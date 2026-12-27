# window-animation-pacing Specification

## Purpose

Make animated split changes responsive and predictable without compromising exact layout restoration or scrolling.

## Requirements

### Requirement: Prompt movement and stable cadence
Animated focus sizing, zoom, restore and equalization SHALL present the first distinct cell change at its earliest eligible update, honor window fps and easing, and avoid cumulative interval rounding. Late callbacks SHALL skip obsolete intermediate frames without replaying a burst.

#### Scenario: Prompt start
- **WHEN** the first frame's eased sample would move a boundary by at least one cell
- **THEN** the resize starts on dispatch without waiting an extra timer period

#### Scenario: Fractional periods
- **WHEN** a long linear resize runs at 60 fps with timely callbacks
- **THEN** its scheduled frame times stay within one millisecond of the ideal frame grid rather than drifting by rounding each period up

#### Scenario: Late frame
- **WHEN** the event loop misses multiple frame times
- **THEN** the next update applies only the latest valid progress and retains the original deadline

### Requirement: Exact completion without a final hold
A valid window animation SHALL commit the exact planned geometry on the first update that rounds to its final step, or on the first available update at or after the configured deadline, whichever comes first. Completion SHALL release the animation immediately without a duplicate final update.

#### Scenario: Early rounded endpoint
- **WHEN** a sine-eased zoom rounds to the last cell before its deadline
- **THEN** that update finishes the zoom and no timer remains to redraw the same target

#### Scenario: Constrained restoration
- **WHEN** zoom is toggled twice in an unchanged nested layout with a fixed or excluded sidebar
- **THEN** restoration returns all windows to their recorded dimensions and preserves the protected axis where feasible

#### Scenario: Instant or unchanged layout
- **WHEN** animation is disabled, duration is zero or the target already matches
- **THEN** the operation completes synchronously without a timer

### Requirement: Safe resize interruption
Window pacing SHALL preserve exclusive animation ownership, invalidation and scroll handoff behavior. Superseded frames SHALL NOT change a replacement layout or view.

#### Scenario: Rapid focus switches
- **WHEN** another eligible split gains focus during a resize
- **THEN** the replacement starts from visible dimensions without snapping to the obsolete endpoint

#### Scenario: Scroll handoff
- **WHEN** scrolling starts during a valid resize
- **THEN** the resize finishes before scroll measurement and no queued resize callback interferes with scrolling

#### Scenario: Invalidated window
- **WHEN** the target closes or changes tab or buffer before a queued frame
- **THEN** the stale resize is cancelled without modifying the new view or leaving idle work
