# Design

## Context

The handoff loop is a documented convention (`start with load`, `finish with
save`) enforced today by human discipline and agent memory. The proposal moves
the boundary into the harness session itself, so the loop runs without anyone
choosing to follow it.

## Goals

- Keep the tool simple: one command pair, plain text note, no new commands.
- Make the automatic run feel like the tool's existing behaviour, not a new one.

## Non-goals

- New harness support inside the tool's own runtime. The tool stays
  harness-agnostic; the integration is the harness's job, via its hooks/skills.
- Changing the note format, `save` semantics, or the lint/refusal behaviour.

## Decisions

### D1: The core is untouched

`load` and `save` keep their contracts. The automatic wiring calls them; it does
not fork their behaviour. An automatic save without a task is a plain save, so
the Task is kept and the existing refusal rules (destructive lint, paragraph
loss without `--replace-task`) still hold.

### D2: Trigger through the harness, protocol through the skill

- The lifecycle hook (session start / session end) triggers the commands.
- The skill carries the protocol: when to load, when to save, what to do when
  no note exists.

### D3: Failure semantics

- A session start that finds no note runs `load` anyway; the command's "nothing
  was handed off" answer is the protocol's empty case.
- A session-end save that refuses writes nothing, which is the safe state, and
  the refusal is surfaced rather than silenced blindly.

### D4: Order of work

Wire the harnesses whose session-lifecycle hooks already exist, claude-code,
codex, and opencode among the first candidates, verifying each one's event names
and failure handling before wiring it.

## Open questions

- Exact session-lifecycle event names and failure handling per harness.
- Whether the automatic save should ever pass `--replace-task` (currently: never
  automatically).
- Whether a crashed session should get any flush behaviour beyond the
  session-end hook.
