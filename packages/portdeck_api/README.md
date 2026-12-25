# portdeck_api

For **portlets**: independent parts of a Flutter desktop app that are built, signed and updated on their own.
[Portdeck](https://github.com/fuinorg/flutter-portdeck) is the app around them: like a web portal, but for the desktop. This is the
only package of Portdeck a portlet depends on. It holds the messages between portal and portlet, and the commands that check, build
and sign a portlet.

An app that shows portlets uses [portdeck](https://pub.dev/packages/portdeck).

## A portlet

A portlet is a Flutter package without a folder `macos/`, `linux/` or `windows/`. Beside `pubspec.yaml`, which needs
`uses-material-design: true`, lies its description, `portlet.json`:

```json
{
  "id": "org.example.greeting",
  "name": "Greeting",
  "version": "1.0.0",
  "api": 1,
  "menu": { "id": "greeting", "label": "Greeting", "icon": "waving_hand", "opens": "greeting:all" },
  "opens": [ { "address": "greeting", "view": "page" } ]
}
```

`lib/main.dart` starts it, and `PortalLook` gives it the look of the app. A portlet with more than one page also says which one it
shows, with a `PlaceMessage`:

```dart
import 'package:flutter/material.dart';
import 'package:portdeck_api/portlet.dart';

void main(List<String> arguments) => runPortlet(
  arguments,
  (portal) => PortalLook(
    look: portal.look,
    builder: (context, theme) => MaterialApp(
      theme: theme,
      home: const Scaffold(body: Center(child: Text('Hello from a portlet'))),
    ),
  ),
);
```

The [example](https://github.com/fuinorg/flutter-portdeck/blob/main/example/README.md) shows two portlets with menus, links between them and notifications.

## Check, build and sign

```
dart run portdeck_api:key ~/keys/my-portlets.key            # once; the file is private, so keep it outside of any repository
dart run portdeck_api:check
dart run portdeck_api:build --key ~/keys/my-portlets.key    # into build/portdeck/<id>/<version>
```

A portlet is built for each system on that system: macOS on Apple silicon, Linux on x64, Windows on x64. An app starts only portlets
signed with a key it trusts, since a portlet has all rights of the person who runs the app.

## Links

**Following a link never changes data.** A link only shows something. Whatever changes data needs a press on a button on the page:
a link can stand in a notification or in the history, and a person follows it without expecting more. Nothing checks this; it is up
to you.

## What is urgent

A notification with `"urgency": "high"` also appears as one of the operating system, and a press on it leads to its entry in the
inbox. The inbox does this; a portlet only sets the urgency.

[Making a portlet](https://github.com/fuinorg/flutter-portdeck/blob/main/doc/portlets.md) explains each part: links, menu, notifications,
events, unsaved input, and an inbox of your own.

## Before you use it

- **Portlet and app must be built with the same version of Flutter**, in release mode. Portdeck depends on internal parts of
  Flutter and is checked with the version in [.fvmrc](https://github.com/fuinorg/flutter-portdeck/blob/main/.fvmrc).
- **Plugins with native code do not work in a portlet.**
- The limits of each system: [macOS](macos/README.md#limits), [Linux](linux/README.md#limits),
  [Windows](windows/README.md#limits).
