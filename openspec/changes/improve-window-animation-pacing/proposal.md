# Proposal

## Why

In a matched 60 fps terminal benchmark, 435 of 480 lazy-windows animations had a final gap over 25 ms versus 131 for windows.nvim. The clock currently withholds a rounded final step until the deadline and uses a rounded repeating interval, both candidates for avoidable latency.

## What Changes

- Start visible window movement promptly and pace updates against elapsed time rather than accumulating timer rounding.
- Commit a valid rounded endpoint without waiting for another tick. Preserve exact restoration, easing, configured fps, duration as a deadline, and safe interruption.
- Measure focus sizing, zoom, restore and equalization against the current implementation and windows.nvim, including constrained and interrupted layouts.

## Capabilities

### New Capabilities

- `window-animation-pacing`: First movement, frame scheduling, timely completion and handoff of animated split changes.

### Modified Capabilities

None published. The unarchived create-lazy-windows motion-control delta describes deadline completion; this proposal explicitly permits earlier completion when the rounded window target is reached. Reconcile that wording before publishing the two specs.

## Impact

Window timing in the shared animation clock, resize integration, deterministic tests, benchmark tooling and documentation. No layout planner rewrite, scroll behavior changes, new options, runtime dependencies or dotfile edits. Coordinate shared clock edits with improve-scroll-smoothness.
