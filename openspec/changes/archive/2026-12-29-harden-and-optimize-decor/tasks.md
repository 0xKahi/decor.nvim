# Tasks

## 1. Config Validation Hardening

- [x] 1.1 Add explicit validation in `lua/decor/config.lua` for `windows`, `smooth_scroll`, and `illuminate` (`enable`, animation `duration`, `autowidth.enable`/`padding`/`filetype`, and `ignore.filetype`/`buftype` lists of strings), and handle `nil` explicitly for optional `ibl.tab_char` and `ibl.scope.char` so invalid values like `false` fail with a clear option-named error; verify by running `tests/setup_test.lua` via `nvim --headless -u NONE -i NONE -l tests/run.lua`
- [x] 1.2 Add unit tests in `tests/setup_test.lua` covering invalid `enable`, negative/NaN/non-numeric durations, invalid `windows.autowidth` values, malformed `windows`/`illuminate` `ignore` lists, and `ibl.tab_char = false` / `ibl.scope.char = false`, confirming previous config, mappings, and autocmds remain intact; verify all `setup_test.lua` cases pass

## 2. Indent Guides & Scope Hot-Path Optimization

- [x] 2.1 Optimize `lua/decor/indent/layout.lua` by replacing `vim.list_contains(stack, col)` with an O(1) monotonic stack index cursor, hoisting the `level` check out of per-call closure creation, and replacing `cells:gsub('[it1]', '')` in `M.levels()` with a byte loop; verify `tests/indent_layout_test.lua` passes
- [x] 2.2 Optimize `lua/decor/indent/init.lua` by caching per-window derived options (`active`, `chars`, `opts`, `wrap`, `folds`, `foldtext`) invalidated on `OptionSet` (including `wrap` and `foldenable`), `FileType`, and `WinResized`, reusing `st.rows` from `onWin` inside `onRange`, precomputing `layout.rows(st.buf, st.opts, st.top, st.bot)` once before the loop in `reconcile()`, using direct `..` string concatenation in `draw()`, and replacing per-cell `cells:sub`/`cell:find` in `render()` with byte comparisons; verify `tests/indent_screen_test.lua` and `tests/indent_scope_test.lua` pass
- [x] 2.3 Harden `lua/decor/indent/init.lua` and `lua/decor/indent/scope.lua`: guard the scheduled `ColorScheme` `highlights()` callback with `if config`, clear or clamp `st.scope` in `shift()` when a line deletion crosses `scope.first` or collapses the scope, eliminate per-node `{}` allocations in `scope.lua`'s `matches()`, and hoist `require('decor.indent.languages')`; add regression tests in `tests/indent_scope_test.lua` and verify they pass

## 3. Smooth Scroll & Animation Optimization

- [x] 3.1 Move `DecorHiddenCursor` highlight setup out of `lua/decor/scroll/display.lua`'s per-scroll `acquire()` into a helper invoked from `lua/decor/init.lua` on `setup()` and `ColorScheme`; verify `tests/display_test.lua` passes (including after `:colorscheme`)
- [x] 3.2 Optimize `lua/decor/scroll/view.lua`, `lua/decor/scroll/init.lua`, and `lua/decor/animate.lua`: precompute `<C-E>`/`<C-Y>` keycodes, replace `vim.deepcopy` in `view.interpolate()` and recursive `vim.deep_equal` in `view.restore()` with flat view helpers, use `nvim_win_get_width`/`nvim_win_get_height` in `valid()`, replace key-string regexes in `scroll/init.lua` with a `MOTIONS` table, reuse a single scheduled closure per job in `animate.lua`, and unify `animate.on_settle` + `job.stopped` into a clean scroll-end listener registry (with a comment explaining why `M.cancel()` runs before `job.apply(1)`); verify `tests/animate_test.lua`, `tests/scroll_test.lua`, and `tests/integration_test.lua` pass

## 4. Reference Illumination Hardening & Optimization

- [x] 4.1 Harden and optimize `lua/decor/illuminate/source.lua`, `lua/decor/illuminate/init.lua`, and `lua/decor/illuminate/jump.lua`: guard malformed LSP `item.range` (`range`, `start`, `end`, numeric coordinates) in `source.merge()`, clear `jump.lua`'s whole-buffer scan cache on `illuminate.reset()` and `BufWipeout`, hoist `vim.regex([[^\k\+]])` to module load, switch `M.index()` to binary search, hoist `under_cursor` and highlight group names out of `draw()`, and reuse the `settle()` timer callback; verify `tests/illuminate_test.lua` passes
- [x] 4.2 Add tests in `tests/illuminate_test.lua` covering malformed LSP highlight entries alongside valid ones, jump cache clearing on `setup({ illuminate = { enable = false } })`, and jump cache release on `BufWipeout`; verify all `illuminate_test.lua` cases pass

## 5. Window Layout Cleanup & State Isolation

- [x] 5.1 Clean up `lua/decor/windows/layout.lua` and `lua/decor/windows/resize.lua`: remove dead `s.pos` / `nvim_win_get_position`, pass `tree` into `M.signature(tree)`, unroll `{ 'size', 'min', 'max' }` in `measure()`, and remove per-window `value()` closures and `vim.fn.winheight` (using `a.nvim_win_get_height`) in `resize.lua`; verify `tests/layout_test.lua`, `tests/resize_test.lua`, and `tests/windows_test.lua` pass
- [x] 5.2 Move `windows` runtime state (`tabs`, `pending`) out of `require('decor').config` into module-local state in `lua/decor/windows/init.lua`, expose `M.reset()` (called from `lua/decor/init.lua` on `setup()`) and a small test accessor, and update the 5 internal test assertions in `tests/keymaps_test.lua`, `tests/integration_test.lua`, and `tests/windows_test.lua`; verify all three test files pass

## 6. Benchmark Isolation & Final Verification

- [x] 6.1 Update `tests/bench_scroll.lua` and `tests/bench_windows.lua` to explicitly disable `illuminate` and `ibl` so isolated scroll and window benchmarks match `BENCHMARK.md` baselines; verify `python3 -B tests/bench_test.py` passes
- [x] 6.2 Run the full test suite (`nvim --headless -u NONE -i NONE -l tests/run.lua`), `nvim --headless -u NONE -i NONE -l tests/bench_illuminate.lua`, and `stylua --check lua/ tests/` (if installed) to confirm zero regressions, zero deprecation warnings, and clean formatting
