# agent-wiring Specification

## Purpose
The instructions that make a note discoverable: a marked block written into the
repository's agent instruction files, replaced in place, and kept in sync with
its copy in the README.

## Requirements

### Requirement: The block is inserted with its markers
The block SHALL be written between its begin and end markers, creating the file when absent and appending it after existing content separated by exactly one blank line, with one trailing newline.

#### Scenario: A new file holds only the block
- **WHEN** the block is applied to a file that does not exist
- **THEN** the file is created with the block and one trailing newline

#### Scenario: Existing content is kept
- **WHEN** the block is applied to a file with other content and no markers
- **THEN** the existing content is unchanged and the block follows it after one blank line

### Requirement: An existing block is replaced in place
When the file already holds a marked block, applying the block SHALL replace only the region between the markers and SHALL leave every byte outside them unchanged.

#### Scenario: Surrounding bytes survive
- **WHEN** the block is applied to a file with text before and after an existing marked block
- **THEN** both surrounding regions are byte-identical afterwards

### Requirement: Wiring is idempotent
Applying the same block to the same file twice SHALL leave the file byte-identical, with no extra blank lines.

#### Scenario: A second run changes nothing
- **WHEN** `init` runs twice on the same repository
- **THEN** the instruction files are byte-identical after both runs

### Requirement: The README copy is generated
The README's documented copy of the block SHALL be produced from the same constant by `rake docs:sync`, and the suite SHALL assert that re-embedding the README leaves it unchanged. The documentation markers SHALL remain distinct from the wiring markers.

#### Scenario: Drift is red
- **WHEN** the block changes and `rake docs:sync` does not run
- **THEN** the suite fails on the README fixed-point assertion

#### Scenario: Sync repairs it
- **WHEN** `rake docs:sync` runs after a block change
- **THEN** the README region matches the block and the assertion passes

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
