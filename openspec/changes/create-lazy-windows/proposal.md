# Proposal

## Why

The current setup needs four plugins for animated splits and scrolling, yet a focus change can leave a stale animation running and counted scrolls can land on the wrong line. Neovim 0.13 offers native anchored resizing, making this a good time to combine the two workflows without external dependencies.

## What Changes

- Introduce lazy-windows.nvim for Neovim 0.13+ with independently enabled window and scroll features.
- **BREAKING** Replace the initial setup schema with `windows` and `smooth_scroll` options, each with `enable`, named `keymaps` and independent `animation` settings. Nest padding and filetype overrides under `windows.autowidth`. Do not retain aliases for the initial schema.
- Let lazy.nvim users override or disable individual shortcuts or all mappings per feature through `opts`. Empty options retain all thirteen default mappings without a separate `keys` declaration.
- Keep focus-based sizing, per-filetype padding, sidebar exclusions, three zoom toggles and equalization.
- Keep nine familiar scroll mappings, handle explicit counts and use Neovim's display rules for wrapped and folded text.
- Coordinate both features through one interruptible animation clock with no idle work.
- Provide migration examples, deterministic tests and benchmarks against the existing setup. Do not reproduce legacy APIs or edit personal dotfiles.

## Capabilities

### New Capabilities

- `window-layout`: Focus sizing, protected splits, tab-local zoom and equalization.
- `smooth-scrolling`: Scroll destinations, selection behavior and repeated input.
- `motion-control`: Feature activation, frame timing, interruption and cleanup across both features.

### Modified Capabilities

None.

## Impact

New Lua modules, tests and documentation in this repository. Users can replace windows.nvim, middleclass, animation.nvim and neoscroll.nvim for these workflows after disabling conflicting mappings. No dependencies or changes to upstream repositories are required.
