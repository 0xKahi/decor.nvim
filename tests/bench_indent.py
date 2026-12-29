"""Indent guide benchmark: Decor, indent-blankline.nvim and no guides.

  python3 tests/bench_indent.py [--ibl PATH] [--runs 3]

Each sample is a fresh Neovim TUI in a pseudoterminal. See BENCHMARK.md.
"""
import argparse, json, os, statistics, subprocess, tempfile, threading, time

from bench import CD, F12, ROOT, now, open_pty, wait_until

# name: [(gap before key in ms, key)]
SCENARIOS = {
    "scroll": [(300, CD)] * 10,
    "quiet": [(300, CD)] * 10,  # WinScrolled and CursorMoved ignored
    "typing": [(0, b"o")] + [(30, k.encode()) for k in "if x then\r  local a = 1\r\r  print(a)\rend\r" * 2],
    "cursor": [(30, b"j")] * 15 + [(30, b"k")] * 30 + [(30, b"j")] * 15,
}
VARIANTS = ("none", "decor", "ibl")


def sample(scenario, variant, ibl, misses):
    with tempfile.TemporaryDirectory() as d:
        spec = dict(scenario=scenario, variant=variant, ibl=ibl, root=ROOT, misses=misses,
                    result=d + "/result", ready=d + "/ready")
        env = dict(os.environ, BENCH_SPEC=json.dumps(spec), TERM="xterm-256color", COLORTERM="truecolor")
        master, slave = open_pty(52, 120)
        sizes = []

        def drain():
            try:
                while data := os.read(master, 65536):
                    sizes.append(len(data))
            except OSError:
                pass

        reader = threading.Thread(target=drain, daemon=True)
        reader.start()
        proc = subprocess.Popen(
            ["nvim", "-u", "NONE", "-i", "NONE", "-n", "+luafile tests/bench_indent.lua"],
            cwd=ROOT, env=env, stdin=slave, stdout=slave, stderr=slave, start_new_session=True,
        )
        try:
            wait_until(lambda: os.path.exists(spec["ready"]) or os.path.exists(spec["result"]), proc, "ready")
            before, at = sum(sizes), now()
            for gap, key in SCENARIOS[scenario]:
                at += gap
                time.sleep(max(0, (at - now()) / 1000))
                os.write(master, key)
            time.sleep(0.8)
            total = sum(sizes) - before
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
        raise RuntimeError(out["error"])
    return dict(out, bytes=total)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--ibl", default=os.path.expanduser("~/.local/share/nvim/lazy/indent-blankline.nvim"))
    p.add_argument("--runs", type=int, default=3)
    args = p.parse_args()
    print("Input | Guides | CPU ms (range) | Bytes | Rows drawn | Frames | Late frames | Missing guides")
    print("---|---|---:|---:|---:|---:|---:|---:")
    for scenario in SCENARIOS:
        runs = {v: [] for v in VARIANTS}
        for i in range(args.runs):
            for variant in VARIANTS[:: -1 if i % 2 else 1]:
                runs[variant].append(sample(scenario, variant, args.ibl, False))
        for variant in VARIANTS:
            # Checking the screen costs time, so misses come from a run of their own.
            miss = sample(scenario, variant, args.ibl, True) if variant != "none" else None
            cpu = [r["cpu"] for r in runs[variant]]
            med = {k: statistics.median(r[k] for r in runs[variant]) for k in ("bytes", "rows", "frames")}
            print(f"{scenario} | {variant} | {statistics.median(cpu):.0f} ({min(cpu):.0f}-{max(cpu):.0f}) | "
                  f"{med['bytes']:.0f} | {med['rows']:.0f} | {med['frames']:.0f} | "
                  + (f"{miss['late']}/{miss['frames']} | {miss['wrong']}" if miss else "- | -"), flush=True)


if __name__ == "__main__":
    main()
