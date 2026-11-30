# frozen_string_literal: true

require 'fileutils'
require 'json'

module Zanoria
  # Harness-native wiring for the automatic handoff.
  #
  # The commands already exist and are not changing: `zanoria load` prints the
  # note and `zanoria save` writes it. What a harness adds is the session
  # boundary, and this module is the scaffolding that turns a boundary into
  # files a harness can act on — the lifecycle hook that runs the commands at
  # session start and end, plus the user-invocable manual trigger that runs a
  # save the user chooses to fire mid-session. The wiring reuses the commands,
  # which is the design: no new command, option, or note format.
  module Harness
    Result = Struct.new(:harness, :path, :changed, :created, keyword_init: true) do
      def changed?
        changed
      end

      def created?
        created
      end
    end

    # One file of handoff wiring for a harness.
    HandoffFile = Struct.new(:path, :content, keyword_init: true)

    module_function

    # Install the handoff wiring for one harness into the directory `root`.
    #
    # Returns one Result per installed file. Content is compared before
    # writing, so an unchanged file is left byte-identical and reported as
    # changed false, and a missing file is created.
    def install(root:, harness:)
      files = adapters[harness]
      raise Error, "unknown harness #{harness.inspect}" if files.nil?

      files.map { |file| install_file(root: root, harness: harness, file: file) }
    end

    # Every harness this version knows how to wire, as a list of handoff files
    # per harness.
    def adapters
      {
        'claude_code' => claude_code_files,
        'codex' => [HandoffFile.new(path: '.codex/hooks.json', content: codex_hooks_json)],
        'opencode' => [HandoffFile.new(path: '.opencode/commands/zanoria-save.md', content: save_command_markdown)]
      }
    end

    def claude_code_files
      [
        HandoffFile.new(path: '.claude/settings.json', content: claude_code_hooks_json),
        HandoffFile.new(path: '.claude/commands/zanoria-save.md', content: save_command_markdown)
      ]
    end

    def install_file(root:, harness:, file:)
      path = File.join(root, file.path)
      original = File.exist?(path) ? File.read(path) : nil
      changed = original != file.content
      FileUtils.mkdir_p(File.dirname(path)) unless File.exist?(path)
      File.write(path, file.content) if changed

      Result.new(harness: harness, path: path, changed: changed, created: original.nil?)
    rescue SystemCallError => e
      raise Error, "could not write #{path}: #{e.message}"
    end

    # The command a harness exposes to run a save the user chooses to fire.
    # OpenCode names its user-invocable commands in `.opencode/commands`; the
    # Claude Code copy lives in `.claude/commands`. OpenCode has no verified
    # session-lifecycle hook event yet, so for it the manual trigger is the
    # installed surface; the automatic session-boundary wiring for it waits on
    # the lifecycle mapping.
    def save_command_markdown
      <<~MARKDOWN.chomp
        ---
        description: Save the current zanoria handoff note now
        ---

        Run `zanoria save` to checkpoint the handoff note while the session is
        still open. The automatic session-end save does not need this; the user
        chooses to fire it.
      MARKDOWN
    end

    def claude_code_hooks_json
      {
        'hooks' => {
          'SessionStart' => [{ 'hooks' => [{ 'type' => 'command', 'command' => 'zanoria load' }] }],
          'SessionEnd' => [{ 'hooks' => [{ 'type' => 'command', 'command' => 'zanoria save' }] }]
        }
      }.to_json
    end

    # Codex hooks: session start loads the note, session end saves it, with the
    # matcher omitted so the hooks cover every session source / end reason.
    # Codex loads a standalone `.codex/hooks.json` from the trusted project
    # layer, and requires a review before a non-managed hook runs.
    def codex_hooks_json
      {
        'hooks' => {
          'SessionStart' => [{ 'hooks' => [{ 'type' => 'command', 'command' => 'zanoria load' }] }],
          'SessionEnd' => [{ 'hooks' => [{ 'type' => 'command', 'command' => 'zanoria save' }] }]
        }
      }.to_json
    end
  end
end
