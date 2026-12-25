#!/bin/bash
# Builds a probe portlet twice, as a team would, and loads both into a small app of its own. Ends with 1 on a fault.
# Needs Apple silicon, Apple's command line tools and a screen; a small window shows for a moment. Flutter comes from fvm.
# usage: bash macos/check/check.sh
set -euo pipefail
cd "$(dirname "$0")"; here=$PWD; W=$here/work
mkdir -p "$W"
prepare() { # name: a copy of the probe with its own name
  local p=$W/$1; mkdir -p "$p/lib"
  for file in pubspec.yaml portlet.json lib/main.dart lib/host.dart; do sed "s/NAME/$1/g" "$here/probe/$file" > "$p/$file"; done
  # The copy lies one folder further down than the probe does from the package, so the path stays as it is.
  (cd "$p" && fvm flutter pub get >/dev/null)
}
prepare one; prepare two; prepare host
(cd "$W/one" && fvm dart run portdeck_api:build) & one=$!
(cd "$W/two" && fvm dart run portdeck_api:build) & two=$!
(cd "$W/host" && fvm flutter assemble --no-version-check --output=out -dTargetPlatform=darwin -dDarwinArchs=arm64 \
  -dTargetFile=lib/host.dart -dBuildMode=release -dTreeShakeIcons=true release_macos_bundle_flutter_assets >/dev/null) & host=$!
wait $one; wait $two; wait $host

F=$W/host/out; c=$W/check.app/Contents
rm -rf "$W/check.app"; mkdir -p "$c/MacOS" "$c/Frameworks"
clang() { xcrun clang++ -arch arm64 -mmacosx-version-min=12.0 -std=c++17 -Wall -fobjc-arc -F"$F" \
  -framework FlutterMacOS -framework Cocoa -framework QuartzCore "$@"; }
clang "$here/host.mm" -o "$c/MacOS/check" -Wl,-rpath,@executable_path/../Frameworks & a=$!
clang -dynamiclib -DPORTDECK_SWITCHES='"switchesOfOld"' "$here/../portlet_shell.mm" -o "$W/gone.dylib" & b=$!
clang -dynamiclib -DPORTDECK_SWITCHES='"binaryMessenger"' "$here/../portlet_shell.mm" -o "$W/changed.dylib" & d=$!
wait $a; wait $b; wait $d
for each in App FlutterMacOS; do
  ditto "$F/$each.framework" "$c/Frameworks/$each.framework"
  codesign --force --sign - "$c/Frameworks/$each.framework" 2>/dev/null
done
printf '%s' '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleExecutable</key><string>check</string><key>CFBundleIdentifier</key><string>org.example.portdeck.check</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>' > "$c/Info.plist"
codesign --force --sign - "$W/check.app" 2>/dev/null
p() { echo "$W/$1/build/portdeck/org.example.probe_$1/1.0.0"; }
"$c/MacOS/check" "$(p one)" "$(p two)" "$W/gone.dylib" "$W/changed.dylib"
