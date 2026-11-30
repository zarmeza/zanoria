# frozen_string_literal: true

require_relative '../lib/zanoria'
require_relative 'spec_helper'

RSpec.describe Zanoria::Init do
  # `Init.run` takes absolute paths, the way the CLI resolves them.
  def run_init(task: nil, files: nil)
    files ||= [File.join(Zanoria::Repo.root, 'AGENTS.md')]
    described_class.run(files: files, task: task)
  end

  describe 'the note' do
    it 'creates one when the repo has none' do
      in_repo do |dir|
        result = run_init(task: 'Wire up handoffs')

        expect(result).to be_note_created
        record = Zanoria::Record.load(File.join(dir, '.carrot.md'))
        expect(record.task).to eq('Wire up handoffs')
      end
    end

    it 'leaves every human section a prompt when no task is given' do
      in_repo do |dir|
        run_init
        record = Zanoria::Record.load(File.join(dir, '.carrot.md'))

        human = Zanoria::Record::SECTIONS.keys - [:state]
        expect(human.map { |key| record[key] }).to all(match(Zanoria::Template::PROMPT_RE))

        # `State` is the exception and is expected to hold real content: it is
        # derived from git, not authored.
        expect(record.state).to include('no commits yet')
      end
    end

    # The property that matters most. `Tried and failed` exists nowhere but the
    # note, and an `init` that rewrote it would destroy the only copy.
    it 'never rewrites a note that already exists' do
      in_repo do |dir|
        path = File.join(dir, '.carrot.md')
        File.write(path, "## Task\n\nReal work.\n\n## Tried and failed\n\nTried the thing.\n")
        before = File.binread(path)

        result = run_init(task: 'a task that must not win')

        expect(result).not_to be_note_created
        expect(File.binread(path)).to eq(before)
        expect(Zanoria::Record.load(path).attempts).to eq('Tried the thing.')
      end
    end
  end

  describe 'which instruction files get wired' do
    # The repository decides. A `CLAUDE.md` that `init` ignores is a file
    # Claude Code reads in preference to the `AGENTS.md` `init` would create,
    # so the handoff would be wired into a file nobody opens.
    it 'wires the instruction file the repository already has' do
      in_repo do |dir|
        File.write(File.join(dir, 'CLAUDE.md'), "# Project\n")

        expect(described_class.default_files(root: dir)).to eq(['CLAUDE.md'])
      end
    end

    # Claude Code reads `CLAUDE.md` and opencode reads `AGENTS.md`, so a
    # repository with both needs the block in each of them.
    it 'wires both when the repository has both' do
      in_repo do |dir|
        File.write(File.join(dir, 'AGENTS.md'), "# Agents\n")
        File.write(File.join(dir, 'CLAUDE.md'), "# Project\n")

        expect(described_class.default_files(root: dir)).to eq(%w[AGENTS.md CLAUDE.md])
      end
    end

    it 'falls back to AGENTS.md when the repository has neither' do
      in_repo do |dir|
        expect(described_class.default_files(root: dir)).to eq(['AGENTS.md'])
      end
    end

    # An instruction file that is not at the repository root is not the one a
    # tool reads, and `init` resolves these at the root for that reason.
    it 'ignores instruction files that are not at the repository root' do
      in_repo do |dir|
        FileUtils.mkdir_p(File.join(dir, 'docs'))
        File.write(File.join(dir, 'docs', 'CLAUDE.md'), "# Nested\n")

        expect(described_class.default_files(root: dir)).to eq(['AGENTS.md'])
      end
    end
  end

  describe 'git staging' do
    it 'stages the note and the instruction file' do
      in_repo do |dir|
        run_init

        staged = git(dir, 'diff', '--cached', '--name-only').lines.map(&:strip)
        expect(staged).to include('.carrot.md', 'AGENTS.md')
      end
    end

    it 'refuses to stage a path outside the repository' do
      in_repo do |dir|
        outside = File.join(File.dirname(dir), 'outside-AGENTS.md')
        result = described_class.run(files: [outside], task: nil)

        expect(result.outside).to eq([outside])
        expect(result.staged_paths).not_to include(outside)
        expect(File).to exist(outside)
      end
    end

    # `/srv/repo-other` starts with `/srv/repo` as a string. A bare prefix
    # comparison would stage it, and `git add` would then fail the whole run.
    it 'does not mistake a sibling directory prefix for the repository' do
      in_repo do |dir|
        sibling = "#{dir}-other"
        FileUtils.mkdir_p(sibling)
        path = File.join(sibling, 'AGENTS.md')

        result = described_class.run(files: [path], task: nil)

        expect(result.outside).to eq([path])
      end
    end

    it 'stages nothing outside a repository' do
      Dir.mktmpdir do |dir|
        allow(Zanoria::Git).to receive(:root).and_return(nil)
        Dir.chdir(dir) { run_init }

        expect(Dir.children(dir)).to contain_exactly('.carrot.md', '.claude', 'AGENTS.md', '.codex', '.opencode')
      end
    end

    # `init` used to stage the instruction file even when only the note
    # changed. `git add` on an unchanged file is a no-op, and reporting it as
    # staged claimed the tool had done something it had not.
    it 'stages only what changed' do
      in_repo do |dir|
        run_init
        git(dir, 'add', '-A')
        git(dir, 'commit', '--quiet', '-m', 'Wired')
        File.delete(File.join(dir, '.carrot.md'))

        result = run_init

        expect(result.staged_relative(File.realpath(dir))).to eq(['.carrot.md'])
      end
    end

    # `git add` stages the paths it can and still exits 1, so one grouped
    # call can say that something failed but never which. The note is the
    # path that matters most: it is the only copy of the handoff.
    it 'stages the paths it can and says which it could not' do
      in_repo do |dir|
        commit_all(dir)
        File.write(File.join(dir, '.gitignore'), ".carrot.md\n")

        result = run_init

        expect(result.staged_relative(File.realpath(dir))).to eq(
          ['AGENTS.md', '.claude/settings.json', '.claude/commands/zanoria-save.md', '.codex/hooks.json',
           '.opencode/plugins/zanoria/index.ts', '.opencode/commands/zanoria-save.md']
        )
        expect(result.failures.map { |failure| failure[:path] }).to eq([File.join(dir, '.carrot.md')])
        expect(result.failures.first[:reason]).to match(/ignored/)
        expect(git(dir, 'diff', '--cached', '--name-only').lines.map(&:strip)).to contain_exactly(
          'AGENTS.md', '.claude/settings.json', '.claude/commands/zanoria-save.md', '.codex/hooks.json',
          '.opencode/plugins/zanoria/index.ts', '.opencode/commands/zanoria-save.md'
        )
      end
    end
  end

  describe 'reporting' do
    it 'reports paths relative to the repository root' do
      in_repo do |dir|
        result = run_init
        expect(result.staged_relative(File.realpath(dir))).to contain_exactly(
          '.carrot.md', '.claude/settings.json', '.claude/commands/zanoria-save.md', '.codex/hooks.json',
          '.opencode/plugins/zanoria/index.ts', '.opencode/commands/zanoria-save.md', 'AGENTS.md'
        )
      end
    end

    it 'separates files it changed from files already current' do
      in_repo do |_dir|
        run_init
        second = run_init

        expect(second.wired_changed).to be_empty
        expect(second.wired_current.size).to eq(1)
      end
    end
  end
end
