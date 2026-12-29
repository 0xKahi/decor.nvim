# Decor benchmarks

## Reference illumination (Neovim 0.13.0)

```sh
nvim --headless -u NONE -i NONE -l tests/bench_illuminate.lua
```

Median milliseconds over 500 refreshes after 50 warmups, no language server.
The viewport starts halfway through each buffer and shows 40 lines of
`foo bar foo` (80 marks). The injected clock skips the delay. Lookup runs
from timer expiry through the visible word scan; draw includes replacing
the extmarks, not UI rendering.

| Buffer lines | Lookup (ms) | Draw (ms) |
| ---: | ---: | ---: |
| 1,000 | 0.0228 | 0.0457 |
| 10,000 | 0.0226 | 0.0468 |
| 100,000 | 0.0232 | 0.0457 |

With the viewport fixed, a 100× increase in buffer length had no appreciable
effect on lookup or draw time. Explicit whole-buffer jumps are not measured.

## Incremental rendering (Neovim 0.13.0)

Use a local neoscroll.nvim checkout ($NS, c8d2997) and a long highlighted
Lua file ($CFG, here cyberpunk/config.lua, SHA256 prefix 0c48fddca020d746).
Install tokyonight.nvim, nvim-highlight-colors, indent-blankline.nvim and
mini.indentscope in the lazy data directory or pass --plugin NAME=PATH.
This fixture approximates the plugin stack, not a full editor session.

```sh
python3 tests/bench.py scroll --plugin neoscroll.nvim="$NS" --config-fixture "$CFG" \
  --runs 3 --order alternate --tail-ms 1500 --variants pre,neoscroll --cases config --scenarios top,taps
```

Defaults now use 233d025 for pre and a 52x220 TUI (50 usable rows,
scrolloff 8). Older results below use different geometry and revisions.
Raw JSONL includes environment metadata. Server CPU includes instrumentation
through 1500 ms after last input. Gaps between completed taps are reported separately as idle. Empty
bursts and boundaries following incomplete taps are flagged; ambiguous
boundaries are excluded from response and idle and can hide active stalls.
Run `python3 -B tests/bench_test.py` to exercise these checks. PTY bytes measure
output, not paints. Compare unequal holds per row, not by total cost.

Before runtime edits, three alternating fresh runs (medians, CPU ms / bytes):
line-one CTRL-D (25 rows) pre 177.3 / 475775 vs neoscroll 92.2 / 60927;
ten CTRL-U at 300 ms (250 rows) pre 1307.8 / 1552728 vs neoscroll
916.5 / 926570. Both finished at 26:34:0 and 81:105:0 respectively.

Before the probe-return optimization (--variants candidate --scenarios top), three
fresh runs gave 134.8 ms / 79949 bytes, same 25 viewport and 33 cursor
rows. In the separate 40-row fake-clock test (scrolloff 8, 10 ms ticks),
frame restores fell from 26/26 to 0/26 at line one and stayed 0/20
mid-buffer. Both cases still use one destination probe, one safety check
and initially one non-frame restore. Returning incrementally from the
probe removes that last full restore in both cases. No counters are
installed in timing runs.

Diagnostic only: config/single ignoring WinScrolled, three runs per
condition. Measuring the native destination before the timing window
and replaying it instead of probing live barely changed median bytes
(115675 to 115672). Omitting the now-redundant full restore in that replay
reduced output to 82263. The runtime keeps the live native probe, returns
incrementally and checks the full saved view before falling back.

Repeat diagnostic (scroll=5, scrolloff=8): both pre and candidate use
one probe and one safety check for an accepted extension. Visiting the
pending target and returning incrementally reduces full restores from
two to zero. A rejected probe that moves beyond the checked viewport
still uses a full restore to avoid assuming uniform display rows. At a full
two-unit lead all three counts are zero, with the next deadline unchanged.
The existing guard already avoids this work; an almost-full lead still
needs native measurement because a boundary can shorten the next step.

At a clamped physical edge, five identical half-page or page repeats
previously made five probes and ten restores. The first native no-op
now establishes exhaustion for this job only: one probe and zero full
restores in the test. Merely rejecting an over-budget extension never
establishes exhaustion.

### Held-key follow-up

After the matrix below, compare the working tree immediately before
and after incremental repeat restoration (three alternating runs,
2250 ms tail, matching travel and endpoints). Median server CPU in ms:

Fixture | held33 before / after | held15 before / after
---|---:|---:
Lua | 256.3 / 268.8 | 284.2 / 262.1
Colors | 611.2 / 598.6 | 624.1 / 611.3
Config | 344.3 / 366.0 | 368.2 / 320.3

Median PTY bytes changed by -2.8% to +1.4%. Fewer full restores did
not produce a consistent CPU, gap or release-latency win.

### Integrated matrix (before held-key follow-up)

Repeat the command above without --variants, --cases or --scenarios,
using --tail-ms 3000 for all samples to accommodate long held motion.
The short colors fixture cannot travel 250 rows. Three fresh runs per
cell, alternating order; native is the endpoint reference. CPU ms / PTY
bytes (both **per viewport row** for held and reverse, totals otherwise).
Win = ignore WinScrolled; preset also ignores CursorMoved and hides cursor.
Release is candidate minus pre in ms; step is median maximum viewport
jump in rows. Final compares candidate with native (holds are capped
and reversals start from the live view).

