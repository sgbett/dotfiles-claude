# frozen_string_literal: true

module SkillSupport
  module Testing
    # The contents API reads of one repository at one ref, as the fake
    # runner answers them. A spec that includes it defines +repository+ and
    # +ref+.
    module ContentsAnswers
      def contents_call(path)
        ['gh', 'api', '--hostname', 'github.com', '-X', 'GET', "repos/#{repository}/contents/#{path}", '-f',
         "ref=#{ref}"]
      end

      # A read of +path+ answered with +body+, or with the recorded 404 for
      # nil.
      def expect_contents(path, body)
        return fake_runner.expect_call(contents_call(path), stdout: JSON.generate(body)) if body

        fake_runner.expect_call(contents_call(path), exit_status: 1, stdout: fixture('contents/not-found.json'),
                                                     stderr: fixture('contents/not-found.stderr'))
      end

      # Each of +paths+ answered with the recorded 404.
      def expect_absent(*paths)
        paths.each { |path| expect_contents(path, nil) }
      end

      # The contents API's answer for a file holding +text+.
      def contents_file(path, text)
        { 'name' => File.basename(path), 'path' => path, 'type' => 'file', 'encoding' => 'base64',
          'content' => [text].pack('m') }
      end

      # A directory's listing of +entries+, each a [path, type].
      def listing(*entries)
        entries.map { |path, type| { 'name' => File.basename(path), 'path' => path, 'type' => type } }
      end
    end
  end
end
