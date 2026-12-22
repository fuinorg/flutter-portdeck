# Prototype: modules loaded into a running Flutter app

A host app loads two modules at run time and shows them in one native window. Each module is a native library with its own Flutter
engine. The prototype backs the figures in the [design of R1](../requirements/R01-portlets-and-host-app_design.md#measured); it is
not the start of the packages. What the requirements call a portlet is a "module" here.

## What it shows

- A module is loaded at the first click and draws its own pages beside the host's menu.
- Its state stays while another module is shown: typed text, scroll position, an open dialog.
- A module can be exchanged for another version without building the host again.
- A module can have a backend of its own: `feed` follows a small service over TCP on 127.0.0.1.
- Buttons in `form` show what a fault does: *Throw* and *Break build* stay in the module, *Block 3 s* stops the whole window,
  *exit(7)* and *Crash hard* end the app on purpose.

## What it does not show

- The interface of the design. It has only `create`, `resize`, `send` and `close`, see [`module_api.h`](api/module_api.h).
- `portlet.json`, `portal.json`, menus from files, events, services, the inbox, signatures.
- macOS, iOS and Android.

## Layout

| Folder | Content |
|---|---|
| `api/` | the C interface between host and module |
| `host/` | the host app's Dart code |
| `form/`, `feed/` | the Dart code of the two modules |
| `service/` | the service behind `feed`, in Dart |
| `linux/`, `windows/` | the native code of host and module, and the scripts to build and start |
| `icons/` | the modules' icons |

`work/` and `out/` are made by the build.

## Build and start

The figures come from Flutter 3.47.0.

**Linux** needs Flutter's tools for Linux desktop apps (clang, CMake, Ninja, GTK 3):

```
bash linux/build.sh
bash out/start.sh
```

**Windows** needs the Visual Studio Build Tools 2022 with C++, in their default folder:

```
powershell -ExecutionPolicy Bypass -File windows\build.ps1
out\start.cmd
```

## Exchange a module

1. Open *Form*, then press *Close module*. Windows locks the library's file until then.
2. Replace the folder `out/modules/form` with `out/exchange/form`.
3. Press *Find again* and open *Form*: it says version 2.

## Worth knowing

- **Windows:** Impeller is off in the host and in the modules. With it, the window stands still for more than 3 seconds while a
  module loads. Set `POC_IMPELLER=1` to see it.
- **Linux:** closing and opening modules again does not give the memory back. On Wayland it works only because the host suppresses
  a call inside Flutter; `POC_EGL_TERMINATE=1` turns that off.
