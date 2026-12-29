# Spec Delta

## MODIFIED Requirements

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
