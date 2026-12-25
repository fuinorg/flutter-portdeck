# The example

A small app with two portlets that know nothing of each other.

| Part | What it is |
|---|---|
| [`orders/`](orders) | a portlet with orders. It leads to the machine an order is made on, adds an item below each machine in the menu, and hears of new machines |
| [`machines/`](machines) | a portlet with machines. It starts with the app and sends a notification when one is too hot |
| [`host/`](host) | the app: [`portal.json`](host/portal.json) and a few lines around the portal and the inbox |

They have only names in common: the address `machine:m7` and the event `org.example.machine.added`. Neither package depends on
the other, and the app depends on neither.

## Try it

You need [fvm](https://fvm.app) with the Flutter version in [`.fvmrc`](../.fvmrc), and what Flutter needs to build an app:

| System | Needs | Build and start | Key and data lie in |
|---|---|---|---|
| macOS, Apple silicon | Xcode | `bash example/build.sh`, `bash example/start.sh` | `~/Library/Application Support` |
| Linux, x64 | clang, CMake, Ninja, pkg-config, the development files of GTK 3 | the same | `~/.local/share` |
| Windows, x64 | the C++ tools of Visual Studio 2022 | `example\build.ps1`, `example\start.ps1`, each with `powershell -ExecutionPolicy Bypass -File` before it | `%LOCALAPPDATA%` |

The first build makes a key to sign the portlets with, `portdeck/example.key` in that folder. It is private and never belongs into a
repository. The app keeps its data in `org.example.workshop` there.

Below, the commands are those for macOS and Linux. On Windows the scripts end with `.ps1`.

## See what makes a portlet

- **Update one without the app.** Raise `version` in `orders/portlet.json`, run `bash example/build.sh orders` and start the app
  again: it uses the new version. In the settings, at the upper right, you can go back to the one before.
- **Remove one.** Move `example/build/app/portlets/org.example.machines` away and start the app again. The orders are still there;
  the link to the machine is only text now, and the item "Orders for it" is gone.
- **Change a file** in the folder of a portlet. The app leaves it out, and the settings say why.
- **Run one alone** in the test portal, with a button for each message: `bash example/try.sh orders`. There is no
  such script for Windows.

`bash example/check.sh` builds the example and lets the app check itself. It also needs rsync on macOS and Linux.

## A portlet of your own

1. Make a Flutter package that depends on `portdeck_api`, with a `portlet.json` and a `lib/main.dart` as in `orders/`, and
   `uses-material-design: true` in its `pubspec.yaml`, or its icons are boxes. It needs no
   folder `macos/`, `linux/` or `windows/`. It is built for each system on that system.
2. Make your own key, once, outside of any repository, and keep a copy: without it you cannot sign an update.
   ```
   dart run portdeck_api:key ~/keys/my-portlets.key
   ```
3. Check, then build and sign:
   ```
   dart run portdeck_api:check
   dart run portdeck_api:build --key ~/keys/my-portlets.key
   ```
4. Whoever makes an app puts your `my-portlets.key.pub` beside `portal.json`, names it under `trustedKeys`, and puts the folder
   from `build/portdeck/` into one of the `folders`.

A portlet has all rights of the person who runs the app. Trust a key only if you trust its owner.

App and portlets must be built with the same version of Flutter, and in release mode. Plugins with native code do not work in a
portlet; see the limits on [macOS](../packages/portdeck_api/macos/README.md#limits),
[Linux](../packages/portdeck_api/linux/README.md#limits) and [Windows](../packages/portdeck_api/windows/README.md#limits).
