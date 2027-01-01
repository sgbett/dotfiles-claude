# frozen_string_literal: true

require_relative 'checkout'
require_relative 'gh'
require_relative 'identifiers'
require_relative 'outcome'
require_relative 'remote_url'

module SkillSupport
  # Where what a skill was given lives: the repository origin resolves to,
  # for an argument that names none, and a host gh is logged in to, checked
  # before any request to it, as every fact the scripts act on comes from
  # there. The skill's Reasons word the stop and the ask.
  class RepositoryLocator
    HOST_NOT_LOGGED_IN = :host_not_logged_in
    NO_ORIGIN = :no_origin
    ORIGIN_FIELDS = %w[nameWithOwner url].freeze
    URL_HOST = %r{\Ahttps?://(?<host>[^/]+)/}

    def initialize(runner, reasons:)
      @runner = runner
      @reasons = reasons
      @checkout = Checkout.new(runner)
      @logged_in = {}
    end

    # Yields the host and nameWithOwner of the repository origin resolves to,
    # and returns what the block returns; or returns the stop or ask that
    # comes first. That is as gh resolves origin's URL: the repository is
    # never parsed from the URL, which can be an alias. Its host is, to check
    # before gh is asked.
    def through_origin
      url = @checkout.origin_url
      host = url && origin_host(url)
      return no_origin unless host
      return not_logged_in(host) unless logged_in?(host)

      origin = view(url, host)
      return no_origin unless origin

      host = answered_host(origin['url'])
      repository = Identifiers.repository!(origin['nameWithOwner'])
      on_logged_in_host(host) { yield host, repository }
    end

    # Yields once gh is logged in to +host+, and returns what the block
    # returns; or returns the stop.
    def on_logged_in_host(host)
      return not_logged_in(host) unless logged_in?(host)

      yield
    end

    private

    def logged_in?(host)
      @logged_in.fetch(host) { @logged_in[host] = Gh.new(host: host, runner: @runner).logged_in? }
    end

    # nil for a local path, and for a host alias that isn't a host name.
    def origin_host(url)
      Identifiers.host!(RemoteUrl.host(url))
    rescue InvalidIdentifier
      nil
    end

    # nil when origin's URL is one gh would read as a local path and resolve
    # against github.com.
    def view(url, host)
      Gh.new(host: host, runner: @runner).repo_view(url, ORIGIN_FIELDS)
    rescue InvalidIdentifier => e
      raise unless e.kind == :repository_url
    end

    def answered_host(url)
      match = URL_HOST.match(url.to_s)
      raise UnexpectedResponse, 'gh repo view returned no repository URL' unless match

      Identifiers.host!(match[:host])
    end

    def no_origin
      Outcome.ask([@reasons.ask(NO_ORIGIN)])
    end

    def not_logged_in(host)
      @reasons.stop(HOST_NOT_LOGGED_IN, host: host)
    end
  end
end
