"""Attached-TUI benchmarks. See BENCHMARK.md.

  bench.py [scroll] [--variants ...]   motion matrix (raw JSONL + median tables)
      --order alternate|fixed          variant order per run (odd runs reversed)
      --pre-ref REV                    revision measured as 'pre'
      --plugin NAME=PATH               local plugin checkout (repeatable)
      --config-fixture PATH            add the highlighted 'config' case
  bench.py report RAW.jsonl...         median tables from raw results
  bench.py layout                      startup/layout/single Ctrl-D matrix
"""

import argparse, fcntl, hashlib, io, json, math, os, pty, statistics, struct
import subprocess, sys, tarfile, tempfile, termios, threading, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PRE_REF = "233d025"
CD, CU = b"\x04", b"\x15"
F12 = b"\x1b[24~"
ROWS, COLUMNS = 52, 220  # window height 50, 'scroll' 25
# Inputs at least this far apart are separate motions: the wait between them is idle.
IDLE_SPLIT_MS = 300
# name: [(offset ms, key)]
SCENARIOS = {
    "single": [(0, CD)],
    "held33": [(i * 33, CD) for i in range(15)],
    "held15": [(i * 15, CD) for i in range(30)],
    "reverse": [(0, CD), (100, CU)],
    "eof": [(0, CD)],
    "bof": [(0, CU)],
    "cursor": [(0, CD)],  # viewport already at EOF: only the cursor can move
    "top": [(0, CD)],  # from line one
    "taps": [(i * 300, CU) for i in range(10)],
}
CASES = ("plain", "lua", "colors", "config")
VARIANTS = ("native", "pre", "neoscroll", "candidate", "winscrolled", "preset")
ALIASES = {"current": "candidate"}
PLUGINS = (
    "neoscroll.nvim", "tokyonight.nvim", "nvim-highlight-colors",
    "indent-blankline.nvim", "mini.indentscope",
)


def now():
    return time.clock_gettime_ns(time.CLOCK_MONOTONIC) / 1e6


def git(*args, cwd=ROOT):
    return subprocess.run(["git", *args], cwd=cwd, capture_output=True, check=True).stdout


def open_pty(rows, columns):
    master, slave = pty.openpty()
    fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", rows, columns, 0, 0))
    return master, slave


def wait_until(pred, proc, what, timeout=8):
    end = now() + timeout * 1000
    while not pred():
        if now() > end or proc.poll() is not None:
            raise RuntimeError("benchmark failed waiting for " + what)
        time.sleep(0.005)


def fixture_path(case, opts):
    return {"colors": opts["colors"], "config": opts["config"]}.get(case)


def line_count(case, opts):
    path = fixture_path(case, opts)
    if path:
        with open(path, "rb") as f:
            return len(f.read().splitlines())
    return 93 if case == "colors" else 2000


