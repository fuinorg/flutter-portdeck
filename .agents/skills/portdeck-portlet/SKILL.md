---
name: portdeck-portlet
description: How to make or change a Portdeck portlet - its description portlet.json, menu, links, notifications, unsaved input, look, tests, and how to check, build and sign it. Use when working on a package that has a portlet.json or depends on portdeck_api.
---

# portdeck-portlet

A portlet is a Flutter package an app made with Portdeck loads while it runs. The full text is
[Making a portlet](https://github.com/fuinorg/flutter-portdeck/blob/main/doc/portlets.md); look up each field and message there, never guess
one. [orders](https://github.com/fuinorg/flutter-portdeck/tree/main/example/orders) and
[machines](https://github.com/fuinorg/flutter-portdeck/tree/main/example/machines) are two whole portlets to copy from.

## Steps

1. **Use the version of Flutter the app is built with**, exactly. Another one, and the app leaves the portlet out.
2. **Make a Flutter package** with `flutter create --template=package <name>`, without `macos/`, `linux/` and `windows/`, and delete
   its sample code and test. Its `pubspec.yaml` has `uses-material-design: true`, names `portlet.json` under `assets`, and depends
   on `portdeck_api`. `portdeck_test_portal` stands under `dev_dependencies`.
3. **Write `portlet.json`**: `id`, `name`, `version`, `"api": 1`, `opens` and `menu`. The main item of the menu needs an `icon` and
   an address in `opens`. One that notifies on its own, or shows a number in the menu right away, needs `"start": "with-app"`.
   Notifications need their two types under `sends`, and their buttons one under `listens`, see
   [Tell the person something](https://github.com/fuinorg/flutter-portdeck/blob/main/doc/portlets.md#tell-the-person-something).
4. **Write `lib/main.dart`**: `main` calls `runPortlet(arguments, start)`, and `start` returns `PortalLook` above a `MaterialApp`.
   What the portlet needs from outside comes through the `PortalLink` that `start` gets.
5. **Show what `portal.shown` says**, follow its changes, and send a `PlaceMessage` with address and title for each page shown.
6. **Test it with the test portal**: `TestPortal` with a `Session` in a widget test, as in
   [orders_test.dart](https://github.com/fuinorg/flutter-portdeck/blob/main/example/orders/test/orders_test.dart), and
   `runTestPortal` to try it by hand.
   - `session.send(ShowMessage(address: …))` opens a page.
   - `session.send(ThemeMessage(values: const Look(dark: true, textSize: 2).values))` sets dark mode and the size of text.
   - `session.record` has all that was said, a notification as an event "heard by nobody here".
7. **Check, build and sign**:
   ```
   dart run portdeck_api:check
   dart run portdeck_api:build --key <private key>
   ```
   The result lies in `build/portdeck/<id>/<version>`. It runs on the system it was built on.
8. **Try it in a release build of the app**: copy it to `<id>/<version>` in one of the app's `folders`. A debug build loads no
   portlets. An urgent notification may appear on the desktop of the person at this computer, also if the app runs on a virtual
   screen; `dbus-run-session -- <app>` keeps it away on Linux.

`portdeck_api` and `portdeck_test_portal` are not on pub.dev yet. Until then both come from Git, at the same commit:

```yaml
dependencies:
  portdeck_api:
    git: { url: https://github.com/fuinorg/flutter-portdeck.git, path: packages/portdeck_api, ref: <commit> }
dev_dependencies:
  portdeck_test_portal:
    git: { url: https://github.com/fuinorg/flutter-portdeck.git, path: test_portal, ref: <commit> }
dependency_overrides:
  portdeck_api:
    git: { url: https://github.com/fuinorg/flutter-portdeck.git, path: packages/portdeck_api, ref: <commit> }
```

## Rules

- **Following a link never changes data.** What changes data is a button on the page.
- **A portlet depends on no other portlet and not on `portdeck`.** Portlets have only names in common: addresses and types of events.
- **Before a link to another portlet is shown, ask `portal.canOpen(kind)`**; if nobody opens it, show plain text.
- **The `id` never changes**, nor do the `id`s in the menu: data, selection and open items hang on them.
- **Each change that is handed out raises `version`** in `portlet.json`. A version that was handed out is never built again.
- **The private key lies outside of every repository** and never appears in a log or an answer. The person makes it, once, with
  `dart run portdeck_api:key <file>`, and keeps a copy. `<file>.pub` beside it is the public one, for the apps. Use a key of your
  own for trials.
- **No secret goes into an event**: every portlet can listen.
- **`urgency: high` is for what cannot wait**, since it also appears in the operating system. Send `Note.goneEvent` with the same
  `subject` as soon as the reason is gone.
- **Colors come from the theme, and no text has a fixed height.** The page works from a width of 390 points on, in dark mode and with
  large text.
- **Long work goes into an isolate**, and what must not be lost into a service outside the app: a portlet that blocks stops the whole
  window.
- **Whoever holds unsaved input sets `portal.unsaved`**, and answers soon.
- **`portal.data` is the only folder the portlet writes to.** Older and newer versions meet the same files there.

## Mistakes that are made often

| You see | Reason |
|---|---|
| icons are boxes | `uses-material-design: true` is missing in the portlet |
| the portlet is not in the menu | the settings of the app name it with the reason: a key it does not trust, another Flutter, a debug build, a changed file |
| a message or a notification does not arrive | its type is not under `sends`, or `source` is not the `id` of the portlet; the log of the app says so |
| entries do not show up below their item | `ItemsMessage` lacks the `values` of the `ListMessage` it answers |
| `open` does nothing | another portlet has the page; only the one that is shown can lead elsewhere |
| back leads to the wrong page, or a title is missing | no `PlaceMessage` was sent |
| a plugin does not work | plugins with native code do not work in a portlet |

`toolbar`, `belowMenu` and `context` of an app, and `actions`, `offers` and `needs` of a portlet, are checked but do nothing yet. Do
not build on them.

## Before you call it ready

`dart run portdeck_api:check`, the analyzer and the tests are green, and the signed build was seen in a release build of an app: its
page, its menu, each link, and each notification with its end. Say what was tried on which system, and what was not.
