# Design

## Context

The existing scroll path probes a native endpoint, restores the start, then calls winrestview for intermediate frames. The shared clock samples elapsed time every 17 ms at 60 fps. Repeats cancel the timer and restart that wait. In one clean 24-row probe the replacement produced 14 redraws and roughly 127 KB of PTY output versus 24 redraws and 7.4 KB with neoscroll. This suggests repaint overhead; it does not prove a Neovim invalidation mechanism. A separate highlighted-buffer probe improved from 16 to 26 changes when WinScrolled was suppressed at 120 fps.

## Goals / Non-Goals

**Goals:** Reduce uneven steps, terminal traffic and input starvation while preserving the original native-motion oracle, safety bounds, mapping modes and one-clock ownership.

**Non-Goals:** Window pacing or sizing changes, pixel scrolling, changing Neovim internals, always suppressing events, unlimited scans, modifying comparison plugins or personal files.

## Decisions

### Native progress with a checked endpoint

Keep scroll/view.lua as the source of truth for half pages, synthetic full pages, increments and z placement. Preserve scroll and desired column effects. On plain eligible ranges, advance via synchronous non-remapped native viewport increments and cursor adjustments only as needed. Do not feed mapped keys from timers. Verify actual progress against the planned cursor and viewport, including scrolloff and EOF. Avoid winrestview on each ordinary step; reserve it for probing, correcting drift and committing an endpoint when necessary. Use bounded existing interpolation for safe nonuniform cursor/view paths where incremental steps would drift; retain immediate fallback for unsafe ranges, selections and macros. Do not route a long accumulated repeat through the 512-row safety cutoff merely because many presses arrived: cap before probing the combined range.

### One clock with scroll-specific timing

Keep animate.lua's exclusive owner, validation, generation guards and single queued callback. Leave resize timing unchanged. Give scroll jobs an immediate first step and absolute due times for remaining distinct rows, instead of rounding a fixed sample to the nearest row. For linear distance N > 1 distribute the remaining N-1 steps over the duration, respecting the minimum interval from fps. Use eased progress for non-linear motion. Coalesce when the ceiling or a late callback prevents a row per tick. Commit when the last row is due rather than scheduling an empty tick. One-row actions finish immediately. A stall past the deadline finishes the current valid target once.

Retarget the same active job for identical uncounted directional input. Preserve the next due time and current pace; extend the deadline by the accepted distance at that pace rather than compressing a backlog into one duration. Limit pending lead to two motions from the displayed view by default (repeat_limit = 2; positive integer or false). Derive lead from the action's actual step size and native boundaries. Excess input does not postpone progress. Counted input always accumulates exactly from a compatible pending endpoint and updates native scroll settings. Never shorten that endpoint to enforce the cap. Preserve existing behavior for different actions and z placement. Reverse from the live view. A timer per press or a queue per row would reintroduce starvation or unbounded work.

### Temporary display state

Default hide_cursor to false and ignored_events to an empty list. Validate only WinScrolled and CursorMoved. The documented performance preset enables both events and hiding, not by default. Acquire only for active animated scrolls; do not touch resize, instant or bypass paths. Use a dedicated invisible cursor highlight where supported. Snapshot prior guicursor and eventignore, respecting existing entries and all. Add only missing entries. Release once on all exits, including failed acquisition, setup, exceptions and invalidation. Restore the cursor only if still owned and remove only owned ignores, preserving concurrent edits. Retarget without toggling options. Do not synthesize missed global events. Document effects on other buffers and plugins.

### Measurements

Extend the attached-TUI harness with fresh processes for pre-change, candidate and local neoscroll, matched geometry and settings, three or more samples, and a decoration provider independent of WinScrolled. Count bytes drained from the PTY only during motion, including final redraw. Record first movement, per-redraw row deltas, max/p95 gaps, elapsed time, release-to-stop time, net distance and idle timers. Compare one press, 15 at 33 ms and 30 at 15 ms, plus reversal. Run plain and highlighted Lua with scrolloff=8, including the user's colors.lua read-only when available and a reproducible synthetic fixture otherwise. Compare default and preset separately. Report unlike distances separately and normalize bytes per row. PTY output is not pixel painting; inspect a matched recording before claiming visual parity.

## Risks / Trade-offs

- A cap trades travel for control; fast taps and key repeat are indistinguishable. Document the opt-out and separate counted behavior.
- 120 fps is a ceiling, not a guarantee. Timely fake-clock tests gate correctness; report real timing variability and missed targets rather than asserting machine-specific CI thresholds.
- Global event suppression can leave decorations stale. Keep it opt-in and verify cleanup, including during window transitions.

## Migration Plan

Keep the existing setup shape. Document 60 fps and repeat_limit=false as separate compatibility choices. Before publishing specs reconcile the unarchived create-lazy-windows requirements Retarget active scrolling, Feature timing and Safe interruption with this change. No auto-archive. Reverting the patch and removing the new options restores prior behavior.
