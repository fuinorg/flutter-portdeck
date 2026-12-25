#!/bin/bash
# Builds a probe portlet twice, as a team would, and loads both into a small app of its own. Ends with 1 on a fault.
# Needs what Flutter needs to build for Linux, and a screen; a small window shows for a moment. Flutter comes from fvm.
# usage: bash linux/check/check.sh
set -euo pipefail
cd "$(dirname "$0")"; here=$PWD; W=$here/work
case $(uname -m) in x86_64) A=x64 ;; aarch64) A=arm64 ;; *) echo "unknown processor $(uname -m)" >&2; exit 1 ;; esac
mkdir -p "$W"
prepare() { # name: a copy of the probe with its own name; it is the one of macOS
  local p=$W/$1; mkdir -p "$p/lib"
  for file in pubspec.yaml portlet.json lib/main.dart lib/host.dart; do sed "s/NAME/$1/g" "$here/../../macos/check/probe/$file" > "$p/$file"; done
  (cd "$p" && fvm flutter pub get >/dev/null)
}
prepare one; prepare two; prepare host
(cd "$W/one" && fvm dart run portdeck_api:build) & one=$!
(cd "$W/two" && fvm dart run portdeck_api:build) & two=$!
(cd "$W/host" && fvm flutter assemble --no-version-check --output=out -dTargetPlatform=linux-$A -dTargetFile=lib/host.dart \
  -dBuildMode=release -dTreeShakeIcons=true release_bundle_linux-${A}_assets >/dev/null) & host=$!
wait $one; wait $two; wait $host

E=$W/host/linux/flutter/ephemeral; app=$W/app
rm -rf "$app"; mkdir -p "$app/data" "$app/lib"
clang() { clang++ -std=c++17 -Wall -I"$E" "$@" -L"$E" -lflutter_linux_gtk $(pkg-config --cflags --libs gtk+-3.0 epoxy); }
clang "$here/host.cc" -o "$app/check" -Wl,-rpath,'$ORIGIN/lib' -ldl & a=$!
clang -shared -fPIC -DPORTDECK_STARTS_AT='"unrealize"' "$here/../portlet_shell.cc" -o "$W/gone.so" & b=$!
wait $a; wait $b
cp "$E/libflutter_linux_gtk.so" "$W/host/out/lib/libapp.so" "$app/lib/"
cp -R "$E/icudtl.dat" "$W/host/out/flutter_assets" "$app/data/"
p() { echo "$W/$1/build/portdeck/org.example.probe_$1/1.0.0"; }
# One whose code is none.
rm -rf "$W/broken"; cp -R "$(p one)" "$W/broken"; echo none > "$W/broken/lib/libapp.so"
# Not through the input method of the person.
GTK_IM_MODULE=gtk-im-context-simple "$app/check" "$(p one)" "$(p two)" "$W/gone.so" "$W/broken"
