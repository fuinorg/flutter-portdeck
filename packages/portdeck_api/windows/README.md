# The native side of a portlet on Windows

| File | Content |
|---|---|
| [`../macos/portdeck_api.h`](../macos/portdeck_api.h) | the C interface between portal and portlet, the same as on macOS; `parent` is an `HWND` here |
| `portlet_shell.cc` | the portlet's side of it; `dart run portdeck_api:build` compiles it for each portlet |
| `check/check.ps1` | builds a probe portlet twice, loads both into a small app and checks what they answer |

## Building a portlet

As [on macOS](../macos/README.md#building-a-portlet), with the same commands, on a computer with the C++ tools of Visual Studio
2022 or its Build Tools. The result is a folder:

```
build/portdeck/<id>/<version>/
  portlet.json      with `flutter` and `library` added
  module.dll        the native side
  app.so            the Dart code
  flutter_assets/   the assets
  ...               each file named by --with, such as a backend; the first argument of `main` is this folder
```

## Signing

As [on macOS](../macos/README.md#signing). `portdeck_api:key` lets only the person who made a key read it. Windows itself asks for
no signature: `module.dll` has none.

## The app

- **Impeller off**, in `windows/runner/main.cpp`: `project.set_impeller_switch(flutter::ImpellerSwitch::Disabled);`. With
  it the window stands still for more than 3 seconds while a portlet loads. The portlets have it off.
- **`FlutterWindow::~FlutterWindow() { Destroy(); }`** in `windows/runner/flutter_window.cpp`. The runner Flutter makes has an empty
  one and crashes when Dart ends the app with `exitApplication`, also without Portdeck.
- The window passes its messages to Flutter, as the runner Flutter makes does. The portal needs them to give the keyboard back to the
  right side and to ask about unsaved input.

## What it depends on in Flutter

The shell uses only the public interface, `flutter_windows.h`: a portlet names its own `app.so` there. Two things are not promised
by it, so run `check/check.ps1` and `packages/portdeck/check/check.ps1` whenever Flutter is raised:

| Internal part | For | If it changes |
|---|---|---|
| an engine started without a view draws in the view it gets later, and only in its first one | a portlet starts without a view. So its window is kept when the view closes, and used again for the next | the portlet draws nothing, and `drawn` does not come |
| the message `System.requestAppExit` on the channel `flutter/platform` | the portal asks about unsaved input also if the app has a second window nobody sees; Flutter asks only for the last one | the window does not close as long as there is a second one |

## Limits

- **For notifications the app writes a key into the registry**, `HKEY_CURRENT_USER\Software\Classes\AppUserModelId\<id>`, with
  its name, its icon and the class Windows calls for a press. It stays there; an uninstaller may remove it.
- **x64 only.** The library has no certificate; Windows may warn of an app that was downloaded.
- **One view at a time**, and **no plugins with native code**, as [on macOS](../macos/README.md#limits). The build hints at them.
- **Libraries from Dart's build hooks**, and one the portlet opens itself, were not tried here. The build hints at the former.
  Windows loads a library of one name once: if two portlets bring different ones with the same name, the second may get the first's.
- **Screens with different scales were not tried.** Flutter learns the scale of a view from a message that a portlet without an open
  view may miss, so it may draw too large or too small there. Read in Flutter's source.
- **Build in a folder with plain letters only.** Flutter's own build fails in one with an umlaut, for any app. Running from such a
  folder works, and so do spaces.
- **When Windows shuts down or the person signs out, nobody asks** about unsaved input. Flutter does not hear of it.
- **No Unix sockets** in a portlet's backend: a fault in the driver `afunix.sys` can restart the computer. Use TCP on 127.0.0.1.
