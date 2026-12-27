# Tasks

## 1. Capture the baseline

- [x] 1.1 Extend the TUI benchmark and document commands in BENCHMARK.md. Before changing runtime code, capture three matched runs each of current code and local neoscroll for single, held and reversed input on plain and highlighted buffers. Verify timestamps, viewport deltas, PTY byte boundaries, travel and release times against a known 24-row motion.

## 2. Pace native scrolling

- [x] 2.1 Add scroll-specific due times and immediate first movement under the shared clock, with a 120 fps scroll default. Update README defaults and verify fake-clock tests for single rows, 24 rows in 250 ms, lower caps, both easing curves, delayed callbacks, exact completion and unchanged resize timing.
- [x] 2.2 Implement checked native incremental frames for eligible views. Compare all nine endpoints, cursor columns, scroll values, scrolloff, boundaries and counts with reference motions. Verify bounded fallback for unsafe views, selections and macros. Document fallback behavior and check PTY bytes per row against baseline.

## 3. Keep repeated input responsive

- [x] 3.1 Retarget identical uncounted directional motions without resetting the next tick. Validate and document repeat_limit=2 and false. Simulate 15 presses at 33 ms and 30 at 15 ms; assert progress during input, bounded lead, no starvation, no backlog jump and exact uncapped accumulation.
- [x] 3.2 Preserve counted and mixed input, reversal and resize handoffs. Test counted pending targets followed by repeats, changed scroll settings, reverse from visible position, stale callbacks and no concurrent or idle timers. Document count exceptions.

## 4. Opt-in display controls

- [x] 4.1 Add independent hide_cursor and ignored_events settings with validation, guarded acquisition and idempotent cleanup. Test disabled defaults, pre-existing ignores including all, concurrent option edits, partial failure, cancellation, target loss, reconfiguration, resize and normal completion. Confirm instant paths never touch options.
- [x] 4.2 Document and run the recommended opt-in preset in a clean session. Verify both controls separately and together, restoration after scrolling and no changes to virtualedit. Explain missed plugin events and how to opt out.

## 5. Integration and performance

- [x] 5.1 Repeat the baseline matrix with candidate defaults and preset. Record medians, first movement, max/p95 gaps, step sizes, travel, release latency, PTY bytes per row and idle timers in BENCHMARK.md. Report regressions and compare highlighted colors.lua where available; distinguish redraws from screen capture.
- [x] 5.2 Run the full Neovim 0.13 headless suite, migration and rollback checks, stylua --check lua tests and openspec validate improve-scroll-smoothness --strict. Verify window transitions still share one timer with scrolling.

## Workflow follow-up

- Reconcile overlapping requirements with create-lazy-windows before publishing specs. Review results before requesting archive.
