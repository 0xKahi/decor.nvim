# Tasks

## 1. Configuration and lifecycle

- [x] 1.1 Repair the `README exclusions` test in `tests/windows_test.lua`, which looks for a `## Partial overrides` heading removed in 2c930cb and stops the suite. Point it at the current README configuration example and fix any failures it was hiding; verify the full suite passes before feature work starts.
- [x] 1.2 Add `indent` defaults, set normalization and validation to `lua/decor/config.lua`. Verify in `tests/setup_test.lua` that partial overrides, extended and removed ignore entries, fresh defaults, invalid characters and unmodified user tables behave as specified.
- [x] 1.3 Register and tear down the feature in `lua/decor/init.lua`, loading `lua/decor/indent/init.lua` only when enabled. Disable it in the shared fixture in `tests/run.lua`; verify repeated setup, indent-only setup and disabling leave no duplicate events, mappings or provider output.

## 2. Indent layout

- [x] 2.1 Implement whitespace parsing in `lua/decor/indent/layout.lua`. Verify in `tests/indent_layout_test.lua` against ibl's cases for spaces, tabs, single-width tabs, vartabstop, mixed whitespace and smart cap.
- [x] 2.2 Add blank lines, closing delimiters and C/C++ preprocessor lines. Verify gaps, trailing blank lines at end of buffer and directives inside indented functions.
- [x] 2.3 Add anchoring, the 512-line limits and the per-buffer row cache. Verify a line gets identical cells when reached from above, below or by jump, that edits and option changes invalidate the cache, and that a jump in a 100,000-line buffer reads a bounded number of lines.

## 3. Drawing guides

- [x] 3.1 Build an attached-TUI test helper that reads screen cells and highlights from a child Neovim, based on the pattern in `tests/bench.py`. Verify it fails when an expected cell is wrong and leaves no child process.
- [x] 3.2 Implement the provider, ignore rules and highlights in `lua/decor/indent/init.lua`. Verify in `tests/indent_screen_test.lua` columns, cycling characters and groups, `Ibl*` fallback, user-defined groups, colorscheme changes and late filetype changes.
- [x] 3.3 Support listchars, horizontal scroll, breakindent and closed folds using options of the drawn window. Verify every scenario under Existing whitespace display and Window display modes, including noncurrent splits.
- [x] 3.4 Repaint rows that depend on an edit. Verify blank-line updates, line insertion and deletion, edits in noncurrent buffers and two windows on one buffer; assert the redraw count settles with no loop.
- [x] 3.5 Document guide options, exclusions and highlight groups in `README.md`, including the full defaults block. Verify each example runs in a clean session.

## 4. Scope highlighting

- [x] 4.1 Adapt the node table into `lua/decor/indent/languages.lua` and add the MIT notice for indent-blankline.nvim to the repository. Verify the table matches ibl 241f445 for every language.
- [x] 4.2 Implement selection and asynchronous parsing in `lua/decor/indent/scope.lua`. Verify in `tests/indent_scope_test.lua` with bundled parsers: nesting, include/exclude rules, embedded languages, missing parsers, slow parses and buffers wiped mid-parse.
- [x] 4.3 Draw scope per window and repaint only affected visible rows. Verify different cursors in two splits, blank lines, off-screen ends, custom character, multiple groups, disabled scope and zero repaints when the scope is unchanged.
- [x] 4.4 Request a scope lookup when any scroll job ends, after `eventignore` is restored. Verify completed, cancelled, reversed, cursor-only and failed animations with both events ignored; confirm `tests/scroll_test.lua` and `tests/display_test.lua` still pass.
- [x] 4.5 Document scope options, the parser requirement and migration from indent-blankline.nvim in `README.md`, with an option table and rollback. Correct the note that suppressed events leave decorations stale, since Decor's own guides stay current. Verify the migration example in an isolated session.

## 5. Integration

- [x] 5.1 Compare rendered cells with ibl 241f445 (underlines off) on Lua, Python, C and tab-indented fixtures. Record intentional differences, including anchored smart cap and fold text, in `BENCHMARK.md`.
- [x] 5.2 Benchmark scrolling, typing and cursor movement with Decor guides, ibl and no guides at matched settings, three alternating runs each. Publish CPU, PTY bytes, rows drawn and misses in `BENCHMARK.md`.
- [x] 5.3 Run the full headless suite, `stylua --check lua tests` and `openspec validate add-indent-guides --strict`; verify all pass and no timers or retained buffer state remain after wiping test buffers.
