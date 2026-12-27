# lazy-windows.nvim

Animated splits and scrolling for Neovim 0.13+. No dependencies.
With lazy.nvim, this enables both features and all thirteen default shortcuts:

```lua
return {
  '0xKahi/lazy-windows.nvim',
  event = { 'BufReadPre', 'BufNewFile' },
  opts = {},
}
```

Load earlier if you want resizing before the first file event. No separate
`keys` declaration is needed. Without lazy.nvim, put the repository on
runtimepath and call `require('lazy-windows').setup()`.

## Full lazy.nvim defaults

```lua
return {
  '0xKahi/lazy-windows.nvim',
  event = { 'BufReadPre', 'BufNewFile' },
  opts = {
    windows = {
      enable = true,
      keymaps = {
        maximize = '<C-w>z',
        maximize_vertically = '<C-w>_',
        maximize_horizontally = '<C-w>|',
        equalize = '<C-w>=',
      },
      autowidth = { enable = true, padding = 5, filetype = { help = 3 } },
      ignore = { buftype = {}, filetype = {} },
      animation = { enable = true, duration = 300, fps = 60, easing = 'in_out_sine' },
    },
    smooth_scroll = {
      enable = true,
      repeat_limit = 2,
      hide_cursor = false,
      ignored_events = {},
      keymaps = {
        half_page_down = '<C-d>',
        half_page_up = '<C-u>',
        page_down = '<C-f>',
        page_up = '<C-b>',
        scroll_down = '<C-e>',
        scroll_up = '<C-y>',
        top = 'zt',
        center = 'zz',
        bottom = 'zb',
      },
      animation = {
        enable = true,
        fps = 120,
        easing = 'linear',
        duration = { half_page = 250, page = 450, scroll = 100 },
      },
    },
  },
}
```

## Partial overrides

Use this table as lazy.nvim's `opts` or pass it to setup as shown:

```lua
require('lazy-windows').setup({
  windows = {
    keymaps = { maximize = '<leader>wz', equalize = false },
    ignore = { filetype = { 'neo-tree' }, buftype = { 'quickfix' } },
    animation = { enable = false },
  },
  smooth_scroll = {
    keymaps = { half_page_down = '<leader>d', scroll_down = false },
    animation = { duration = { half_page = 200 } },
  },
})
```

Omitted actions and `keymaps = {}` inherit defaults. A string replaces the
default trigger; `false` leaves that action unmapped by the plugin. Native
keys still work. Use `keymaps = false` to skip all mappings for one feature
without disabling its other behavior. Calling setup again starts from fresh
defaults and removes only plugin-owned mappings.

Each feature has its own `enable` flag. Set it to false to skip the whole
feature, or set its `animation.enable` to false for instant actions.
Durations are milliseconds; zero is instant. Both features support positive
finite fps and either `linear` or `in_out_sine` easing, sharing one timer.

## Splits

Window animations sample one frame ahead on dispatch. With the defaults
(300 ms, 60 fps, `in_out_sine`), a 100-cell resize moves one cell immediately;
a two-cell resize waits until the eased distance rounds to a cell. Duration
is a deadline, not a minimum: the first sample that rounds to the target
finishes the resize. A move shorter than one frame finishes immediately.
If Neovim is busy, the next update skips missed frames and commits the exact
layout if the deadline has passed.

Normal-mode Ctrl-W z toggles both axes, Ctrl-W _ height, Ctrl-W | width,
and Ctrl-W = clears zoom and equalizes. Zoom is tab-local. A new editor focus
restores the original layout before applying autowidth. A changed split tree
or grid discards the restore point.

Focus targets at least an equal share or textwidth (80 if unset) plus
padding, subject to minima and fixed splits. Set `windows.autowidth.enable = false`
for manual actions only. The plugin does not set your split options; to keep
the previous behavior use `set winwidth=10 winminwidth=10 noequalalways`.
Check `:setlocal filetype? buftype?` in each sidebar. Translate sidebar names
to `windows.ignore.filetype` and quickfix to `windows.ignore.buftype` as above.

## Scrolling

Normal and Visual modes, with buffer-local mappings taking precedence:

- Ctrl-D / Ctrl-U use native half pages (250 ms). A count sets 'scroll'.
- Ctrl-F / Ctrl-B move a window height per page (450 ms), preserving 'scroll'.
- Ctrl-E / Ctrl-Y move 10% of the text height, rounded down, minimum one
  (100 ms). In 40 rows Ctrl-E moves four rows and 5 Ctrl-E moves five.
- zt, zz and zb use native counts and placement. Time scales with distance
  relative to a half page.

Plain ranges use checked native viewport increments. Nonuniform cursor
and viewport movement uses bounded view interpolation; drift is corrected
against the native destination. Scrolling starts immediately and defaults
to a 120 fps ceiling (set `smooth_scroll.animation.fps = 60` for the old cap).

**Repeat behavior change:** identical uncounted directional presses keep
the running clock. Up to two motions can be pending by default; further
presses that would exceed the limit are ignored. Set
`smooth_scroll.repeat_limit` to a positive integer or `false` for the old
uncapped accumulation. Explicit counts always extend a same-direction
destination in full, even beyond the limit. Later repeats cannot shorten it.
Changing direction discards the pending destination. Reversing starts from the visible view. Visual
selections and macros move immediately. Bound windows, diff, filler, wrapped
or folded ranges, partial lines and probes over 512 rows may skip animation.
Command windows, prompts and terminals use native motions.

### Optional performance preset

For expensive highlighting, try this preset and compare it with the defaults:

```lua
require('lazy-windows').setup({
  smooth_scroll = {
    hide_cursor = true,
    ignored_events = { 'WinScrolled', 'CursorMoved' },
  },
})
```

Both settings are independent and global during animated scrolling. Cursor
hiding depends on UI support for the transparent cursor highlight. Ignored
events affect plugins in **all buffers** and aren't replayed; decorations
may stay stale until the next movement. Only the two events above are
supported. Set `hide_cursor = false` or `ignored_events = {}` to opt out
individually. Scrolling restores its own changes and never sets `virtualedit`.

## Migration and rollback

**Breaking change from the initial configuration:** replace `scroll` with
`smooth_scroll`, boolean switches and `enabled` with nested `enable` flags,
and global animation settings with each feature's `animation` table.
Move padding and filetype overrides to `windows.autowidth.padding` and
`windows.autowidth.filetype`. Use the nested durations above instead of
flat `duration`, `half`, `page` and `increment`. There are no legacy aliases.

Disable windows.nvim and neoscroll.nvim and their custom mappings before
enabling this plugin. Start a fresh session with the setup above. Remove
middleclass and animation.nvim only if nothing else depends on them.
To roll back, disable Lazy Windows and restore both previous configurations,
their mappings and dependencies, then restart Neovim.

From this directory, check the replacement and rollback in separate sessions
with the baseline checkouts described in [BENCHMARK.md](BENCHMARK.md):

```sh
nvim --headless -u NONE -i NONE -l tests/migrate.lua
ROLLBACK=1 nvim --headless -u NONE -i NONE -l tests/migrate.lua
```

Run the dependency-free suite with
`nvim --headless -u NONE -i NONE -l tests/run.lua`.
