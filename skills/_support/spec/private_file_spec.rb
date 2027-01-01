# frozen_string_literal: true

RSpec.describe SkillSupport::PrivateFile do
  let(:directory) { sandbox.path('private') }
  let(:path) { File.join(directory, 'record.md') }

  it 'makes a missing directory 0700 and the file 0600' do
    described_class.write(path, "text\n")

    expect([File.stat(directory).mode & 0o777, File.stat(path).mode & 0o777, File.read(path)])
      .to eq([0o700, 0o600, "text\n"])
  end

  it 'tightens a directory that was looser, and replaces a file that was' do
    FileUtils.mkdir_p(directory, mode: 0o755)
    File.write(path, 'old')
    File.chmod(0o644, path)
    described_class.write(path, 'new')

    expect([File.stat(directory).mode & 0o777, File.stat(path).mode & 0o777, File.read(path)])
      .to eq([0o700, 0o600, 'new'])
    expect(Dir.children(directory)).to eq(['record.md'])
  end

  it 'refuses a directory reached through a symlink, writing nothing there' do
    decoy = sandbox.path('decoy')
    FileUtils.mkdir_p(decoy)
    File.symlink(decoy, directory)

    expect { described_class.write(path, 'text') }.to raise_error(SkillSupport::UnsafePrivatePath, /is a symlink/)
    expect(Dir.children(decoy)).to be_empty
  end

  it 'replaces a symlink at the path rather than writing through it' do
    target = sandbox.path('target.md')
    File.write(target, 'untouched')
    FileUtils.mkdir_p(directory)
    File.symlink(target, path)
    described_class.write(path, 'text')

    expect([File.symlink?(path), File.read(path), File.read(target)]).to eq([false, 'text', 'untouched'])
  end

  it 'leaves the old file as it was, and nothing beside it, when the write fails' do
    FileUtils.mkdir_p(directory)
    File.write(path, 'old')
    allow(File).to receive(:rename).and_raise(Errno::EXDEV)

    expect { described_class.write(path, 'new') }.to raise_error(Errno::EXDEV)
    expect([File.read(path), Dir.children(directory)]).to eq(['old', ['record.md']])
  end

  describe '.read' do
    it 'gives the text as UTF-8, an invalid byte replaced' do
      FileUtils.mkdir_p(directory)
      File.binwrite(path, "caf\u00e9 \xFF\n")

      expect(described_class.read(path)).to eq("caf\u00e9 \uFFFD\n")
    end

    it 'gives nil when the file, or its directory, is missing' do
      expect(described_class.read(path)).to be_nil
      FileUtils.mkdir_p(directory)
      expect(described_class.read(path)).to be_nil
    end

    it 'refuses a directory that is a symlink' do
      decoy = sandbox.path('decoy')
      FileUtils.mkdir_p(decoy)
      File.write(File.join(decoy, 'record.md'), 'text')
      File.symlink(decoy, directory)

      expect { described_class.read(path) }.to raise_error(SkillSupport::UnsafePrivatePath, /private is a symlink/)
    end

    it 'refuses a symlink as the file' do
      File.write(sandbox.path('target.md'), 'text')
      FileUtils.mkdir_p(directory)
      File.symlink(sandbox.path('target.md'), path)

      expect { described_class.read(path) }.to raise_error(SkillSupport::UnsafePrivatePath, /record.md is a symlink/)
    end

    it 'refuses anything but a regular file, without waiting on a FIFO' do
      FileUtils.mkdir_p(directory)
      File.mkfifo(path)

      expect { described_class.read(path) }.to raise_error(SkillSupport::UnsafePrivatePath, /not a regular file/)
    end
  end
end
