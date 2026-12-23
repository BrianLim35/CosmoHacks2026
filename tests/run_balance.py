"""Seeded strategy comparison for the fictional semester (tests/balance.lua).

Usage, from the repository root:
    python tests/run_balance.py [first_seed] [last_seed]

Every scenario plays the same seeds (same hidden effort and event rolls until
choices diverge) through the public story API. Prints one line per scenario:
mean and range of the overall score, work finished on time, missed deadlines
and commitments, contingency planned and used, stress, late nights, study
outside the timetable, events, then the mean of each metric that was scored.
"""
import pathlib
import sys

from lupa import lua51

ROOT = pathlib.Path(__file__).resolve().parent.parent


def main() -> int:
    first = int(sys.argv[1]) if len(sys.argv) > 1 else 1
    last = int(sys.argv[2]) if len(sys.argv) > 2 else 100
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(f'package.path = "{ROOT.as_posix()}/?.lua;" .. package.path')
    report = lua.execute(r'''
      local first, last = ...
      local balance = require "tests.balance"
      local rows = balance.sweep(first, last)
      local ids = { "estimation", "coverage", "adherence", "completion", "commitments", "contingency", "sustainability", "unexpected" }
      local out = { string.format("%-32s %5s %9s %7s %6s %6s %11s %6s %5s %7s %5s  %s", "scenario", "mean", "range",
        "ontime", "missed", "m.com", "cont p/u", "stress", "late", "unplan", "ev", "est cov adh cmp com cnt sus unx") }
      for _, r in ipairs(rows) do
        local ms = {}
        for _, id in ipairs(ids) do
          local m = r.metric[id]
          ms[#ms + 1] = m.n > 0 and string.format("%3d", math.floor(m.sum / m.n + 0.5)) or "n/a"
        end
        out[#out + 1] = string.format("%-32s %5.1f %4d-%-4d %6.0f%% %6.2f %6.2f %5.0f/%-5.0f %6.1f %5.2f %6.0f %5.2f  %s",
          r.name, r.mean, r.min, r.max, 100 * r.on_time / r.tasks, r.missed / r.n, r.missed_c / r.n,
          r.bplanned / r.n, r.bused / r.n, r.stress / r.n, r.late / r.n, r.unplanned / r.n, r.events / r.n,
          table.concat(ms, " "))
      end
      return table.concat(out, "\n")
    ''', first, last)
    print(f"seeds {first}-{last}")
    print(report)
    return 0


if __name__ == "__main__":
    sys.exit(main())
