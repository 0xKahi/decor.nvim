# Design

## Context

See proposal.md for motivation. The reference is indent-blankline.nvim 241f445. Decor registers features in `lua/decor/init.lua`, merges and validates options in `lua/decor/config.lua`, and loads feature internals on demand. `lua/decor/scroll/display.lua` can add WinScrolled and CursorMoved to `eventignore` during a scroll; they are not replayed.

Probes in an attached Neovim 0.13.0 TUI, with two 14-row splits on one buffer, showed:

| Action | Provider rows |
| --- | --- |
| Cursor movement | 0 |
| Scroll 1 / 3 lines, with or without suppressed events | 1 / 3 |
| Edit one line | 2 |
| Full redraw | 27 |

Further probes confirmed that ephemeral marks can differ per window and repeat on wrapped rows, that a scheduled partial redraw requested from `on_win` paints once without looping, and that an empty provider removes everything. They also showed that `leftcol` does not clip overlay text and that an overlay overwrites nonempty fold text.

## Goals / Non-Goals

**Goals:** Make each row's guides a function of buffer text and options, not of how the user scrolled there. Keep drawing independent of autocommands. Keep parsing out of redraw callbacks.

**Non-Goals:** Persistent marks, a debounce setting, a public refresh API, priority settings, or sharing the animation timer.

## Decisions

### 1. Draw ephemeral marks from a decoration provider

Register one provider with `on_win` and `on_range`. `on_win` rejects ignored buffers and prepares window state; `on_range` places one overlay mark per row, normalizing the end-exclusive range and drawing each row once. Use `on_range` because `on_line` is deprecated in 0.13.

Alternatives: persistent marks need event-driven invalidation and cannot differ by window. `listchars` guides are cheapest but cannot do scope, blank lines or per-level colors.

### 2. Separate layout, scope and drawing

```
buffer text + options --> layout.lua --> rows of cell types  (per buffer)
cursor + syntax tree  --> scope.lua  --> range, column       (per window)
both + listchars etc. --> init.lua   --> overlay marks       (per redraw)
```

- `indent/layout.lua`: pure whitespace parsing, smart cap, blank lines, preprocessor lines and the row cache.
- `indent/scope.lua`: node selection and asynchronous parsing.
- `indent/languages.lua`: node type table, loaded on the first scope lookup.
- `indent/init.lua`: provider, events, highlights and window state.

Do not write scope adjustments into cached layouts as ibl does; that would leak one window's scope into another.

### 3. Anchor layout at an unindented line

Smart cap depends on earlier lines. ibl starts 30 lines above the viewport, so its result can change with scroll position. Instead scan up to the nearest nonblank line with no indentation, where the indent stack is always `{ 0 }`, and compute forward. Skip preprocessor lines when looking for the anchor. Limit lookback to 512 lines and blank-line lookahead to 512; at the limit, start with fresh state. The 512 limit matches the scroll module's inspection bound.

Cache rows sparsely per buffer, keyed by changedtick and the relevant options, together with the indent state after each row. Any uncached row continues from the row above it or from a new anchor. Unlike one contiguous range, this lets distant splits and closed folds share the cache. Discard it on edits, on BufWipeout and beyond 4096 rows.

### 4. Repaint dependents after an edit

Neovim repaints edited rows, but a neighboring blank or capped row can also change. Each window remembers what it drew on every visible row, including the scope. `nvim_buf_attach` moves these records when lines are inserted or deleted. When `on_win` sees a new changedtick, a scheduled check compares them with the current layout and requests one `nvim__redraw({ win, range })` for the rows that differ. Dependent rows may therefore lag by one redraw.

Repainting the whole view after insertions was tried first. It made Treesitter redraw unchanged rows without colors while a parse was pending, a visible flash on every new line. The scheduled callback revalidates the window, buffer and generation.

This works for edits in noncurrent windows, which TextChanged does not cover.

