# Design

## Context

The initial plugin and headless tests are implemented. The configuration revision below replaces their initial options schema before release. The comparison baselines are windows.nvim c749255 and neoscroll.nvim c8d2997, matching the reviewed dotfiles. The editor runs Neovim 0.13 with nowrap and scrolloff=8. A headless nested split test confirmed native two-axis resizing and restoration for that fixture. Early scroll checks covered destinations, not intermediate frames or real UI cost.

## Goals / Non-Goals

**Goals:** Keep frame work independent of scroll distance, isolate state by tab and view, and make final geometry and motion testable without sleeping.

**Non-Goals:** Older Neovim shims, legacy commands, arbitrary width ratios, global event suppression, cursor hiding, optional integrations and extra motions such as gg/G. No automatic changes to user dotfiles.

## Decisions

### Small entry point and independent features

Use require('lazy-windows').setup() with fresh defaults for `windows` and `smooth_scroll`. Keep the internal scroll module name separate from the public option name. Under lua/lazy-windows/, init/config own registrations and normalized ignore sets; windows/{init,layout,resize} own events, geometry and execution; scroll/{init,view} own mappings and destinations; animate owns timing. Load feature internals on demand rather than loading both solvers on every buffer read. Teardown only owned mappings, events and jobs before repeated setup. Check the version before registration.

### Declarative configuration (breaking)

The following lazy.nvim example spells out the defaults. `opts = {}` is equivalent. The loading events are a user choice, not a dependency; use earlier loading if autowidth is needed before the first file event.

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

Merge named actions over defaults, not lists of keys. Omission or an empty table inherits defaults; a string replaces only that action's left-hand side, an action set to false removes it, and `keymaps = false` removes the entire feature's mappings. Keep the action identity separate from the chosen key so counts, directions and durations still use the intended native motion. No separate lazy.nvim key declarations or new public action wrappers are required.

Replace rather than alias the old top-level `scroll` and `animation`, `enabled` flags, boolean feature switches, flat timing and padding options, and boolean autowidth. A feature's `enable = false` skips its registrations; disabling its animation only makes its actions instant. Pass the active feature's fps and easing to the shared clock, applying easing once per frame. Support `linear` and `in_out_sine` on either feature.

Timing defaults: 60 fps cap, 300 ms sine window transitions, linear scrolling at 250 ms per half page, 450 ms per full page and 100 ms per increment. Scale z motions by distance relative to half a page. Allow instant operation per feature. Document padding 5 and help override 3; keep plugin-specific sidebar names in a migration example rather than hardcoding a user's plugin list.

### One clock, explicit ownership

Use one on-demand vim.uv timer with a monotonic hrtime clock, a single outstanding scheduled callback and a generation token. Compute absolute progress from elapsed time instead of queuing line-by-line delays. Skip unchanged rounded values, commit exact endpoints, and stop and close the handle through one idempotent cleanup path. Inject clock and scheduling for deterministic tests.

Serialize conflicting jobs. Finish a valid scroll before a managed resize; finish a pending resize before measuring a new scroll. Retarget competing resizes from live geometry. On focus loss cancel scroll without touching the new focus. Validate tab, window, buffer and changedtick before a scroll frame; cancel on edits, mode changes, external geometry changes or invalidation. Invalidate queued callbacks even if the timer already stopped. Never feed keys from a timer or alter global options to hide redraws.

### Measure splits rather than reconstructing the editor grid

Coalesce WinNew, WinEnter, BufWinEnter, WinClosed and VimResized with one scheduled check of final focus and exclusions. Compare actual split topology so floating events do not invalidate zoom. Ignore self-generated resize events; manual dragging must not trigger autowidth. A generation check prevents deferred work from overriding explicit equalization. Clear dead tab state on TabClosed.

Snapshot winlayout() and live dimensions, positions, minima and fixed axes once per operation. Skip single leaves. For a simple boundary, skip a second resize if the first already put the neighboring split at its target. For nested or constrained cases, compute branch spans and flexible capacity bottom-up, then allocate targets top-down. A row shares height and divides width; a column does the reverse. Account for separators and winbars once, reserve fixed and minimum spans, distribute remaining space by flexible leaf spans on that axis, and assign rounding remainder deterministically. Avoid a general-purpose frame class hierarchy or guessing screen height from global options.

Store original sizes by stable tab and window handles with a topology signature. Changing zoom axes uses the same original snapshot. Restore only matching layouts. Visit leaves in layout order and compare each interpolated target with live dimensions. Call nvim_win_resize with Neovim's default anchors only when a dimension differs, passing -1 for unchanged axes. Repeat the traversal at the final frame to correct drift when resizing a nested sibling moved an earlier leaf. Excluding a leaf from direct calls alone cannot pin it: constrain neighboring moves, check resulting dimensions and correct drift where feasible. Abort safely if topology changes.

### Native scroll destinations, bounded interpolation

Capture winsaveview(), execute the chosen non-remapped motion synchronously, capture the destination and restore the visible start before yielding. Preserve native count effects for CTRL-D/U; restore the scroll option after synthetic window-height counts for CTRL-F/B even on failure. Use counted CTRL-E/Y for incremental distance. Retarget repeats from the pending endpoint, reversals from the visible view. Preserve visual type and anchor; use an immediate selection-safe path if probing would disturb a selection.

Prefer this over a second implementation of Neovim's fold, scrolloff and EOF rules. On plain text interpolate cursor and viewport together. For complex views bound nvim_win_text_height to the relevant range and cap work; account for skipcol and topfill. Commit the saved endpoint with winrestview. If wrapping, filler, huge counts or bound windows prevent safe interpolation, execute the intended result immediately rather than guessing. Bypass animation for macro recording/replay and leave special contexts such as command windows to native behavior.

## Risks / Trade-offs

- Native probes can affect selection or window-local options → compare complete view, anchor, mode and scroll against reference commands, including error paths.
- Resizing one split can move a neighbor → test anchored operations with fixed and ignored sidebars, nested grids, winbars and narrow screens, not just computed targets.
- Headless timing omits redraw cost → compare matched fixtures with a real attached UI and the user's Treesitter and diagnostic settings. Treat median setup under 1 ms and a ten-window layout calculation under 1 ms as measurement targets, not verified claims or machine-independent CI gates. Record startup, frame count, p95 frame time, elapsed duration and idle handles at 24/50/100 rows.

## Migration Plan

Document disabling both old plugins before enabling overlapping mappings, retaining winwidth=10, winminwidth=10 and noequalalways as user options. Translate filetype exclusions separately from buftype=quickfix and verify actual sidebar filetypes. Remove old dependencies only if unused elsewhere. To roll back, disable Lazy Windows and re-enable the previous plugin configurations in a fresh session.
