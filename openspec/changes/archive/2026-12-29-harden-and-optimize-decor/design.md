# Design

## Context

`decor.nvim` consists of four independently toggleable features (`windows`, `smooth_scroll`, `illuminate`, `ibl`) plus a shared `animate` timer and `config` validator. See `proposal.md` for the review findings and motivation.

Key constraints shaping this design:
- Requires Neovim 0.13+ with zero external dependencies and zero deprecated API usage (`tests/run.lua` turns `vim.deprecate` into an error).
- All user-visible configuration keys, defaults, keymap ownership semantics, highlight group links, and public functions (`require('decor').setup`, `require('decor.illuminate').toggle`) must remain backwards-compatible.
- Indent guides render synchronously inside `nvim_set_decoration_provider` (`on_win` / `on_range`) with zero late frames; smooth scrolling runs up to 120 fps.

## Goals / Non-Goals

**Goals:**
- Cut per-redraw overhead in `decor.indent` (`onWin` option queries, `onRange` repeated `layout.rows`, `reconcile` hash-order scans, O(depth²) `layout.parse` stack lookup, per-cell pattern matching, and `scope.lua` AST-walk allocations).
- Cut per-frame overhead in `decor.scroll` and `decor.animate` (highlight invalidation on scroll start, deep-copy/deep-equal per frame, keycode parsing, closure churn, Vimscript bridge calls).
- Eliminate redundant work in `decor.illuminate` (per-call regex compilation, linear `CursorMoved` ref scan, per-frame closures) and `decor.windows` (dead `s.pos`, double `winlayout()`, per-window frame closures, `vim.fn.winheight`).
- Harden edge cases (malformed LSP ranges, retained jump cache, missing config validations, disabled `ColorScheme` callback, overlapping scope line deletions) and isolate scroll/window benchmarks.

**Non-Goals:**
- Changing `windows.ignore` or `illuminate.ignore` from replace-semantics to additive-semantics (would break existing configs and specs).
- Changing `ibl` visual output, scope language definitions, or scroll/window easing curves.
- Introducing background threads or external dependencies.

## Decisions

### 1. Caching derived options in `indent/init.lua` `onWin`
- **Decision:** Cache derived options per window and buffer. Invalidate on OptionSet, FileType and WinResized. Also compare raw options during redraw: non-nested autocmds can suppress OptionSet. Reuse derived settings when inputs match, avoiding repeated splitting and key construction. Read horizontal scroll and the available wrapped text width live because sign columns can change without an option event.
- **Trade-off:** Correctness takes priority over eliminating every option query.

### 2. Reusing `st.rows` in `onRange` and single-pass `layout.rows` in `reconcile`
- **Decision:** When `onWin` computes `layout.rows(buf, opts, top, bot)`, store the returned `rows` table on `st.rows` (cleared or refreshed if `bot - top > 2 * height` where `onWin` skips upfront layout). In `onRange`, use `st.rows` directly when `st.rows.cells[row]` is present, falling back to `layout.rows(buf, st.opts, row, row)` only for uncomputed rows. In `reconcile()`, compute `local rows = layout.rows(st.buf, st.opts, st.top, st.bot)` once before iterating `st.drawn` (when `st.top` and `st.bot` are bounded, otherwise compute per row).
- **Alternative considered:** Sort `st.drawn` keys in `reconcile()`. Rejected as extra allocation when `st.top..st.bot` is already known and contiguous.

### 3. O(1) stack cursor and zero-allocation helpers in `indent/layout.lua` and `indent/init.lua`
- **Decision:** In `M.parse()`, maintain a monotonically advancing index `si = 1` over `stack` (`while stack[si] and stack[si] < col do si = si + 1 end; if stack[si] == col then ...`), hoist `level` logic out of per-call closure creation, and implement `M.levels()` with a byte loop (`105` `'i'`, `116` `'t'`, `49` `'1'`). In `render()`, compare bytes directly instead of `cells:sub(i,i)` + `cell:find('[...]')`. In `draw()`, build the cache key with `..` instead of `table.concat({...})`.
- **Rationale:** `stack` and `col` are strictly increasing by construction, so the pointer scan is provably equivalent to `vim.list_contains(stack, col)` while reducing deep-indent complexity from O(depth²) to O(depth) and allowing LuaJIT trace compilation.

