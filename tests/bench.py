"""Attached-TUI benchmarks. See BENCHMARK.md.

  bench.py [scroll] [--variants ...]   motion matrix (raw JSONL + median tables)
  bench.py report RAW.jsonl...         median tables from raw results
  bench.py layout                      startup/layout/single Ctrl-D matrix
"""

import argparse, fcntl, hashlib, io, json, math, os, pty, statistics, struct
import subprocess, sys, tarfile, tempfile, termios, threading, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PRE_REF = "c45eb00"
CD, CU = b"\x04", b"\x15"
F12 = b"\x1b[24~"
ROWS, COLUMNS, SCROLL = 50, 220, 24  # window height 48, 'scroll' 24
# name: [(offset ms, key)]
SCENARIOS = {
    "single": [(0, CD)],
    "held33": [(i * 33, CD) for i in range(15)],
    "held15": [(i * 15, CD) for i in range(30)],
    "reverse": [(0, CD), (100, CU)],
    "eof": [(0, CD)],
    "bof": [(0, CU)],
}
CASES = ("plain", "lua", "colors")
VARIANTS = ("native", "pre", "neoscroll", "candidate", "preset")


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


def sample(case, scenario, variant, rtp, colors):
    lines = 93 if case == "colors" else 2000
    if case == "colors" and colors:
        with open(colors, "rb") as f:
            lines = len(f.read().splitlines())
    if case == "colors":  # too short for mid-buffer motion
        start = {"reverse": lines // 2, "eof": lines - 5, "bof": 10}.get(scenario, 1)
    else:
        start = {"reverse": 1000, "eof": lines - 30, "bof": 40}.get(scenario, 500)

    with tempfile.TemporaryDirectory() as d:
        spec = dict(
            case=case, variant=variant, rtp=rtp, colors=colors, line=start,
            rows=ROWS, columns=COLUMNS, scroll=SCROLL, clock_id=int(time.CLOCK_MONOTONIC),
            result=d + "/result", ready=d + "/ready",
        )
        env = dict(os.environ, BENCH_SPEC=json.dumps(spec), TERM="xterm-256color", COLORTERM="truecolor")
        master, slave = open_pty(ROWS, COLUMNS)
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
                # Settled: >= 1 s after release and 500 ms without output.
                wait_until(
                    lambda: now() - sends[-1] > 1000 and (not chunks or now() - chunks[-1][0] > 500),
                    proc, "settle",
                )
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
    check(out)
    return out


def metrics(s):
    frames, views = s["frames"], [s["start"], *s["frames"]]
    top = [y["top"] - x["top"] for x, y in zip(views, views[1:])]
    cur = [y["lnum"] - x["lnum"] for x, y in zip(views, views[1:])]
    s["top_deltas"], s["cursor_deltas"] = top, cur
    gaps = sorted(y["t"] - x["t"] for x, y in zip(frames, frames[1:]))
    rows = sum(map(abs, top))
    total = sum(n for _, n in s["chunks"])
    release = s["sends"][-1]
    return dict(
        first_ms=frames[0]["t"] if frames else None,
        redraws=len(frames),
        max_step=max(map(abs, top), default=0),
        max_cursor_step=max(map(abs, cur), default=0),
        gap_max_ms=gaps[-1] if gaps else 0,
        gap_p95_ms=gaps[math.ceil(len(gaps) * 0.95) - 1] if gaps else 0,
        elapsed_ms=frames[-1]["t"] if frames else 0,
        release_ms=frames[-1]["t"] - release if frames else None,
        rows_during_input=sum(abs(d) for d, f in zip(top, frames) if f["t"] <= release),
        net_rows=s["final"]["top"] - s["start"]["top"],
        rows=rows,
        bytes=total,
        bytes_per_row=total / rows if rows else None,
        timers_open=s["timers_open"],
        timers_active=s["timers_active"],
    )


def check(s):
    """Fail loudly if the measurement itself cannot be trusted."""
    where = f"{s['case']}/{s['scenario']}/{s['variant']}"
    times = [f["t"] for f in s["frames"]]
    assert not s["modified"], where
    assert s["height"] == 2 * SCROLL, where
    assert times == sorted(times) and all(0 < t < s["end_ms"] for t in times), (where, times)
    assert s["quiet_before_ms"] >= 300, (where, "output before motion")
    assert not s["chunks"] or s["end_ms"] - s["chunks"][-1][0] >= 500, (where, "output not settled")
    assert bool(s["frames"]) == bool(s["chunks"]) or not s["frames"], (where, "redraw without bytes")
    last = s["frames"][-1] if s["frames"] else s["start"]
    assert (last["top"], last["lnum"]) == (s["final"]["top"], s["final"]["lnum"]), (where, "missed final redraw")
    # Known motion: one Ctrl-D/Ctrl-U from mid-buffer is exactly 24 rows.
    if s["scenario"] == "single" and s["case"] != "colors":
        assert s["metrics"]["net_rows"] == SCROLL, (where, s["start"], s["final"])


def prepare(args, tmp):
    """Return runtimepath per plugin variant and reproducibility metadata."""
    pre = os.path.join(tmp, "pre")
    with tarfile.open(fileobj=io.BytesIO(git("archive", args.pre_ref, "lua"))) as tar:
        tar.extractall(pre, filter="data")
    data = subprocess.run(
        ["nvim", "--headless", "-u", "NONE", "-i", "NONE", "+lua io.stdout:write(vim.fn.stdpath('data'))", "+q"],
        capture_output=True, check=True, text=True,
    ).stdout.strip()
    commits = {}
    for name in ("neoscroll.nvim", "tokyonight.nvim", "nvim-highlight-colors"):
        path = os.path.join(data, "lazy", name)
        if os.path.isdir(path):
            commits[name] = git("rev-parse", "--short", "HEAD", cwd=path).decode().strip()
    digest = hashlib.sha256()
    for base, dirs, files in os.walk(os.path.join(ROOT, "lua")):
        dirs.sort()
        for name in sorted(files):
            with open(os.path.join(base, name), "rb") as f:
                digest.update(f.read())
    meta = dict(
        nvim=subprocess.run(["nvim", "--version"], capture_output=True, text=True).stdout.splitlines()[0],
        pre_ref=git("rev-parse", "--short", args.pre_ref).decode().strip(),
        candidate_lua_sha256=digest.hexdigest()[:16],
        candidate_lua_dirty=bool(git("status", "--porcelain", "lua").strip()),
        plugins=commits,
        colors=args.colors,
        colors_sha256=None,
        geometry=[ROWS, COLUMNS, SCROLL],
        runs=args.runs,
    )
    if args.colors:
        with open(args.colors, "rb") as f:
            meta["colors_sha256"] = hashlib.sha256(f.read()).hexdigest()[:16]
    return {"pre": pre, "candidate": ROOT, "preset": ROOT}, meta


def scroll(args):
    out = args.out or tempfile.mkdtemp(prefix="lazy-windows-bench-")
    os.makedirs(out, exist_ok=True)
    raw = os.path.join(out, time.strftime("raw-%Y%m%d-%H%M%S.jsonl"))
    if not os.path.exists(args.colors):
        print("colors.lua not found; using synthetic color fixture", file=sys.stderr)
        args.colors = None
    with tempfile.TemporaryDirectory() as tmp, open(raw, "w") as f:
        rtp, meta = prepare(args, tmp)
        f.write(json.dumps({"meta": meta}) + "\n")
        print("raw:", raw, file=sys.stderr, flush=True)
        for case in args.cases:
            for scenario in args.scenarios:
                for run in range(args.runs):  # interleave variants to share drift
                    for variant in args.variants:
                        s = sample(case, scenario, variant, rtp.get(variant), args.colors)
                        s["run"] = run
                        f.write(json.dumps(s) + "\n")
                        f.flush()
                print("done", case, scenario, file=sys.stderr, flush=True)
    text = report([raw])
    with open(raw[:-6] + ".md", "w") as f:
        f.write(text)
    print(text)
    print("raw:", raw, "\ntables:", raw[:-6] + ".md", file=sys.stderr)


COLUMNS_OUT = [
    ("first_ms", "First ms"), ("redraws", "Redraws"), ("max_step", "Max step"),
    ("max_cursor_step", "Max cursor step"), ("gap_p95_ms", "p95 gap"), ("gap_max_ms", "Max gap"),
    ("elapsed_ms", "Elapsed ms"), ("release_ms", "Release ms"), ("rows_during_input", "Rows in input"),
    ("net_rows", "Net rows"), ("rows", "Rows"), ("bytes", "Bytes"), ("bytes_per_row", "Bytes/row"),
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
        ends = set()
        for variant in sorted(variants, key=VARIANTS.index):
            ss = variants[variant]
            final = sorted({"{top}:{lnum}:{col}".format(**s["final"]) for s in ss})
            ends.add(tuple(final))
            cells = [median(s["metrics"][k] for s in ss) for k, _ in COLUMNS_OUT]
            out.append(" | ".join([variant, str(len(ss)), *cells, ", ".join(final)]))
        if len(ends) > 1:
            out.append("\nEndpoints differ: compare distance-dependent values per row only.")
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
            values = text.split(",")
            if bad := set(values) - set(allowed):
                raise argparse.ArgumentTypeError(f"unknown: {', '.join(sorted(bad))}")
            return values

        return parse

    p = argparse.ArgumentParser(prog="bench.py scroll")
    p.add_argument("--variants", type=names(VARIANTS), default=["native", "pre", "neoscroll"])
    p.add_argument("--cases", type=names(CASES), default=list(CASES))
    p.add_argument("--scenarios", type=names(SCENARIOS), default=list(SCENARIOS))
    p.add_argument("--runs", type=int, default=int(os.getenv("RUNS", 3)))
    p.add_argument("--pre-ref", default=PRE_REF, help="git revision measured as 'pre'")
    p.add_argument("--colors", default=os.path.expanduser("~/.config/nvim/lua/config/cyberpunk/colors.lua"))
    p.add_argument("--out", help="directory for raw results (default: new temp directory)")
    scroll(p.parse_args(argv))


if __name__ == "__main__":
    main()
