# Tasks

## 1. Establish a reproducible baseline

- [ ] 1.1 Add an isolated attached-TUI window benchmark with explicit baseline dependency paths and document commands in BENCHMARK.md. Verify it runs without the scratch harness and records distinct redraws, first/last latency, gaps, CPU, final sizes and timers.
- [ ] 1.2 Before changing runtime code, capture matched current-plugin and windows.nvim results for focus, zoom, restore and equalize at 30/60 fps across 2/4/10 splits. Verify exact pre-zoom restoration and document sample counts, warmups and any geometry differences.

## 2. Improve window frame timing

- [ ] 2.1 Extend the fake clock to observe due times and implement resize-only on-dispatch sampling and absolute scheduling. Test 30/60 fps, fractional periods, both curves, short moves, unchanged cells and delayed callbacks without bursts. Verify scroll timing remains unchanged.
- [ ] 2.2 Finish immediately on the first rounded final step through the validated endpoint path. Test one exact final application, correction of nested sibling drift, instant actions, stalled deadlines, reentrant cancellation and callback errors with no live timer.
- [ ] 2.3 Document first movement and duration-as-deadline behavior in README.md. Verify the documented defaults and examples against the timing tests for small and large moves.

## 3. Verify ownership and performance

- [ ] 3.1 Exercise rapid focus changes, stale queued callbacks, tab/buffer/window loss, resize-to-scroll and scroll-to-resize transitions. Verify visible-start retargeting, exact protected dimensions, no stale writes and at most one live timer.
- [ ] 3.2 Repeat the matched benchmark with the candidate and add fixed/excluded sidebar and interrupted cases. Publish before/after first movement, final-gap rates, median/p95 gaps, frame counts, CPU and restore correctness in BENCHMARK.md, identifying regressions and limitations.
- [ ] 3.3 Run nvim --headless -u NONE -i NONE -l tests/run.lua, stylua --check lua tests and openspec validate improve-window-animation-pacing --strict. Confirm existing layout and scrolling tests still pass.

## Workflow follow-up

- Reconcile the baseline deadline language before publishing specs. Review the measured trade-offs before requesting archive.
