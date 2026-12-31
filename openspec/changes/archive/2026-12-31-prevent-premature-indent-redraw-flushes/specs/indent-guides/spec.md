# Spec Delta

## ADDED Requirements

### Requirement: Indent updates respect UI frame boundaries

When a watched option or filetype changes, indent guides SHALL reflect the change on the next normal redraw without requiring further input. Handling these events SHALL NOT force an intermediate UI flush.

#### Scenario: Completion float configured before final placement

- **WHEN** a completion window opens at a temporary position and sets wrap, foldenable and filetype before moving to its final position in the same operation
- **THEN** indent updates do not present the temporary window or a blank statusline to the user

#### Scenario: Indentation changes in a visible window

- **WHEN** the user changes shiftwidth in a visible buffer
- **THEN** guides align with the new levels on the next normal redraw without cursor movement

#### Scenario: Filetype changes while a buffer is visible

- **WHEN** a visible buffer switches to an ignored filetype and later back to a supported filetype
- **THEN** guides disappear and reappear respectively on the next normal redraw after each change without additional input
