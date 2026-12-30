# frozen_string_literal: true

module Zendesk
  module Testing
    # A curl first on PATH that answers as Zendesk would and records each
    # address asked for, so that no script under test makes a real request.
    class FakeZendesk
      CURL = <<~'SH'
        #!/bin/sh
        for argument in "$@"; do
          case "$argument" in http://*|https://*) address=$argument ;; esac
        done
        printf '%s\n' "$address" >> "$FAKE_ADDRESSES"
        case "$address" in
          */oauth/tokens) printf '%s\n200' "$FAKE_TOKEN" ;;
          */incremental/*) printf '%s\n200' "$FAKE_TICKETS" ;;
          */comments.json) printf '%s\n200' "$FAKE_COMMENTS" ;;
          */tickets/*) printf '%s\n200' "$FAKE_TICKET" ;;
          */users/*) id=${address##*/}
            printf '%s\n200' "$(printf '%s' "$FAKE_USERS" | jq --arg id "${id%.json}" '{user: .[$id]}')" ;;
          *) printf '%s' "$FAKE_ATTACHMENT_STATUS" ;;
        esac
      SH
      CREDENTIALS = { 'ZENDESK_SUBDOMAIN' => 'example', 'ZENDESK_CLIENT_ID' => 'id',
                      'ZENDESK_CLIENT_SECRET' => 'secret' }.freeze
      TICKETS = { tickets: [{ id: 1, updated_at: '2026-01-01T00:00:00Z', custom_fields: [{ id: 9, value: 'x' }] }],
                  end_of_stream: true }.freeze

      DEFAULTS = { expires_in: 7200, ticket: {}, users: {}, attachments: [], attachment_status: 200 }.freeze

      def initialize(sandbox, **replies)
        @sandbox = sandbox
        replies = DEFAULTS.merge(replies)
        @attachment_status = replies[:attachment_status].to_s
        @answers = { 'FAKE_TOKEN' => { access_token: 'example-token', expires_in: replies[:expires_in] },
                     'FAKE_TICKETS' => TICKETS, 'FAKE_TICKET' => { ticket: replies[:ticket] },
                     'FAKE_USERS' => replies[:users],
                     'FAKE_COMMENTS' => { comments: [{ author_id: 5, attachments: replies[:attachments] }] } }
        install_curl
      end

      def environment
        CREDENTIALS.merge(@answers.transform_values { |answer| JSON.generate(answer) })
                   .merge('PATH' => [bin, ENV.fetch('PATH')].join(File::PATH_SEPARATOR),
                          'ZENDESK_TOKEN_CACHE_DIR' => @sandbox.path('cache'), 'FAKE_ADDRESSES' => addresses_file,
                          'FAKE_ATTACHMENT_STATUS' => @attachment_status)
      end

      def cached_expiry
        Integer(File.read(@sandbox.path('cache', 'oauth-token')).split.first, 10)
      end

      # Every address but Zendesk's own API and sign-in.
      def other_addresses
        File.readlines(addresses_file, chomp: true).grep_v(%r{\Ahttps://example\.zendesk\.com/(api|oauth)/})
      end

      private

      def install_curl
        FileUtils.mkdir_p(bin)
        File.write(File.join(bin, 'curl'), CURL)
        File.chmod(0o755, File.join(bin, 'curl'))
      end

      def bin
        @sandbox.path('fake-bin')
      end

      def addresses_file
        @sandbox.path('addresses')
      end
    end
  end
end
