# indent-scope Specification

## Purpose

Help users see the code block around the cursor by emphasizing the indent guide that belongs to its syntax scope.

## Requirements

### Requirement: Scope guide
When a supported scope contains the cursor, the plugin SHALL highlight one guide column on the lines below the scope's first line through its last. The column SHALL be the smaller indentation of the scope's first and last lines. It SHALL NOT underline scope boundaries or restyle inlay hints.

#### Scenario: Cursor in a nested block
- **WHEN** the cursor is inside an `if` block within a function and both are supported scopes
- **THEN** only the guide belonging to the `if` block is highlighted

#### Scenario: Blank or continued lines
- **WHEN** a scope contains blank lines
- **THEN** its highlighted guide continues through them

#### Scenario: Scope larger than the window
- **WHEN** both ends of the scope are outside the visible lines
- **THEN** its guide is highlighted on every visible line that has that level

### Requirement: Scope selection
The plugin SHALL use the innermost enclosing syntax node whose type is a scope for its language. Defaults SHALL match indent-blankline's supported languages and node types. Users SHALL be able to include or exclude node types per language or for all languages, and to exclude languages.

#### Scenario: Included node type
- **WHEN** a node type is added for a language and the cursor is inside such a node
- **THEN** that node can become the scope

#### Scenario: Excluded node type
- **WHEN** the innermost node type is excluded
- **THEN** the next supported enclosing node becomes the scope

#### Scenario: Embedded language
- **WHEN** the cursor is inside an embedded language and injected language support is enabled
- **THEN** scope selection uses the embedded language

### Requirement: Scope appearance
Scope highlighting SHALL accept one group or a list selected by scope level, and MAY use its own guide character. Setting `ibl.scope.enable` to false SHALL remove scope highlighting while keeping indent guides.

#### Scenario: Scope disabled
- **WHEN** scope highlighting is disabled
- **THEN** ordinary guides remain and no syntax scope is looked up

#### Scenario: Custom character
- **WHEN** a scope character is configured
- **THEN** it replaces the normal character only on the highlighted guide

### Requirement: Scope per window
Each window SHALL highlight the scope around its own cursor.

#### Scenario: Two views of one file
- **WHEN** two splits show the same buffer with cursors in different functions
- **THEN** each split highlights its own function's scope

### Requirement: Scope follows the cursor
Scope highlighting SHALL update when cursor movement, an edit or a completed parse changes the scope, repainting only lines whose appearance can change. During an animated scroll the previous scope MAY remain highlighted. When the animation ends, including with cursor events suppressed, the scope SHALL match the final cursor position.

#### Scenario: Moving to another scope
- **WHEN** the cursor moves to a different scope without scrolling
- **THEN** the old highlight is removed and the new one appears without further input

#### Scenario: Suppressed cursor events
- **WHEN** an animation with ignored CursorMoved ends inside another scope
- **THEN** that scope is highlighted without another key press

#### Scenario: Cancelled scroll
- **WHEN** an animation with ignored CursorMoved is cancelled
- **THEN** the scope matches the cursor position where scrolling stopped

### Requirement: Safe scope lookup
Parsing SHALL NOT block input or redraw. A missing parser, unsupported language or parse failure SHALL leave ordinary guides working without errors. A lookup finishing after its buffer or window became invalid SHALL have no effect.

#### Scenario: No parser
- **WHEN** a buffer has no treesitter parser
- **THEN** ordinary guides appear without a scope highlight or error

#### Scenario: Slow parse
- **WHEN** parsing continues in the background
- **THEN** guides are drawn immediately and the scope appears when parsing finishes

#### Scenario: Buffer removed during parsing
- **WHEN** the buffer is wiped before parsing finishes
- **THEN** no error is raised and no other buffer is changed
