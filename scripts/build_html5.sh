#!/usr/bin/env bash
# Builds the HTML5 bundle into dist/html5/ with Defold's command-line builder (bob).
# Pinned: Defold 1.14.2 (sha1 6e41e89fcfe6b560631b4387edbe3740c398f73c), which needs JDK 25.
# bob.jar: https://github.com/defold/defold/releases/tag/1.14.2
# Override paths with BOB=/path/to/bob.jar JAVA=/path/to/java; VARIANT=debug for a debug build.
set -euo pipefail
cd "$(dirname "$0")/.."
BOB="${BOB:-../.tools/bob-1.14.2.jar}"
JAVA="${JAVA:-java}"
VARIANT="${VARIANT:-release}"
"$JAVA" -jar "$BOB" --platform wasm-web --architectures wasm-web --variant "$VARIANT" \
  --bundle-output dist/html5 resolve distclean build bundle
echo "Built dist/html5/ (serve it over HTTP, e.g. python -m http.server -d \"dist/html5/<project title>\")"