Case | Pre | Candidate | Win | Preset | neoscroll | Release | Step | Final
---|---:|---:|---:|---:|---:|---:|---:|---
plain/single | 22.5/29527 | 23.9/27686 | 25.9/27686 | 26.1/29255 | 19.6/27414 | 0.8 | 1 | =
plain/held33 | 0.9/1133 | 0.9/1109 | 0.9/1109 | 0.9/1122 | 0.6/1097 | 0.3 | 1 | diff
plain/held15 | 1.1/1133 | 1.1/1109 | 1.0/1109 | 1.1/1122 | 0.6/1097 | -0.6 | 1 | diff
plain/reverse | 0.7/1272 | 0.8/1166 | 0.8/1166 | 0.9/1261 | 0.8/1139 | 0.5 | 1 | diff
plain/eof | 29.6/34337 | 19.6/24618 | 24.1/24618 | 24.6/24346 | 17.9/24305 | -0.4 | 1 | =
plain/bof | 23.7/52082 | 24.5/27511 | 23.2/27511 | 24.6/28875 | 15.9/27239 | -0.7 | 1 | =
plain/cursor | 20.2/18993 | 22.8/18993 | 18.5/18993 | 18.8/18781 | 15.8/18781 | -1.6 | 0 | =
plain/top | 29.9/63110 | 21.4/28382 | 18.5/28380 | 22.0/29048 | 17.7/27197 | -0.1 | 2 | =
plain/taps | 170.7/314350 | 186.4/296754 | 167.6/296754 | 182.6/311630 | 158.2/294034 | -0.2 | 1 | =
lua/single | 84.9/154796 | 78.9/110177 | 73.0/110177 | 88.5/154524 | 76.4/109905 | 1.2 | 1 | =
lua/held33 | 3.7/4958 | 3.4/4320 | 3.6/4320 | 3.6/4908 | 3.0/4395 | 0.3 | 2 | diff
lua/held15 | 2.7/4875 | 3.8/4368 | 3.6/4324 | 2.5/4947 | 2.9/4396 | 1.3 | 2 | diff
lua/reverse | 3.0/6981 | 2.7/4469 | 3.3/4469 | 2.8/6970 | 3.2/4447 | -0.6 | 1 | diff
lua/eof | 139.4/307831 | 55.6/85133 | 49.7/85133 | 39.9/84861 | 47.5/84861 | -3.3 | 1 | =
lua/bof | 144.6/752853 | 77.1/98957 | 51.6/98957 | 72.6/142270 | 51.8/98685 | -0.7 | 1 | =
lua/cursor | 120.2/63018 | 37.1/63018 | 35.8/63018 | 37.1/62806 | 38.1/62806 | -2.0 | 0 | =
lua/top | 146.3/994223 | 76.2/112869 | 77.6/113131 | 75.7/113160 | 64.3/108537 | -1.0 | 3 | =
lua/taps | 794.9/1595507 | 739.1/1114438 | 637.1/1117789 | 551.4/1508042 | 786.3/1118420 | 0.2 | 2 | =
colors/single | 239.7/202892 | 209.2/171423 | 99.3/68428 | 103.9/67095 | 95.9/65183 | -3.9 | 6 | =
colors/held33 | 14.7/18289 | 13.9/11817 | 3.1/3038 | 3.3/3003 | 2.7/3357 | -2.4 | 3 | =
colors/held15 | 14.6/17747 | 13.9/11736 | 3.0/3046 | 3.1/3035 | 2.4/3357 | -1.2 | 4 | =
colors/reverse | 11.3/9434 | 11.5/7837 | 3.3/2269 | 3.6/3147 | 4.1/1975 | 3.1 | 3 | diff
colors/eof | 26.0/5777 | 9.4/5777 | 10.0/5777 | 14.3/5745 | 6.0/5745 | -3.2 | 0 | =
colors/bof | 45.6/14408 | 15.3/14408 | 16.9/14408 | 17.8/14328 | 10.1/14328 | -1.9 | 0 | =
colors/cursor | 69.4/29078 | 27.3/29078 | 27.1/29078 | 24.9/28866 | 20.7/28866 | -2.2 | 0 | =
colors/top | 240.3/203444 | 216.0/174114 | 81.3/65017 | 93.3/65106 | 92.8/65183 | 1.2 | 5 | =
config/single | 185.3/115675 | 179.0/85856 | 159.0/84620 | 141.7/112612 | 139.4/84047 | 1.0 | 1 | =
config/held33 | 4.6/4286 | 4.9/3969 | 4.0/3545 | 4.0/3858 | 3.2/3534 | -1.7 | 2 | diff
config/held15 | 5.2/4325 | 5.3/3958 | 4.3/3561 | 4.4/3796 | 3.0/3552 | 4.1 | 2 | diff
config/reverse | 6.4/6359 | 6.9/4576 | 5.4/4594 | 4.2/6328 | 5.2/3727 | 4.1 | 2 | diff
config/eof | 167.0/112143 | 83.3/39785 | 86.7/39703 | 61.6/37958 | 57.2/37958 | -2.0 | 1 | =
config/bof | 140.6/375055 | 107.7/62629 | 90.5/62629 | 81.9/82129 | 56.6/62357 | -3.0 | 1 | =
config/cursor | 131.1/28186 | 65.5/28186 | 59.1/28186 | 44.7/27659 | 23.5/26059 | -2.2 | 0 | =
config/top | 186.8/476091 | 129.0/76197 | 132.2/59466 | 108.5/55959 | 76.4/60927 | -2.2 | 3 | =
config/taps | 1318.6/1551977 | 1302.6/1340727 | 913.3/914416 | 945.3/1204799 | 931.9/927532 | -0.1 | 2 | =

