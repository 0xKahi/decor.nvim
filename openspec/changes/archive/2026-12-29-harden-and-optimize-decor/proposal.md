# Proposal

## Why

A code, maintainability, and benchmark review of `decor.nvim` on Neovim 0.13.0 identified hot-path overhead in indent redraws, smooth scrolling, reference illumination, and window resizing, alongside minor defensive gaps (unvalidated config fields, unguarded malformed LSP ranges, retained jump-cache memory, and dead snapshot work). In addition, the isolated scroll and window benchmarks no longer disable the default-on `illuminate` and `ibl` features, inflating baseline measurements by 25–100%.

## What Changes

- **Indent guide hot-path optimization (`lua/decor/indent/`):**
  - Cache per-window/buffer derived options (`active`, `chars`, `opts`, `wrap`, `folds`, `foldtext`) in `onWin` and invalidate via `OptionSet`, `FileType`, and `WinResized`.
  - Reuse the `onWin` viewport layout in `onRange` and precompute the viewport in a single forward pass in `reconcile()`.
  - Replace O(depth²) `vim.list_contains(stack, col)` in `layout.parse()` with an O(1) index cursor, hoist `level()`, and count levels with a zero-allocation byte loop.
  - Eliminate per-row `table.concat({...})` in `draw()`, replace per-cell Lua pattern matches in `render()` with byte/equality checks, remove empty-table allocations in `scope.lua`, guard the scheduled `ColorScheme` highlight callback after disable, and clamp/clear stale scope bounds on overlapping line deletions.
- **Smooth scroll and animation hot-path optimization (`lua/decor/scroll/`, `lua/decor/animate.lua`):**
  - Define `DecorHiddenCursor` once on `setup()` and `ColorScheme` instead of calling `nvim_set_hl` on every scroll start.
  - Precompute `<C-E>`/`<C-Y>` keycodes, replace `vim.deepcopy` in `view.interpolate()` and recursive `vim.deep_equal` in `view.restore()` with flat view helpers, reuse the `clock.schedule` closure in `animate.lua`, and use `nvim_win_get_width`/`nvim_win_get_height` in `valid()`.
  - Replace scattered key-string regexes in `scroll/init.lua` with a `MOTIONS` table and unify scroll-end notifications (`animate.on_settle` + `job.stopped`).
- **Reference illumination hardening and optimization (`lua/decor/illuminate/`):**
  - Guard malformed LSP `documentHighlight` items missing `range`, `start`, or `end` in `source.merge()`.
  - Clear the whole-buffer jump scan cache in `jump.lua` on `illuminate.reset()` and `BufWipeout`.
  - Hoist `vim.regex([[^\k\+]])` to module load, binary-search `M.index()`, hoist `under_cursor` and highlight group names out of `draw()`, and reuse the `settle()` timer callback.
- **Window layout cleanup and optimization (`lua/decor/windows/`):**
  - Remove dead `s.pos` / `nvim_win_get_position` from `layout.snapshot()`.
  - Pass `tree` into `layout.signature(tree)` to avoid calling `winlayout()` twice per snapshot, unroll `{ 'size', 'min', 'max' }` in `measure()`, and remove per-window closures / `vim.fn.winheight` in `resize.lua`.
  - Move `windows` runtime state (`tabs`, `pending`) out of `require('decor').config` into module-local state with a test accessor (updating the 5 internal test assertions that read `p.config.pending`/`p.config.tabs`).
- **Config validation hardening (`lua/decor/config.lua`):**
  - Validate `enable`, `animation.duration` (finite non-negative numbers), `autowidth.padding`/`filetype`, and `ignore.filetype`/`ignore.buftype` lists for `windows`, `smooth_scroll`, and `illuminate` before mutating active registrations, and handle `nil` explicitly for optional `ibl.tab_char` and `ibl.scope.char`.
- **Benchmark isolation (`tests/bench_scroll.lua`, `tests/bench_windows.lua`):**
  - Explicitly disable `illuminate` and `ibl` in the isolated scroll and window benchmarks so measurements match `BENCHMARK.md` baselines.

## Capabilities

### New Capabilities

### Modified Capabilities
- `motion-control`: Reject invalid `enable`, animation `duration`, `autowidth`, and `ignore` settings for `windows`, `smooth_scroll`, and `illuminate` (and invalid non-nil `ibl.tab_char`/`ibl.scope.char`) before altering existing registrations.
- `reference-illumination`: Ignore malformed LSP highlight items missing valid range fields without error, and release cached whole-buffer jump scan results when a buffer is wiped or illumination is reset/disabled.

## Impact

- **Affected code:** `lua/decor/init.lua`, `lua/decor/config.lua`, `lua/decor/animate.lua`, `lua/decor/indent/{init,layout,scope}.lua`, `lua/decor/scroll/{init,view,display}.lua`, `lua/decor/illuminate/{init,source,jump}.lua`, `lua/decor/windows/{init,layout,resize}.lua`.
- **Affected tests & benchmarks:** `tests/setup_test.lua`, `tests/illuminate_test.lua`, `tests/keymaps_test.lua`, `tests/integration_test.lua`, `tests/windows_test.lua`, `tests/bench_scroll.lua`, `tests/bench_windows.lua`.
- **Compatibility:** Non-breaking for all valid user configurations, keymaps, highlight groups, and public APIs (`require('decor').setup`, `require('decor.illuminate').toggle`). Only invalid configurations that previously caused raw runtime errors now fail cleanly during `setup()`.
