# Proposal

## Why

Highlighting other uses of the symbol under the cursor currently needs vim-illuminate, which carries compatibility code for old editors, polls for language server replies and scans whole buffers. It also cannot see Decor's scroll animations: with `smooth_scroll.ignored_events` suppressing `CursorMoved`, its highlights can stay stale after a scroll. Decor already requires Neovim 0.13 and owns those animations, so it can do this with less work and correct timing.

## What Changes

- Add an `illuminate` feature, enabled by default, that highlights references to the symbol under the cursor after a short delay.
- Use language server document highlights when available, otherwise whole-word matches in the visible text.
- Add `<a-n>` / `<a-p>` to jump between references, `<a-i>` as a reference text object, and a global toggle with no default key.
- Add `illuminate` options: `enable`, `delay`, `under_cursor`, `ignore` and `keymaps`.
- Hold highlights steady during smooth scrolling and refresh once when it ends, even when cursor events are suppressed.
- Document migration from vim-illuminate.

Existing Decor users gain highlights and three mappings by default; `illuminate = { enable = false }` opts out.

Out of scope: a Treesitter provider, per-filetype overrides, mode and syntax lists, minimum match count, large-file settings, per-buffer pause/freeze/visibility states, user commands and changes to personal dotfiles.

## Capabilities

### New Capabilities

- `reference-illumination`: Finding, highlighting, navigating and selecting references to the symbol under the cursor.

### Modified Capabilities

- `motion-control`: Setup, declarative settings and mapping ownership cover a third feature that has no animation settings; the shared animation timer rule names the two animated features explicitly.

## Impact

- New `lua/decor/illuminate/` module; changes to `lua/decor/init.lua` and `lua/decor/config.lua`, and a small completion hook in `lua/decor/animate.lua`.
- New `tests/illuminate_test.lua`; updates to `tests/run.lua`, `tests/setup_test.lua` and `README.md`.
- `tests/windows_test.lua` currently fails because it looks for a README heading that no longer exists. This is repaired first so the suite is a usable gate.
- No new dependencies.
