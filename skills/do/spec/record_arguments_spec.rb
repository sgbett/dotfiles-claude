# frozen_string_literal: true

require_relative '../lib/do/record_arguments'

RSpec.describe Do::RecordArguments do
  def parse(*arguments)
    described_class.parse(arguments, runner: SkillSupport::CommandRunner.new)
  end

  def options(*arguments)
    parse(*arguments).to_h.compact
  end

  it 'reads each subcommand, the issue, then its flags in any order' do
    digest = 'e' * 64

    expect(options('closes', '24', '--verified-boxes', '2,1,2', '--base', 'feat/24+x', '--boxes-digest', digest,
                   '--verified-items', 'L1,#31,example-owner/upstream#5,P4'))
      .to eq(command: 'closes', reference: '24', base: 'feat/24+x', verified_boxes: [2, 1], boxes_digest: digest,
             verified_items: %w[L1 #31 example-owner/upstream#5 P4], dry_run: false)
    expect(options('closes', '24', '--dry-run', '--branch', 'feat/#48+x', '--base', 'master',
                   '--push-remote', 'origin'))
      .to eq(command: 'closes', reference: '24', base: 'master', branch: 'feat/#48+x', push_remote: 'origin',
             dry_run: true)
    expect([options('tick', '24', '--dry-run', '--ledger', 'L2'),
            options('tick', '24', '--boxes-digest', digest, '--issue-boxes', '3')])
      .to eq([{ command: 'tick', reference: '24', ledger: ['L2'], dry_run: true },
              { command: 'tick', reference: '24', issue_boxes: [3], boxes_digest: digest, dry_run: false }])
  end

  it 'reads the gate actions, with answers and states as the gate file and the ledger write them' do
    parsed = [options('gate', 'add', '24', '--finding-file', '/scratch/finding.md'),
              options('gate', 'answer', '24', '--k', 'G2', '--answer', 'fix-here'),
              options('gate', 'publish', '24', '--k', 'G2', '--dry-run'),
              options('gate', 'mark', '24', '--state', 'user-decided', '--k', 'G2')]

    expect(parsed.map { |option| option.except(:reference) })
      .to eq([{ command: 'gate add', finding_file: '/scratch/finding.md', dry_run: false },
              { command: 'gate answer', k: 'G2', answer: 'fix here', dry_run: false },
              { command: 'gate publish', k: 'G2', dry_run: true },
              { command: 'gate mark', k: 'G2', state: 'user decided', dry_run: false }])
  end

  it 'reads sub-issue' do
    expect(options('sub-issue', '24', '--item', 'L3', '--number', '31'))
      .to eq(command: 'sub-issue', reference: '24', item: 'L3', number: 31, dry_run: false)
  end

  it "reads the yes to the scripts' checkout that every subcommand takes" do
    digest = 'c' * 64

    expect([options('closes', '24', '--accept-scripts', digest, '--base', 'master')[:accept_scripts],
            options('gate', 'publish', '24', '--k', 'G1', '--accept-scripts', digest)[:accept_scripts]])
      .to eq([digest, digest])
  end

  it 'refuses an unknown subcommand, a missing issue, a flag missing, unknown, repeated or unpaired, box ' \
     'positions without the digest of the body they were counted in, or a digest without them, a dry run of ' \
     'closes without the branch it would write to, and the branch without the push remote, or the other way round' do
    twice = %W[--accept-scripts #{'c' * 64} --accept-scripts #{'d' * 64}]
    [[], %w[close 24 --base master], %w[gate 24], %w[gate open 24 --k G1], %w[closes --base master],
     %w[closes 24], %w[closes 24 --base master --base main], %w[closes 24 --base master --dry-run],
     %w[closes 24 --base], %w[tick 24], %w[tick 24 --ledger L1 --issue-boxes 1],
     %w[tick 24 --ledger L1 --dry-run --dry-run], %w[gate add 24 --k G1],
     %w[gate answer 24 --k G1 --dry-run --answer advisory], %w[sub-issue 24 --item L1],
     %w[closes 24 --base=master], %w[tick 24 --ledger L1] + twice, %w[closes 24 --base master --verified-boxes 1],
     %w[tick 24 --issue-boxes 1], %W[tick 24 --ledger L1 --boxes-digest #{'e' * 64}], %w[closes 24 --branch x],
     %w[closes 24 --base master --branch x --push-remote origin --dry-run --dry-run],
     %w[closes 24 --base master --branch x], %w[closes 24 --base master --push-remote origin],
     %w[closes 24 --base master --push-remote origin --dry-run]].each do |arguments|
      expect { parse(*arguments) }.to raise_error(Do::RecordUsageError, /usage: record closes/), arguments.inspect
    end
  end

  it 'refuses any value that is not valid, or could be read as an option' do
    { %w[closes --base] => ['-master', 'a..b'],
      %w[closes --base master --verified-items] => ['', 'L1,', 'L0', 'X1', '#0', 'a b#1', '-L1', 'Gate G1'],
      %W[closes --base master --boxes-digest #{'e' * 64} --verified-boxes] => ['0', '1,,2', 'one', '-1'],
      %w[closes --base master --verified-boxes 1 --boxes-digest] => ['E' * 64, 'e' * 63, 'yes', '-x'],
      %w[gate-answer --k G1 --answer] => ['fix here', 'yes'],
      %w[gate-mark --k G1 --state] => ['user decided', 'open'],
      %w[gate-publish --k] => %w[1 G0 g1 G1x],
      %w[gate-add --finding-file] => ['-f', "a\nb"],
      %w[closes --base master --push-remote origin --branch] => ['-x', 'a..b', 'x y'],
      %w[closes --base master --branch x --push-remote] => ['-origin', 'a/b', 'x y'],
      %w[closes --base master --accept-scripts] => ['C' * 64, 'c' * 63, 'yes'],
      %w[sub-issue --number 31 --item] => %w[#31 L1a G1], %w[sub-issue --item L1 --number] => %w[0 -3 x] }
      .each do |(command, *flags), values|
        values.each do |value|
          arguments = [*command.sub(/\Agate-/, 'gate ').split, '24', *flags, value]
          expect { parse(*arguments) }.to raise_error(SkillSupport::InvalidIdentifier), arguments.inspect
        end
      end
  end
end
