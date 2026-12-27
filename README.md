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
        fps = 60,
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

Repeated input accumulates; reversing starts from the visible view. Visual
selections and macros move immediately. Bound windows, diff, filler, wrapped
or folded ranges, partial lines and probes over 512 rows may skip animation.
Command windows, prompts and terminals use native motions.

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