Boundary output improved substantially on Lua and config, but parity
is not met. On config/taps, ignoring WinScrolled narrowly beats neoscroll
on median CPU and bytes, but defaults still cost more and the result does
not generalize to held keys. Colors/single still jumps six rows by default.
Positive release deltas are misses, not proof of a statistically significant
regression. Tap timing flags affect neoscroll and preset; see the raw
report before interpreting gaps. PTY measurements cannot verify visible
continuity in a real terminal.

## Window pacing

Run before editing the clock, then again with the candidate. Supply local
checkouts of windows.nvim (c749255), animation.nvim (fb77091) and middleclass
(9fab4d5) respectively. No user config or scratch harness is loaded.

```sh
python3 tests/bench_windows.py --label pre --windows "$WINDOWS" "$ANIMATION" "$MIDDLECLASS" > pre.jsonl
python3 tests/bench_windows.py > candidate.jsonl
```

Each JSON line records a fresh attached TUI. A decoration provider counts
distinct size vectors at redraw end, not physical paints. First/last and gaps
are milliseconds; CPU is server user + system ms over 450 ms. Timers are
active timer counts relative to settled idle. Restore compares every window
against the dimensions immediately before zoom.

Measured on Neovim 0.13.0 with 300 ms in_out_sine, 2,000 Lua lines,
Treesitter, nowrap, noequalalways, winwidth=winminwidth=10, target 85.
We ran the commands above concurrently by geometry (one process per
`--geo two`, `--geo four`, `--geo ten`; 120×50, 120×50, 220×50).
Each rate and geometry used two fresh processes per plugin, alternating
plugin order for the baseline pair. After a focus round trip and one warmup
cycle, each process measured two cycles: 12 samples per action/rate/plugin.
Pre is c45eb00 with the pending scroll changes, before resize edits.

Both baselines restored exactly 24/24 times. Two/four splits had identical
geometry; ten differed in which siblings received spare rows and the extra
equalized column. Maximum cell distances still matched: focus 51/51/41,
zoom and restore 24/24/102, equalize 26/26/31 (two/four/ten).
At 60 fps, 45/48 pre final gaps exceeded 25 ms vs 10/48 for windows.nvim;
at 30 fps, 25/48 vs 0/48 exceeded 50 ms.

Candidate sizes matched pre throughout the matrix at both endpoints, with
24/24 exact restores. No main sample had fewer than two distinct changes
or extra active timers. Long final gaps fell to 0/48 at **each** rate.
Times below are medians in ms except the nearest-rank p95 of pooled redraw
gaps. Long means a final gap over 1.5 periods. Frames count changes only.

| fps | plugin | action | first | last | gap | p95 | long | frames | CPU |
|---:|---|---|---:|---:|---:|---:|---:|---:|---:|
| 30 | candidate | equalize | 11.4 | 274.0 | 32.8 | 36.2 | 0/12 | 9.0 | 53.2 |
| 30 | candidate | focus | 10.9 | 274.2 | 33.2 | 37.9 | 0/12 | 9.0 | 55.8 |
| 30 | candidate | restore | 5.5 | 273.4 | 33.4 | 39.0 | 0/12 | 9.0 | 56.2 |
| 30 | candidate | zoom | 9.2 | 272.4 | 32.9 | 36.6 | 0/12 | 9.0 | 55.5 |
| 30 | pre | equalize | 44.8 | 318.4 | 34.7 | 70.9 | 9/12 | 8.0 | 56.1 |
| 30 | pre | focus | 45.3 | 319.5 | 34.1 | 38.5 | 0/12 | 9.0 | 66.9 |
| 30 | pre | restore | 42.4 | 316.0 | 34.8 | 70.4 | 8/12 | 8.0 | 50.7 |
| 30 | pre | zoom | 43.9 | 318.8 | 34.0 | 72.9 | 8/12 | 8.0 | 52.9 |
| 30 | windows | equalize | 13.1 | 269.8 | 32.7 | 35.7 | 0/12 | 9.0 | 56.7 |
| 30 | windows | focus | 26.3 | 283.1 | 32.3 | 35.9 | 0/12 | 9.0 | 64.1 |
| 30 | windows | restore | 8.8 | 269.9 | 32.8 | 37.5 | 0/12 | 9.0 | 58.0 |
| 30 | windows | zoom | 12.3 | 270.3 | 32.1 | 36.3 | 0/12 | 9.0 | 50.8 |
| 60 | candidate | equalize | 24.2 | 271.9 | 16.5 | 18.5 | 0/12 | 16.0 | 60.9 |
| 60 | candidate | focus | 25.0 | 271.7 | 16.6 | 18.2 | 0/12 | 16.0 | 58.4 |
| 60 | candidate | restore | 19.0 | 271.3 | 16.7 | 18.4 | 0/12 | 16.0 | 50.7 |
| 60 | candidate | zoom | 20.5 | 271.2 | 16.5 | 18.4 | 0/12 | 16.0 | 48.3 |
| 60 | pre | equalize | 44.7 | 307.8 | 17.8 | 35.8 | 12/12 | 15.0 | 72.1 |
| 60 | pre | focus | 43.1 | 308.1 | 17.9 | 35.2 | 12/12 | 15.0 | 65.1 |
| 60 | pre | restore | 40.1 | 312.3 | 18.0 | 36.0 | 12/12 | 15.0 | 73.1 |
| 60 | pre | zoom | 38.7 | 306.1 | 17.7 | 34.9 | 9/12 | 15.0 | 56.2 |
| 60 | windows | equalize | 23.2 | 270.2 | 17.0 | 33.8 | 9/12 | 15.0 | 70.0 |
| 60 | windows | focus | 37.3 | 288.3 | 16.9 | 18.6 | 0/12 | 16.0 | 82.2 |
| 60 | windows | restore | 26.7 | 261.7 | 17.0 | 19.6 | 0/12 | 15.0 | 80.4 |
| 60 | windows | zoom | 23.4 | 266.7 | 16.9 | 19.1 | 1/12 | 15.0 | 67.3 |

