# smooth-scrolling Specification

## Purpose

Animate familiar viewport motions while preserving accurate destinations and responsive repeated input.

## Requirements

### Requirement: Page motions
CTRL-D and CTRL-U SHALL land at Neovim's half-page destinations, respecting counts and the window's scroll setting. CTRL-F and CTRL-B SHALL move like a downward or upward half-page command counted to one window height per requested page, without changing the saved scroll setting.

#### Scenario: Counted half-page
- **WHEN** the user enters 3 CTRL-D followed by CTRL-D
- **THEN** the cursor, viewport and scroll setting match the same sequence without the plugin

#### Scenario: Full page near end
- **WHEN** CTRL-F reaches the end of the buffer
- **THEN** it stops at the window-height CTRL-D destination and leaves the previous scroll setting intact

### Requirement: Incremental scroll
CTRL-E and CTRL-Y SHALL scroll down and up respectively by 10% of window height rounded down to at least one display line, or by the exact explicit count, subject to Neovim's viewport limits.

#### Scenario: Default versus count
- **WHEN** the user presses CTRL-E in a 40-row window away from boundaries
- **THEN** the view advances four rows

#### Scenario: Explicit count
- **WHEN** the user presses 5 CTRL-Y in that window away from boundaries
- **THEN** the view moves back five rows

### Requirement: Reposition cursor line
zt, zz and zb SHALL match the corresponding native top, center and bottom motions including counts, scrolloff and file boundaries.

#### Scenario: Wrapped text
- **WHEN** the user presses zz with wrapped text and scrolloff set to eight
- **THEN** the final cursor and visible view match native zz

### Requirement: Named motion triggers
The plugin SHALL associate `smooth_scroll.keymaps` actions `half_page_down`, `half_page_up`, `page_down`, `page_up`, `scroll_down`, `scroll_up`, `top`, `center` and `bottom` with CTRL-D, CTRL-U, CTRL-F, CTRL-B, CTRL-E, CTRL-Y, zt, zz and zb respectively by default. Changing the trigger SHALL preserve the motion's count semantics and timing.

#### Scenario: Default triggers
- **WHEN** smooth_scroll.keymaps is empty
- **THEN** all nine named motions use their respective default keys

### Requirement: Mapping context
All nine motions SHALL work in normal and visual modes, preserve the visual selection anchor, defer to buffer-local mappings and leave operator-pending mode unmapped. Final views SHALL respect folds and wrapping even when animation must be skipped.

#### Scenario: Counted custom trigger
- **WHEN** half_page_down is mapped to <leader>d and the user types 3<leader>d
- **THEN** the destination and scroll setting match native 3 CTRL-D and the plugin does not map CTRL-D

#### Scenario: Disabled increment
- **WHEN** scroll_down is false and the other actions are omitted
- **THEN** CTRL-E is left untouched in normal and visual modes and the other eight defaults remain

#### Scenario: Visual selection
- **WHEN** a visual selection is extended with CTRL-D across a closed fold
- **THEN** its anchor and selection type remain intact and its endpoint matches native movement

#### Scenario: Picker bindings
- **WHEN** a picker has a buffer-local CTRL-D mapping
- **THEN** the picker handles the key without starting plugin scrolling

### Requirement: Retarget active scrolling
Same-direction repeats SHALL accumulate from the pending destination. Reversals SHALL start from the displayed view without jumping to the previous target.

#### Scenario: Repeated input
- **WHEN** CTRL-D is pressed twice before the first animation finishes
- **THEN** the final position matches two completed motions

#### Scenario: Reverse motion
- **WHEN** CTRL-U interrupts a downward scroll
- **THEN** the viewport moves up from its visible position without first completing the downward movement
