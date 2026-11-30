# frozen_string_literal: true

require 'json'

module Zanoria
  # The handoff wiring files each harness gets: the session-boundary file plus
  # the user-invocable manual save trigger, as a path and its content. Content
  # lives here, out of the install machinery, because it is per harness prose.
  module HarnessFiles
    # One file of handoff wiring for a harness.
    HandoffFile = Struct.new(:path, :content, keyword_init: true)

    # Session start loads the note, session end saves it, with the matcher
    # omitted so the hooks cover every session source / end reason. Claude Code
    # reads `.claude/settings.json`; Codex reads `.codex/hooks.json` from its
    # trusted project layer, which requires a review before a non-managed hook
    # runs.
    SESSION_HOOKS = {
      'hooks' => {
        'SessionStart' => [{ 'hooks' => [{ 'type' => 'command', 'command' => 'zanoria load' }] }],
        'SessionEnd' => [{ 'hooks' => [{ 'type' => 'command', 'command' => 'zanoria save' }] }]
      }
    }.to_json

    # OpenCode has no session-lifecycle hook event to point at, but its plugin
    # event stream carries the session lifecycle: `session.created` opens a
    # session and the execution terminal events close the work it was opened
    # for, which is the session-end signal for the handoff. The plugin
    # subscribes and shells out to the same commands the manual trigger runs.
    # OpenCode loads server plugins under `.opencode/plugins/` with no further
    # wiring.
    OPENDCODE_PLUGIN_SOURCE = <<~TS.chomp
      import { Plugin } from "@opencode/plugin"

      const run = async (args: string[]) => {
        const proc = Bun.spawn(["zanoria", ...args], { stdout: "pipe", stderr: "pipe" })
        await proc.exited
      }

      export default Plugin.define({
        id: "zanoria",
        async setup(ctx) {
          const controller = new AbortController()
          void (async () => {
            for await (const event of ctx.event.subscribe({
              types: [
                "session.created",
                "session.execution.succeeded",
                "session.execution.failed",
                "session.execution.interrupted",
              ],
              signal: controller.signal,
            })) {
              if (event.type === "session.created") {
                await run(["load"])
              } else if (
                event.type === "session.execution.succeeded" ||
                event.type === "session.execution.failed" ||
                event.type === "session.execution.interrupted"
              ) {
                await run(["save"])
              }
            }
          })()
          return () => controller.abort()
        },
      })
    TS

    module_function

    # Every harness this version knows how to wire, as a list of handoff files
    # per harness. The key order is the order `init` reports and stages them in.
    def handoff_wirings
      {
        'claude_code' => claude_code_wiring,
        'codex' => codex_wiring,
        'opencode' => opencode_wiring
      }
    end

    def claude_code_wiring
      [
        HandoffFile.new(path: '.claude/settings.json', content: SESSION_HOOKS),
        HandoffFile.new(path: '.claude/commands/zanoria-save.md', content: save_command_markdown)
      ]
    end

    def codex_wiring
      [HandoffFile.new(path: '.codex/hooks.json', content: SESSION_HOOKS)]
    end

    def opencode_wiring
      [
        HandoffFile.new(path: '.opencode/plugins/zanoria/index.ts', content: OPENDCODE_PLUGIN_SOURCE),
        HandoffFile.new(path: '.opencode/commands/zanoria-save.md', content: save_command_markdown)
      ]
    end

    # The command a harness exposes to run a save the user chooses to fire.
    # OpenCode names its user-invocable commands in `.opencode/commands`; the
    # Claude Code copy lives in `.claude/commands`. OpenCode additionally gets
    # an automatic plugin (see `OPENDCODE_PLUGIN_SOURCE`) that runs the same pair
    # at the session boundary, so this stays as the user-triggered path.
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
  end
end
