# Scroll and layout benchmark

Run `python3 tests/bench.py` from the repository root on macOS with Neovim
0.13.0 and Python 3. Install these checkouts under Neovim's data/lazy/
directory: windows.nvim c749255, neoscroll.nvim c8d2997, animation.nvim
fb77091 and middleclass 9fab4d5. The replacement needs none of them.

Each cell is the median of three fresh processes (override RUNS). Startup
measures cold plugin require + setup, excluding Neovim launch and runtimepath
changes. Layout measures median of 101 ten-split autowidth calculations
without applying changes. Each process runs one Ctrl-D at line 500 of 2,000
Lua lines, 220 columns, nowrap, scrolloff 8, Treesitter highlighting and
400 diagnostics with signs and virtual text. UI runs use Neovim's TUI in a
drained pseudoterminal; this includes UI updates, not terminal pixel painting.
A decoration provider counts distinct viewport changes at redraw rather than
WinScrolled (suppressed by the baseline). p95 is the interval between those
changes including time to first change, not CPU time. Elapsed ends at last
change. Idle counts unclosed Lua uv timers after 800 ms, not necessarily
running timers. All times in ms. Local measurements, not CI thresholds.

## Headless

Rows | Plugin | Startup | Layout | Frames | p95 | Elapsed | Idle
---|---|---:|---:|---:|---:|---:|---:
24 | old | 2.760 | 0.026 | 11 | 27.50 | 260.85 | 1
24 | new | 1.004 | 0.079 | 11 | 36.57 | 267.90 | 0
50 | old | 2.995 | 0.015 | 24 | 13.22 | 274.19 | 1
50 | new | 0.753 | 0.071 | 14 | 35.84 | 268.59 | 0
100 | old | 3.633 | 0.024 | 49 | 6.42 | 256.63 | 1
100 | new | 0.938 | 0.073 | 14 | 20.42 | 255.20 | 0

## Attached UI

Rows | Plugin | Startup | Layout | Frames | p95 | Elapsed | Idle
---|---|---:|---:|---:|---:|---:|---:
24 | old | 3.803 | 0.022 | 11 | 26.94 | 260.06 | 1
24 | new | 0.886 | 0.093 | 11 | 35.79 | 253.45 | 0
50 | old | 4.964 | 0.020 | 24 | 12.80 | 272.95 | 1
50 | new | 0.841 | 0.080 | 14 | 34.18 | 265.94 | 0
100 | old | 4.317 | 0.026 | 49 | 7.24 | 261.17 | 1
100 | new | 0.652 | 0.071 | 14 | 21.23 | 255.43 | 0

**Targets:** headless startup at 24 rows narrowly missed the 1 ms target
(1.004 ms). The other headless startup medians and all attached UI startup
medians were under 1 ms. All new layout medians were under 0.1 ms, though
slower than the baseline. The new plugin left no idle timers. The frame cap
reduced redraws at larger heights, with longer p95 intervals at all heights.