At 60 fps, pooling zoom and restore, first movement for 24-cell paths
fell from 39.2 to 20.8 ms (15 → 16 frames); for 102 cells it fell from
32.8 to 6.8 ms (17 → 18 frames). The longer path moves on dispatch;
the shorter path needs another sample. At 30 fps CPU rose for restore
(+5.5 ms) and zoom (+2.6 ms) alongside an extra frame. At 60 fps
equalization started 1 ms later than windows.nvim. These are small local
samples, not CI thresholds. The candidate ran after the baselines and
partly overlapped the additional cases; load and redraw cost can vary.

Additional candidate checks: `python3 tests/bench_windows.py --geo fixed excluded interrupt`.
A 15-column sidebar alongside four splits retained its width at redraw
in 32/32 actions with winfixwidth and 32/32 with an excluded filetype.
Both restored exactly 8/8 times. Switching focus back after 100 ms
returned to the original dimensions 8/8 times (550 ms observation window).
No extra active timers remained in these cases.

## Startup, layout and single Ctrl-D

Run `python3 tests/bench.py layout` from the repository root on macOS with Neovim
0.13.0 and Python 3. Install these checkouts under Neovim's data/lazy/
directory: windows.nvim c749255, neoscroll.nvim c8d2997, animation.nvim
fb77091 and middleclass 9fab4d5. The replacement needs none of them. The `old`
rows fail without all four checkouts (windows.nvim is not currently installed
on the machine used for the scroll baseline).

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

## Scroll motion matrix

Needs macOS or Linux, Python 3.12+, Neovim 0.13, git, and (under Neovim's
data/lazy/) neoscroll.nvim, tokyonight.nvim and nvim-highlight-colors.

```sh
# Baseline (default variants: native,pre,neoscroll)
python3 tests/bench.py
# After runtime changes: full matrix, raw JSONL and median tables
python3 tests/bench.py --variants native,pre,neoscroll,candidate,preset
# Rebuild median tables from retained raw results
python3 tests/bench.py report /path/to/raw-*.jsonl
```

Options: `--cases plain,lua,colors`, `--scenarios
single,held33,held15,reverse,eof,bof`, `--runs 3`, `--pre-ref c45eb00`,
`--colors PATH`, `--out DIR`. The raw and table paths are printed; the default
output is a new temporary directory, so copy results worth keeping.

**Variants.** `pre` is `lua/` extracted from `--pre-ref`; `candidate` is the
working tree with default scroll settings; `preset` adds `hide_cursor` and
`ignored_events` and fails until the candidate implements them; `neoscroll` is
the local checkout with `setup({})` (hides the cursor and ignores WinScrolled
and CursorMoved by default, 250 ms linear); `native` has no mappings and is the
endpoint reference. decor window management is disabled.

**Setup.** Each sample is a fresh `-u NONE` Neovim TUI in a 220x50
pseudoterminal (window height 48, `scroll` 24), with nowrap, scrolloff 8,
number, relativenumber, cursorline, signcolumn and termguicolors. `plain` is
2,000 unhighlighted lines; `lua` is the same text with Treesitter; `colors` is
a read-only copy of the user's cyberpunk colors.lua (93 lines; synthetic
fixture if absent) with tokyonight, Treesitter and nvim-highlight-colors
virtual symbols. Keys are written to the PTY: one Ctrl-D (`single`), 15 at
33 ms, 30 at 15 ms, Ctrl-D then Ctrl-U after 100 ms (`reverse`), and one motion
near the end or start (`eof`, `bof`). colors.lua clamps at EOF after 45 rows,
and its `eof`/`bof` cases move only the cursor.

**Measurements.** Times are ms from the first key write, on a monotonic clock
shared by the driver and Neovim. A decoration provider's `on_end` records each
redraw that changed topline or cursor line, independently of WinScrolled;
"Max step" is in topline rows. Gaps are between those redraws. "Release" runs
from the last key write to the last change. "Rows in input" moved before the
last key. Bytes are PTY output from the first key until at least 1 s after the
last key and 500 ms of silence, after at least 300 ms of silence before motion.
Bytes/row divides by total topline travel. Timers are Lua uv handles left open
or active after settling. Raw JSONL keeps send times, frames, per-redraw
deltas, timestamped byte chunks and final views. The harness aborts a run if
the byte window is not quiet at both ends, the last recorded redraw differs
from the final view, or a mid-buffer single motion is not exactly 24 rows.
These count screen updates and terminal output, not painted pixels.

### Pre-change baseline

Medians of three runs: Neovim 0.13.0, runtime at c45eb00, neoscroll c8d2997.
All `pre` endpoints match `native` except `reverse`, which turns around from
the live view; neoscroll also travels less on plain/lua held input. Compare
bytes per row, not totals, where travel differs. Local measurements, not CI
thresholds.

