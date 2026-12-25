# Technical guide to the prototype

For an agent, or a person, who changes this code. The purpose and how to try it are in [README.md](README.md). The target design
is in [`requirements/`](../requirements/README.md); where the prototype differs from it, the design holds.

## Map

| Path | Content |
|---|---|
| `api/module_api.h` | the C interface between host and module; the only thing both know |
| `host/lib/main.dart` | the host's Dart code: finds modules, draws the menu |
| `linux/my_application.cc`, `windows/flutter_window.*`, `macos/main.mm` | the host's native code: loads a library, places its view, passes messages |
| `linux/module_shell.cc`, `windows/module_shell.cc`, `macos/module_shell.mm` | a module's native code; the same source for every module |
| `form/lib/`, `feed/lib/`, `tasks/lib/` | the modules' Dart code; `link.dart` is the same file in each |
| `service/feed_service.dart` | the program behind `feed` |
| `tasks/backend/` | the backend of `tasks`, a Rust `cdylib` without dependencies |
| `macos/check/` | checks what the macOS build relies on: own code, a module without a view, real input |
| `linux/build.sh`, `windows/build.ps1`, `macos/build.sh` | make Flutter projects in `work/`, copy the sources in, build into `out/` |

Never edit `work/` or `out/`; the build overwrites them.

## A built module

```
out/modules/<id>/
  module.json          id, name, icon, library
  icon.png
  module.so|.dll       module_shell, exports poc_module_api
  lib/libapp.so        the compiled Dart code (Windows: app.so beside module.dll)
  flutter_assets/
  libtasks_backend.so  tasks only (Windows: tasks_backend.dll)
```

On macOS a module holds `App.framework` (code and assets), `module.dylib` and, for `tasks`, `libtasks_backend.dylib`.

The host looks in `../modules` beside its own folder, or where `POC_MODULES` points; `start.command` on macOS sets it.

## From click to picture

1. Host Dart calls `load` on the method channel `poc/modules` with `id`, `directory`, `library`.
2. Host native loads the library, gets `poc_module_api`, checks `api_version`, and calls `create(parent, directory, callback, context)`.
3. The shell starts an engine with the module's own Dart code. `directory` is the one argument of the module's `main`.
4. The module's view becomes a child of `parent`. After its first frame the shell reports `ready`.

`create`, `resize`, `send`, `close` and the callback run on the host's main thread only.

On macOS `create` with a NULL parent starts the module without a view (`load` with `headless`). It reports no `ready`. Its `main`
and its widgets run all the same, and it answers messages.

## Messages

JSON objects with a `type`, over the message channel `poc/host` inside the module.

| `type` | Direction | Meaning |
|---|---|---|
| `listening` | module Dart to shell | from here on the shell delivers; it keeps earlier messages until then |
| `ready`, `failed` | shell to host | first frame drawn; could not start, with `reason` |
| `theme` | host to module | `dark` |
| `shown` | host to module | `shown`: whether the module is the visible one |
| `count` | module to host | the number in the menu |
| `title` | module to host | what the host shows above the page |

## The Rust backend

| Function | Called by | Meaning |
|---|---|---|
| `backend_start(post, port)` | Dart | starts a thread, returns a handle |
| `backend_command(handle, n)` | Dart | 0 adds a task, 1 works for 3 s, 2 panics; returns at once |
| `backend_stop(handle)` | a Dart `NativeFinalizer` | stops the thread and waits for it |

- **Messages go through `NativeApi.postCObject` to a Dart port, never through a callback.** A port that is gone refuses a message; a
  callback into a closed module would crash.
- **The `NativeFinalizer` is held in a static field.** Dart runs a finalizer at the end of an engine only while it is reachable. Without
  the field the Rust thread keeps running after the module is closed.
- **`DartObject` mirrors `Dart_CObject`** of the Dart SDK, for texts only. Compare it when Flutter is raised.
- **A panic must not cross into C.** It is caught in the backend's loop; new exported functions need the same care.
- Another language fits as well, if it can export these three C functions.

## Rules learned the hard way

| Rule | Otherwise |
|---|---|
| Windows: no Unix sockets, use TCP on 127.0.0.1 | a fault in the driver `afunix.sys` can restart the machine |
| Windows: Impeller off in host and modules | the window stands still for more than 3 s at each load |
| Windows: close a module before replacing its folder | the loaded library's file is locked |
| Linux, X11: clear GTK's GL context before the engine starts (`module_shell.cc`) | the engine cannot take its own context |
| Wayland: suppress `eglTerminate` (`my_application.cc`) | opening a module again after closing ends the app |
| Linux: do not close a module that is animating | the app can abort, see below |
| macOS: name the module's compiled code to the engine, see below | every module shows the host inside itself |
| macOS: do not resize hidden modules (`main.mm`) | a Flutter view waits up to a second for a picture in its new size |
| macOS: with the hardened runtime and ad hoc signing, the entitlement `com.apple.security.cs.disable-library-validation` | the app does not start |

**Closing while drawing (open fault):** with the turning gear of `tasks`, seven times opening and closing ended the app in 6 of 12
runs even without the Rust backend, with `g_mutex_clear() called on uninitialised or locked mutex`. Without the gear 12 of 12 runs
survived with the Rust backend. The likely cause is Flutter's Linux engine being taken down while its drawing thread still works.
On Windows 6 of 6 runs survived the same, with Rust at work. The design avoids it: a portlet stays loaded until the app ends.

