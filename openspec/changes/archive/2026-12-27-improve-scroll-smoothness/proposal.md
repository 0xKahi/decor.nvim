# Proposal

## Why

In the comparison recording a 25-row scroll took five visible updates here versus fifteen with neoscroll, with jumps of up to eight rows. Clean terminal probes also show high output volume and repeat starvation; highlighting adds per-scroll work.

## What Changes

- Prefer native incremental movement and an immediate first step for safe scrolls, with distance-aware pacing and a default scroll ceiling of 120 fps. Preserve native endpoints, counts and fallback behavior.
- **BREAKING** Keep the running clock on rapid identical repeats. Limit uncounted directional lead to two motions by default; allow uncapped accumulation. Never discard an explicit count.
- Offer independent, opt-in cursor hiding and event suppression with reliable cleanup. Publish a performance preset without changing global options by default.
- Compare visible progress, gaps, input latency, terminal bytes and repeat behavior against the current plugin and neoscroll, including highlighted Lua colors.

## Capabilities

### New Capabilities

- `scroll-pacing`: Visible scroll progression under input load, repeat policy and temporary display controls.

### Modified Capabilities

None published yet. The unarchived `create-lazy-windows` change contains the baseline. This follow-up supersedes its unbounded repeat rule, scroll fps default and unconditional cursor/event prohibition only as described here. Reconcile those requirements when publishing the baseline; do not silently publish contradictory contracts.

## Impact

Affects scroll execution, shared clock interfaces, setup, tests, benchmarks and documentation. No window layout changes, new runtime dependencies, dotfile edits or changes to comparison plugins.
