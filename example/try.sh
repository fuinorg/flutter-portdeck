#!/bin/bash
# Runs one portlet of the example alone in the test portal, without the app and without the other portlet.
# usage: bash example/try.sh orders|machines
set -euo pipefail
cd "$(dirname "$0")"; name=${1:-}
. ../tool/system.sh
case $name in orders) start=startOrders ;; machines) start=startMachines ;; *) echo "usage: bash example/try.sh orders|machines" >&2; exit 2 ;; esac
app=build/try/$name
[ -d "$app/$system" ] || fvm flutter create --platforms=$system --org org.example --project-name "try_$name" "$app" >/dev/null
rm -rf "$app/test"
cat > "$app/pubspec.yaml" <<YAML
name: try_$name
publish_to: none
environment:
  sdk: ^3.13.0
dependencies:
  flutter:
    sdk: flutter
  portdeck_api:
    path: ../../../../packages/portdeck_api
  portdeck_test_portal:
    path: ../../../../test_portal
  portdeck_example_$name:
    path: ../../../$name
dependency_overrides:
  portdeck_api:
    path: ../../../../packages/portdeck_api
flutter:
  uses-material-design: true
YAML
cat > "$app/lib/main.dart" <<DART
import 'package:flutter/widgets.dart';
import 'package:portdeck_api/portlet.dart';
import 'package:portdeck_example_$name/$name.dart';
import 'package:portdeck_test_portal/test_portal.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runTestPortal(await BuiltInPortlet.fromAsset('packages/portdeck_example_$name/portlet.json', $start));
}
DART
cd "$app"
fvm flutter build $system --debug
launch "$(built "$PWD" Debug "try_$name")" "try_$name"
