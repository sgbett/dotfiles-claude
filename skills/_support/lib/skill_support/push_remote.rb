# frozen_string_literal: true

require_relative 'gh'
require_relative 'identifiers'
require_relative 'remote_url'

module SkillSupport
  # Whether a remote pushes only where a skill may push: every URL it pushes
  # to must be on the repository's host and resolve, through GitHub, to that
  # repository or, where the skill allows one, a fork of it the user can write
  # to. The hosts are all checked before gh is asked about any URL.
  class PushRemote
    VIEW_FIELDS = %w[nameWithOwner parent viewerPermission].freeze
    # A fork to push to is one the user controls, not merely one they can
    # read.
    WRITE_PERMISSIONS = %w[WRITE MAINTAIN ADMIN].freeze
    NOT_A_GH_URL = 'gh reads this URL as a local path, not a repository URL'
    # What a URL may resolve to, by the +forks+ a skill allows.
    ACCEPTED = { writable: %i[this_repository fork], none: %i[this_repository] }.freeze

    # +stop_reason+ is nil when every URL passed. +urls+ are redacted, for
    # reporting; +checked_urls+ are the same URLs as git gave them, for git
    # to reach exactly what passed, and never reported, as a URL can carry a
    # token. +repositories+ are the nameWithOwner each URL resolved to, and
    # +forks+ those that are forks of this repository (on fork_not_writable,
    # the forks the user can't write to); +stderr+ is gh's answer for a URL
    # that didn't resolve.
    Verdict = Struct.new(:remote, :stop_reason, :urls, :checked_urls, :repositories, :forks, :stderr,
                         keyword_init: true) do
      def fork?
        !forks.to_a.empty?
      end
    end

    # What +view+ (gh repo view's nameWithOwner and parent) is to
    # +repository+, ignoring case as GitHub does: :this_repository, :fork for
    # a fork whose parent it is, or :other.
    def self.classify(view, repository)
      return :this_repository if Identifiers.repository!(view['nameWithOwner']).casecmp?(repository)

      parent = view['parent']
      return :other unless parent.is_a?(Hash)

      "#{parent.dig('owner', 'login')}/#{parent['name']}".casecmp?(repository) ? :fork : :other
    end

    # +host+ is the host of this repository and +repository+ its
    # nameWithOwner as GitHub gives it. +forks+ has no default, so that a
    # skill which must push to one exact repository can't allow a fork of it
    # by leaving something out.
    def initialize(checkout:, github:, host:, repository:, forks:)
      @checkout = checkout
      @github = github
      @host = host
      @repository = repository
      @accepted = ACCEPTED.fetch(forks)
    end

    # The Verdict on the remote named +remote+.
    def assess(remote)
      return verdict(remote, :remote_missing) unless @checkout.remote_names.include?(remote)

      urls = @checkout.push_urls(remote)
      return verdict(remote, :remote_missing) if urls.empty?
      return verdict(remote, :host_mismatch, urls) unless urls.all? { |url| RemoteUrl.host(url) == @host }

      resolve(remote, urls)
    end

    private

    def resolve(remote, urls)
      views = urls.map do |url|
        view, stderr = view(url)
        return verdict(remote, :remote_unresolvable, urls, stderr: stderr) unless view

        view
      end
      classified(remote, urls, views)
    end

    def classified(remote, urls, views)
      kinds = views.map { |view| self.class.classify(view, @repository) }
      return verdict(remote, :push_remote_not_this_repository, urls) unless (kinds - @accepted).empty?

      writable(remote, urls, views, views.zip(kinds).filter_map { |view, kind| view if kind == :fork })
    end

    # Passes once the user can write to each of +forks+, the views of forks.
    def writable(remote, urls, views, forks)
      unwritable = forks.reject { |view| WRITE_PERMISSIONS.include?(view['viewerPermission']) }
      return verdict(remote, :fork_not_writable, urls, forks: names(unwritable)) unless unwritable.empty?

      Verdict.new(remote: remote, urls: redacted(urls), checked_urls: urls, repositories: names(views),
                  forks: names(forks))
    end

    # gh's view of +url+, or nil and why it didn't resolve.
    def view(url)
      [@github.repo_view(url, VIEW_FIELDS), nil]
    rescue GhError => e
      [nil, e.stderr.scrub.strip]
    rescue InvalidIdentifier => e
      raise unless e.kind == :repository_url

      [nil, NOT_A_GH_URL]
    end

    def verdict(remote, stop_reason, urls = [], stderr: nil, forks: [])
      Verdict.new(remote: remote, stop_reason: stop_reason, urls: redacted(urls), checked_urls: [], repositories: [],
                  forks: forks, stderr: stderr)
    end

    def names(views)
      views.map { |view| view['nameWithOwner'] }.uniq
    end

    def redacted(urls)
      urls.map { |url| RemoteUrl.redacted(url) }
    end
  end
end
