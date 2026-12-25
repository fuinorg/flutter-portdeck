# portdeck_test_portal

Runs one [Portdeck](https://github.com/fuinorg/flutter-portdeck) portlet alone, without an app and without other portlets. It has a
button for each message the portal can send, and shows everything the portlet answers. For developing a portlet, and for its tests.

Add it under `dev_dependencies`, name `portlet.json` under `assets` in the `pubspec.yaml` of the portlet, and start the portlet with it:

```dart
import 'package:flutter/material.dart';
import 'package:portdeck_api/portlet.dart';
import 'package:portdeck_test_portal/test_portal.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runTestPortal(await BuiltInPortlet.fromAsset('portlet.json', startGreeting));
}

Widget startGreeting(PortalLink portal) => const Center(child: Text('Hello from a portlet'));
```

In a widget test, `TestPortal` with a `Session` does the same, see
[the tests of the example](https://github.com/fuinorg/flutter-portdeck/blob/main/example/orders/test/orders_test.dart).
