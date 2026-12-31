# Design

## Context

Blink opens a cursor-relative window, configures it, then places it relative to the editor. During that synchronous setup, wrap and foldenable trigger OptionSet and the menu filetype triggers FileType. Each indent handler requests a redraw that flushes by default on Neovim 0.13. This exposes the temporary geometry before Blink finishes. See proposal.md for the visible symptoms.

## Goals / Non-Goals

**Goals:** Keep invalidation synchronous while leaving frame presentation to Neovim or the caller. Preserve the existing next-redraw behavior without new scheduling or input delay.

**Non-Goals:** Changing the shared redraw helper, skipping ignored buffers, reducing invalidation regions, or introducing completion-specific logic.

## Decisions

- Pass `flush = false` only on the two event redraw requests in `lua/decor/indent/init.lua`. Preserve `valid = false`, the FileType buffer target, and all cache and scope work. A global default would also change unrelated setup, teardown and asynchronous redraws.
- Do not use a timer or scheduled replacement flush. The next normal presentation already includes pending changes. Hiding Blink's float instead would leave the statusline flash and extra flushes intact.
- Check requests and visible frames separately. A final screen snapshot alone misses transient frames. Record the flush sequence during a fresh menu opening and compare against the same setup before the change.

## Risks / Trade-offs

- Stale guides if presentation is delayed → test visible option and filetype transitions without forced redraws or extra keystrokes, including a non-current visible buffer.
- Flush counts vary by configuration → the isolated Neovim 0.13 trial went from five to two flushes for `:B`. Require zero forced flushes from the two handlers, not a universal total. Invalidation work remains; compare time to the first correctly positioned menu separately from flush counts.
