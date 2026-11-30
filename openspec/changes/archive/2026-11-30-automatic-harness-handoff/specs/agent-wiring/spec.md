# Spec Delta

## ADDED Requirements

### Requirement: A harness session may run the handoff automatically

A harness that exposes a session lifecycle hook MAY wire the handoff commands so
that a session start runs the load command and a session end runs the save
command, without the harness user or the agent having to follow a convention.

The automatic run SHALL reuse the existing commands and SHALL NOT add a new
command, option, or note format to the tool.

#### Scenario: A session starts and loads the note
- **WHEN** a harness session starts and its hook runs the load command
- **THEN** the note is printed to the session

#### Scenario: A session ends and saves the note
- **WHEN** a harness session ends and its hook runs the save command
- **THEN** the note is written

#### Scenario: A session starts with no note
- **WHEN** the session start runs the load command and no note exists
- **THEN** the session is told nothing was handed off

#### Scenario: The session-end save keeps the task
- **WHEN** the session-end save runs without a task argument
- **THEN** the existing task semantics are preserved
