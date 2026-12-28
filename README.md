# decor.nvim

Decor automatically widens the focused split, lets you toggle a maximized view,
animates scrolling, and highlights references to the symbol under the cursor.
You can use each feature on its own.

**Requires Neovim 0.13+**. No external dependencies.

## Installation

Decor is a combined fork of [windows.nvim](https://github.com/anuvyklack/windows.nvim)
and [neoscroll.nvim](https://github.com/karb94/neoscroll.nvim). If you're
switching from either plugin, [disable it and its mappings first](#migration).

### lazy.nvim

```lua
return {
  '0xKahi/decor.nvim',
  event = { 'BufReadPre', 'BufNewFile' },
  opts = {},
}
```

Decor installs its own mappings. You don't need a `keys` table. To enable
resizing at startup, replace `event` with `lazy = false`.

### Other plugin managers

Add the plugin to Neovim's runtime path, then call:

```lua
require('decor').setup()
```

## Default keymaps

### Splits · Normal mode

| Key | Action | `windows.keymaps` field |
| --- | --- | --- |
| `<C-w>z` | Toggle maximized width and height | `maximize` |
| `<C-w>_` | Toggle maximum height | `maximize_vertically` |
| `<C-w>\|` | Toggle maximum width | `maximize_horizontally` |
| `<C-w>=` | Clear zoom and equalize splits | `equalize` |

Try `<C-w>z` twice to maximize a split and restore its previous size. Decor
tracks zoom per tab. Focusing another editor split restores the layout before
applying automatic width adjustments. Changing the split tree or resizing the
editor invalidates the saved layout.

### Scrolling · Normal and Visual modes

| Keys | Action | `smooth_scroll.keymaps` fields |
| --- | --- | --- |
| `<C-d>` / `<C-u>` | Half a page down / up | `half_page_down` / `half_page_up` |
| `<C-f>` / `<C-b>` | A full window down / up | `page_down` / `page_up` |
| `<C-e>` / `<C-y>` | 10% of the visible text height down / up | `scroll_down` / `scroll_up` |
| `zt` / `zz` / `zb` | Place the cursor line at the top / center / bottom | `top` / `center` / `bottom` |

**Unlike native Neovim, `<C-e>` and `<C-y>` scroll more than one line in
most windows.** Decor rounds down to the nearest whole row, with a minimum
of one. In a 40-row window, `<C-e>` moves four rows and `5<C-e>` moves five.

Counts on half-page motions update Neovim's `'scroll'` option. Full-page
motions leave it unchanged. The `z` motions use native counts and placement.

### References

| Key | Mode | Action | `illuminate.keymaps` field |
| --- | --- | --- | --- |
| `<a-n>` | Normal | Next reference | `next` |
| `<a-p>` | Normal | Previous reference | `prev` |
| `<a-i>` | Visual, operator-pending | Select the reference (e.g. `d<a-i>`) | `textobject` |
| Unmapped | Normal | Toggle illumination | `toggle` |

Jumps accept a count, respect `wrapscan`, and record your starting point for
`CTRL-O`. Word jumps search the whole buffer. With a supporting language
server, wait for the highlights before using reference actions.

## Configuration

Pass only the options you want to change. With lazy.nvim, use the table
inside `setup()` as your `opts` instead of calling `setup()` separately.

```lua
require('decor').setup({
  windows = {
    keymaps = { maximize = '<leader>wz' },
    ignore = { filetype = { 'neo-tree' }, buftype = { 'quickfix' } },
  },
  smooth_scroll = {
    -- Keep native single-line scrolling.
    keymaps = { scroll_down = false, scroll_up = false },
    animation = { duration = { half_page = 200 } },
  },
})
```

All three features accept these settings, except where noted:

| Setting | Effect |
| --- | --- |
| `enable = false` | Disable the entire feature. |
| `animation.enable = false` | Make movements instant (`windows` and `smooth_scroll` only). |
| `keymaps = false` | Skip all mappings for this feature. |
| `keymaps = { action = false }` | Leave one action unmapped. Replace `action` with a field from the tables above. |
| `keymaps = { action = '<leader>x' }` | Replace one default mapping. |

Omitted mappings and `keymaps = {}` inherit the defaults. Buffer-local
mappings take precedence. Each call to `setup()` starts from fresh defaults
and removes only mappings still owned by Decor.

<details>
<summary>All default options</summary>

```lua
require('decor').setup({
  illuminate = {
    enable = true,
    delay = 100,
    under_cursor = true,
    ignore = { buftype = {}, filetype = { 'dirbuf', 'dirvish', 'fugitive' } },
    keymaps = { next = '<a-n>', prev = '<a-p>', textobject = '<a-i>', toggle = false },
  },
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
})
```

</details>

### Reference highlighting

After `illuminate.delay` milliseconds, Decor asks all attached language servers
that support document highlights for references in the current buffer. If none
support them, Decor matches the exact keyword (case-sensitive) in visible lines
across this tab's windows. An empty or failed server reply does not trigger a
word search.

Set `under_cursor = false` to omit the current reference. Lists in
`illuminate.ignore.filetype` and `illuminate.ignore.buftype` replace their
defaults; use `{}` to clear a list. Style `DecorIlluminateText`,
`DecorIlluminateRead` and `DecorIlluminateWrite` independently; they link to
the corresponding `LspReference*` groups by default.

Call `require('decor.illuminate').toggle()` to turn highlighting and reference
actions off or on until the next setup. To disable them altogether, use
`illuminate = { enable = false }`.

### Automatic split width

Decor aims for the larger of an equal share of the available width and
`'textwidth'` plus padding. It uses 80 columns when `'textwidth'` is unset
and respects minimum sizes and fixed splits.

- Set `windows.autowidth.enable = false` to resize only with the split mappings.
- Set `windows.autowidth.padding` to change the default padding. Override it
  per filetype with `windows.autowidth.filetype = { help = 3 }`.
- To exclude a sidebar, run `:setlocal filetype? buftype?` inside it and add
  the matching value to `windows.ignore` as shown above.

Decor doesn't change your split options. If you previously relied on
`winwidth=10 winminwidth=10 noequalalways`, set those options yourself.

### Repeated scrolling

Repeated presses of the same direction key extend the current animation
without restarting its clock. By default, Decor queues up to two pending
motions and ignores additional uncounted presses until there's room.

Set `smooth_scroll.repeat_limit` to a positive integer or `false` for no cap.
Explicit counts always extend the destination in full. Reversing direction
discards pending motions and starts from the visible position.

### Animation and performance

Durations are in milliseconds. Use `0` for instant movement. Window and scroll animations
share one timer but accept independent frame rates (positive, finite numbers)
and easing curves (`linear` or `in_out_sine`). The time for `zt`, `zz`, and
`zb` scales with distance relative to a half page.

Visual selections and macros move immediately. Decor uses native motions
in command windows, prompts, and terminals. It may skip animation for bound
windows, diff views, filler rows, wraps, folds, partial lines, or when it
needs to inspect more than 512 rows.

If highlighting slows down scrolling, try either or both of these options:

```lua
require('decor').setup({
  smooth_scroll = {
    hide_cursor = true,
    ignored_events = { 'WinScrolled', 'CursorMoved' },
  },
})
```

**Both options apply globally during animated scrolling.** Cursor hiding
requires a UI that supports transparent cursor highlights. The two events
shown are the only ones Decor can suppress. Suppressed events aren't replayed,
so other plugins' decorations may stay stale until the next movement.
Decor keeps its own reference highlights steady during the animation and
refreshes them after scrolling stops, even when both events are suppressed.

## Migration

**From vim-illuminate:** Disable vim-illuminate and its mappings first to avoid
duplicate requests and highlights. Move `delay` and `under_cursor` into
`illuminate`, and `filetypes_denylist` into `illuminate.ignore.filetype`.
Decor replaces existing global mappings on its default keys. Remap them or set
`illuminate.keymaps = false` before restarting Neovim.

**From windows.nvim or neoscroll.nvim:** Disable the old plugins and their
custom mappings, configure Decor, then restart Neovim. Remove `middleclass`
and `animation.nvim` only if no other plugin needs them. To roll back, disable
Decor, restore the previous plugins, dependencies, and mappings, then restart.

**From an earlier Decor configuration:** There are no legacy aliases.

| Old setting | Replacement |
| --- | --- |
| `scroll` | `smooth_scroll` |
| Boolean feature switches or `enabled` | `enable` inside each feature table |
| Global animation options | `windows.animation` and `smooth_scroll.animation` |
| Window padding and filetype overrides | `windows.autowidth.padding` and `windows.autowidth.filetype` |
| Flat duration settings | `windows.animation.duration` and `smooth_scroll.animation.duration.{half_page,page,scroll}` |

## Development

Start with [setup and mappings](lua/decor/init.lua) or
[defaults and validation](lua/decor/config.lua). The [window](lua/decor/windows/)
and [scroll](lua/decor/scroll/) modules share the [animation timer](lua/decor/animate.lua).

Run the dependency-free test suite from the repository root:

```sh
nvim --headless -u NONE -i NONE -l tests/run.lua
```

For benchmarks and the baseline checkouts needed for migration tests, see
[BENCHMARK.md](BENCHMARK.md). Test replacement and rollback in separate sessions:

```sh
nvim --headless -u NONE -i NONE -l tests/migrate.lua
ROLLBACK=1 nvim --headless -u NONE -i NONE -l tests/migrate.lua
```

## Credits

Thanks to [anuvyklack](https://github.com/anuvyklack) and the contributors to
[windows.nvim](https://github.com/anuvyklack/windows.nvim) for the split
resizing and maximization logic, and to [karb94](https://github.com/karb94)
and the contributors to [neoscroll.nvim](https://github.com/karb94/neoscroll.nvim)
for smooth scrolling. Reference highlighting and navigation are inspired by
[RRethy/vim-illuminate](https://github.com/RRethy/vim-illuminate).
