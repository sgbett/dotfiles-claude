# frozen_string_literal: true

RSpec.describe SkillSupport::RecordLock do
  let(:directory) { File.join(sandbox.work_directory, '.git', 'example-skill') }
  let(:path) { File.join(directory, 'example.lock') }

  # Holds the lock at +path+ from another open file, as a second process
  # would, until the block returns.
  def held_elsewhere
    FileUtils.mkdir_p(directory)
    File.open(path, File::RDWR | File::CREAT, 0o600) do |file|
      file.flock(File::LOCK_EX)
      yield
    end
  end

  describe '.hold' do
    it 'runs the block with the lock held, in a file 0600 in a directory 0700, and returns what it returns' do
      result = described_class.hold(path) do
        File.open(path) { |file| expect(file.flock(File::LOCK_EX | File::LOCK_NB)).to be(false) }
        :done
      end

      expect([result, File.stat(directory).mode & 0o777, File.stat(path).mode & 0o777]).to eq([:done, 0o700, 0o600])
      File.open(path) { |file| expect(file.flock(File::LOCK_EX | File::LOCK_NB)).to eq(0) }
    end

    it 'waits for a lock held elsewhere, then fails as a tool once the wait is over, never running the block' do
      ran = false

      held_elsewhere do
        expect { described_class.hold(path, wait: 0.2) { ran = true } }
          .to raise_error(SkillSupport::LockTimeout, /run one record call at a time/)
      end
      expect(ran).to be(false)
    end

    it 'releases the lock when the block raises' do
      expect { described_class.hold(path) { raise ArgumentError, 'failed' } }.to raise_error(ArgumentError)

      expect(described_class.hold(path, wait: 0) { :again }).to eq(:again)
    end

    it 'refuses a lock file that is a symlink or not a regular file, and a directory that is a symlink' do
      FileUtils.mkdir_p(directory)
      File.symlink(sandbox.path('elsewhere'), path)
      expect { described_class.hold(path) { nil } }.to raise_error(SkillSupport::UnsafePrivatePath, /is a symlink/)

      File.delete(path)
      File.mkfifo(path)
      expect { described_class.hold(path) { nil } }
        .to raise_error(SkillSupport::UnsafePrivatePath, /not a regular file/)

      FileUtils.rm_rf(directory)
      File.symlink(sandbox.path('decoy'), directory)
      expect { described_class.hold(path) { nil } }.to raise_error(SkillSupport::UnsafePrivatePath, /is a symlink/)
      expect(File.exist?(sandbox.path('elsewhere'))).to be(false)
    end
  end
end
