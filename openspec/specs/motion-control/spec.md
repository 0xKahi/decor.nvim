# motion-control Specification

## Purpose

Coordinate animated scrolling and resizing without leaving background work or changing unrelated editor state.

## Requirements

### Requirement: Independent setup
The plugin SHALL run on Neovim 0.13+ without external dependencies. Setup SHALL enable both features by default, allow either to be disabled and replace prior registrations without duplication.

#### Scenario: Scroll only
- **WHEN** setup runs twice with window management disabled
- **THEN** scroll mappings run once per key and the plugin installs neither window mappings nor autowidth behavior

#### Scenario: Window only
- **WHEN** scrolling is disabled
- **THEN** window actions remain available and the plugin owns no scroll mappings

### Requirement: Declarative feature settings
Setup SHALL accept `windows` and `smooth_scroll` tables with independent `enable`, `keymaps` and `animation` settings. Each feature SHALL inherit default mappings for omitted actions, replace an action's key with a supplied string and skip an action set to false. Setting `keymaps = false` SHALL suppress only that feature's mappings. Repeated setup SHALL remove only plugin-owned registrations and start from fresh defaults.

#### Scenario: Default setup
- **WHEN** setup receives empty options or both keymap tables are empty
- **THEN** all four window and nine scroll actions have their default keys

#### Scenario: Mapping ownership
- **WHEN** a user replaces a plugin mapping and setup runs again with that feature's keymaps disabled
- **THEN** the user's replacement remains and the plugin's other mappings for that feature are removed

#### Scenario: Independent animation
- **WHEN** windows.animation.enable is false and smooth_scroll.animation.enable is true
- **THEN** window actions finish synchronously while scroll animations use their own timing

### Requirement: Bounded animation work
Both features SHALL share at most one active animation timer, with none idle. Animations SHALL honor configurable duration and frame rate, skip redundant intermediate states and reach the exact target on the first available frame at or after the deadline.

#### Scenario: Shared clock
- **WHEN** an action interrupts an animation from the other feature
- **THEN** at most one timer is active during the transition and none remain after completion

### Requirement: Feature timing
Each feature's animation settings SHALL independently select positive finite fps, duration in milliseconds and easing (`linear` or `in_out_sine`). Both features SHALL default to 60 fps, with 300 ms sine window transitions and linear scrolling at 250 ms per half page, 450 ms per page and 100 ms per increment. Repositioning SHALL scale the half-page duration by distance relative to half a page.

#### Scenario: Different frame rates
- **WHEN** a 30 fps window transition is followed by a 60 fps scroll
- **THEN** the shared clock uses the corresponding rate and easing for each job without concurrent timers

#### Scenario: Delayed frame
- **WHEN** a stalled event loop resumes after the animation deadline
- **THEN** the destination is applied immediately without replaying missed frames and the timer stops

#### Scenario: Instant action
- **WHEN** animation is disabled, duration is zero or the view already matches its target
- **THEN** the action completes synchronously without starting a timer

### Requirement: Safe interruption
The plugin SHALL prevent stale frames from modifying another window, buffer or tab. It SHALL leave global cursor, event suppression and virtual editing options untouched and release animation resources on cancellation, completion or error.

#### Scenario: Resize during scrolling
- **WHEN** a layout action would resize a scrolling editor with a valid destination
- **THEN** scrolling finishes before its geometry changes and no later scroll frame replays

#### Scenario: Rapid focus change
- **WHEN** a different eligible split gains focus during a resize
- **THEN** the next resize starts from visible dimensions without snapping to the obsolete target

#### Scenario: Invalidated target
- **WHEN** the target closes, changes buffer or leaves the active tab
- **THEN** pending frames are cancelled without invalid-window errors or modifications to the replacement view
