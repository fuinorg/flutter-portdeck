#!/bin/bash
# Checks the format, analyzes and tests every package. Shows no window. Flutter comes from fvm. Ends with 1 on a fault.
# usage: bash tool/test.sh
set -uo pipefail
cd "$(dirname "$0")/.."
faults=0
for package in packages/portdeck_api packages/portdeck test_portal example/orders example/machines example/host; do
  echo "== $package"
  (
    cd "$package" && fvm flutter pub get >/dev/null &&
      git ls-files -z '*.dart' | xargs -0 fvm dart format --output=none --set-exit-if-changed &&
      fvm flutter analyze && fvm flutter test
  ) || { echo "FAULT $package"; faults=1; }
done
exit $faults
