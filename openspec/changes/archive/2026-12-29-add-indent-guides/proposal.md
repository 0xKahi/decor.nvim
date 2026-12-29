# Proposal

## Why

Indent guides currently need indent-blankline.nvim, which refreshes from editor events with a 200 ms debounce and keeps one result per buffer. Decor can suppress two of those events while scrolling, so guides can go stale, and splits showing the same file share one scope. Neovim 0.13 can draw guides during redraw, which avoids both problems.

## What Changes

- Add indent guides, configured in `ibl`, enabled by default, alongside `windows`, `smooth_scroll` and `illuminate`.
- Draw guides for space, tab and mixed indentation, including blank lines, wrapped lines and horizontally scrolled windows. Respect `listchars` and support per-level characters and highlights.
- Highlight the guide of the treesitter scope around the cursor, independently in each window.
- Skip configurable filetypes and buftypes, with defaults matching indent-blankline.
- Keep guides and scope current when scroll event suppression is enabled.
- Document migration from indent-blankline.nvim. Users upgrading Decor with that plugin installed must disable one of the two.

Out of scope: scope start/end underlines, inlay hint restyling, hooks, per-buffer configuration, user commands and indent-blankline option aliases. Personal dotfiles are not edited.

## Capabilities

### New Capabilities

- `indent-guides`: Where indent guides appear, how they look, which buffers they skip and when they update.
- `indent-scope`: Which scope is highlighted in each window and how it follows the cursor and syntax tree.

### Modified Capabilities

- `motion-control`: Extend setup to a fourth, independently enabled feature and add its settings, which have no mappings or animation.

## Impact

New modules under `lua/decor/indent/`; changes to `lua/decor/init.lua`, `lua/decor/config.lua` and the end of a scroll animation; new tests, a benchmark and README sections. No runtime dependencies. Scope highlighting needs an installed treesitter parser. The scope language table is adapted from indent-blankline.nvim under its MIT licence, which must be credited in the repository.