**A module's own code on macOS (open risk):** a release engine looks for compiled Dart code by a name over the whole process and finds
the host's. Flutter has a switch for it, `--aot-shared-library-name`, but no public way to set it on macOS. `macos/module_shell.mm`
therefore makes a subclass of `FlutterEngine` at run time that overrides the internal method `switches`. When Flutter is raised, check
that the method still exists and still returns a `std::vector<std::string>`: a missing one is reported, a changed type is not.

## Switches

Environment variables that turn a measure off, or on, to see its effect:

| Variable | System | Effect |
|---|---|---|
| `POC_MODULES` | all | another folder with modules |
| `POC_NO_FOCUS` | Linux, Windows | a click into a module does not move the keyboard focus |
| `POC_LOG` | Windows, macOS | file for the log; on Linux it goes to standard error |
| `POC_CODE=plain` | macOS | only Flutter's public interface: a module shows the host |
| `POC_IMPELLER` | Windows | Impeller stays on |
| `POC_KEEP_LIBRARY` | Windows | the library stays loaded after closing |
| `POC_KEEP_GL` | Linux | GTK's GL context is not cleared |
| `POC_EGL_TERMINATE` | Linux | `eglTerminate` is not suppressed |
| `POC_DEEPBIND` | Linux | loads modules with `RTLD_DEEPBIND` |

`POC_FEED_PORT_FILE` is set by the start script; the service writes its port there.

## Add a module

1. Copy `form/` to `<id>/` and keep `link.dart`. Its `main` may take the module's folder as an argument.
2. Add `icons/<id>.png`, 48 by 48 pixels.
3. Add a `module` line to `linux/build.sh`, `windows/build.ps1` and `macos/build.sh`.

The host needs no change. If it does, the module knows too much.

## Check a change

Build, start, and look: every module opens, typed text survives a switch, the number in the menu counts, the exchange works, and
closing the window ends the app and `feed-service`. There are no automated tests.

On macOS, after `macos/build.sh` and with the same Flutter first on `PATH`:

```
bash macos/check/check.sh          # every module runs its own code, also one without a view
bash macos/check/check.sh plain    # counter-check: with POC_CODE=plain every module runs the host's code
bash macos/check/check.sh input    # mouse and keyboard events of the system; needs the right "Accessibility"
```

They print what host and modules say; read it, nothing is asserted. `input` takes the pointer and the keyboard for a few seconds and
stops when the checked window is not in front.

## Verified

With Flutter 3.47.0 and Rust 1.100.1:

| | Linux, X11 and Wayland | Windows | macOS 27.3, Apple silicon |
|---|---|---|---|
| `form`, `tasks` with Rust | yes | yes | yes, with input made by the app itself |
| `feed` | yes | yes; in this layout only built, not opened | yes |

Measured on Linux without a graphics card: `libtasks_backend.so` has 0.4 MB, a module draws its first frame 130 to 210 ms after the
click, and `tasks` adds 104 to 112 MB, no more than `form`.

Measured on Windows with a graphics card: `tasks_backend.dll` has 0.2 MB, a module draws its first frame 130 to 225 ms after the first
click and 50 to 100 ms after later ones, and `tasks` adds 10 to 14 MB of working set, without what lies on the graphics card.

Measured on macOS with Impeller: a module draws its first frame 140 to 165 ms after the first click and 13 to 15 ms after later ones,
and each adds 34 to 40 MB. Closing `tasks` while its gear turns was survived 36 of 36 times. Closing gives the memory back.

Open on macOS: after typing in the host and then in a module both fields show a text cursor, and arrow keys did not choose a menu
entry in the test.

### macOS with Flutter 3.47.2

Checked with Flutter 3.47.2 (engine 1cf1c4773f, Dart 3.13.2), Rust 1.99.1, Xcode 26.5, macOS 26.7.3, Apple silicon, signed ad hoc.
Build with that Flutter first on `PATH`, for example `PATH=$HOME/fvm/versions/3.47.2/bin:$PATH bash macos/build.sh`.

| Check | Result |
|---|---|
| `macos/build.sh` | runs through |
| Own code, through `switches` | `form`, `feed`, `tasks` and the probe of the check run their own code |
| Counter-check `POC_CODE=plain` | the modules run the host's code |
| Module without a view | starts, runs `main` and its widgets, answers messages; the engine still counts one view |
| A view given later to such a module | drawn; tried once by hand with a temporary patch, the module interface has no call for it yet |
| Mouse and keyboard as system events | a click moves the keyboard between host and module; typing and Tab work on both sides |
| Seen by a person | not checked: the check reads messages, not the screen |

**Open fault: keys cross between host and module.** When the side clicked last has no text field focused (a click on empty space),
typed characters arrive in the text field of the *other* side, which never lost its Flutter focus. AppKit's first responder is
the clicked side's `FlutterView` then. Seen in both directions. The cause, found later: a key nobody handled is offered to all
views of the window, and Flutter's `FlutterTextInputPlugin` takes it without asking whether it has the keyboard. The packages fix
that, see `KeepKeysApart` in `packages/portdeck/macos/`; the prototype does not.
