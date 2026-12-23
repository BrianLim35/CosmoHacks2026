"""Large matched comparison of ways to play a semester (tests/strategies.lua).

Usage, from the repository root:
    python tests/run_strategies.py [seeds] [--root DIR] [--csv FILE] [--only TEXT]

Every strategy plays seeds 1..N with the same mixture of circumstances. Prints
the mean, median, spread and the usual facts per strategy. --root loads
story/ from another checkout, so an older version can be measured with the
same strategies; --csv keeps one row per semester.
"""
import argparse
import multiprocessing
import os
import pathlib
import statistics
import sys

HERE = pathlib.Path(__file__).resolve().parent.parent
CHUNK = 50


def full_speed():
    """Windows slows background programs down; ask it not to."""
    if sys.platform != "win32":
        return
    import ctypes
    state = (ctypes.c_ulong * 3)(1, 1, 0)
    ctypes.windll.kernel32.SetProcessInformation(ctypes.c_void_p(-1), 4, ctypes.byref(state), ctypes.sizeof(state))


def runtime(root):
    from lupa import lua51
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(f'package.path = "{pathlib.Path(root).as_posix()}/?.lua;{HERE.as_posix()}/?.lua"')
    return lua


def work(job):
    full_speed()
    root, index, first, last = job
    lua = runtime(root)
    rows = lua.execute("""
      local index, first, last = ...
      local S = require "tests.strategies"
      local out = {}
      for seed = first, last do out[#out + 1] = seed .. "," .. S.row(S.LIST[index], seed) end
      return table.concat(out, "\\n")""", index, first, last)
    return index, rows


def collect(seeds, root, only=""):
    lua = runtime(root)
    names, fields = lua.execute("""
      local S, n, f = require "tests.strategies", {}, {}
      for i, e in ipairs(S.LIST) do n[i] = e.id end
      for _, x in ipairs(S.FIELDS) do f[#f + 1] = x end
      for _, x in ipairs(S.METRICS) do f[#f + 1] = x end
      return table.concat(n, "|"), table.concat(f, ",")""")
    names, fields = names.split("|"), fields.split(",")
    jobs = [(str(root), i + 1, a, min(seeds, a + CHUNK - 1)) for i, n in enumerate(names) if only in n for a in range(1, seeds + 1, CHUNK)]
    data = {n: [] for n in names if only in n}
    with multiprocessing.Pool(max(1, (os.cpu_count() or 2) - 2)) as pool:
        for index, text in pool.imap(work, jobs):
            for line in text.split("\n"):
                values = line.split(",")
                row = {"seed": int(values[0])}
                for field, value in zip(fields, values[1:]):
                    row[field] = float(value) if value != "" else None
                data[names[index - 1]].append(row)
    return data, fields


def mean(rows, field):
    values = [r[field] for r in rows if r[field] is not None]
    return statistics.fmean(values) if values else float("nan")


def report(data):
    print(f"{'strategy':28} {'mean':>5} {'med':>4} {'sd':>4} {'p5':>3} {'p95':>3} {'min':>3} {'max':>3} {'ontime':>6} {'miss':>5} {'m.com':>5} "
          f"{'strs':>4} {'late':>4} {'rest':>4} {'unpl h':>6} {'cont p/u h':>10} {'lost m':>6} {'ev':>4} {'chc':>4} {'idle':>4}  est cov adh cmp com cnt sus unx")
    for name, rows in data.items():
        s = sorted(r["overall"] for r in rows)
        q = lambda p: s[min(len(s) - 1, int(p * len(s)))]
        parts = " ".join(f"{mean(rows, m):3.0f}" for m in
                         ("estimation", "coverage", "adherence", "completion", "commitments", "contingency", "sustainability", "unexpected"))
        g = lambda f: mean(rows, f)
        print(f"{name:28} {statistics.fmean(s):5.1f} {statistics.median(s):4.0f} {statistics.pstdev(s):4.1f} {q(.05):3.0f} {q(.95):3.0f} {s[0]:3.0f} {s[-1]:3.0f} "
              f"{100 * g('ontime'):5.0f}% {g('missed'):5.2f} {g('missedc'):5.2f} {g('stress'):4.1f} {g('late'):4.1f} {g('rest'):4.1f} {g('unplanned') / 60:6.1f} "
              f"{g('planned') / 60:5.1f}/{g('used') / 60:4.1f} {g('lost'):6.0f} {g('events'):4.1f} {g('choices'):4.1f} {g('idle'):4.1f}  {parts}")


def main():
    p = argparse.ArgumentParser()
    p.add_argument("seeds", nargs="?", type=int, default=200)
    p.add_argument("--root", default=str(HERE))
    p.add_argument("--csv")
    p.add_argument("--only", default="")
    a = p.parse_args()
    full_speed()
    data, fields = collect(a.seeds, a.root, a.only)
    print(f"seeds 1-{a.seeds}, story from {a.root if a.root != str(HERE) else 'this checkout'}")
    report(data)
    if a.csv:
        with open(a.csv, "w", newline="") as f:
            f.write("strategy,seed," + ",".join(fields) + "\n")
            for name, rows in data.items():
                for r in rows:
                    f.write(f'"{name}",{r["seed"]},' + ",".join("" if r[x] is None else f"{r[x]:g}" for x in fields) + "\n")


if __name__ == "__main__":
    main()
