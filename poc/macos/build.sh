#!/bin/bash
# Builds the prototype on a Mac with Apple silicon into ../out. Needs Flutter, Apple's command line tools and Rust.
# Without Xcode: `flutter assemble` makes each App.framework, clang makes the host and the module library.
# usage: bash macos/build.sh
set -euo pipefail
cd "$(dirname "$0")/.."; S=$PWD; O=$S/out; W=$S/work
export MACOSX_DEPLOYMENT_TARGET=12.0
for tool in clang++ dsymutil strip lipo codesign; do
  xcrun --find "$tool" >/dev/null || { echo "missing: $tool, see xcode-select --install" >&2; exit 1; }
done
flutter precache --macos >/dev/null
rm -rf "$O"; mkdir -p "$O/modules" "$O/exchange" "$W"
sign() { codesign --force --sign - "$1"; }
app() { # name version: App.framework and FlutterMacOS.framework into work/name-version
  local p=$W/$1 to=$W/$1-$2
  [ -d "$p/macos" ] || flutter create --platforms=macos --project-name "poc_$1" --org org.example.poc "$p" >/dev/null
  rm -rf "$p/test" "$to"; mkdir -p "$to"; cp "$S/$1"/lib/*.dart "$p/lib/"
  (cd "$p" && flutter pub get >/dev/null && flutter assemble --no-version-check --output="$to" \
    -dTargetPlatform=darwin -dDarwinArchs=arm64 -dTargetFile=lib/main.dart -dBuildMode=release -dTreeShakeIcons=true \
    --DartDefines="$(printf 'VERSION=%s' "$2" | base64)" release_macos_bundle_flutter_assets)
}
native() { # output source option...: against the FlutterMacOS.framework of the host
  local to=$1; shift
  xcrun clang++ -arch arm64 -std=c++17 -O2 -Wall -fobjc-arc -fvisibility=hidden -I"$S/api" "$@" -o "$to" \
    -F"$W/host-1" -framework FlutterMacOS -framework Cocoa -framework QuartzCore \
    -Wl,-rpath,@executable_path/../Frameworks
}
module() { # name shown-name version output-dir
  app "$1" "$3"; local d=$4/$1
  mkdir -p "$d"
  ditto "$W/$1-$3/App.framework" "$d/App.framework"; sign "$d/App.framework"
  cp "$W/module.dylib" "$d/"; cp "$S/icons/$1.png" "$d/icon.png"
  printf '{"id": "%s", "name": "%s", "icon": "icon.png", "library": "module.dylib"}\n' "$1" "$2" > "$d/module.json"
}
app host 1
c=$O/host.app/Contents; mkdir -p "$c/MacOS" "$c/Frameworks"
native "$c/MacOS/poc_host" "$S/macos/main.mm"
native "$W/module.dylib" "$S/macos/module_shell.mm" -dynamiclib -install_name @rpath/module.dylib
sign "$W/module.dylib"
cp "$S/macos/Info.plist" "$c/"
for each in FlutterMacOS App; do
  ditto "$W/host-1/$each.framework" "$c/Frameworks/$each.framework"; sign "$c/Frameworks/$each.framework"
done
sign "$O/host.app"
module form Form 1 "$O/modules"; module form Form 2 "$O/exchange"
module feed "Service feed" 1 "$O/modules"
module tasks "Tasks (Rust)" 1 "$O/modules"
cargo build --release --locked --manifest-path "$S/tasks/backend/Cargo.toml" --target-dir "$W/tasks-backend"
cp "$W/tasks-backend/release/libtasks_backend.dylib" "$O/modules/tasks/"; sign "$O/modules/tasks/libtasks_backend.dylib"
dart compile exe "$S/service/feed_service.dart" -o "$O/feed-service"
cp "$S/macos/start.command" "$O/"; chmod +x "$O/start.command"
echo "Done. Start it with a double click on $O/start.command"
