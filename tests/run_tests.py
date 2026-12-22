"""Run the headless Lua tests (tests/*_test.lua) outside the Defold engine.

Usage, from the repository root:
    python -m pip install -r tests/requirements.txt
    python tests/run_tests.py

Each test file runs under Lua 5.1 (the language Defold's HTML5 build uses) and
LuaJIT 2.1 (Defold's native builds), so behaviour that differs between Lua
versions shows up here first. Only pure Lua modules are tested; engine APIs
(gui, go, msg, sys) are not available.
"""
import importlib
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
RUNTIMES = ("lupa.lua51", "lupa.luajit21")


def run_file(runtime_module: str, path: pathlib.Path) -> tuple[int, int, list[str]]:
    lua = importlib.import_module(runtime_module).LuaRuntime(unpack_returned_tuples=True)
    lua.execute(f'package.path = "{ROOT.as_posix()}/?.lua;" .. package.path')
    result = lua.execute(path.read_text(encoding="utf-8"))
    failures = [str(f) for f in result.failures.values()]
    return result.passed, result.total, failures


def main() -> int:
    files = sorted((ROOT / "tests").glob("*_test.lua"))
    if not files:
        print("No tests found.")
        return 1
    exit_code = 0
    for runtime_module in RUNTIMES:
        for path in files:
            passed, total, failures = run_file(runtime_module, path)
            status = "ok" if not failures else "FAILED"
            print(f"[{runtime_module}] {path.name}: {passed}/{total} {status}")
            for failure in failures:
                print(f"  - {failure}")
            if failures:
                exit_code = 1
    return exit_code


if __name__ == "__main__":
    sys.exit(main())
