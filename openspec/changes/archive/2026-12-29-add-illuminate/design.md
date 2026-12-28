# Design

## Context

See proposal.md for motivation and specs/ for behavior. Facts that shape the approach:

- `lua/decor/init.lua` registers all autocmds and mappings per setup, tracks owned mappings by callback, and lazy-loads feature modules. It only looks for owned mappings in modes `n` and `x`.
- `lua/decor/animate.lua` has one `active` job. Every ending (completion, retarget, invalidation, error) passes through `M.cancel()`, which also releases the temporary `eventignore`. Suppressed events are never replayed.
- `vim.lsp.buf_request_all` notifies the user when clients exist but none support the method, so support must be checked first. `vim.range.lsp` converts positions using a supplied encoding.
- In vim-illuminate at 1cc33d3, a timer polls every 17 ms until a reply arrives, requests are sent before the delay, and the client encoding is read from a field the results do not contain.

A throwaway benchmark on Neovim 0.13.0 (10,000 lines, 20,000 matches):

| Work | Time |
| --- | --- |
| `vim.regex`, whole buffer | 3.4 ms |
| `matchbufline()`, whole buffer | 7.9 ms |
| Clear and set 20,000 extmarks | 12.9 ms |
| `vim.regex`, 60 lines | 0.02 ms |

## Goals / Non-Goals

**Goals:** near-zero cost per cursor event, no polling, word-match cost bounded by the viewport, one owner for all illumination state, correct behavior next to Decor's scrolling.

**Non-Goals:** drop-in API or option compatibility with vim-illuminate; sharing the animation clock; highlighting several buffers at once.

## Decisions

### Module layout

- `lua/decor/illuminate/init.lua`: state, debounce, events, drawing, toggle, reset.
- `lua/decor/illuminate/source.lua`: language server and word lookups, both returning sorted, deduplicated byte ranges with a kind.
- `lua/decor/illuminate/jump.lua`: navigation and text object.

`init.lua` keeps registering events and mappings, as for the other features. Its owned-mapping cleanup adds mode `o`, and setup resets `decor.illuminate` when loaded, mirroring `animate.cancel()`.

### One state record and a generation counter

Keep a single record: buffer, changedtick, references, source, pending cancel function and generation. Every invalidation increments the generation; delayed and server callbacks compare theirs before acting. This replaces vim-illuminate's per-buffer tables, timers and frozen/written flags, and leaves nothing to clean up on buffer deletion.

Consequence: only the current buffer is illuminated. vim-illuminate leaves old highlights in the previous split; here they clear on entering another buffer.

### One reusable debounce timer

Create one `vim.uv` timer on first use and restart it as a one-shot. Expiry performs the lookup, and the server callback draws directly. It is separate from the animation timer because their lifetimes differ and the animation clock is exclusive. Expose the timer constructor and scheduler like `animate.clock` so tests need no real waits.

Alternative: `CursorHold`. Rejected because it depends on the global 'updatetime'.

### Event handling

| Event | Action |
| --- | --- |
| `CursorMoved`, `CursorMovedI` | Inside the same reference: nothing. Inside another displayed reference: keep, repaint if `under_cursor` is false, refresh after delay. Elsewhere: clear, look up after delay |
| `TextChanged`, `TextChangedI`, `TextChangedP` | Clear, look up after delay |
| `BufEnter`, `WinEnter`, `FileType` | Re-evaluate exclusions; clear if the buffer changed or is excluded, look up after delay |
| `LspAttach`, `LspDetach` | Look up after delay, if for the current buffer |
| `WinScrolled` | For word matches only, rescan after delay when the visible lines changed |
| `ColorScheme` | Reapply default links |

Refreshing when moving between references, instead of trusting the cached set, matters because servers may return different sets for overlapping constructs such as `return`. Moving within one reference does not refresh; that is the common case and must stay cheap.

### Lookups

