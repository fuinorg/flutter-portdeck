# portdeck

A **portal** for Flutter desktop apps on macOS, Linux and Windows. It loads independent parts, called *portlets*, while the app runs,
and gives them one window, one menu, one look, one list of notifications and links between them. Each portlet is built, signed and
updated on its own.

Whoever writes a portlet uses [`portdeck_api`](https://pub.dev/packages/portdeck_api) instead.

## The app

```dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:portdeck/portdeck.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final base = Directory('/opt/workshop');
  final checked = AppDefinition.check(File('${base.path}/portal.json').readAsStringSync());
  // Else `checked.faults` says what is wrong.
  final app = checked.value!;
  final data = Directory('${Platform.environment['HOME']}/.local/share/${app.id}');
  runApp(Portal(await PortalCore.open(app: app, base: base, data: data, builtIn: [inbox])));
}
```

`portal.json` lies in `base` and says who the app is, where its portlets lie, and whose it trusts:

```json
{
  "id": "org.example.workshop",
  "name": "Workshop",
  "version": "1.0.0",
  "icon": "icon.png",
  "start": "orders:all",
  "portlets": { "folders": ["portlets"], "trustedKeys": ["keys/example.pub"] },
  "theme": { "color": "#006a6a" },
  "menu": ["org.example.orders", "org.example.machines", "---", "org.fuin.portdeck.inbox"]
}
```

`dart run portdeck:check portal.json` checks it. The app needs `uses-material-design: true` in its `pubspec.yaml`, or its icons are
boxes. The [example](https://github.com/fuinorg/flutter-portdeck/blob/main/example/README.md) is a whole app with two portlets.

[Making an app](https://github.com/fuinorg/flutter-portdeck/blob/main/doc/apps.md) explains each field, updates, trust and what your
runner has to do. On Windows the runner needs [two lines](https://github.com/fuinorg/flutter-portdeck/blob/main/packages/portdeck_api/windows/README.md#the-app).

## Before you use it

- **App and portlets must be built with the same version of Flutter**, in release mode. Portdeck depends on internal parts of
  Flutter and is checked with the version in [`.fvmrc`](https://github.com/fuinorg/flutter-portdeck/blob/main/.fvmrc).
- **A portlet has all rights of the person who runs the app.** Trust a key only if you trust its owner.
- [What is proven, and what is not](https://github.com/fuinorg/flutter-portdeck/blob/main/doc/proven.md). On Linux and Windows no person has used it yet, only
  automatic checks.
