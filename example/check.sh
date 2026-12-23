#!/bin/bash
# Builds the example into a folder of its own and lets the app check itself twice, with both portlets loaded. A window shows for
# some seconds. The key is made for this run alone. Ends with 1 on a fault.
# usage: bash example/check.sh
set -euo pipefail
cd "$(dirname "$0")"; here=$PWD; W=$here/build/check; H=$W/home
rm -rf "$H" "$W/data"; mkdir -p "$W/host" "$H"
secret=$(mktemp -d); trap 'rm -rf "$secret"' EXIT
PORTDECK_KEY=$secret/key PORTDECK_BUILD=$H bash build.sh orders machines
# The same app with another main and a runner that can click.
rsync -a --delete --exclude build --exclude .dart_tool --exclude ephemeral host/ "$W/host/"
sed -i '' 's#\.\./\.\./packages/#../../../../packages/#' "$W/host/pubspec.yaml"
cp ../packages/portdeck/check/AppDelegate.swift "$W/host/macos/Runner/"
(cd "$W/host" && fvm flutter build macos --release -t lib/check.dart)
cp host/portal.json host/icon.png "$H/"
app=$W/host/build/macos/Build/Products/Release/portdeck_example_host.app/Contents/MacOS/portdeck_example_host
for part in first again; do
  PORTDECK_HOME=$H PORTDECK_DATA=$W/data PORTDECK_CHECK=$part "$app" >/dev/null 2>&1 || echo "FAULT the app ended with $?" >> "$H/log"
done
cat "$H/log"
[ "$(grep -c '^All good' "$H/log")" = 2 ] && ! grep -q '^FAULT' "$H/log"