Case | Input | Variant | First | Redraws | Max step | p95 gap | Max gap | Release | Net rows | Bytes/row
---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
plain | single | pre | 19.2 | 14 | 2 | 36 | 36 | 269.3 | 24 | 1652.4
plain | single | neoscroll | 1.2 | 24 | 1 | 12.7 | 12.7 | 275.3 | 24 | 1080.5
plain | held33 | pre | 19.5 | 31 | 15 | 33.8 | 34.3 | 266.2 | 360 | 217.4
plain | held33 | neoscroll | 1 | 88 | 1 | 12.7 | 12.9 | 562.7 | 88 | 1080.9
plain | held15 | pre | 258.1 | 18 | 476 | 152.9 | 152.9 | 253 | 720 | 65
plain | held15 | neoscroll | 0.6 | 86 | 1 | 12.7 | 12.8 | 559.9 | 86 | 1080.9
plain | reverse | pre | 18.3 | 19 | 2 | 35.7 | 35.7 | 268.3 | -16 | 1719.6
plain | reverse | neoscroll | 0.8 | 18 | 1 | 12.8 | 12.8 | 103.2 | 0 | 1122.6
lua | single | pre | 27.7 | 14 | 2 | 36.6 | 36.6 | 277.6 | 24 | 27097.7
lua | single | neoscroll | 4.5 | 24 | 1 | 13.8 | 15.2 | 280.1 | 24 | 4380.2
lua | held33 | pre | 29.2 | 31 | 16 | 36.4 | 36.8 | 278.5 | 360 | 3590.5
lua | held33 | neoscroll | 5.6 | 88 | 1 | 14.3 | 16 | 568 | 88 | 4377.6
lua | held15 | pre | 146.8 | 16 | 469 | 168.3 | 168.3 | 273.9 | 720 | 996
lua | held15 | neoscroll | 4.6 | 86 | 1 | 14 | 15.5 | 564.5 | 86 | 4377.6
lua | reverse | pre | 28.2 | 19 | 2 | 32.7 | 32.7 | 258.4 | -16 | 27891.8
lua | reverse | neoscroll | 3.9 | 18 | 1 | 13.5 | 13.5 | 104.3 | 0 | 4422.9
colors | single | pre | 21.4 | 13 | 5 | 54.4 | 54.4 | 280.9 | 24 | 7447
colors | single | neoscroll | 5.6 | 24 | 1 | 13.3 | 52.2 | 316.6 | 24 | 2654
colors | held33 | pre | 21.1 | 27 | 3 | 51.2 | 66.3 | 272.6 | 45 | 9867.4
colors | held33 | neoscroll | 2.6 | 84 | 1 | 13 | 15.1 | 513.2 | 45 | 3190.8
colors | held15 | pre | 172.9 | 16 | 6 | 149.9 | 149.9 | 277.5 | 45 | 6383.3
colors | held15 | neoscroll | 3.1 | 84 | 1 | 12.7 | 13.8 | 536 | 45 | 3190.8
colors | reverse | pre | 60.2 | 19 | 4 | 32.8 | 32.8 | 287 | -15 | 9506.6
colors | reverse | neoscroll | 3.6 | 18 | 1 | 44.3 | 44.3 | 129.6 | 0 | 2044.9

### Candidate and preset comparison

Medians of three fresh processes per cell, Neovim 0.13.0, uncommitted runtime
with `lua/` SHA-256 prefix 15cd2c7a2c61e403 and default scroll settings (120 fps
ceiling, `repeat_limit = 2`). `preset` adds `hide_cursor = true` and ignores
WinScrolled and CursorMoved. The `pre` and `neoscroll` rows are the earlier
baseline run, not re-measured: geometry, plugin commits, colors.lua hash and
harness match, but the two runs were separate sessions, so small timing
differences may be drift. All 108 new samples passed the byte-window, travel
and view checks; a mid-buffer single motion was exactly 24 rows. No Lua timer
remained open or active. A separate headless probe confirmed that the preset
options apply during a scroll and are restored afterwards.

**These results are redraw and PTY-output measurements. No screen was captured
or recorded, so they do not establish painted frame rate or visual parity.**
The colors.lua case is the Treesitter and nvim-highlight-colors comparison.

#### Improvements

- Single half page on plain and Lua: 24 one-row redraws (pre: 14 of up to 2),
  p95 gap 12-14 ms (pre: 36-37), first movement 5-15 ms (pre: 19-28).
  Bytes fell 30% on plain and 77% on Lua against pre.
- Held 15 ms input no longer starves: first movement 1-15 ms (pre: 147-258),
  largest step 1-2 rows on plain/Lua (pre: 469-476) and 4 on colors with
  defaults.
- colors.lua held input: the preset held steps to 2 rows with 15 ms p95 gaps
  (defaults: 4 rows, 23-24 ms; pre: 3-6 rows, 51-150 ms).

#### Regressions and limits

- **Held travel is 72 rows** on plain/Lua, against 360 or 720 for pre and
  native. This is the intended `repeat_limit = 2` behavior (neoscroll: 86-88),
  so compare those byte totals only per row.
- **Release latency on held input** rose to 314-344 ms on plain/Lua from
  253-279 ms for pre (neoscroll: 560-568). On colors.lua it is 278-307 ms
  against 273-278.
- **PTY output on colors.lua** is well above pre and neoscroll. Single: 198 KB
  default, 340 KB preset, 179 KB pre, 64 KB neoscroll. Held: 596-706 KB
  against 287-444 KB pre and 144 KB neoscroll, for the same 45 rows.
- **PTY output on Lua** remains above neoscroll: single +41%; `eof` 338 KB
  against 83 KB; `bof` 763 KB against 97 KB, and 26% above pre.
- **Plain bytes per row** are 2-8% above neoscroll for single and held input,
  and `eof`/`bof` output is 1.5-2 times neoscroll's.
  Held totals are similar to or above pre despite much less travel, because
  pre skipped rows.