def start_line(case, scenario, lines):
    if scenario == "top":
        return 1
    if scenario == "cursor":
        return lines - 20
    if scenario == "taps":
        return min(1000, lines - 40)
    if case == "colors":  # too short for mid-buffer motion
        return {"reverse": lines // 2, "eof": lines - 5, "bof": 10}.get(scenario, 1)
    if case == "config":
        return {"eof": lines - 30, "bof": 40, "held33": lines // 4, "held15": lines // 4}.get(scenario, lines // 2)
    return {"reverse": 1000, "eof": lines - 30, "bof": 40}.get(scenario, 500)


def fits(case, scenario, opts):
    # Ten half pages up need that much buffer above the first viewport.
    return scenario != "taps" or line_count(case, opts) - 40 > 10 * opts["scroll"] + opts["rows"] // 2


def sample(case, scenario, variant, rtp, opts):
    start = start_line(case, scenario, line_count(case, opts))

    with tempfile.TemporaryDirectory() as d:
        spec = dict(
            case=case, variant=variant, rtp=rtp, fixture=fixture_path(case, opts), line=start,
            anchor="bottom" if scenario == "cursor" else None, plugins=opts["plugins"],
            rows=opts["rows"], columns=COLUMNS, scroll=opts["scroll"], clock_id=int(time.CLOCK_MONOTONIC),
            result=d + "/result", ready=d + "/ready",
        )
        env = dict(os.environ, BENCH_SPEC=json.dumps(spec), TERM="xterm-256color", COLORTERM="truecolor")
        master, slave = open_pty(opts["rows"], COLUMNS)
        chunks = []  # (time, bytes)

        def drain():
            try:
                while data := os.read(master, 65536):
                    chunks.append((now(), len(data)))
            except OSError:
                pass

        reader = threading.Thread(target=drain, daemon=True)
        reader.start()
        cmd = ["nvim", "-u", "NONE", "-i", "NONE", "-n", "+luafile tests/bench_scroll.lua"]
        proc = subprocess.Popen(
            cmd, cwd=ROOT, env=env, stdin=slave, stdout=slave, stderr=slave, start_new_session=True
        )
        try:
            wait_until(lambda: os.path.exists(spec["ready"]) or os.path.exists(spec["result"]), proc, "ready")
            if not os.path.exists(spec["result"]):
                wait_until(lambda: not chunks or now() - chunks[-1][0] > 300, proc, "quiet terminal")
                quiet_from = chunks[-1][0] if chunks else now()
                sends = []
                t0 = now() + 5
                for offset, key in SCENARIOS[scenario]:
                    time.sleep(max(0, (t0 + offset - now()) / 1000))
                    sends.append(now())
                    os.write(master, key)
                # Same observation window for every variant of a scenario.
                window_end = t0 + SCENARIOS[scenario][-1][0] + opts["tail_ms"]
                time.sleep(max(0, (window_end - now()) / 1000))
                end = now()
                os.write(master, F12)
            proc.wait(timeout=5)
            with open(spec["result"]) as f:
                out = json.load(f)
        finally:
            if proc.poll() is None:
                proc.kill()
                proc.wait()
            os.close(slave)
            os.close(master)
            reader.join(1)
    if "error" in out:
        raise RuntimeError(f"{case}/{scenario}/{variant}: {out['error']}")

    t0 = sends[0]
    motion = [(round(t - t0, 3), n) for t, n in chunks if t0 <= t <= end]
    for fr in out["frames"]:
        fr["t"] = round(fr["t"] - t0, 3)
    out.update(
        case=case, scenario=scenario, variant=variant,
        sends=[round(t - t0, 3) for t in sends],
        chunks=motion,
        quiet_before_ms=round(t0 - quiet_from, 3),
        end_ms=round(end - t0, 3),
    )
    out["metrics"] = metrics(out)
    check(out, opts["scroll"])
    return out


def burst_metrics(s):
    """Response and idle per separate motion, leaving out what cannot be attributed.

    A burst is empty when no frame follows its input before the next one. The
    boundary after an empty or (taps) unfinished burst is ambiguous: the next
    frames may belong to the earlier motion, so they are neither idle nor response.
    """
    frames, sends = s["frames"], s["sends"]
    bursts = [sends[0]] + [y for x, y in zip(sends, sends[1:]) if y - x >= IDLE_SPLIT_MS - 50]
    gaps, idle, response = [], [], []
    empty = ambiguous = 0
    complete = True
    for i, at in enumerate(bursts):
        until = bursts[i + 1] if i + 1 < len(bursts) else math.inf
        ts = [f["t"] for f in frames if at <= f["t"] < until]
        gaps += [y - x for x, y in zip(ts, ts[1:])]
        empty += not ts
        if not complete:
            ambiguous += 1
        elif ts:
            response.append(ts[0] - at)
            if i:
                idle.append(ts[0] - max(f["t"] for f in frames if f["t"] < at))
        complete = bool(ts)
        if complete and s["scenario"] == "taps":
            last = [f for f in frames if f["t"] < until][-1]
            rows = (i + 1) * s["height"] // 2  # one half page up per tap
            complete = all(last[k] == s["start"][k] - rows for k in ("top", "lnum"))
    return gaps, dict(
        response_max_ms=max(response, default=None),
        idle_max_ms=max(idle, default=None),
        empty_bursts=empty,
        ambiguous_bursts=ambiguous,
    )


def metrics(s):
    frames, views = s["frames"], [s["start"], *s["frames"]]
    top = [y["top"] - x["top"] for x, y in zip(views, views[1:])]
    cur = [y["lnum"] - x["lnum"] for x, y in zip(views, views[1:])]
    s["top_deltas"], s["cursor_deltas"] = top, cur
    sends = s["sends"]
    gaps, bursts = burst_metrics(s)
    gaps.sort()
    rows = sum(map(abs, top))
    cursor_rows = sum(map(abs, cur))
    total = sum(n for _, n in s["chunks"])
    release = sends[-1]
    return dict(
        cpu_ms=s["cpu_ms"],
        cpu_ms_per_row=s["cpu_ms"] / rows if rows else None,
        first_ms=frames[0]["t"] if frames else None,
        **bursts,
        redraws=len(frames),
        cursor_only_frames=sum(not t and bool(c) for t, c in zip(top, cur)),
        max_step=max(map(abs, top), default=0),
        max_cursor_step=max(map(abs, cur), default=0),
        gap_max_ms=gaps[-1] if gaps else 0,
        gap_p95_ms=gaps[math.ceil(len(gaps) * 0.95) - 1] if gaps else 0,
        elapsed_ms=frames[-1]["t"] if frames else 0,
        release_ms=frames[-1]["t"] - release if frames else None,
        rows_during_input=sum(abs(d) for d, f in zip(top, frames) if f["t"] <= release),
        net_rows=s["final"]["top"] - s["start"]["top"],
        rows=rows,
        cursor_rows=cursor_rows,
        bytes=total,
        bytes_per_row=total / rows if rows else None,
        timers_open=s["timers_open"],
        timers_active=s["timers_active"],
    )


def check(s, scroll):
    """Fail loudly if the measurement itself cannot be trusted."""
    where = f"{s['case']}/{s['scenario']}/{s['variant']}"
    times = [f["t"] for f in s["frames"]]
    assert not s["modified"], where
    assert s["height"] == 2 * scroll, where
    assert times == sorted(times) and all(0 < t < s["end_ms"] for t in times), (where, times)
    assert s["quiet_before_ms"] >= 300, (where, "output before motion")
    assert not s["chunks"] or s["end_ms"] - s["chunks"][-1][0] >= 500, (where, "output not settled; raise --tail-ms")
    assert bool(s["frames"]) == bool(s["chunks"]) or not s["frames"], (where, "redraw without bytes")
    last = s["frames"][-1] if s["frames"] else s["start"]
    assert (last["top"], last["lnum"]) == (s["final"]["top"], s["final"]["lnum"]), (where, "missed final redraw")
    # Known motions: every variant must travel the full distance if the fixture allows it.
    name, rows = s["scenario"], s["metrics"]["net_rows"]
    if name == "single" and s["case"] != "colors":
        assert rows == scroll, (where, s["start"], s["final"])
    elif name == "top" and s["line_count"] >= scroll + s["height"]:
        assert rows == scroll, (where, s["start"], s["final"])
    elif name == "taps" and s["start"]["top"] > 10 * scroll:
        assert rows == -10 * scroll, (where, s["start"], s["final"])
    if s["scenario"] == "cursor" and s["variant"] == "native":
        assert s["metrics"]["net_rows"] == 0 and s["final"]["lnum"] > s["start"]["lnum"], (where, s["final"])


def prepare(args, tmp):
    """Return runtimepath per plugin variant and reproducibility metadata."""
    pre = os.path.join(tmp, "pre")
    with tarfile.open(fileobj=io.BytesIO(git("archive", args.pre_ref, "lua"))) as tar:
        tar.extractall(pre, filter="data")
    data = subprocess.run(
        ["nvim", "--headless", "-u", "NONE", "-i", "NONE", "+lua io.stdout:write(vim.fn.stdpath('data'))", "+q"],
        capture_output=True, check=True, text=True,
    ).stdout.strip()
    overrides = {}
    for item in args.plugin:
        name, sep, path = item.partition("=")
        path = os.path.abspath(os.path.expanduser(path))
        if not sep or name not in PLUGINS or not os.path.isdir(path):
            raise SystemExit(f"--plugin expects NAME=DIRECTORY with NAME in {', '.join(PLUGINS)}: {item}")
        overrides[name] = path
    plugins, commits = {}, {}
    for name in PLUGINS:
        path = overrides.get(name, os.path.join(data, "lazy", name))
        if os.path.isdir(path):
            plugins[name] = path
            commits[name] = dict(
                commit=git("rev-parse", "--short", "HEAD", cwd=path).decode().strip(),
                dirty=bool(git("status", "--porcelain", "--untracked-files=no", cwd=path).strip()),
                override=name in overrides,
            )
    digest = hashlib.sha256()
    for base, dirs, files in os.walk(os.path.join(ROOT, "lua")):
        dirs.sort()
        for name in sorted(files):
            with open(os.path.join(base, name), "rb") as f:
                digest.update(f.read())
    meta = dict(
        nvim=subprocess.run(["nvim", "--version"], capture_output=True, text=True).stdout.splitlines()[0],
        pre_ref=git("rev-parse", "--short", args.pre_ref).decode().strip(),
        head=git("rev-parse", "--short", "HEAD").decode().strip(),
        candidate_lua_sha256=digest.hexdigest()[:16],
        candidate_lua_dirty=bool(git("status", "--porcelain", "lua").strip()),
        plugins=commits,
        colors=args.colors,
        config_fixture=args.config_fixture,
        fixtures_sha256={},
        geometry=[args.rows, COLUMNS, (args.rows - 2) // 2],
        options="termguicolors nowrap scrolloff=8 number relativenumber cursorline signcolumn=yes laststatus=2",
        runs=args.runs,
        order=args.order,
        variants=args.variants,
        tail_ms=args.tail_ms,
    )
    for name, path in (("colors", args.colors), ("config", args.config_fixture)):
        if path:
            with open(path, "rb") as f:
                meta["fixtures_sha256"][name] = hashlib.sha256(f.read()).hexdigest()[:16]
    opts = dict(
        colors=args.colors, config=args.config_fixture, plugins=plugins,
        rows=args.rows, scroll=(args.rows - 2) // 2, tail_ms=args.tail_ms,
    )
    return {"pre": pre, "candidate": ROOT, "winscrolled": ROOT, "preset": ROOT}, meta, opts


def scroll(args):
    out = args.out or tempfile.mkdtemp(prefix="lazy-windows-bench-")
    os.makedirs(out, exist_ok=True)
    raw = os.path.join(out, time.strftime("raw-%Y%m%d-%H%M%S.jsonl"))
    if not os.path.exists(args.colors):
        print("colors.lua not found; using synthetic color fixture", file=sys.stderr)
        args.colors = None
    if args.config_fixture:
        args.config_fixture = os.path.abspath(os.path.expanduser(args.config_fixture))
        if not os.path.isfile(args.config_fixture):
            raise SystemExit("no such fixture: " + args.config_fixture)
    if args.cases is None:
        args.cases = ["plain", "lua", "colors", *(["config"] if args.config_fixture else [])]
    elif "config" in args.cases and not args.config_fixture:
        raise SystemExit("case 'config' needs --config-fixture")
    with tempfile.TemporaryDirectory() as tmp, open(raw, "w") as f:
        rtp, meta, opts = prepare(args, tmp)
        f.write(json.dumps({"meta": meta}) + "\n")
        print("raw:", raw, file=sys.stderr, flush=True)
        for case in args.cases:
            for scenario in args.scenarios:
                if not fits(case, scenario, opts):
                    print("skip", case, scenario, "(fixture too short)", file=sys.stderr)
                    continue
                for run in range(args.runs):  # interleave variants to share drift
                    order = args.variants
                    if args.order == "alternate" and run % 2:
                        order = order[::-1]
                    for position, variant in enumerate(order):
                        s = sample(case, scenario, variant, rtp.get(variant), opts)
                        s.update(run=run, position=position)
                        f.write(json.dumps(s) + "\n")
                        f.flush()
                print("done", case, scenario, file=sys.stderr, flush=True)
    text = report([raw])
    with open(raw[:-6] + ".md", "w") as f:
        f.write(text)
    print(text)
    print("raw:", raw, "\ntables:", raw[:-6] + ".md", file=sys.stderr)


COLUMNS_OUT = [
    ("cpu_ms", "CPU ms"), ("cpu_ms_per_row", "CPU ms/row"), ("first_ms", "First ms"),
    ("response_max_ms", "Max response"), ("empty_bursts", "Empty bursts"),
    ("ambiguous_bursts", "Ambiguous bursts"), ("redraws", "Redraws"), ("cursor_only_frames", "Cursor-only"),
    ("max_step", "Max step"), ("max_cursor_step", "Max cursor step"), ("gap_p95_ms", "p95 active gap"),
    ("gap_max_ms", "Max active gap"), ("idle_max_ms", "Max idle"), ("elapsed_ms", "Elapsed ms"),
    ("release_ms", "Release ms"), ("rows_during_input", "Rows in input"), ("net_rows", "Net rows"),
    ("rows", "Rows"), ("cursor_rows", "Cursor rows"), ("bytes", "Bytes"), ("bytes_per_row", "Bytes/row"),
    ("timers_open", "Timers open"), ("timers_active", "Active"),
]


def report(paths):
    groups, metas = {}, []
    for path in paths:
        with open(path) as f:
            for line in f:
                s = json.loads(line)
                if "meta" in s:
                    metas.append(s["meta"])
                else:
                    if {"sends", "frames", "start", "height"} <= s.keys():  # older raw files: recompute
                        s["metrics"].update(burst_metrics(s)[1])
                    groups.setdefault((s["case"], s["scenario"]), {}).setdefault(s["variant"], []).append(s)

    def median(values):
        values = [v for v in values if v is not None]
        if not values:
            return "-"
        return f"{statistics.median(values):.1f}".removesuffix(".0")

    out = [f"<!-- {json.dumps(m)} -->" for m in metas]
    for (case, scenario), variants in groups.items():
        out += ["", f"### {case} / {scenario}", ""]
        out.append(" | ".join(["Variant", "n", *(h for _, h in COLUMNS_OUT), "Final top:line:col"]))
        out.append("|".join(["---", *["---:"] * (len(COLUMNS_OUT) + 2)]))
        ends, travel, flagged = set(), {}, []
        for variant in sorted(variants, key=VARIANTS.index):
            ss = variants[variant]
            final = sorted({"{top}:{lnum}:{col}".format(**s["final"]) for s in ss})
            ends.add(tuple(final))
            travel[variant] = median(s["metrics"]["net_rows"] for s in ss)
            cells = [median(s["metrics"].get(k) for s in ss) for k, _ in COLUMNS_OUT]
            # Counts are totals: a median would hide a single bad run.
            counts = {k: [s["metrics"][k] for s in ss if k in s["metrics"]] for k in ("empty_bursts", "ambiguous_bursts")}
            for i, (k, _) in enumerate(COLUMNS_OUT):
                if counts.get(k):
                    cells[i] = str(sum(counts[k]))
            if any(map(sum, counts.values())):
                flagged.append(variant)
            out.append(" | ".join([variant, str(len(ss)), *cells, ", ".join(final)]))
        if scenario.startswith("held") and len(set(travel.values())) > 1:
            listed = ", ".join(f"{v} {n}" for v, n in travel.items())
            out.append(f"\nUnequal held travel (net rows): {listed}. Not a matched comparison; use per-row values only.")
        elif len(ends) > 1:
            out.append("\nEndpoints differ: compare distance-dependent values per row only.")
        if flagged:
            out.append(
                f"\nEmpty or ambiguous bursts ({', '.join(flagged)}): max response and max idle omit them, "
                "and active gaps may miss a stall at those boundaries."
            )
    return "\n".join(out) + "\n"


def layout_run(name, rows, ui):
    with tempfile.TemporaryDirectory() as d:
        path = d + "/result"
        env = dict(os.environ, RESULT=path, BASE=name, ROWS=str(rows), TERM="xterm-256color")
        cmd = ["nvim", "-u", "NONE", "-i", "NONE", "-n", "+luafile tests/bench.lua"]
        master, slave = open_pty(rows, 220)

        def drain():
            try:
                while os.read(master, 65536):
                    pass
            except OSError:
                pass

        reader = threading.Thread(target=drain, daemon=True)
        reader.start()
        try:
            if not ui:
                cmd.append("--headless")
            subprocess.run(cmd, cwd=ROOT, env=env, stdin=slave, stdout=slave, stderr=slave, timeout=6, check=True)
            with open(path) as f:
                return json.load(f)
        finally:
            os.close(slave)
            os.close(master)
            reader.join(1)


def layout():
    for ui in (False, True):
        for rows in (24, 50, 100):
            for name in ("old", "new"):
                samples = [layout_run(name, rows, ui) for _ in range(int(os.getenv("RUNS", 3)))]
                print("ui" if ui else "headless", rows, name,
                      {k: round(statistics.median(s[k] for s in samples), 3) for k in samples[0]}, flush=True)


def main():
    argv = sys.argv[1:]
    command = argv.pop(0) if argv and argv[0] in ("scroll", "report", "layout") else "scroll"
    if command == "layout":
        return layout()
    if command == "report":
        return print(report(argv), end="")

    def names(allowed):
        def parse(text):
            values = [ALIASES.get(v, v) for v in text.split(",")]
            if bad := set(values) - set(allowed):
                raise argparse.ArgumentTypeError(f"unknown: {', '.join(sorted(bad))}")
            return values

        return parse

    p = argparse.ArgumentParser(prog="bench.py scroll")
    p.add_argument("--variants", type=names(VARIANTS), default=list(VARIANTS))
    p.add_argument("--cases", type=names(CASES), help="default: all; config only with --config-fixture")
    p.add_argument("--scenarios", type=names(SCENARIOS), default=list(SCENARIOS))
    p.add_argument("--runs", type=int, default=int(os.getenv("RUNS", 3)))
    p.add_argument("--pre-ref", default=PRE_REF, help="git revision measured as 'pre'")
    p.add_argument("--colors", default=os.path.expanduser("~/.config/nvim/lua/config/cyberpunk/colors.lua"))
    p.add_argument("--order", choices=("alternate", "fixed"), default="alternate")
    p.add_argument("--rows", type=int, default=ROWS, help="terminal rows (window height is rows - 2)")
    p.add_argument("--tail-ms", type=int, default=1500, help="observation window after the last input")
    p.add_argument("--plugin", action="append", default=[], metavar="NAME=PATH", help="local plugin checkout")
    p.add_argument("--config-fixture", help="Lua file shown with Treesitter, ibl, mini.indentscope and colors")
    p.add_argument("--out", help="directory for raw results (default: new temp directory)")
    scroll(p.parse_args(argv))


if __name__ == "__main__":
    main()
