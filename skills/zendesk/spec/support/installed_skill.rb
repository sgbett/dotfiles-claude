# frozen_string_literal: true

# The scripts load their library from ~/.claude, so HOME holds a link to this
# checkout's copy.
RSpec.shared_context 'with the zendesk skill installed' do
  let(:home) do
    sandbox.path('home').tap do |path|
      skills = File.join(path, '.claude', 'skills')
      FileUtils.mkdir_p(skills)
      FileUtils.ln_s(File.join(repository_root, 'skills', 'zendesk'), skills)
    end
  end
end
