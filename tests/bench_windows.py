"""One isolated NVIM TUI per variant, geometry, rate and round."""
import argparse, json, os, subprocess, tempfile, threading
from bench import ROOT, open_pty


def run(**spec):
    with tempfile.TemporaryDirectory() as d:
        result = d + "/result"
        env = {k: v for k, v in os.environ.items()
               if not k.startswith(("NVIM", "VIM", "TMUX", "TERM_PROGRAM"))}
        env.update({f"XDG_{key}_HOME": d + "/" + key for key in ("CONFIG", "DATA", "STATE", "CACHE")})
        env.update(TERM="xterm-256color", WINDOW_BENCH=json.dumps(dict(spec, result=result)))
        master, slave = open_pty(50, spec["columns"])

        def drain():
            try:
                while os.read(master, 65536):
                    pass
            except OSError:
                pass

        reader = threading.Thread(target=drain, daemon=True)
        reader.start()
        try:
            subprocess.run(["nvim", "-u", "NONE", "-i", "NONE", "-n", "+luafile tests/bench_windows.lua"],
                           cwd=ROOT, env=env, stdin=slave, stdout=slave, stderr=slave,
                           check=True, timeout=15 + 4 * spec["count"])
            with open(result) as f:
                data = json.load(f)
        finally:
            os.close(slave)
            os.close(master)
            reader.join(1)
        if "error" in data:
            raise RuntimeError(data["error"])
        return dict(spec, **data)


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--windows", nargs=3, type=os.path.abspath, metavar=("WINDOWS", "ANIMATION", "MIDDLECLASS"))
    p.add_argument("--label", default="candidate")
    p.add_argument("--rounds", type=int, default=2)
    p.add_argument("--count", type=int, default=2)
    p.add_argument("--geo", nargs="+", choices=["two", "four", "ten", "fixed", "excluded", "interrupt"],
                   default=["two", "four", "ten"])
    p.add_argument("--fps", nargs="+", type=int, default=[30, 60])
    args = p.parse_args()
    variants = [(args.label, [ROOT])]
    if args.windows:
        variants.append(("windows", args.windows))
    for i in range(args.rounds):
        for fps in args.fps:
            for geo in args.geo:
                for variant, paths in variants[::1 if i % 2 == 0 else -1]:
                    print(json.dumps(run(round=i, variant=variant, paths=paths, geo=geo,
                                         columns=220 if geo == "ten" else 120, fps=fps,
                                         count=args.count)), flush=True)
