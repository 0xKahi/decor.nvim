# scroll-pacing Specification

## Purpose

Keep scrolling responsive during rapid input while preserving accurate native destinations and protecting the user's editor settings.

## Requirements

### Requirement: Distance-aware movement
Safe animated directional scrolling SHALL take a first step synchronously, prefer single display rows when time permits and use the configured duration, easing and frame ceiling (120 fps by default for scrolling). A delayed update SHALL skip missed work, not replay a burst. All nine actions SHALL retain their specified final cursor, viewport and scroll option effects.

#### Scenario: Regular half page
- **WHEN** a plain 24-row linear half page runs for 250 ms with timely callbacks at the default ceiling
- **THEN** it starts with one row before returning to the input loop, advances by single rows and ends at the native destination without a duplicate final pause

#### Scenario: Stall or unsafe range
- **WHEN** a callback resumes after its deadline or safe interpolation is impossible
- **THEN** the valid destination is applied immediately, with no pending animation or idle timer

#### Scenario: Existing safeguards
- **WHEN** an action is remapped, counted, visual, recorded or replayed
- **THEN** it preserves action identity, native count effects and visual anchors, with immediate motion for visual selections and macros

### Requirement: Continuous directional input
Repeated identical uncounted half-page, page or incremental actions SHALL extend the pending target without delaying scheduled progress. By default the target SHALL be at most two such motions ahead of the visible position, respecting boundaries. With `smooth_scroll.repeat_limit = false` every repeat SHALL accumulate. Reversals SHALL start from the displayed view.

#### Scenario: Faster input than ticks
- **WHEN** identical uncounted presses arrive faster than animation updates on a long plain buffer
- **THEN** movement continues during input, two presses accumulate, and further presses cannot build an unbounded jump on release

#### Scenario: Exact accumulation
- **WHEN** the limit is disabled and three identical presses arrive before completion
- **THEN** the final state matches three sequential motions

#### Scenario: Explicit count
- **WHEN** a counted same-direction motion extends an active target
- **THEN** its full count is applied from the pending endpoint and later uncounted input cannot truncate that accepted distance

#### Scenario: Reverse direction
- **WHEN** an upward action interrupts a downward action
- **THEN** the previous destination is not displayed first and no stale callback replays it

### Requirement: Optional display controls
Scrolling SHALL leave global options untouched by default. Only while animating, users MAY opt into `smooth_scroll.hide_cursor` and independently `smooth_scroll.ignored_events` for WinScrolled and CursorMoved. The plugin SHALL preserve existing ignores and unrelated option changes, restore only its own changes on every exit and never alter virtualedit.

#### Scenario: Performance preset
- **WHEN** cursor hiding and both event exclusions are enabled and one event was already ignored
- **THEN** both events are ignored during animation and the pre-existing ignore and cursor settings survive completion

#### Scenario: Interruption or failure
- **WHEN** a scroll ends through cancellation, setup, target loss, callback failure or transfer to a resize
- **THEN** temporary changes are released before subsequent work without overwriting user replacements or leaving a timer alive

#### Scenario: No animation
- **WHEN** a motion is immediate or has no distance
- **THEN** neither temporary option is applied even with the preset enabled

### Requirement: Incremental viewport updates
On safe, uniform display rows, the plugin SHALL update the viewport incrementally whenever native scrolling and cursor movement can represent the intended frame. Unequal cursor and viewport travel alone SHALL NOT cause full viewport restoration on each frame. The final view and scroll setting SHALL remain exact.

#### Scenario: Leaving the start of a file
- **WHEN** CTRL-D starts on line one of a long unwrapped buffer with scrolloff eight and the viewport and cursor advance by different distances
- **THEN** representable frames scroll incrementally without repeatedly restoring the entire viewport and the final view matches native CTRL-D

#### Scenario: Approaching a boundary
- **WHEN** CTRL-U approaches the start or CTRL-D approaches the end and only the cursor can continue moving
- **THEN** cursor-only frames keep the viewport stationary without reapplying it when cursor movement alone suffices

#### Scenario: Constrained frame
- **WHEN** editor constraints prevent incremental movement from producing the intended safe frame
- **THEN** the plugin may correct the view and SHALL still reach the exact valid destination without replaying missed frames

### Requirement: No redundant motion at the repeat limit
When the configured lead limit already precludes any further extension, an identical uncounted repeat SHALL leave the visible view, pending destination and scheduled progress unchanged without temporarily visiting the pending destination.

#### Scenario: Saturated hold
- **WHEN** another CTRL-D arrives while the pending target is already two full half pages ahead at the default limit
- **THEN** no viewport movement occurs for that input and the next scheduled frame proceeds on the existing timeline
