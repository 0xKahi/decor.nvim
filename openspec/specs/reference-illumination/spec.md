# reference-illumination Specification

## Purpose

Show where the symbol under the cursor is used, and let users move between and select those references, without slowing editing or scrolling.

## Requirements

### Requirement: Delayed reference highlighting
After the cursor rests on a symbol for `illuminate.delay` milliseconds (100 by default), the plugin SHALL highlight that symbol's references in the current buffer. Further movement to a different symbol before the delay ends SHALL restart the wait.

#### Scenario: Cursor rests on a symbol
- **WHEN** the cursor stays on a symbol for the configured delay
- **THEN** its references are highlighted

#### Scenario: Rapid movement
- **WHEN** the cursor crosses several symbols, each for less than the delay
- **THEN** only the symbol where it finally rests is looked up and highlighted

#### Scenario: No symbol
- **WHEN** the cursor rests on whitespace or punctuation and no language server reports references there
- **THEN** nothing is highlighted

### Requirement: Reference sources
The plugin SHALL use document highlights from every attached language server that supports them, honoring each server's position encoding. Malformed highlight entries missing valid range coordinates SHALL be ignored without error. Only when no attached server supports them SHALL it match the whole keyword under the cursor, case-sensitively.

#### Scenario: Language server available
- **WHEN** an attached server supports document highlights and the buffer has a same-named symbol in another scope
- **THEN** only the references the server reports are highlighted

#### Scenario: Server reports nothing
- **WHEN** a supporting server returns an error or no references
- **THEN** nothing is highlighted and no word match is substituted

#### Scenario: Malformed server entry
- **WHEN** a supporting server returns a highlight item missing `range`, `start`, `end`, or numeric line/character coordinates alongside valid items
- **THEN** the malformed item is ignored without raising an error and the valid items are highlighted

#### Scenario: Position encoding
- **WHEN** a server using UTF-8, UTF-16 or UTF-32 positions reports a reference after multibyte text
- **THEN** the highlight covers exactly that reference

#### Scenario: Word fallback
- **WHEN** no server supports document highlights and the cursor is on `foo` with 'ignorecase' set
- **THEN** visible occurrences of `foo` are highlighted and `Foo` and `foobar` are not

#### Scenario: Server attaches later
- **WHEN** a supporting server attaches while the cursor is resting on a word-matched symbol
- **THEN** the highlights are replaced by that server's references without cursor movement

### Requirement: Viewport-bounded word matching
Highlighting by word match SHALL examine only text displayed in the current tab's windows showing the buffer, so its cost does not grow with buffer length. Newly displayed text SHALL be highlighted after scrolling settles.

#### Scenario: Large buffer
- **WHEN** the cursor rests on a word in a 100,000-line buffer
- **THEN** visible matches are highlighted without examining the rest of the buffer

#### Scenario: Viewport moves
- **WHEN** the view scrolls while the cursor remains on the same word
- **THEN** matches in the newly visible lines are highlighted after the delay

#### Scenario: Closed folds
- **WHEN** a closed fold containing thousands of lines is visible
- **THEN** its hidden lines are not examined for highlighting

### Requirement: Stable and current highlights
Highlights SHALL remain without flicker while the cursor moves among the displayed references. They SHALL be removed immediately when the cursor leaves those references, the text changes or another buffer becomes current. Results for an outdated position, text or buffer SHALL be discarded.

#### Scenario: Moving between references
- **WHEN** the cursor moves directly from one highlighted reference to another
- **THEN** existing highlights stay visible while the results are refreshed after the delay

#### Scenario: Leaving a reference
- **WHEN** the cursor moves onto unrelated text
- **THEN** the old highlights disappear before the delay for new ones begins

#### Scenario: Late reply
- **WHEN** a server replies after the cursor, text or buffer has changed
- **THEN** the reply has no visible effect and raises no error

### Requirement: Highlight appearance
Text, read and write references SHALL use `DecorIlluminateText`, `DecorIlluminateRead` and `DecorIlluminateWrite`, linked by default to the matching `LspReference*` groups. User or colorscheme definitions SHALL take precedence. With `illuminate.under_cursor = false`, the reference under the cursor SHALL NOT be highlighted; the default is true.

#### Scenario: Reference kinds
- **WHEN** a server reports read and write references and one with no kind
- **THEN** they use the read, write and text groups respectively

#### Scenario: Custom colors
- **WHEN** the user defines `DecorIlluminateRead` and setup runs again
- **THEN** the user's definition remains

#### Scenario: Current reference excluded
- **WHEN** under_cursor is false and the cursor moves from one reference to another
- **THEN** the reference it left becomes highlighted and the one it entered does not, without waiting for the delay