### 4. Defining `DecorHiddenCursor` at setup and `ColorScheme`
- **Decision:** Move `nvim_set_hl(0, 'DecorHiddenCursor', { blend = 100, nocombine = true })` out of `scroll/display.lua`'s per-scroll `acquire()` into a helper called on `setup()` (when `smooth_scroll.enable` is true) and on `ColorScheme`.
- **Alternative considered:** Only set it when `nvim_get_hl` returns empty inside `acquire()`. Rejected because `setup()` + `ColorScheme` matches the exact pattern already used by `illuminate.groups()` and `indent`'s `highlights()`, with zero work on the scroll hot path.

### 5. Flat view helpers and unified scroll-end listeners
- **Decision:**
  - In `scroll/view.lua`, precompute `CTRL_E` / `CTRL_Y`, implement a shallow copy for `interpolate()`, and compare the flat `winsaveview` keys directly instead of recursive `vim.deep_equal`.
  - In `scroll/init.lua`, replace key regexes with a `MOTIONS` table keyed by canonical key (`<C-D>`, `<C-U>`, etc.).
  - In `animate.lua`, reuse one scheduled runner closure per job, and replace the singleton `M.on_settle` + `job.stopped` split with a small `M.on_stop` listener list (or keyed map by feature name, e.g. `animate.on_scroll_end.illuminate`, `animate.on_scroll_end.indent`) cleared cleanly on `setup()`/`disable()`/`reset()`.
- **Alternative considered:** Keep `job.stopped` hardcoded in `scroll/init.lua`. A keyed listener map removes direct `scroll -> indent` coupling while staying under 5 lines of code.

### 6. Moving `windows` runtime state out of `M.config`
- **Decision:** Store `tabs` and `pending` in module-local state inside `lua/decor/windows/init.lua`, expose `M.reset()` (called from `decor/init.lua` on `setup()`), and expose a small internal/test accessor (e.g. `M.state()` or `M.pending()`/`M.zoom(tab)`) analogous to `indent.retained()`. Update the 5 internal test lines in `tests/keymaps_test.lua`, `tests/integration_test.lua`, and `tests/windows_test.lua`.
- **Alternative considered:** Leave `c.tabs` and `c.pending` on `M.config`. Rejected because mutating the user-facing config table mixes immutable config with runtime state and breaks `setup()` cleanliness when `windows` is disabled.

### 7. Config validation hardening
- **Decision:** Validate `enable` (boolean), `windows.animation.duration` and `smooth_scroll.animation.duration.{half_page,page,scroll}` (finite numbers `>= 0`), `windows.autowidth.enable` (boolean), `windows.autowidth.padding` (finite number `>= 0`), `windows.autowidth.filetype` (table of string keys to finite numbers `>= 0`), and `windows.ignore`/`illuminate.ignore` (`filetype`/`buftype` lists of strings). For `ibl.tab_char` and `ibl.scope.char`, check `if value ~= nil then strings(...) end` explicitly instead of relying on Lua dropping `nil` table keys.

## Risks / Trade-offs

- **[Stale cached options in `indent/init.lua` if an option changes without triggering `OptionSet`]** → Include `wrap`, `foldenable`, `WinResized`, `OptionSet`, and `FileType` in invalidation, and also reset per-window cache when `st.buf ~= buf`. Verify against `tests/indent_screen_test.lua` (which toggles `wrap`, `list`, `listchars`, `shiftwidth`, `foldtext`, `filetype`, `buftype` dynamically).
- **[Scroll `view.restore()` flat comparison missing a `winsaveview` field]** → Compare all keys of `target` with `for k, v in pairs(target) do if current[k] ~= v then ... end end` (flat loop over `target` keys, no recursion, guaranteed to cover every field Neovim's `winsaveview()` returns).
- **[Stricter `config.lua` assertions rejecting previously tolerated malformed configs]** → Only invalid types/values (e.g., negative/NaN durations, non-boolean `enable`, non-list `ignore`) are rejected; all valid configs and documented defaults pass unchanged.
- **[Moving `windows` state off `M.config` breaking internal tests]** → All 5 test references are identified (`tests/keymaps_test.lua:63`, `tests/integration_test.lua:102`, `tests/windows_test.lua:5,92,96`) and updated in the same task.
