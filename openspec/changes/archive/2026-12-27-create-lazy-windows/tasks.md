# Tasks

## 1. Setup and motion control

- [x] 1.1 Add a dependency-free headless runner with isolated editor fixtures and a fake clock. Verify nvim --headless -u NONE -i NONE -l tests/run.lua reports failures with a nonzero exit.
- [x] 1.2 Implement version checking, fresh configuration defaults, independent feature registration and teardown. Test repeated setup, disabled features and rejection before registration on an unsupported version.
- [x] 1.3 Implement shared elapsed-time animation with a single timer, scheduled-frame guard and generation checks. Test stalled frames, deduplication, instant actions, cancellation and callback errors with no live timer afterward.
- [x] 1.4 Document setup, timing controls and Neovim 0.13+ in README.md; exercise the example from a clean runtime with no third-party plugins.

## 2. Window layout

- [x] 2.1 Implement live layout snapshots, exclusion sets and constrained branch allocation. Test exact dimensions and minima on synthetic nested trees, a 12-split row and fixed-axis fixtures.
- [x] 2.2 Implement anchored resize execution and animated retargeting. Check real final sizes in nested splits with pinned sidebars, winbars, varying status lines and narrow grids.
- [x] 2.3 Implement coalesced focus sizing and per-filetype padding. Test 85-column default and 81-column help fixtures, insufficient space, ignored focus, floating pickers and manual resizing.
- [x] 2.4 Wire three normal-mode zoom toggles and equalization to tab-local snapshots. Test both axes, each individual axis, equalization overriding pending work, editor focus changes, independent tabs and invalidation on topology or grid changes.
- [x] 2.5 Document the four mappings, user-owned split options and translated ignore rules. Run the example against quickfix and a simulated excluded sidebar and verify neither triggers resizing.

## 3. Smooth scrolling

- [x] 3.1 Implement destination selection for all nine motions. Compare cursor, view and scroll settings with reference motions for counted and uncounted input, EOF, short files and scrolloff values 0, 8 and 99.
- [x] 3.2 Implement bounded intermediate frames and immediate fallback for unsafe views. Test monotonic progress and exact endpoints on plain text, folds, wrapping, skipcol and filler without unbounded buffer scans.
- [x] 3.3 Register normal and visual mappings with macro and special-window safeguards. Verify character, line and block selection anchors, buffer-local overrides and unchanged operator-pending bindings.
- [x] 3.4 Implement repeat accumulation, reversal and cancellation on edits, mode changes and target loss. Simulate held keys and closing a window mid-scroll; assert no stale callbacks or global option changes.
- [x] 3.5 Document counts, page behavior, durations and fallback cases. Verify the documented CTRL-E and 5 CTRL-E examples in a 40-row window.

## 4. Integration and performance

- [x] 4.1 Coordinate scroll and layout transitions. Test resize during scroll, scroll during resize, rapid focus changes and tab switches with one active timer at most and no idle work.
- [x] 4.2 Run the full suite on Neovim 0.13 with deprecation warnings treated as failures; verify both features together and each in isolation after repeated setup.
- [x] 4.3 Add reproducible benchmark instructions and record matched baseline and plugin results for startup, ten-window layout calculation, frame count, p95 frame time and duration at 24/50/100 rows. Include an attached UI with diagnostics and Treesitter; report missed targets separately from headless results.
- [x] 4.4 Verify migration and rollback instructions in isolated sessions: enable only the replacement, exercise all thirteen mappings, then restore the prior setup without editing personal dotfiles.

## 5. Declarative configuration revision (pending after initial implementation)

- [x] 5.1 Replace the initial schema with the defaults in design.md, without compatibility aliases. Migrate option consumers and fixtures to windows and smooth_scroll, nested autowidth and feature enable flags. Test fresh defaults, partial overrides, exclusions and feature isolation.
- [x] 5.2 Register all thirteen actions by name and decouple triggers from native motion IDs. Test default and empty tables, custom and disabled keys, feature-wide keymaps=false, buffer-local precedence, counts, visual selections and repeated setup preserving user replacements.
- [x] 5.3 Pass per-feature animation settings to the shared clock. Test both easing curves, independent fps and durations, invalid fps, instant actions, distance-scaled z motions and transitions between features with a single timer.
- [x] 5.4 Update README.md and migration fixtures for the breaking schema. Show minimal and full lazy.nvim opts, partial overrides, verified ignore categories and user-owned split options. Exercise all thirteen defaults and rollback in isolated sessions without editing dotfiles.
- [x] 5.5 Run the Neovim 0.13 headless suite with deprecations treated as failures, StyLua checks and strict OpenSpec validation. Recheck the matched headless and attached UI benchmarks after timing changes and update BENCHMARK.md.
