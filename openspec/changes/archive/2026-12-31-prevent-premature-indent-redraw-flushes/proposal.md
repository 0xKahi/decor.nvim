# Proposal

## Why

When a completion plugin opens a float and sets its options, Decor can flush the screen before the plugin positions the window. In the Neovim 0.13 reproduction, Blink briefly appeared at the editor cursor and the statusline went blank before the menu settled below Noice.

## What Changes

- Keep indent guide invalidation on watched option and filetype changes, but let Neovim present the results at the next normal redraw.
- Test that float setup does not force intermediate frames and that visible guides still update without another keystroke.
- Compare UI flush counts and menu appearance before and after the change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `indent-guides`: Option and filetype handlers must not force a UI flush during window setup.

## Impact

Only the indent handlers in `lua/decor/indent/init.lua` and their regression tests are in scope. No public API, configuration, dependency, or other plugin changes. This does not narrow invalidation ranges or change other redraw paths.