- **colors.lua single with defaults** still moves up to 5 rows per redraw
  (p95 48 ms), like pre; neoscroll moves 1 topline row (p95 13 ms). The preset
  improves this to 2 rows and 15 ms but not to single rows.
- **First movement** is slower than neoscroll: 11-17 ms against 4-6 on Lua.
  colors.lua reversal with defaults took 45 ms (pre: 60, neoscroll: 4).
- **Preset is not uniformly better.** It barely changes plain output, sends
  11% and 16% more on Lua held33 and reversal, and 72% more on a colors.lua
  single motion (with more, smaller steps). Its colors.lua reversal max gap is
  57 ms (default: 19, pre: 33).
- **Reversal** ends 14 rows above the start (pre: 16; neoscroll: 0) because it
  turns around from the live view. It releases after about 252-301 ms,
  against 103-130 for neoscroll.
- **Cursor-only motion** on colors.lua (`eof`/`bof`) has 36-67 ms p95 gaps,
  against about 12 ms for neoscroll, which also finishes sooner.

The cause of the higher highlighted-buffer output was not isolated.

#### Full matrix

Times are ms; bytes are PTY bytes. `eof`/`bof` on colors.lua have no topline
travel (cursor only).

Case | Input | Variant | First | Redraws | Max step | p95 gap | Max gap | Release | Net/total rows | Bytes | Bytes/row | Timers open/active
---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:
plain | single | pre | 19.2 | 14 | 2 | 36 | 36 | 269.3 | 24/24 | 39658 | 1652.4 | 0/0
plain | single | neoscroll | 1.2 | 24 | 1 | 12.7 | 12.7 | 275.3 | 24/24 | 25931 | 1080.5 | 1/0
plain | single | candidate | 4.9 | 24 | 1 | 12 | 12.2 | 254.3 | 24/24 | 27930 | 1163.8 | 0/0
plain | single | preset | 5.8 | 24 | 1 | 12.2 | 12.6 | 255.3 | 24/24 | 27670 | 1152.9 | 0/0
plain | held33 | pre | 19.5 | 31 | 15 | 33.8 | 34.3 | 266.2 | 360/360 | 78274 | 217.4 | 0/0
plain | held33 | neoscroll | 1 | 88 | 1 | 12.7 | 12.9 | 562.7 | 88/88 | 95119 | 1080.9 | 1/0
plain | held33 | candidate | 4.6 | 72 | 1 | 12.5 | 12.6 | 314.5 | 72/72 | 80409 | 1116.8 | 0/0
plain | held33 | preset | 4.6 | 72 | 1 | 12.3 | 12.8 | 315.4 | 72/72 | 79573 | 1105.2 | 0/0
plain | held15 | pre | 258.1 | 18 | 476 | 152.9 | 152.9 | 253 | 720/720 | 46817 | 65 | 0/0
plain | held15 | neoscroll | 0.6 | 86 | 1 | 12.7 | 12.8 | 559.9 | 86/86 | 92957 | 1080.9 | 1/0
plain | held15 | candidate | 1.2 | 72 | 1 | 12.5 | 12.7 | 338.6 | 72/72 | 80409 | 1116.8 | 0/0
plain | held15 | preset | 1.2 | 72 | 1 | 12.3 | 12.4 | 337.5 | 72/72 | 79573 | 1105.2 | 0/0
plain | reverse | pre | 18.3 | 19 | 2 | 35.7 | 35.7 | 268.3 | -16/32 | 55027 | 1719.6 | 0/0
plain | reverse | neoscroll | 0.8 | 18 | 1 | 12.8 | 12.8 | 103.2 | 0/18 | 20207 | 1122.6 | 1/0
plain | reverse | candidate | 1.1 | 34 | 1 | 12.3 | 12.3 | 251.8 | -14/34 | 42595 | 1252.8 | 0/0
plain | reverse | preset | 4.4 | 34 | 1 | 12.3 | 12.3 | 252.3 | -14/34 | 42239 | 1242.3 | 0/0
plain | eof | pre | 18.6 | 14 | 1 | 36.3 | 36.3 | 269.9 | 6/6 | 46527 | 7754.5 | 0/0
plain | eof | neoscroll | 1 | 24 | 1 | 12.8 | 12.8 | 272.8 | 6/6 | 23135 | 3855.8 | 1/0
plain | eof | candidate | 1.1 | 24 | 1 | 12.3 | 12.4 | 252.1 | 6/6 | 34514 | 5752.3 | 0/0
plain | eof | preset | 1.3 | 24 | 1 | 12.3 | 12.4 | 253 | 6/6 | 34254 | 5709 | 0/0
plain | bof | pre | 19.4 | 14 | 2 | 36.3 | 36.3 | 267.5 | -16/16 | 71917 | 4494.8 | 0/0
plain | bof | neoscroll | 1.1 | 24 | 1 | 12.7 | 12.9 | 272.2 | -16/16 | 26078 | 1629.9 | 1/0
plain | bof | candidate | 4.5 | 24 | 1 | 12.2 | 12.3 | 255.4 | -16/16 | 51152 | 3197 | 0/0
plain | bof | preset | 4.5 | 24 | 1 | 12 | 12.7 | 254 | -16/16 | 50892 | 3180.8 | 0/0
lua | single | pre | 27.7 | 14 | 2 | 36.6 | 36.6 | 277.6 | 24/24 | 650345 | 27097.7 | 0/0
lua | single | neoscroll | 4.5 | 24 | 1 | 13.8 | 15.2 | 280.1 | 24/24 | 105124 | 4380.2 | 1/0
lua | single | candidate | 12.1 | 24 | 1 | 13.3 | 13.6 | 257.7 | 24/24 | 148038 | 6168.2 | 0/0
lua | single | preset | 14.8 | 24 | 1 | 13.8 | 14.3 | 257.8 | 24/24 | 147778 | 6157.4 | 0/0
lua | held33 | pre | 29.2 | 31 | 16 | 36.4 | 36.8 | 278.5 | 360/360 | 1292564 | 3590.5 | 0/0
lua | held33 | neoscroll | 5.6 | 88 | 1 | 14.3 | 16 | 568 | 88/88 | 385229 | 4377.6 | 1/0
lua | held33 | candidate | 14.8 | 71 | 2 | 16.1 | 19.8 | 314.1 | 72/72 | 355877 | 4942.7 | 0/0
lua | held33 | preset | 14.5 | 70 | 2 | 15.1 | 19.4 | 314.7 | 72/72 | 394620 | 5480.8 | 0/0
lua | held15 | pre | 146.8 | 16 | 469 | 168.3 | 168.3 | 273.9 | 720/720 | 717116 | 996 | 0/0
lua | held15 | neoscroll | 4.6 | 86 | 1 | 14 | 15.5 | 564.5 | 86/86 | 376471 | 4377.6 | 1/0
lua | held15 | candidate | 14.6 | 70 | 2 | 15.9 | 18.2 | 342.5 | 72/72 | 352305 | 4893.1 | 0/0
lua | held15 | preset | 13.5 | 71 | 2 | 14.3 | 17.2 | 343.8 | 72/72 | 354739 | 4926.9 | 0/0
lua | reverse | pre | 28.2 | 19 | 2 | 32.7 | 32.7 | 258.4 | -16/32 | 892537 | 27891.8 | 0/0
lua | reverse | neoscroll | 3.9 | 18 | 1 | 13.5 | 13.5 | 104.3 | 0/18 | 79612 | 4422.9 | 1/0
lua | reverse | candidate | 16.5 | 34 | 1 | 13 | 15.3 | 258.8 | -14/34 | 235559 | 6928.2 | 0/0
lua | reverse | preset | 14.9 | 34 | 1 | 14.7 | 15.6 | 255.8 | -14/34 | 273431 | 8147.9 | 0/0
lua | eof | pre | 25.4 | 14 | 1 | 36.3 | 36.3 | 271.6 | 6/6 | 347828 | 57971.3 | 0/0
lua | eof | neoscroll | 5.5 | 24 | 1 | 12.6 | 13.1 | 273.5 | 6/6 | 82540 | 13756.7 | 1/0
lua | eof | candidate | 11.3 | 24 | 1 | 15.5 | 17.2 | 257.6 | 6/6 | 338438 | 56406.3 | 0/0
lua | eof | preset | 10.4 | 24 | 1 | 13.7 | 16.2 | 258.5 | 6/6 | 338178 | 56363 | 0/0
lua | bof | pre | 23.6 | 14 | 2 | 22.9 | 22.9 | 270.3 | -16/16 | 606364 | 37897.8 | 0/0
lua | bof | neoscroll | 5 | 24 | 1 | 13.1 | 14.2 | 271.6 | -16/16 | 96528 | 6033 | 1/0
lua | bof | candidate | 14.2 | 24 | 1 | 13.6 | 15.4 | 259.9 | -16/16 | 763334 | 47708.4 | 0/0
lua | bof | preset | 14.1 | 24 | 1 | 12.8 | 13.6 | 257.5 | -16/16 | 763074 | 47692.1 | 0/0
colors | single | pre | 21.4 | 13 | 5 | 54.4 | 54.4 | 280.9 | 24/24 | 178727 | 7447 | 0/0
colors | single | neoscroll | 5.6 | 24 | 1 | 13.3 | 52.2 | 316.6 | 24/24 | 63697 | 2654 | 1/0
colors | single | candidate | 8.7 | 18 | 5 | 47.8 | 47.8 | 273.7 | 24/24 | 197755 | 8239.8 | 0/0
colors | single | preset | 9.2 | 27 | 2 | 14.5 | 37.7 | 281.8 | 24/24 | 339834 | 14159.8 | 0/0
colors | held33 | pre | 21.1 | 27 | 3 | 51.2 | 66.3 | 272.6 | 45/45 | 444034 | 9867.4 | 0/0
colors | held33 | neoscroll | 2.6 | 84 | 1 | 13 | 15.1 | 513.2 | 45/45 | 143588 | 3190.8 | 1/0
colors | held33 | candidate | 9.2 | 58 | 4 | 23.4 | 35.4 | 277.6 | 45/45 | 596017 | 13244.8 | 0/0
colors | held33 | preset | 12.3 | 76 | 2 | 14.7 | 16 | 281 | 45/45 | 692296 | 15384.4 | 0/0
colors | held15 | pre | 172.9 | 16 | 6 | 149.9 | 149.9 | 277.5 | 45/45 | 287249 | 6383.3 | 0/0
colors | held15 | neoscroll | 3.1 | 84 | 1 | 12.7 | 13.8 | 536 | 45/45 | 143588 | 3190.8 | 1/0
colors | held15 | candidate | 10.6 | 57 | 4 | 23.6 | 39.1 | 303.4 | 45/45 | 615378 | 13675.1 | 0/0
colors | held15 | preset | 8.3 | 77 | 2 | 13.2 | 15.3 | 306.5 | 45/45 | 705560 | 15679.1 | 0/0
colors | reverse | pre | 60.2 | 19 | 4 | 32.8 | 32.8 | 287 | -15/33 | 313719 | 9506.6 | 0/0
colors | reverse | neoscroll | 3.6 | 18 | 1 | 44.3 | 44.3 | 129.6 | 0/18 | 36808 | 2044.9 | 1/0
colors | reverse | candidate | 44.7 | 23 | 3 | 18.2 | 19 | 283.2 | -15/33 | 295517 | 8955.1 | 0/0
colors | reverse | preset | 10.1 | 33 | 1 | 14.8 | 56.9 | 300.9 | -15/33 | 215439 | 6528.5 | 0/0
colors | eof | pre | 39.4 | 5 | 0 | 91.8 | 91.8 | 275.4 | 0/0 | 5737 | - | 0/0
colors | eof | neoscroll | 1.7 | 5 | 0 | 12.5 | 12.5 | 48.4 | 0/0 | 5705 | - | 1/0
colors | eof | candidate | 5.5 | 5 | 0 | 64.3 | 64.3 | 257.5 | 0/0 | 5737 | - | 0/0
colors | eof | preset | 6.5 | 5 | 0 | 67.2 | 67.2 | 262 | 0/0 | 5705 | - | 0/0
colors | bof | pre | 20.3 | 9 | 0 | 52.3 | 52.3 | 272 | 0/0 | 14263 | - | 0/0
colors | bof | neoscroll | 1.6 | 9 | 0 | 12.3 | 12.3 | 95.9 | 0/0 | 14183 | - | 1/0
colors | bof | candidate | 9.6 | 9 | 0 | 36.4 | 36.4 | 257.3 | 0/0 | 14263 | - | 0/0
colors | bof | preset | 9.3 | 9 | 0 | 36.9 | 36.9 | 259.4 | 0/0 | 14183 | - | 0/0