**Language server:** check `vim.lsp.get_clients({ bufnr, method })`. If any exist, call `buf_request_all` with per-client position parameters, then convert each result with that client's `offset_encoding`. Merge clients by sorting and dropping identical ranges. An empty or failed reply is final, since substituting word matches would contradict the server. Guard conversion against clients that vanished and ranges beyond the buffer.

**Word match:** extract the keyword under the cursor using `\k`, build `\C\V\<word\>`, and scan with `vim.regex:match_line`. Collect visible line ranges from every window in the current tab showing the buffer, skip closed folds with `foldclosedend()`, and merge overlaps. `vim.regex` is preferred over `matchbufline()` based on the measurements above.

Alternative: a decoration provider with ephemeral marks. Rejected: it would run Lua during every redraw, including every scroll frame, to save a small rescan after the view settles.

### Drawing

Draw extmarks in one namespace at priority 199, just below `vim.hl.priorities.user`, matching vim-illuminate. Define three `DecorIlluminate*` groups with `default = true` links so users can restyle this feature without affecting other `LspReference*` consumers.

### Scroll coordination

`animate.cancel()` gains one optional `on_settle` callback, invoked after a scroll job is released. Illumination uses it to invalidate and restart its delay. The callback does no lookup itself, because `cancel()` runs before the final frame is applied and when one job replaces another. When the delay expires while a scroll is active, the lookup is skipped, as settling will restart it. Cursor events delivered during a scroll are ignored for the same reason.

Alternative: replay suppressed events with `doautocmd`. Rejected: it would trigger other plugins, which README explicitly says does not happen.

### Navigation and text object

Navigation uses the server references in state. For word matches it scans the whole buffer on demand and caches the result by buffer, changedtick and word, so it also works before the delay expires. Server navigation before a reply is a no-op.

Before moving, cancel any active scroll: its next frame would otherwise overwrite the cursor. Set the jump mark only if the cursor will move. A count that passes the edge without 'wrapscan' does not move at all, like a counted `n`.

The text object sets both ends explicitly and adjusts the end for 'selection'. With no reference it feeds `<Esc>` in operator-pending mode; otherwise `c` would enter insert mode.

Navigation keeps working while text under it is unchanged; toggling off disables both actions.

### Configuration

```lua
illuminate = {
  enable = true,
  delay = 100,
  under_cursor = true,
  ignore = { buftype = {}, filetype = { 'dirbuf', 'dirvish', 'fugitive' } },
  keymaps = { next = '<a-n>', prev = '<a-p>', textobject = '<a-i>', toggle = false },
}
```

Reuse the existing list-to-set conversion for both `ignore` tables. The easing and fps checks stay limited to the two animated features. The Lua entry point is `require('decor.illuminate').toggle()`.

Mappings follow Decor's convention of being set unconditionally, unlike vim-illuminate, which skips keys that are already mapped.

## Risks / Trade-offs

- [Default mappings replace a user's existing `<a-n>`, `<a-p>` or `<a-i>`] → Document them and the opt-out, as for scroll keys.
- [Running vim-illuminate at the same time doubles highlights and requests] → Migration notes say to disable it first.
- [Highlights briefly disappear after each edit while typing] → Accepted: it prevents stale ranges, and they return after the delay.
- [One slow server among several delays all results] → Accepted; superseded requests are cancelled and nothing polls.
- [A very long line is scanned whole even if partly visible] → Accepted; bounded by the visible lines.
- [The settle hook touches timing-sensitive code] → It only fires for scroll jobs and only restarts a timer; existing animation tests must pass unchanged.

## Migration Plan

Additive. Users disable vim-illuminate, move `under_cursor`, `delay` and `filetypes_denylist` to the new names, and restart. Rollback is `illuminate = { enable = false }` and re-enabling vim-illuminate.

## Existing inconsistency

The `motion-control` "Feature timing" requirement says both features default to 60 fps, while `scroll-pacing` and the code use 120 fps for scrolling. This change does not depend on it and leaves it alone.
