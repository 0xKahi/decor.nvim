# Tasks

## 1. Preserve frame boundaries during indent updates

- [x] 1.1 In `tests/indent_screen_test.lua`, capture Decor redraw requests while a temporary float sets wrap, foldenable and filetype before repositioning. Confirm the test observes both handlers and fails before the fix when flush is omitted or true. Restore instrumentation after the test.
- [x] 1.2 In `lua/decor/indent/init.lua`, pass `flush = false` only in OptionSet and FileType. Verify the regression passes with the same invalidation scope and no extra callbacks or timers.
- [x] 1.3 Check screen coverage for shiftwidth and ignored filetype transitions, including a visible non-current buffer. Extend where necessary to verify the next normal redraw without extra input or forced redraw. Run `nvim --headless -u NONE -i NONE -l tests/run.lua` and confirm all tests pass.

## 2. Verify completion behavior and cost

- [x] 2.1 Compare repeated fresh `:B` openings before and after the change on Neovim 0.13 with Decor, Noice, Blink and lualine. Inspect each flushed frame and verify the first visible menu is below the centered command line and the statusline stays visible.
- [x] 2.2 Record per-opening flush counts and time from input to first correctly positioned menu under the same conditions. Verify no forced flushes from the two indent handlers and investigate any repeatable latency increase before accepting the change.
