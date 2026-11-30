# Tasks

## 1. Specify the automatic handoff

- [x] 1.1 Draft the `agent-wiring` delta: a harness session may run the load and
      save commands at session boundaries through harness-native hooks/skills

## 2. Design the harness adapters

- [ ] 2.1 Map session-lifecycle hook support across claude-code, codex and
      opencode (event names, failure handling, skill locations)
- [x] 2.2 Decide the trigger/skill split and the failure semantics

## 3. Implement

- [x] 3.1 Add scaffolding/assets for the chosen harness wiring
- [x] 3.2 Cover the new behaviour in the specs and the suite
- [x] 3.3 Run the gate (`bundle exec rake`) and validate

## 4. Archive

- [ ] 4.1 Archive the change and validate the main specs
