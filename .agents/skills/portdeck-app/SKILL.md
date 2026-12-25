---
name: portdeck-app
description: How to make or change a desktop app with Portdeck - portal.json, trusted keys, the runner on macOS, Linux and Windows, built-in portlets, updates and checks. Use when working on an app that has a portal.json or depends on portdeck.
---

# portdeck-app

The app is a thin frame: it says who it is and whom it trusts, and its content comes from portlets. The full text is
[Making an app](https://github.com/fuinorg/flutter-portdeck/blob/main/doc/apps.md); look up each field there, never guess one.
[example/host](https://github.com/fuinorg/flutter-portdeck/tree/main/example/host) is a whole app to copy from. For a portlet, use
the skill `portdeck-portlet`.

## Steps

1. **Fix the version of Flutter** the app and all its portlets are built with, in `.fvmrc`: the one in
   [Portdeck's own](https://github.com/fuinorg/flutter-portdeck/blob/main/.fvmrc), since Portdeck depends on internal parts of Flutter.
2. **Make a Flutter app** with `flutter create --empty --platforms=<of linux, macos, windows> <name>`. Its `pubspec.yaml` has
   `uses-material-design: true` and depends on `portdeck`.
3. **Write `portal.json`**: `id`, `name` and `version`, then `portlets` with `folders` and `trustedKeys`, `menu`, `theme` and `start`.
   All paths in it start at its own folder.
4. **Write `lib/main.dart`** as in the [README of
   portdeck](https://github.com/fuinorg/flutter-portdeck/blob/main/packages/portdeck/README.md#the-app): read the definition with
   `AppDefinition.check`, stop with its `faults` if there are any, then `runApp(Portal(await PortalCore.open(…)))`. Hand over
   `inbox` under `builtIn`, or notifications reach nobody. `base` is the folder `portal.json` lies in; take it from where the
   program lies, as `home` in [example/host](https://github.com/fuinorg/flutter-portdeck/blob/main/example/host/lib/main.dart) does.
5. **Adapt the runner**:
   - macOS: switch Apple's sandbox off in both `.entitlements` files; it keeps the app from loading portlets.
   - Linux: nothing. Name and icon before the start come from the file that starts the app on a desktop.
   - Windows: [two lines](https://github.com/fuinorg/flutter-portdeck/blob/main/packages/portdeck_api/windows/README.md#the-app).
   - macOS and Windows: name and icon too, since `portal.json` sets them only while the app runs.
6. **Check it in the build**: `dart run portdeck:check portal.json`. It does not look at the portlets, so a wrong `id` in `menu` or a
   wrong `start` shows only in the running app.
7. **Build in release mode, then put `portal.json`, the keys and the portlets into `base`**, each portlet at
   `<folder>/<id>/<version>`: the build of Flutter copies none of them. Start the app with at least one signed portlet. A debug build
   loads none.

`portdeck` is not on pub.dev yet. Until then it comes from Git, and `portdeck_api` at the same commit:

```yaml
dependencies:
  portdeck:
    git: { url: https://github.com/fuinorg/flutter-portdeck.git, path: packages/portdeck, ref: <commit> }
dependency_overrides:
  portdeck_api:
    git: { url: https://github.com/fuinorg/flutter-portdeck.git, path: packages/portdeck_api, ref: <commit> }
```

## Rules

- **A portlet has all rights of the person who runs the app.** Which key is trusted is decided by the person responsible for the
  app, never by an agent. A key for trials never goes into an app that is handed out.
- **Only public keys, files that end with `.pub`, lie beside `portal.json`.** A private key never lies in the repository.
- **`portal.json` and the keys are not signed**, so the installed app keeps them where other persons cannot write.
- **The app knows no portlet by its code**: no dependency, no special case, only the `id` in `menu` and `openWith`. What concerns one
  portlet belongs into that portlet, its settings too.
- **A portlet is updated by a new folder beside the old one**, `<id>/<version>`. An older version stays, or there is nothing to go
  back to. Nothing is changed in the folder of a version: its signature would break.
- **Raising Flutter means building all portlets again**, with exactly that version.
- **Build a portlet into the app only if it must run without a signature or in a debug build.** It then shares its packages with the
  app and is updated only with it.
- **What Portdeck lacks is proposed there**, never rebuilt in the app.

## Mistakes that are made often

| You see | Reason |
|---|---|
| the app does not find `portal.json` | nobody copied it to `base` after the build |
| the app shows no portlets | it is a debug build, or no key is trusted; the settings name each portlet left out with the reason |
| on macOS no portlet can be loaded | Apple's sandbox is still on |
| icons are boxes | `uses-material-design: true` is missing in the app |
| notifications reach nobody | `inbox` is not under `builtIn` |
| on macOS nobody is asked about unsaved input | a delegate of the app's own does not pass the end on |
| brightness, size of text and size of the window are gone after a restart | the portal does not keep them |

`toolbar`, `belowMenu` and `context` in `portal.json` are checked but do nothing yet. Do not build on them.

## Before you call it ready

`dart run portdeck:check portal.json`, the analyzer and the tests are green. The release build was started on each system it is for,
with a loaded portlet: its page, the menu, a link, a notification, the settings, and the last page after a restart. Say what was
tried on which system, and what was not.
