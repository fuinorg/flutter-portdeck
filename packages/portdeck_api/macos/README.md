# The native side of a portlet on macOS

| File | Content |
|---|---|
| `portdeck_api.h` | the C interface between portal and portlet; it names nothing of Flutter |
| `portlet_shell.mm` | the portlet's side of it; `dart run portdeck_api:build` compiles it for each portlet |
| `check/check.sh` | builds a probe portlet twice, loads both into a small app and checks what they answer |

## Building a portlet

In the package of the portlet, with `portlet.json` and `lib/main.dart`:

```
dart run portdeck_api:build --key <file> [--output folder] [--with file]...
```

Use the `dart` of the Flutter the app is built with. Neither the app nor the portal is needed. The result is a folder:

```
build/portdeck/<id>/<version>/
  portlet.json      with `flutter` and `library` added
  module.dylib      the native side
  App.framework     the Dart code and the assets
  ...               each file named by --with, such as a backend; the first argument of `main` is this folder
```

`dart run portdeck_api:check --built <folder>` checks a finished one.

## Signing

An app starts only portlets signed with a key it trusts, since they run with all rights of the person.

1. Once: `dart run portdeck_api:key <file>` makes a key. The file is private: keep it outside of any repository, and make a copy;
   without it no update can be signed. `<file>.pub` is for the apps.
2. `build --key <file>` signs, or later `dart run portdeck_api:sign --key <file> <folder>...`. After that nothing in the folder
   may change.
3. The app names the public key under `trustedKeys` in its `portal.json`.

## What it depends on in Flutter

An engine runs a portlet's own code only through `switches`, an internal method of `FlutterEngine`. The shell looks at it
before it starts: if it is missing or returns something else, `create` returns NULL and the message `failed` says so. Run
`check/check.sh` whenever Flutter is raised.

The portal depends on more of it, all in `PortdeckPlugin.mm`. Run `packages/portdeck/check/check.sh` as well:

| Internal part | For | If it is missing |
|---|---|---|
| `terminationHandler` of `FlutterAppDelegate` | the portal, not a portlet, asks about unsaved input when the app ends | no portlet starts, and the settings say why |
| `performKeyEquivalent:` and `resignAndRemoveFromSuperview` of `FlutterTextInputPlugin` | keys stay on the side that has the keyboard | only the log says so |

## Limits

- **macOS asks the person once** whether the app may show notifications, at the first one. Until they answer, none is shown. An
  app that is not in a bundle shows none.
- **Apple silicon only**, and without a certificate of Apple. `codesign` signs for macOS; that says nothing about the maker.
- **One view at a time.** Close it before the next one; the portlet goes on in between.
- **Plugins with native code do not work.** Nobody compiles and registers them. The build hints at each. It is possible: tried
  by hand with `url_launcher_macos` 3.2.6, its Swift code compiled into a library with a module name of its own and registered
  with the portlet's engine. A name of its own is needed, or the classes of two portlets clash.
- **Libraries from Dart's build hooks do not work**, such as `objective_c`, which `path_provider` uses. Flutter looks for them in
  the frameworks of the app alone. The build hints at each. Loading the library beforehand or an rpath to the portlet's folder
  did not help.
- **A library the portlet opens itself works**, by its full path: `DynamicLibrary.open('$folder/libbackend.dylib')`.
