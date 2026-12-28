# Tasks

## 1. Restore the test baseline

- [x] 1.1 Update the "README exclusions" test in `tests/windows_test.lua` to extract the current README configuration example instead of the removed "Partial overrides" section. Verify `nvim --headless -u NONE -i NONE -l tests/run.lua` exits 0 before any feature code is added.

## 2. Configuration and registration

- [x] 2.1 Add `illuminate` defaults, ignore-set conversion and validation of `delay` and `under_cursor` to `lua/decor/config.lua`. Verify in `tests/setup_test.lua`: fresh defaults per setup, replaced ignore lists, and invalid values failing with the option name while keeping the previous config.
- [x] 2.2 Register illumination events and mappings in `lua/decor/init.lua`, include mode `o` in owned-mapping cleanup, and reset the loaded module on setup. Disable illumination in the `test` helper in `tests/run.lua`. Verify in `tests/setup_test.lua`: default, replaced, false and `keymaps = false` mappings; user replacements surviving; no duplicate autocmds; each feature working alone.

## 3. Highlighting

- [x] 3.1 Implement word lookup in `lua/decor/illuminate/source.lua`. Verify in `tests/illuminate_test.lua`: case sensitivity with 'ignorecase', whole words, multibyte text, no keyword, two windows on one buffer, closed folds, and a scan limited to visible lines in a 100,000-line buffer.
- [x] 3.2 Implement state, generation checks, the debounce timer, event handling, drawing and highlight groups in `lua/decor/illuminate/init.lua`, with an injectable clock. Verify: coalesced rapid movement, no flicker between references, immediate clearing on leaving or editing, `under_cursor = false` repainting, rescans after scrolling, late filetype exclusion, user-defined groups and no active timer at rest.
- [x] 3.3 Implement language server lookup using an in-process fake server. Verify: read/write/text kinds, all three encodings, merged duplicate results from two servers, empty and error replies without fallback, late replies after movement/edit/buffer change, cancellation of superseded requests, an unresponsive server, no "unsupported method" notification, and refresh on attach and detach.
- [x] 3.4 Implement `toggle()` and the setup reset. Verify: immediate clearing, no lookups while off, return without cursor movement, no error when the feature is disabled, and setup restoring the configured state.
- [x] 3.5 Document the feature, its options, highlight groups and toggle in `README.md`, including the full defaults block. Verify the documented defaults match `require('decor.config')()`.

## 4. Navigation and selection

- [x] 4.1 Implement `next` and `prev` in `lua/decor/illuminate/jump.lua`. Verify: counts, both 'wrapscan' settings, jumplist, offscreen word matches, use before the delay expires, and no references leaving cursor and jumplist untouched.
- [x] 4.2 Implement the text object. Verify through real key input: `d`, `c` and `v` on multibyte references, both 'selection' values, forward and backward visual selections, and a cancelled operator when nothing is under the cursor.
- [x] 4.3 Document the default keys and their `illuminate.keymaps` fields in `README.md`, and add vim-illuminate migration steps and credit. Verify every documented key matches the defaults.

## 5. Scroll coordination

- [x] 5.1 Add the scroll settle callback to `lua/decor/animate.lua` and connect it. Verify: refresh after CTRL-D with both events ignored, no lookup during a held scroll longer than the delay, one refresh after completion, cancellation, retargeting and error, no callback for resize jobs, and existing animation tests passing unchanged.
- [x] 5.2 Cancel an active scroll before a reference jump. Verify that no later frame moves the cursor or view.
- [x] 5.3 Note in the README performance section that Decor's own highlights refresh after a scroll with suppressed events. Verify the example there still runs.

## 6. Integration checks

- [x] 6.1 Run `nvim --headless -u NONE -i NONE -l tests/run.lua`, `stylua --check lua tests` and `openspec validate add-illuminate --strict`; all must pass.
- [x] 6.2 Compare lookup and draw time for 1,000, 10,000 and 100,000-line buffers without a language server. Verify word-match time does not grow with buffer length, and record the command and results in `BENCHMARK.md`.
