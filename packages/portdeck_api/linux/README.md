# The native side of a portlet on Linux

| File | Content |
|---|---|
| [`../macos/portdeck_api.h`](../macos/portdeck_api.h) | the C interface between portal and portlet, the same on every system |
| `portlet_shell.cc` | the portlet's side of it; `dart run portdeck_api:build` compiles it for each portlet |
| `check/check.sh` | builds a probe portlet twice, loads both into a small app and checks what they answer |

## Building a portlet

As on [macOS](../macos/README.md#building-a-portlet), with the same command and the same keys. It needs what Flutter needs to build
for Linux: `clang`, `pkg-config` and the files of GTK 3 for developers. The portlet is for the processor of the computer that builds
it. The result is a folder:

```
build/portdeck/<id>/<version>/
  portlet.json      with `flutter` and `library` added
  module.so         the native side
  lib/libapp.so     the Dart code
  flutter_assets/   the assets
  ...               each file named by --with, such as a backend; the first argument of `main` is this folder
```

The package of the portlet needs no `linux/` folder. Flutter makes one while it builds, and the command takes it away again.

## What it depends on in Flutter

Run `check/check.sh` and `packages/portdeck/check/check.sh` whenever Flutter is raised.

| Internal part | For | If it is missing |
|---|---|---|
| the widget inside `FlView` starts the engine at its signal `realize` | a portlet starts without a view, and its view moves into the app later | no portlet starts, and the message `failed` says why |
| the same in the view of the app | the portal puts the views of portlets above its own | no portlet starts, and the settings say why |
| the view of the app hears `delete-event` of the window | the portal, not a portlet, asks about unsaved input when the window closes | no portlet starts, and the settings say why |
| that widget answers `draw` with `FALSE` while it has no picture | the message `drawn` | `drawn` comes too early or never; only the check shows it |
| the message `flutter/lifecycle` with the names of Flutter's states | a portlet hears that the app lost the focus or was minimized | a portlet does not hear of it; only the check shows it |
| the engine ends before the widget it draws into is freed | a portlet can end while it draws | the app might crash when it ends; the check ends drawing portlets, but did not notice an order broken on purpose |
| an engine that ended calls `eglTerminate` through libepoxy | the display stays open for the app and the other portlets | nothing says so |

## Limits

- **Notifications need a service on the desktop** that speaks `org.freedesktop.Notifications`, as GNOME and KDE have. Without one
  the log says so. Tried with a stand-in for the service, not on a real desktop.
- **Tried on X11 alone**, on x64, on a screen in memory without a window manager. Not tried: Wayland, arm64, and a real window
  manager, so minimizing and losing the focus were checked with events the check makes itself.
- **On Wayland the window probably keeps its icon** when the app sets another one while it runs: the desktop takes it from the
  file that starts the app. Not tried.
- **One view at a time.** Close it before the next one; the portlet goes on in between. Each time a view is opened again, a
  drawing context and a compositor of Flutter with its last picture stay behind until the app ends. Read in Flutter's source, not
  measured. The portal opens one view for each portlet and keeps it.
- **A portlet without a view does not hear** that the app lost the focus or was minimized. It does from its first view on, with
  the next change.
- **A portlet must not end the app.** `SystemNavigator.pop` and `exitApplication`, called in a portlet, end the app at once, and
  nobody is asked about unsaved input. Read in Flutter's source, not tried.
- **Plugins with native code and libraries from Dart's build hooks do not work**, as on macOS. The build hints at each.
- **A library the portlet opens itself works**, by its full path: `DynamicLibrary.open('$folder/libbackend.so')`.
