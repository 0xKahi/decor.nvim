import os, pty, fcntl, termios, struct, tempfile, subprocess, threading, json, statistics

def run(name, rows, ui):
    with tempfile.TemporaryDirectory() as d:
        path = d + "/result"
        env = dict(os.environ, RESULT=path, BASE=name, ROWS=str(rows), TERM="xterm-256color")
        cmd = ["nvim", "-u", "NONE", "-i", "NONE", "-n", "+luafile tests/bench.lua"]
        master, slave = pty.openpty()
        fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", rows, 220, 0, 0))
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
            subprocess.run(cmd, env=env, stdin=slave, stdout=slave, stderr=slave, timeout=6, check=True)
            with open(path) as f:
                return json.load(f)
        finally:
            os.close(slave)
            os.close(master)
            reader.join(1)

for ui in (False, True):
    for rows in (24, 50, 100):
        for name in ("old", "new"):
            samples = [run(name, rows, ui) for _ in range(int(os.getenv("RUNS", 3)))]
            print("ui" if ui else "headless", rows, name,
                  {k: round(statistics.median(s[k] for s in samples), 3) for k in samples[0]}, flush=True)
