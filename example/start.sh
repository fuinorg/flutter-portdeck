#!/bin/bash
# Starts the example that build.sh built.
set -euo pipefail
app=$(cd "$(dirname "$0")" && pwd)/build/app/Workshop.app
[ -d "$app" ] || { echo "Build it first: bash example/build.sh" >&2; exit 1; }
open -n "$app"
