# Proposal

## Why

Scrolling highlighted Lua files visibly stalls and jumps despite a 120 fps ceiling. A local half-page from line one sent about 376 KB to the terminal versus 48 KB for neoscroll over the same 25 rows; the recording alone cannot identify what caused each pause.

## What Changes

- Render safe scroll steps incrementally even when the cursor travels farther than the viewport, including near file boundaries and during cursor-only movement.
- Avoid redundant view changes during repeated input without compromising native destinations, counts, interruption or deadlines.
- Compare CPU, terminal output and movement continuity against the current revision and neoscroll at matched travel. Verify visible motion separately in a real terminal.
- Retain opt-in event suppression and current timing and resize behavior. Investigate remaining stalls before considering a different catch-up policy.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `scroll-pacing`: Require incremental updates on representable scroll paths and prevent unnecessary viewport changes on cursor-only frames and rejected repeats.

## Impact

Primarily `lua/lazy-windows/scroll/view.lua` and `scroll/init.lua`, scroll tests, the attached-TUI benchmark and `BENCHMARK.md`. No new runtime dependencies, configuration keys, mappings or changes to the window engine or user dotfiles.
