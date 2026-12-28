# Tasks

## 1. Capture comparable baselines

- [x] 1.1 Extend tests/bench.py and tests/bench_scroll.lua with server CPU, active gaps, the WinScrolled-only variant, local plugin checkout overrides and optional highlighted config.lua fixture. Verify a smoke run reports CPU, bytes, travel, release and timer counts without timing inter-key idle as a stall.
- [x] 1.2 Add line-one CTRL-D and ten spaced CTRL-U inputs. Verify 25 and 250 rows respectively in the specified geometry against native and report unequal held travel separately.
- [x] 1.3 Document reproducible commands, revisions and fixtures in BENCHMARK.md. Run them before runtime edits against 233d025 and neoscroll, retaining raw results and checking repeatability over three fresh runs.

## 2. Render incremental frames

- [x] 2.1 Add test-only counters distinguishing frame restores from destination probes and safety checks. Reproduce the line-one fallback in tests/scroll_test.lua and contrast it with a mid-buffer motion.
- [x] 2.2 Decouple viewport and cursor movement in scroll/view.lua. Verify representable boundary frames avoid full restores and cursor-only steps do not reapply a stationary viewport, in both directions with scrolloff 0 and 8.
- [x] 2.3 Retain constrained-frame correction and unsafe-path handling. Test mismatched columns, curswant, short lines, folds, wraps and high scrolloff; compare complete final saved views and scroll settings against the reference for all nine actions.
- [x] 2.4 Re-run the boundary diagnostic and document before/after counts in BENCHMARK.md; verify fewer full restores and lower PTY output at matched travel.

## 3. Bound repeat work and preserve cleanup

- [x] 3.1 Instrument identical repeats in scroll/init.lua tests. Verify saturated repeats do not visit the pending view, probe a new destination or delay the next tick. Remove measured redundant probes or restores where state equality proves them unnecessary; record counts before and after.
- [x] 3.2 Verify accepted repeats, exact accumulation, counts, reversals, boundary clamping and late callbacks retain their destinations and deadlines using the fake clock and scroll tests.
- [x] 3.3 Exercise unchanged default event delivery and both opt-in configurations. Verify final updates, cancellation, errors and resize handoff restore owned options and leave no stale callback or timer.

## 4. Validate the integrated result

- [x] 4.1 Run the full Neovim test suite and confirm mapping, layout, shared timer and interruption regressions are absent.
- [x] 4.2 Run the design matrix in alternating order with at least three fresh runs per variant. Publish medians and misses in BENCHMARK.md, distinguishing default from opt-in results. Check matched CPU and PTY output against neoscroll, release against pre-change and native endpoints where applicable.
- [ ] 4.3 Compare real-terminal recordings with the same buffer, settings and inputs. Document visible step sizes, pauses and capture limitations against both baselines. Leave performance acceptance open if parity is missed or unverified; report residual stalls without changing the timing contract.