### 5. Resolve scope outside redraw

Schedule a coalesced lookup per window on CursorMoved, CursorMovedI, WinEnter, BufWinEnter, FileType, and edits. `on_win` also schedules one if the window's cursor or changedtick differs from the last lookup, which covers scrolling with suppressed events. Cursor-only movement does not trigger `on_win`, so the end of every scroll job, including cancellation and errors, explicitly requests a lookup after `eventignore` is restored. Event suppression itself is unchanged. No lookup runs while Decor animates a scroll in that window: a new scope on every frame doubled the CPU cost, and ordinary guides do not depend on it.

Use the existing tree when valid; otherwise call `LanguageTree:parse(range, callback)` and keep the last scope until it finishes. Store row range and column, not a TSNode. Compare with the previous scope and redraw only visible rows that change. Generation checks discard late results.

Adapt ibl's node table rather than using `locals` queries or indentation. The user chose the same look, and `locals` queries vary by installation while indentation cannot match ibl's scopes. The cost is about 700 lines of static data that must be updated by hand.

### 6. Configuration

```lua
ibl = {
  enable = true,
  char = '▎',                 -- string or list
  tab_char = nil,             -- string or list; falls back to listchars, then char
  highlight = 'DecorIndent',  -- string or list
  smart_cap = true,
  repeat_linebreak = true,
  whitespace = { highlight = 'DecorIndentWhitespace', remove_blankline_trail = true },
  scope = {
    enable = true,
    char = nil,
    highlight = 'DecorIndentScope',
    injected_languages = true,
    include = { node_type = {} },
    exclude = { language = {}, node_type = { ['*'] = { 'source_file', 'program' }, lua = { 'chunk' }, python = { 'module' } } },
  },
  ignore = {
    filetype = { 'lspinfo', 'packer', 'checkhealth', 'help', 'man', 'gitcommit', 'TelescopePrompt', 'TelescopeResults', '' },
    buftype = { 'terminal', 'nofile', 'quickfix', 'prompt' },
  },
}
```

The table is named after the plugin it replaces, like `illuminate`. Inside it, use Decor's names (`enable`, `ignore.filetype`), not indent-blankline's. Normalize `ignore` and scope include/exclude lists to sets. User entries extend defaults and `name = false` removes one, because replacing the list would silently re-enable guides in help and other special buffers. `windows.ignore` has empty defaults and is unchanged. Validate everything before setup changes existing registrations.

### 7. Highlights

Define the three `Decor*` groups only when unset. Each uses its `Ibl*` counterpart if defined, then `Whitespace` for guides and whitespace or `LineNr` for scope. Stack configured groups on an internal `nocombine` group, so syntax styles do not bleed into guides and later changes to a group apply without copying it. Redefine defaults on ColorScheme.

### 8. Setup and teardown

Setup installs the provider, or an empty one when disabled, clears caches, advances the generation and redraws. Events belong to the existing `Decor` augroup. OptionSet triggers a redraw for indentation and display options not covered by the cache key.

## Risks / Trade-offs

- **`nvim__redraw` is experimental** → Keep it behind one local function; `nvim_win_call` with `:redraw!` is the fallback.
- **An error in a redraw callback repeats every frame** → Keep callbacks to cached reads, layout and mark placement; test wiped buffers, closed windows and out-of-range rows.
- **Fold and option lookups depend on the current window** → Read them for the drawn window; test closed folds in noncurrent splits.
- **More than 512 deeply indented lines without an anchor** → Smart cap may differ between approaches; the basic levels stay correct.
- **Guides add cost to 120 fps scrolling** → Benchmark against ibl and no guides. Report misses instead of adding a debounce.
- **Upgrading users see doubled guides** → Put the ibl conflict at the top of the README migration section.

## Migration Plan

Disable indent-blankline.nvim, translate options using the README table and restart. To roll back, set `ibl.enable = false` and restore the old plugin.
