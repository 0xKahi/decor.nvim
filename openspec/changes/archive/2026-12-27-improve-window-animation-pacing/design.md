# Design

## Context

The shared animate.lua clock currently repeats ceil(1000/fps) milliseconds, starts after a whole interval and ignores a rounded endpoint until elapsed time reaches duration. windows/resize.lua maps normalized progress onto live cells and performs a correction pass at progress 1. The observed final gaps suggest an artificial hold; the benchmark does not establish that every long gap has this cause.

## Goals / Non-Goals

**Goals:** Remove avoidable start and end waits, avoid cumulative rounding drift, retain exact geometry and make the result measurable.

**Non-Goals:** Changing layout allocation, autowidth event coalescing, window defaults (300 ms, 60 fps, in_out_sine), scroll timing, keymaps, event suppression or external plugin configuration.

## Decisions

### Window-only scheduling

Use a resize-specific scheduling policy under the existing exclusive owner in animate.lua. Reuse monotonic time, validity checks, cancellation, callback error cleanup and a single outstanding scheduled callback. Do not fork a second clock or give scroll jobs the resize sampling rule. Serialize edits to this shared file with improve-scroll-smoothness; test against whichever scroll policy is present.

For a positive duration D and period P = 1000/fps, evaluate the first frame on dispatch, sampling one period ahead, bounded by D. Subsequent due times are derived from start + kP, rounded only at the timer boundary. Sample the latest due slot after a stall, not each missed slot. Clamp to the deadline; guard against sub-millisecond busy loops. An immediate first sample may finish a sub-period action. Skip unchanged rounded values, including an initial sine sample too small to move a cell. Avoid forcing a one-cell jump that would distort short moves. Compare absolute due times with a fake clock rather than asserting a repeating timer's interval field.

### Endpoint and handoff

For resize only, when eased progress rounds to the last step, use the same validated completion path as an explicit finish: invalidate pending work, release the handle and apply exactly 1 once. Preserve the final correction traversal within that application. Do not allocate a timer after synchronous completion. Retarget from visible geometry; finish a valid resize before measuring scroll. Keep disabled, zero-distance, invalidation and error paths idempotent.

### Evidence and acceptance

Capture pre-change measurements before editing runtime code. Use a repository-owned reproducible benchmark; /tmp/lw-winbench is optional reference material, not a dependency. Support explicit checkout paths for windows.nvim c749255, animation.nvim fb77091 and middleclass 9fab4d5. Run isolated Neovim 0.13 TUIs with matched 300 ms sine and 60 fps, then repeat at 30 fps. Use 120x50 for two/four splits and 220x50 for ten, nowrap, Treesitter, 2,000 Lua lines, winwidth=winminwidth=10, noequalalways and target 85. Include separate fixed/excluded sidebar and mid-flight interruption cases.

Record visible dimension changes at redraw, not timer callback counts. Separate first and last latency, median/p95 gaps, final gap, changed frames, server CPU, exact restore and leaked handles by action. Report final gaps over 25 ms at 60 fps for comparison with the original 435/480 observation; use 1.5 periods at other rates. Report single-change actions separately. Use warmups, alternating order and repeated processes. Compare like-for-like distances and final sizes, not pixel painting or dispatch overhead.

Require deterministic cadence, exact restoration, no stale callbacks and no timing changes to scroll. Look for lower median first latency and fewer long final gaps against the pre-change baseline without materially increasing CPU or dropping intermediate frames. Report mixed results explicitly; machine timing is not a CI gate.

## Risks / Trade-offs

- Early rounding shortens visible duration, especially for small movements. Treat duration as a deadline, document the distinction and retain easing. Reconcile create-lazy-windows' Bounded animation work wording before publishing.
- Integer geometry and redraw cost can still cause gaps. Compare small and large moves separately rather than increasing fps globally.
- A synchronous first frame can trigger editor events before timer setup. Recheck ownership before arming and exercise reentrant cancellation and failure.
