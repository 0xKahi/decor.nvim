# Design

## Context

The current renderer in `scroll/view.lua` tries native scrolling only if cursor and viewport travel are equal or the cursor stays fixed. A local probe on Neovim 0.13 with highlighted Lua counted 26 full view restores in 26 frame applications from line one versus zero in a mid-buffer sample. This correlates with the output gap in the proposal, but is not evidence that every restore forces a full terminal repaint.

In three matched 250-row runs with Treesitter, indent guides and color highlighting, median server CPU was 1,220 ms by default, 789 ms ignoring WinScrolled and 854 ms with neoscroll. Terminal output remained higher even with suppression (920 vs 722 KB). One suppressed run still jumped seven rows. The recording shows larger jumps; neither the recording nor a drained PTY identifies the source of all stalls.

## Goals / Non-Goals

**Goals:** Reduce work per displayed row without buying speed by skipping visible movement, shortening travel or losing native editor state. Separate rendering cost from event-handler cost.

**Non-Goals:** No changes to resize, shared clock, mappings, public defaults, syntax highlighting or user configuration. No promise of a physical frame rate. The older motion-control default-rate text differs from scroll-pacing; retain the implemented 120 fps scroll ceiling and 60 fps resize rate.

## Decisions

1. **Separate cursor and viewport deltas.** Keep native destination measurement and existing safety checks. For each safe frame, compare the live topline to the desired one. Use native incremental scrolling for nonzero differences regardless of total cursor travel; correct the cursor independently. For stationary frames, move only the cursor if needed. Verify the resulting view; correct mismatches, including scrolloff constraints, with the existing fallback. Do not equate matching line numbers with matching columns, curswant, horizontal offsets or virtual positions. Preserve full endpoint checks and exact scroll option effects. Retain the current immediate path for unsafe ranges rather than approximating folds or wraps.

2. **Limit speculative work conservatively.** Count destination probes, safety checks and restores separately from frame applications in test instrumentation. Preserve the existing early limit rejection in `scroll/init.lua`. Skip provably redundant probes or restores when the live state already suffices; do not infer a future endpoint from line arithmetic where boundaries, counts or display rows could affect it. Do not cache across invalidations. Keep accepted repeats on the existing clock and restore the visible state after probing. The probe did not observe pre-frame events; do not assume event suppression around measurement is necessary.

3. **Keep event policy and timing independent.** Compare defaults, WinScrolled alone and the existing two-event/cursor preset. Global suppression can hide unrelated editor events; keep it opt-in and test cleanup and final refresh. A step cap could reduce jumps but prolong release or force a final snap. The current deadline contract precludes stretching the timeline. If stalls persist, document a separate pacing decision rather than changing it here.

4. **Compare like with like.** Extend the attached-TUI harness in `tests/bench.py` and `tests/bench_scroll.lua`. Alternate at least three fresh runs each of pre-change 233d025, candidate variants and neoscroll c8d2997; use native motions as the correctness reference. Record versions, fixture hashes, geometry and options. Include plain, highlighted Lua and colors, both boundaries, mid-buffer, cursor-only, reversal, held input and 10 CTRL-U taps at 300 ms over 250 rows (50 usable rows, scrolloff 8, long fixture). Include an optional local config.lua fixture with Treesitter, ibl, mini.indentscope and nvim-highlight-colors. No user paths or plugins required at runtime.

   Measure server CPU over identical observation windows, PTY bytes, first movement, changed frames, p95/max gap, max row step, release latency, total travel, final state and timers. Separate inter-key idle from active gaps. Normalize unequal holds by total travel and report cursor-only cases separately. Compare instrumented diagnostics separately from uninstrumented timing. Record matched real-terminal playback under the same settings, checking jumps and pauses against neoscroll and pre-change; mark missing captures unverified.

## Risks / Trade-offs

- **Extra native commands can cost more on constrained paths** → Compare fallback counts and bytes against pre-change, retaining correctness over fast-path coverage.
- **Fewer redraws can disguise worse continuity** → Require correct endpoints, no idle timers, fewer boundary restores and lower boundary output than pre-change. Target CPU, bytes and visible continuity at least as good as neoscroll on matched cases, without worse release latency than pre-change. Report misses by case and do not claim parity or mark performance acceptance complete on a miss. Use repeated local comparisons, not machine-specific CI thresholds.
- **Terminal and plugin variability** → Keep raw results, distinguish defaults from opt-ins and report unresolved stalls separately. Revert renderer and probe changes independently if necessary; no migration is required.
