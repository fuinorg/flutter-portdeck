#!/bin/bash
# Builds three small portlets as teams would, and an app with the portal, and checks that the app finds, picks and loads them.
# Needs what Flutter needs to build for macOS or Linux, rsync and a screen; a window shows for some seconds.
# Flutter comes from fvm. Ends with 1 on a fault.
# usage: bash check/check.sh         build and check
#        bash check/check.sh keys    build and check the keyboard alone
#        bash check/check.sh play    build, then leave the app open to try by hand; `play again` and `keys again` do not build
set -euo pipefail
cd "$(dirname "$0")"; here=$PWD; W=$here/work; H=$W/home
. ../../../tool/system.sh
app=$(program "$(built "$W/host" Release portdeck_example_host)" portdeck_example_host)
fill() { # from to words...: copies text files and replaces the words in capitals
  local from=$1 to=$2; shift 2; mkdir -p "$to/lib"
  for file in $(cd "$from" && find . -type f); do sed "$@" "$from/$file" > "$to/$file"; done
}
portlet() { # name version version-of-the-package start
  fill probe "$W/$1_$2" -e "s/NAME/$1/g" -e "s/VERSION/$2/g" -e "s/GREETING/$3/g" -e "s/START/$4/g"
  (cd "$W/$1_$2" && fvm flutter pub get >/dev/null && fvm dart run portdeck_api:build --output "$H/portlets" 2>/dev/null)
}
sign() { (cd "$W/one_1.0.0" && fvm dart run portdeck_api:sign --key "$1" "${@:2}" >/dev/null); }
host() { # the example host with the check in place of its own code
  mkdir -p "$W/host/lib"
  rsync -a --delete --exclude build --exclude .dart_tool --exclude ephemeral --exclude lib --exclude pubspec.lock ../../../example/host/ "$W/host/"
  sed 's#\.\./\.\./packages/#../../../../#' ../../../example/host/pubspec.yaml > "$W/host/pubspec.yaml"
  printf '\ndependency_overrides:\n  portdeck_api:\n    path: ../../../../portdeck_api\n' >> "$W/host/pubspec.yaml"
  cp host.dart "$W/host/lib/main.dart"; add_input "$W/host"
  (cd "$W/host" && fvm flutter build $system --release)
}
run() { checked env PORTDECK_HOME="$H" PORTDECK_CHECK="$1" "$app" >/dev/null 2>&1; }

if [ "${2:-}" != again ]; then
  rm -rf "$H"; mkdir -p "$H/portlets"
  for v in 1.0.0 2.0.0; do fill greeting "$W/greeting_$v" "s/VERSION/$v/g"; done
  host > "$W/host.txt" 2>&1 & jobs=($!)
  portlet one 1.0.0 1.0.0 with-app > "$W/one1.txt" 2>&1 & jobs+=($!)
  portlet one 2.0.0 2.0.0 with-app > "$W/one2.txt" 2>&1 & jobs+=($!)
  portlet two 1.0.0 1.0.0 on-open > "$W/two.txt" 2>&1 & jobs+=($!)
  for job in "${jobs[@]}"; do wait "$job" || { tail -n 25 "$W"/*.txt; exit 1; }; done
  # One for another Flutter, and one whose library is none.
  mkdir -p "$H/portlets/org.example.two/2.0.0" "$H/portlets/org.example.broken/1.0.0"
  sed -e 's/"1.0.0"/"2.0.0"/' -e 's/"flutter": "[^"]*"/"flutter": "1.0.0"/' "$H/portlets/org.example.two/1.0.0/portlet.json" > "$H/portlets/org.example.two/2.0.0/portlet.json"
  sed -e 's/example\.two/example.broken/' -e 's/two:all/broken:all/' -e 's/"address": "two"/"address": "broken"/' "$H/portlets/org.example.two/1.0.0/portlet.json" > "$H/portlets/org.example.broken/1.0.0/portlet.json"
  for each in two/2.0.0 broken/1.0.0; do echo none > "$H/portlets/org.example.$each/$library"; done
  # An update for later, and one of a stranger.
  mkdir -p "$W/later"; rm -rf "$W/later/3.0.0"
  copy "$H/portlets/org.example.one/2.0.0" "$W/later/3.0.0"
  edit 's/"version": "2.0.0"/"version": "3.0.0"/' "$W/later/3.0.0/portlet.json"
  copy "$H/portlets/org.example.one/2.0.0" "$H/portlets/org.example.one/9.0.0"
  edit 's/"version": "2.0.0"/"version": "9.0.0"/' "$H/portlets/org.example.one/9.0.0/portlet.json"
  # The keys are made anew each time; the private ones never lie in the repository and are gone right after.
  secret=$(mktemp -d); trap 'rm -rf "$secret"' EXIT; mkdir -p "$H/keys"
  for who in maker stranger; do (cd "$W/one_1.0.0" && fvm dart run portdeck_api:key "$secret/$who" >/dev/null); done
  cp "$secret/maker.pub" "$H/keys/"
  sign "$secret/stranger" "$H/portlets/org.example.one/9.0.0"
  sign "$secret/maker" "$H"/portlets/org.example.one/[12].0.0 "$H"/portlets/org.example.two/* "$H"/portlets/org.example.broken/* "$W/later/3.0.0"
  rm -rf "$secret"
  printf '{"id": "org.example.check", "name": "Check", "version": "1.0.0", "menu": ["org.example.one", "org.example.two"], "portlets": {"folders": ["portlets"], "trustedKeys": ["keys/maker.pub"]}}' > "$H/portal.json"
fi
if [ "${1:-}" = play ]; then
  echo "The portlets are in $H/portlets"; PORTDECK_HOME=$H exec "$app"
fi
rm -f "$H/log"
if [ "${1:-}" = keys ]; then
  run keys; cat "$H/log"
  grep -q '^All good' "$H/log"; exit
fi
run first; run keys; run back
# An update: a new folder beside the others.
copy "$W/later/3.0.0" "$H/portlets/org.example.one/3.0.0"
run update
rm -rf "$H/portlets/org.example.one/3.0.0"
cat "$H/log"
[ "$(grep -c '^All good' "$H/log")" = 4 ]
