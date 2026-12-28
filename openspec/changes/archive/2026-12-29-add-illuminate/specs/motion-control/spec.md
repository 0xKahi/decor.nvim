# Spec Delta

## MODIFIED Requirements

### Requirement: Independent setup
The plugin SHALL run on Neovim 0.13+ without external dependencies. Setup SHALL enable window management, smooth scrolling and illumination by default, allow each to be disabled independently and replace prior registrations without duplication.

#### Scenario: Scroll only
- **WHEN** setup runs twice with window management and illumination disabled
- **THEN** scroll mappings run once per key and the plugin installs neither window nor illumination mappings and no autowidth behavior

#### Scenario: Window only
- **WHEN** scrolling and illumination are disabled
- **THEN** window actions remain available and the plugin owns no scroll or illumination mappings

#### Scenario: Illumination only
- **WHEN** window management and scrolling are disabled
- **THEN** references are highlighted and navigable, and the plugin owns no window or scroll mappings

### Requirement: Declarative feature settings
Setup SHALL accept `windows`, `smooth_scroll` and `illuminate` tables with independent `enable` and `keymaps` settings, plus `animation` for the first two. Each feature SHALL inherit default mappings for omitted actions, replace an action's key with a supplied string and skip an action set to false. Setting `keymaps = false` SHALL suppress only that feature's mappings. Repeated setup SHALL remove only plugin-owned registrations and start from fresh defaults.

#### Scenario: Default setup
- **WHEN** setup receives empty options or all keymap tables are empty
- **THEN** all four window and nine scroll actions and the three illumination actions `next`, `prev` and `textobject` have their default keys, and the illumination `toggle` action is unmapped

#### Scenario: Mapping ownership
- **WHEN** a user replaces a plugin mapping and setup runs again with that feature's keymaps disabled
- **THEN** the user's replacement remains and the plugin's other mappings for that feature are removed

#### Scenario: Independent animation
- **WHEN** windows.animation.enable is false and smooth_scroll.animation.enable is true
- **THEN** window actions finish synchronously while scroll animations use their own timing

#### Scenario: Invalid illumination settings
- **WHEN** setup receives a negative, non-finite or non-numeric illuminate.delay, or a non-boolean illuminate.under_cursor
- **THEN** setup fails with an error naming the option and the previous configuration stays active

### Requirement: Bounded animation work
Window and scroll animations SHALL share at most one active animation timer, with none idle. Animations SHALL honor configurable duration and frame rate, skip redundant intermediate states and reach the exact target on the first available frame at or after the deadline.

#### Scenario: Shared clock
- **WHEN** an action interrupts an animation from the other feature
- **THEN** at most one timer is active during the transition and none remain after completion
