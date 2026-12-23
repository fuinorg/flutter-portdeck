#!/bin/bash
# Checks on a Mac what the prototype relies on, after macos/build.sh with the same Flutter:
#   every module runs its own code, one without a view answers, and, with `input`, real mouse and keyboard.
# `plain` is the counter-check: with Flutter's public interface alone every module must run the host's code.
# usage: bash macos/check/check.sh [modules|plain|input]
set -euo pipefail
cd "$(dirname "$0")/../.."; S=$PWD; O=$S/out; W=$S/work
mode=${1:-modules}
[ -d "$O/host.app" ] || { echo "run macos/build.sh first" >&2; exit 1; }
probe() { # role
  local p=$W/check-probe to=$W/check-$1
  [ -d "$p/macos" ] || flutter create --platforms=macos --project-name poc_probe --org org.example.poc "$p" >/dev/null
  rm -rf "$p/test" "$to"; mkdir -p "$to"; cp "$S/macos/check/probe.dart" "$p/lib/main.dart"
  (cd "$p" && flutter pub get >/dev/null && flutter assemble --no-version-check --output="$to" \
    -dTargetPlatform=darwin -dDarwinArchs=arm64 -dTargetFile=lib/main.dart -dBuildMode=release -dTreeShakeIcons=true \
    --DartDefines="$(printf 'ROLE=%s' "$1" | base64)" release_macos_bundle_flutter_assets >/dev/null)
}
probe host; probe module
rm -rf "$W/check.app" "$W/probe"
ditto "$O/host.app" "$W/check.app"; rm -rf "$W/check.app/Contents/Frameworks/App.framework"
ditto "$W/check-host/App.framework" "$W/check.app/Contents/Frameworks/App.framework"
codesign --force --sign - "$W/check.app/Contents/Frameworks/App.framework" 2>/dev/null
codesign --force --sign - "$W/check.app" 2>/dev/null
mkdir -p "$W/probe"
ditto "$W/check-module/App.framework" "$W/probe/App.framework"
codesign --force --sign - "$W/probe/App.framework" 2>/dev/null
cp "$O/modules/form/module.dylib" "$W/probe/"

log=$W/check.log; rm -f "$log"
case $mode in
  modules) load=$W/probe,$W/probe:headless,$O/modules/form,$O/modules/feed,$O/modules/tasks,$O/modules/feed:headless ;;
  plain) export POC_CODE=plain; load=$W/probe,$O/modules/form ;;
  input) load=$W/probe; xcrun swiftc -O "$S/macos/check/input.swift" -o "$W/input" ;;
  *) echo "usage: check.sh [modules|plain|input]" >&2; exit 2 ;;
esac
POC_CHECK_LOG=$log POC_CHECK_LOAD=$load POC_LOG=$W/check.native.log "$W/check.app/Contents/MacOS/poc_host" & app=$!
trap 'kill "$app" 2>/dev/null || true' EXIT
for _ in $(seq 60); do grep -q "host loaded all" "$log" 2>/dev/null && break; sleep 0.5; done
if [ "$mode" = input ]; then
  act() { "$W/input" "$app" "$@"; sleep 0.4; echo "-- $*" >> "$log"; }
  # The host's page is the left half, the module's the right one; each has two fields, 80 high.
  # STEPS replaces the sequence: actions of input.swift, separated by semicolons.
  IFS=';' read -ra steps <<<"${STEPS:-click 300 40;type a;click 940 40;type b;click 300 40;type c;click 940 120;type d;tab;type e}"
  for step in "${steps[@]}"; do
    # shellcheck disable=SC2086
    act $step
  done
fi
cat "$log"
