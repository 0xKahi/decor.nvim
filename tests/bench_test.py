"""Checks of bench.py's analysis on synthetic samples: python3 tests/bench_test.py"""

import json, os, sys, tempfile, unittest

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench

SCROLL, START = 25, {"top": 975, "lnum": 1000}


def frame(t, tap):
    """View after `tap` half pages up (fractions are mid-motion)."""
    return {"t": t, **{k: v - round(tap * SCROLL) for k, v in START.items()}}


def sample(frames, scenario="taps", taps=3, **extra):
    s = dict(
        case="lua", scenario=scenario, variant="candidate", start=START, frames=frames,
        final={**(frames[-1] if frames else START), "col": 0},
        sends=[i * 300 for i in range(taps)], chunks=[(f["t"], 10) for f in frames],
        height=2 * SCROLL, line_count=2000, modified=False, end_ms=5000, quiet_before_ms=400,
        cpu_ms=1, timers_open=0, timers_active=0,
    )
    s.update(extra)
    s["metrics"] = bench.metrics(s)
    return s


# Three taps, each a two-frame motion that finishes well before the next input.
CLEAN = [frame(10, 0.5), frame(250, 1), frame(312, 1.5), frame(550, 2), frame(608, 2.5), frame(850, 3)]


class Bursts(unittest.TestCase):
    def check_metrics(self, s, **expected):
        self.assertEqual({k: s["metrics"][k] for k in expected}, expected)

    def test_clean(self):
        self.check_metrics(
            sample(CLEAN), empty_bursts=0, ambiguous_bursts=0,
            response_max_ms=12, idle_max_ms=62, gap_max_ms=242,
        )

    def test_missing(self):
        # The second input draws nothing; the third starts from where the first ended.
        s = sample([*CLEAN[:2], frame(608, 1.5), frame(850, 2)])
        self.check_metrics(s, empty_bursts=1, ambiguous_bursts=1, response_max_ms=10, idle_max_ms=None)

    def test_overrun(self):
        # The first motion is still running when the second input arrives.
        frames = [frame(10, 0.5), frame(305, 1), frame(330, 1.5), frame(550, 2), *CLEAN[4:]]
        self.check_metrics(
            sample(frames), empty_bursts=0, ambiguous_bursts=1,
            response_max_ms=10, idle_max_ms=58,  # not 5 ms response or 295 ms idle
        )

    def test_report_flags_and_recomputes_old_metrics(self):
        bad = sample([*CLEAN[:2], frame(608, 1.5), frame(850, 2)])
        del bad["metrics"]["empty_bursts"], bad["metrics"]["ambiguous_bursts"]
        bad["metrics"]["idle_max_ms"] = 358
        with tempfile.TemporaryDirectory() as d:
            path = d + "/raw.jsonl"
            with open(path, "w") as f:
                for s in (sample(CLEAN), sample(CLEAN), bad):
                    f.write(json.dumps(s) + "\n")
            text = bench.report([path])
        self.assertIn("Empty or ambiguous bursts (candidate)", text)
        lines = text.splitlines()
        at = next(i for i, line in enumerate(lines) if line.startswith("Variant"))
        header, row = lines[at].split(" | "), lines[at + 2].split(" | ")
        self.assertEqual(row[header.index("Empty bursts")], "1")
        self.assertEqual(row[header.index("Ambiguous bursts")], "1")


class Endpoints(unittest.TestCase):
    def test_taps(self):
        full = [frame(10 + i * 300, i + 1) for i in range(10)]
        for variant in bench.VARIANTS:
            bench.check(sample(full, taps=10, variant=variant), SCROLL)
            short = [*full[:-1], frame(2710, 9.5)]
            with self.assertRaises(AssertionError):
                bench.check(sample(short, taps=10, variant=variant), SCROLL)
        # Too little buffer above the start: travel cannot be required.
        start = {"top": 100, "lnum": 125}
        frames = [{"t": 10, "top": 1, "lnum": 1}]
        bench.check(sample(frames, taps=1, start=start), SCROLL)

    def test_top(self):
        def top(rows, **extra):
            frames = [{"t": 10, "top": 1 + rows, "lnum": 34}]
            return sample(frames, "top", 1, start={"top": 1, "lnum": 1}, **extra)

        for case in ("lua", "colors"):
            bench.check(top(25, case=case), SCROLL)
            with self.assertRaises(AssertionError):
                bench.check(top(24, case=case), SCROLL)
        bench.check(top(10, case="colors", line_count=60), SCROLL)


if __name__ == "__main__":
    unittest.main()
