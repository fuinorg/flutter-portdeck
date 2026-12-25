#!/bin/bash
# Checks that the three packages can be published in one version, and prints what is new in it. Changes and sends nothing.
# usage: bash tool/release.sh 1.2.3
set -euo pipefail
cd "$(dirname "$0")/.."
version=${1:-}
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "usage: bash tool/release.sh 1.2.3" >&2; exit 2; }
fault() { echo "FAULT $1" >&2; exit 1; }
for package in packages/portdeck_api packages/portdeck test_portal; do
  grep -qxF "version: $version" "$package/pubspec.yaml" || fault "$package/pubspec.yaml has another version than $version"
  if [ "$package" != packages/portdeck_api ]; then
    grep -qxF "  portdeck_api: ^$version" "$package/pubspec.yaml" || fault "$package/pubspec.yaml does not ask for portdeck_api ^$version"
  fi
  news=$(awk -v head="## $version" '/^## /{on = $0 == head; next} on' "$package/CHANGELOG.md" | sed '/./,$!d')
  [ -n "$news" ] || fault "$package/CHANGELOG.md says nothing about $version"
  name=$(sed -n 's/^name: //p' "$package/pubspec.yaml")
  printf '## [%s](https://pub.dev/packages/%s/versions/%s)\n\n%s\n\n' "$name" "$name" "$version" "$news"
done
