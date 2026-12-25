#!/bin/bash
# Builds the example: both portlets, each on its own, and the app. Needs a Mac with Apple silicon and Xcode, or Linux
# with what Flutter needs to build there; Flutter comes from fvm. The first time it also makes a key to sign the
# portlets with, outside of the repository.
# usage: bash example/build.sh [orders|machines|host]...     all three if none is named
set -euo pipefail
cd "$(dirname "$0")"; here=$PWD; to=${PORTDECK_BUILD:-$here/build/app}
. ../tool/system.sh
key=${PORTDECK_KEY:-$data_home/portdeck/example.key}
[ $# -gt 0 ] || set -- orders machines host
mkdir -p "$to/portlets" "$to/keys"

(cd host && fvm flutter pub get >/dev/null)
[ -f "$key" ] || (cd host && fvm dart run portdeck_api:key "$key")
cp "$key.pub" "$to/keys/example.pub"

portlet() { # name
  (cd "$1" && fvm flutter pub get >/dev/null && fvm dart run portdeck_api:build --key "$key" --output "$to/portlets")
}
host() {
  cp host/portal.json host/icon.png "$to/"
  (cd host && fvm dart run portdeck:check "$to/portal.json" && fvm flutter build $system --release)
  rm -rf "$to/Workshop$app_suffix"
  copy "$(built host Release portdeck_example_host)" "$to/Workshop$app_suffix"
}
jobs=()
for each in "$@"; do
  case $each in
    host) host & ;;
    orders | machines) portlet "$each" & ;;
    *) echo "usage: bash example/build.sh [orders|machines|host]..." >&2; exit 2 ;;
  esac
  jobs+=($!)
done
for job in "${jobs[@]}"; do wait "$job"; done
echo "Built into $to. Start it with: bash example/start.sh"
