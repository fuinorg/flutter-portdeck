#!/bin/bash
# Starts the example that build.sh built.
set -euo pipefail
cd "$(dirname "$0")"
. ../tool/system.sh
app=$PWD/build/app/Workshop$app_suffix
[ -d "$app" ] || { echo "Build it first: bash example/build.sh" >&2; exit 1; }
launch "$app" portdeck_example_host
