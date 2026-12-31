# indent-guides Specification

## Purpose

Show indentation levels as vertical guides that stay correct while editing and scrolling, without changing buffer contents.

## Requirements

### Requirement: Guides at each indent level
The plugin SHALL draw a guide at the start of each indent level in a line's leading whitespace. Levels SHALL follow `shiftwidth`, `tabstop` and `vartabstop`, with `shiftwidth=0` using the stops of `vartabstop`, or `tabstop` when that is empty. Guides SHALL NOT modify buffer text, undo history or the modified flag.

#### Scenario: Space indentation
- **WHEN** a line has four leading spaces and shiftwidth is 2
- **THEN** guides appear in display columns 1 and 3

#### Scenario: Tabs and variable tab stops
- **WHEN** a line starts with tabs, or with mixed tabs and spaces, and vartabstop is set
- **THEN** each guide appears at the display column where that indent level starts

#### Scenario: Variable indent levels
- **WHEN** shiftwidth is 0, vartabstop is `2,4` and a line has 12 leading spaces
- **THEN** guides appear in display columns 1, 3, 7 and 11

#### Scenario: Indentation option changes
- **WHEN** shiftwidth, tabstop or vartabstop changes
- **THEN** visible guides move to the new levels on the next redraw

### Requirement: Smart indent cap
With `ibl.smart_cap` enabled, which SHALL be the default, the plugin SHALL omit extra guides inside alignment whitespace that goes deeper than the surrounding indentation. Disabling it SHALL draw every level.

#### Scenario: Aligned continuation
- **WHEN** a line indented by 2 is followed by a continuation aligned at 12, with shiftwidth 2
- **THEN** the continuation shows guides only up to one level past the preceding indentation

#### Scenario: Stable while scrolling
- **WHEN** the same line is reached by scrolling from above, from below or by jumping, within the supported lookback
- **THEN** it shows identical guides each time

### Requirement: Blank lines
Empty lines SHALL continue the guides of the next nonblank line. When that line closes a block, they SHALL also show the block's inner level. Blank lines at the end of the buffer SHALL have no guides.

#### Scenario: Blank line inside a block
- **WHEN** an empty line separates two statements at the same indentation
- **THEN** the guides continue through it without a gap

#### Scenario: Blank line before a closing delimiter
- **WHEN** an empty line is followed by a line starting with `end`, `}`, `]` or `)`
- **THEN** the empty line keeps the guide for the block being closed

### Requirement: Guide appearance
Space and tab guide characters SHALL be configurable as one string or a list cycled by level, each at most one display cell wide. Highlights SHALL accept one group or a list cycled by level. Default groups SHALL follow the active colorscheme, reuse existing `Ibl*` groups when defined and never overwrite user-defined groups.

#### Scenario: Multiple highlights
- **WHEN** two highlight groups are configured and a line has three levels
- **THEN** the levels use the first, second and first group

#### Scenario: Colorscheme change
- **WHEN** the colorscheme changes
- **THEN** visible guides use the new colors without another setup call

#### Scenario: Invalid character
- **WHEN** setup receives an empty list or a character wider than one cell
- **THEN** it fails with an error naming the option and leaves the previous configuration active

### Requirement: Existing whitespace display
When `list` is enabled, cells without a guide SHALL keep the characters set by the leading, trailing, space and tab fields of `listchars`. Without a configured tab guide character, tab guides SHALL use the leading tab character from `listchars`.

#### Scenario: Leading characters
- **WHEN** list is enabled with a `lead` character and shiftwidth is 4
- **THEN** guides replace that character only at the start of each level

#### Scenario: Different windows
- **WHEN** two windows show one buffer with different listchars
- **THEN** each window shows its own characters between guides

### Requirement: Window display modes
Guides SHALL stay aligned with buffer indentation in horizontally scrolled windows and SHALL repeat on wrapped rows when `breakindent` preserves the indentation. Closed folds SHALL show guides only when `foldtext` is empty.

#### Scenario: Horizontal scroll
- **WHEN** a nowrap window is scrolled three columns to the right
- **THEN** guides left of the view are hidden and the others stay aligned with the text

#### Scenario: Wrapped line
- **WHEN** an indented line wraps with breakindent enabled
- **THEN** its guides continue on every wrapped row

#### Scenario: Incompatible breakindent
- **WHEN** breakindent is off, or breakindentopt uses sbr, column or a negative shift
- **THEN** guides appear only on the first row of the line

#### Scenario: Closed fold
- **WHEN** a closed fold displays nonempty fold text
- **THEN** no guide overwrites the fold text

### Requirement: Ignored buffers
The plugin SHALL draw no guides in filetypes or buftypes listed in `ibl.ignore`. User lists SHALL extend the defaults, and setting an entry to false SHALL remove it. Each part of a dotted filetype SHALL be checked.

#### Scenario: Default exclusions
- **WHEN** a help, terminal, quickfix, prompt or nofile buffer is shown
- **THEN** it has no guides

#### Scenario: Extended exclusions
- **WHEN** setup adds `markdown` and sets `help = false`
- **THEN** markdown is ignored, help is no longer ignored by filetype and the other defaults remain

#### Scenario: Filetype set after display
- **WHEN** a visible buffer changes to or from an ignored filetype
- **THEN** its guides disappear or appear without further input

### Requirement: Preprocessor lines
In C and C++ buffers, preprocessor directive lines SHALL have no guides and SHALL NOT change the guides of surrounding lines.

#### Scenario: Unindented directive
- **WHEN** an `#ifdef` at column one sits inside an indented function
- **THEN** the lines before and after it keep the guides they would have without it

### Requirement: Current guides without delay
Newly exposed or edited lines SHALL be drawn with their guides in the same redraw. Unchanged visible lines whose guides depend on an edit SHALL update promptly without further input. Updates SHALL NOT depend on scroll or cursor events.

#### Scenario: Suppressed scroll events
- **WHEN** smooth scrolling ignores WinScrolled and CursorMoved
- **THEN** every line shown during and after the animation has correct guides

#### Scenario: Edit affects a blank line
- **WHEN** the line after a visible blank line is indented further
- **THEN** the blank line's guides update without cursor movement or another edit

#### Scenario: Edit in another window
- **WHEN** a plugin edits a visible buffer that is not current
- **THEN** its guides update in every window showing it

### Requirement: Bounded guide work
Work per redraw SHALL be limited to the lines being drawn plus a bounded amount of surrounding context, regardless of file length. Idle editors SHALL run no timers for this feature, and wiped buffers and closed windows SHALL leave no retained state.

#### Scenario: Large file
- **WHEN** the cursor jumps to the middle of a 100,000-line file
- **THEN** the number of lines examined depends on window height and the context limit, not file length

#### Scenario: Cursor movement within a scope
- **WHEN** the cursor moves without scrolling or changing scope
- **THEN** no guides are redrawn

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