## Indent guides

### Same cells as indent-blankline.nvim

```sh
PARSERS=/path/with/parser/dir nvim --headless -u NONE -i NONE -l tests/compare_ibl.lua
```

Compares text and color of the first 40 columns with indent-blankline.nvim
241f445 (default options, underlines off, `skip_preproc_lines` registered) in an
attached TUI, once per cursor line. `PARSERS` supplies the Python parser. All
rows matched: 42,640 for two Lua files, 529 each for Python with spaces and
tabs, 441 each for C with spaces and tabs. A last fixture holds cases that
differ on purpose.

Intentional differences:

- A blank line before an unindented closing delimiter shows the first level.
  ibl shows a gap there, though not for nested blocks.
- Indented preprocessor directives have no guides. ibl's hook only skips those
  in the first column.
- Smart cap is computed from the nearest unindented line, up to 512 lines back,
  so it does not change with scroll position. ibl starts 30 lines above the view.
- A line after a gap keeps the levels shown in the gap. ibl can drop some when
  the line is capped.
- Levels after an indent that is not a multiple of `shiftwidth` continue from it.
- With `shiftwidth=0`, levels follow `vartabstop` like `>>` does. ibl uses `tabstop`.
- Nonempty fold text is never overlaid. ibl allows it when the text is indented
  as far as the line.