### Requirement: Reference navigation
In normal mode, the `next` and `prev` actions (`<a-n>` and `<a-p>` by default) SHALL move to the start of the count-th following or preceding reference, record the starting position in the jumplist and follow 'wrapscan'. Word-matched navigation SHALL cover the whole buffer.

#### Scenario: Counted jump
- **WHEN** the user enters 2 `<a-n>` on the first of four references
- **THEN** the cursor lands at the start of the third and CTRL-O returns to the original position

#### Scenario: Wrapping
- **WHEN** `<a-n>` is pressed on the last reference
- **THEN** it moves to the first with 'wrapscan' set, or leaves the cursor in place and reports the limit without it

#### Scenario: Offscreen word match
- **WHEN** the next word-matched occurrence is outside the viewport
- **THEN** `<a-n>` moves to it

#### Scenario: Jump during a scroll
- **WHEN** `<a-n>` is pressed during a smooth scroll
- **THEN** the scroll stops and no later frame moves the cursor away from the reference

#### Scenario: No references
- **WHEN** a jump is requested with no references available
- **THEN** the cursor and jumplist are unchanged and no error is raised

### Requirement: Reference text object
The `textobject` action (`<a-i>` by default) SHALL select exactly the reference under the cursor in operator-pending and visual modes, regardless of the 'selection' option.

#### Scenario: Delete a reference
- **WHEN** the user enters `d<a-i>` with the cursor inside a multibyte reference
- **THEN** exactly that reference is deleted

#### Scenario: Exclusive selection
- **WHEN** 'selection' is exclusive and the user enters `v<a-i>`
- **THEN** the selection covers the full reference and nothing more

#### Scenario: Nothing to select
- **WHEN** the user enters `c<a-i>` with no reference under the cursor
- **THEN** the operator is cancelled, the text is unchanged and the editor stays in normal mode

### Requirement: Exclusions
The plugin SHALL NOT illuminate buffers whose filetype or buftype is listed in `illuminate.ignore`. By default the ignored filetypes SHALL be `dirbuf`, `dirvish` and `fugitive`; a supplied list SHALL replace the default list.

#### Scenario: Ignored filetype
- **WHEN** the cursor rests on a word in a buffer whose filetype is ignored
- **THEN** nothing is highlighted and no language server request is sent

#### Scenario: Filetype set late
- **WHEN** an already highlighted buffer changes to an ignored filetype
- **THEN** its highlights are removed

### Requirement: Runtime toggle
Users SHALL be able to turn illumination off and on for the session through a public Lua function or an optional `keymaps.toggle` mapping, which has no default key. Calling setup SHALL restore the configured state.

#### Scenario: Toggle off and on
- **WHEN** the user toggles illumination off and then on with the cursor resting on a symbol
- **THEN** highlights disappear immediately, no lookups occur while off, and highlights return without cursor movement

#### Scenario: Feature disabled
- **WHEN** illuminate.enable is false and the toggle function is called
- **THEN** illumination stays off and no error is raised

### Requirement: Scroll coordination
The plugin SHALL NOT look up references while a smooth scroll is running. When it ends for any reason, illumination SHALL refresh for the resulting cursor position after the delay, including when `smooth_scroll.ignored_events` suppresses cursor and scroll events.

#### Scenario: Suppressed events
- **WHEN** CTRL-D runs with both WinScrolled and CursorMoved ignored and ends on a different symbol
- **THEN** the old highlights are replaced by the new symbol's without further input

#### Scenario: Held scroll key
- **WHEN** CTRL-D repeats continuously extend one scroll for longer than the delay
- **THEN** no lookup occurs until the scroll ends

### Requirement: No idle work
While the cursor rests and nothing changes, illumination SHALL run no timer and send no requests. Superseded requests SHALL be cancelled. Disabling the feature through setup SHALL remove its highlights, pending work, cached scan results and registrations, and wiping a buffer SHALL release any cached jump scan results for that buffer.

#### Scenario: Unresponsive server
- **WHEN** a server never replies
- **THEN** no timer runs while waiting, and moving to another symbol cancels the request

#### Scenario: Disabled by setup
- **WHEN** setup runs with illuminate.enable false while highlights are visible, a request is pending and a jump cache entry exists
- **THEN** the highlights disappear, a late reply is ignored, the jump cache is cleared and only plugin-owned mappings are removed

#### Scenario: Buffer wiped after word jump
- **WHEN** a user performs a word-matched reference jump in a buffer and later wipes that buffer
- **THEN** the cached whole-buffer scan results for that buffer are released
