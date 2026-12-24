"""Checks the release HTML5 build and packs it for a web host. Uploads nothing.

    bash scripts/build_html5.sh          # first, a release build
    python scripts/package_web.py        # dist/TheOpportunityAtlas-web.zip
    python scripts/package_web.py serve  # plays the packed files locally, in a sub-folder

The ZIP has index.html at its root, as itch.io asks, and suits any static host.
Standard library only. See docs/web-release.md.
"""
import functools, http.server, pathlib, re, shutil, subprocess, sys, zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
BUILD = ROOT / "dist" / "html5" / "TheOpportunityAtlas"
OUT = ROOT / "dist" / "TheOpportunityAtlas-web.zip"
PORT = 8060


def check(build):
    """Returns the files to pack, or stops with the reason the build is not fit to publish."""
    index = build / "index.html"
    if not index.is_file():
        sys.exit("No build found. Run: bash scripts/build_html5.sh")
    files = sorted(p for p in build.rglob("*") if p.is_file())
    names = {p.relative_to(build).as_posix() for p in files}
    html = index.read_text(encoding="utf-8")
    problems = []
    for ref in re.findall(r'(?:src|href)="([^"#]+)"', html):
        if ref.startswith(("http://", "https://", "data:")):
            continue
        if ref.startswith("/"):
            problems.append(f"absolute path (breaks in a sub-folder): {ref}")
        elif ref not in names:
            problems.append(f"missing file, or different capitals: {ref}")
    if not any(n.endswith(".wasm") for n in names):
        problems.append("no .wasm engine file")
    if any(n.endswith((".symbols", ".map")) for n in names):
        problems.append("debug files present: build with VARIANT=release")
    # limits itch.io documents for HTML games
    if len(files) > 1000 or max(p.stat().st_size for p in files) > 200 * 2**20:
        problems.append("over itch.io's limits of 1000 files or 200 MB a file")
    if problems:
        sys.exit("Not packed:\n- " + "\n- ".join(problems))
    return files


def pack():
    files = check(BUILD)
    commit = subprocess.run(["git", "describe", "--always", "--dirty"], cwd=ROOT, capture_output=True, text=True).stdout.strip()
    with zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for p in files:
            z.write(p, p.relative_to(BUILD).as_posix())
        z.writestr("version.txt", f"The Opportunity Atlas, built from {commit or 'unknown'}\n")
    size = sum(p.stat().st_size for p in files)
    print(f"{OUT.relative_to(ROOT)}: {len(files) + 1} files, {size / 2**20:.1f} MB, {OUT.stat().st_size / 2**20:.1f} MB zipped, from {commit}")


class Handler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {**http.server.SimpleHTTPRequestHandler.extensions_map, ".wasm": "application/wasm"}

    def end_headers(self):
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()


def serve():
    if not OUT.is_file():
        pack()
    site = ROOT / "dist" / "web-test"
    shutil.rmtree(site, ignore_errors=True)
    with zipfile.ZipFile(OUT) as z:
        z.extractall(site / "game")  # a sub-folder, as on GitHub Pages
    print(f"Play at http://127.0.0.1:{PORT}/game/  (Ctrl+C stops it)")
    http.server.ThreadingHTTPServer(("127.0.0.1", PORT), functools.partial(Handler, directory=site)).serve_forever()


if __name__ == "__main__":
    if "serve" in sys.argv[1:]:
        serve()
    else:
        pack()