- An embedded language without a scope falls back to the language around it.
- A scope ending at the start of a line does not include that line.

The last seven are not exercised by the comparison; most are covered by the tests.

### Cost

```sh
python3 tests/bench_indent.py --runs 3
```

Medians of three fresh TUIs (120x52, Neovim 0.13.0, 3,000 Lua lines with
Treesitter), alternating order, default guide options, ibl underlines off. All
variants scroll with Decor. `scroll` and `quiet` are ten Ctrl-D 300 ms apart;
`quiet` also ignores WinScrolled and CursorMoved. `typing` is 75 keys and
`cursor` 60 `j`/`k`, both every 30 ms. CPU is the server's, until 800 ms after
the last key. Rows drawn counts every redraw, including Treesitter's own.
Late frames ended with an indented row lacking its first guide; they come from
one separate run because checking the screen costs time.

Input | Guides | CPU ms (range) | Bytes | Rows drawn | Frames | Late frames | Missing guides
---|---|---:|---:|---:|---:|---:|---:
scroll | none | 433 (433-473) | 154516 | 250 | 250 | - | -
scroll | decor | 515 (439-521) | 157411 | 580 | 251 | 0/253 | 0
scroll | ibl | 584 (581-646) | 156937 | 1317 | 249 | 0/251 | 0
quiet | none | 462 (461-493) | 154516 | 350 | 252 | - | -
quiet | decor | 533 (493-594) | 157411 | 630 | 252 | 0/250 | 0
quiet | ibl | 688 (672-699) | 156806 | 1277 | 259 | 0/258 | 0
typing | none | 893 (874-895) | 17152 | 4141 | 162 | - | -
typing | decor | 970 (966-987) | 23921 | 4222 | 170 | 0/171 | 0
typing | ibl | 872 (836-934) | 47213 | 4612 | 157 | 32/156 | 32
cursor | none | 34 (34-36) | 9023 | 0 | 0 | - | -
cursor | decor | 120 (110-127) | 9023 | 312 | 12 | 0/12 | 0
cursor | ibl | 158 (147-163) | 8982 | 576 | 12 | 0/12 | 0

Decor used less CPU than ibl for scrolling and cursor movement and never showed
a row without its guide. **Typing cost about 11% more CPU than ibl** (9% more
than no guides): ibl waits up to 200 ms between refreshes, which is also why
new lines appeared without guides in 32 of 156 frames. The check does not cover
the scope highlight. Three runs on one machine are not CI thresholds.

Before two fixes found by this benchmark, Decor drew 2,809 rows for `scroll`
and sent 112,020 bytes for `typing`. It now holds the scope during an animated
scroll and follows inserted lines instead of repainting the view.
