#!/bin/bash
# Builds the prototype on Linux into ../out. Needs Flutter's desktop build tools for Linux (clang, GTK 3) and Rust.
# usage: bash linux/build.sh
set -euo pipefail
cd "$(dirname "$0")/.."; S=$PWD; O=$S/out; W=$S/work
F=$(flutter --version --machine | sed -n 's/.*"flutterRoot": *"\([^"]*\)".*/\1/p')
flutter precache --linux >/dev/null
case $(uname -m) in x86_64) A=x64;; aarch64) A=arm64;; *) echo "unknown processor $(uname -m)" >&2; exit 1;; esac
E=$F/bin/cache/artifacts/engine/linux-$A-release
rm -rf "$O"; mkdir -p "$O/modules" "$O/exchange" "$W"
app() { # name version
  local p=$W/$1
  [ -d "$p/linux" ] || flutter create --platforms=linux --project-name "poc_$1" --org org.example.poc "$p" >/dev/null
  rm -rf "$p/test"; cp "$S/$1"/lib/*.dart "$p/lib/"
  if [ "$1" = host ]; then cp "$S/linux/my_application.cc" "$S/api/module_api.h" "$p/linux/runner/"; fi
  (cd "$p" && flutter build linux --release --dart-define=VERSION="$2")
}
module() { # name shown-name version output-dir
  app "$1" "$3"; local b=$W/$1/build/linux/$A/release/bundle d=$4/$1
  mkdir -p "$d/lib"
  cp "$b/lib/libapp.so" "$d/lib/"; cp -r "$b/data/flutter_assets" "$d/"; cp "$S/icons/$1.png" "$d/icon.png"
  clang++ -std=c++17 -O2 -Wall -shared -fPIC -fvisibility=hidden -I"$S/api" -I"$E" "$S/linux/module_shell.cc" \
    -o "$d/module.so" -L"$E" -lflutter_linux_gtk $(pkg-config --cflags --libs gtk+-3.0)
  printf '{"id": "%s", "name": "%s", "icon": "icon.png", "library": "module.so"}\n' "$1" "$2" > "$d/module.json"
}
(app host 1) & a=$!
(module form Form 1 "$O/modules"; module form Form 2 "$O/exchange") & b=$!
(module feed "Service feed" 1 "$O/modules") & c=$!
(module tasks "Tasks (Rust)" 1 "$O/modules"
  cargo build --release --locked --manifest-path "$S/tasks/backend/Cargo.toml" --target-dir "$W/tasks-backend"
  cp "$W/tasks-backend/release/libtasks_backend.so" "$O/modules/tasks/") & e=$!
dart compile exe "$S/service/feed_service.dart" -o "$O/feed-service" & d=$!
wait $a; wait $b; wait $c; wait $d; wait $e
cp -r "$W/host/build/linux/$A/release/bundle" "$O/host"; cp "$S/linux/start.sh" "$O/"
echo "Done. Start it with: bash $O/start.sh"
