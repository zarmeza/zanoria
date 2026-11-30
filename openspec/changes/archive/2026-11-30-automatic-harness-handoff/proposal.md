# Proposal

## Why

The handoff loop is only as reliable as the discipline of whoever runs it: the
wired block says to start a session with `zanoria load` and finish it with
`zanoria save`, and an agent that forgets — or a human that never reads the
block — gets no handoff at all.

The loop was already implemented in the tool's behaviour; it was only a
convention that had to be followed. The proposal moves the trigger to the
harness session boundary: a session start loads the note, a session end saves
it, wired through the harness's own skills/hooks mechanism.

## What Changes

- A harness that exposes session lifecycle hooks may wire the handoff: the load
  command runs at session start, the save command runs at session end.
- The wiring reuses the existing commands and the existing note format — no new
  command, option, or content shape.
- The tool's own behaviour is unchanged; the change is additive harness wiring.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `agent-wiring`: a repository may wire the handoff to run automatically at
  session boundaries through harness-native skills/hooks.

## Impact

Scaffolding and documentation only. No change to `load`, `save`, the note
format, or the CLI surface. Implementation would live in the wiring layer the
block already comes from, plus per-harness assets, and would touch the specs in
`agent-wiring` first.
