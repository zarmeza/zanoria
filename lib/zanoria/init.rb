# frozen_string_literal: true

require 'date'

module Zanoria
  # One-time setup for a repository: the note, the agent wiring, and the git
  # tracking that makes both of them durable.
  #
  # `init` is scaffolding and `save` is content. The split matters most in the
  # refusal below: `save` may rewrite the note on every call, but `init` will not
  # touch a note that already exists, because the sections it holds are the only
  # record of what was tried and there is no second copy of them anywhere.
  #
  # Lives outside `CLI` because the orchestration is long enough to matter on its
  # own and is worth testing without going through argument dispatch.
  module Init
    # The instruction files a repository may already have, and therefore the
    # ones worth wiring.
    #
    # `AGENTS.md` comes first because it is the name the most tools read:
    # Codex, opencode, and Claude Code itself when the repository has no
    # `CLAUDE.md`. `CLAUDE.md` is here because Claude Code reads it in
    # preference to an `AGENTS.md`, so in a repository that uses that name it
    # is the file the instructions have to reach.
    CANDIDATE_FILES = %w[AGENTS.md CLAUDE.md].freeze

    # What gets created when the repository has neither.
    FALLBACK_FILES = ['AGENTS.md'].freeze

    Result = Struct.new(:note, :note_created, :wired, :staged_paths, :failures, :outside, keyword_init: true) do
      def note_created?
        note_created
      end

      def wired_changed
        wired.select(&:changed?)
      end

      def wired_current
        wired.reject(&:changed?)
      end

      # Paths relative to the repo root, which is how they read in the suggested
      # `git commit` line and how the person typing it would write them.
      def staged_relative(root)
        staged_paths.map { |path| relative(path, root) }
      end

      # The paths git refused, and why, relative to the repo root.
      def failures_relative(root)
        failures.map { |failure| failure.merge(path: relative(failure[:path], root)) }
      end

      def outside_relative(root)
        outside.map { |path| relative(path, root) }
      end

      private

      def relative(path, root)
        prefix = root.end_with?(File::SEPARATOR) ? root : "#{root}#{File::SEPARATOR}"
        path.start_with?(prefix) ? path.delete_prefix(prefix) : path
      end
    end

    module_function

    # The instruction files to wire when the caller named none.
    #
    # The repository decides, not the tool. Claude Code reads `CLAUDE.md` in
    # preference to an `AGENTS.md`, so wiring an `AGENTS.md` into a repository
    # that has a `CLAUDE.md` leaves the handoff in a file nobody reads — the
    # note is created and the instructions never arrive. Wiring the files the
    # repository already has puts the block where that repository's agent
    # looks for it.
    #
    # A repository with both is wired in both, on purpose: Claude Code reads
    # `CLAUDE.md` and opencode reads `AGENTS.md`, and each tool needs the
    # block in the file it reads. The block is marked and idempotent, so the
    # two copies are replaced in place rather than stacked.
    #
    # With neither file present, `AGENTS.md` is created: it is the name the
    # most tools read, and a repository with no instruction file yet is a
    # repository that has not chosen one.
    def default_files(root: Zanoria::Repo.root)
      existing = CANDIDATE_FILES.select { |name| File.exist?(File.join(root, name)) }

      existing.empty? ? FALLBACK_FILES : existing
    end

    # Wire `files`, create the note if the repository has none, and stage
    # whatever landed inside the repository.
    def run(files:, task: nil)
      note, created = create_note(task)
      wired = files.map { |path| Wiring.apply(path) }
      handoff_wiring = install_harness

      inside, outside = split_by_repo(wired.map(&:path) + [note] + handoff_wiring)
      staged = stage_inside(inside)

      Result.new(
        note: note,
        note_created: created,
        wired: wired,
        staged_paths: staged.paths,
        failures: staged.failed,
        outside: outside
      )
    end

    # Stage what is inside the repository, when there is one.
    #
    # Outside a repository there is nothing to stage into, and `git add`
    # would fail with a message about there being no repository — noise
    # about a situation the CLI already reports in its own words.
    def stage_inside(paths)
      return Git::Staged.new(paths: [], failed: []) if paths.empty? || !Zanoria::Repo.in_repo?

      Git.stage(paths)
    end

    # Install the harness wiring the automatic handoff is delivered through,
    # and return the paths that changed, so staging and reporting treat them
    # like any other file `init` writes. The writes themselves are idempotent
    # and live in `Zanoria::Harness`; the files themselves are chosen in
    # `Zanoria::HarnessFiles`.
    def install_harness
      Zanoria::HarnessFiles.handoff_wirings.keys.flat_map do |harness|
        installed = Zanoria::Harness.install(root: Zanoria::Repo.root, harness: harness)
        installed.select { |result| result.changed? || result.created? }.map(&:path)
      end
    end

    # Write the note, but only when there is not one already.
    #
    # `task` seeds the `Task` section on creation and is ignored otherwise, so
    # re-running `init` with a fresh task line cannot quietly reword a note that
    # an agent has since filled in.
    def create_note(task)
      path = Zanoria::Repo.path
      return [path, false] if File.exist?(path)

      record = Record.new({ task: task.to_s }, path: path).with_started_at(Date.today.iso8601)
      [Store.write(path, Template.render(record)), true]
    end

    def split_by_repo(paths)
      return [paths, []] unless Zanoria::Repo.in_repo?

      paths.partition { |path| inside_repo?(path) }
    end

    # Whether `path` resolves under the repository root.
    #
    # Compared with a trailing separator rather than a bare prefix, because
    # `/srv/repo-other` starts with `/srv/repo` as a string and is a different
    # directory. `git add` would reject the path and take the whole command down
    # with it, which is a poor outcome for an instruction file the person
    # deliberately pointed outside the tree.
    def inside_repo?(path)
      root = File.realpath(Zanoria::Repo.root)
      dir = File.realpath(File.dirname(path))
      prefix = root.end_with?(File::SEPARATOR) ? root : "#{root}#{File::SEPARATOR}"

      dir == root || dir.start_with?(prefix)
    rescue SystemCallError
      false
    end
  end
end
