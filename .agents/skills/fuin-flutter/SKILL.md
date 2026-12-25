---
name: fuin-flutter
description: Rules for Flutter apps, widgets and plugins - state after an await, what the screen says when something is unknown or refused, accessibility, widget tests, tests in a real window and builds for Linux, macOS and Windows. Use before changing or testing anything a person sees in a Flutter app, or a plugin's native side, together with fuin-dart.
---

# fuin-flutter

## Widgets

- **After an `await`, `mounted` is checked before the `BuildContext` or `setState` is used.**
- **`dispose` ends what the state created**, not what was passed in, and takes its own listeners off that.
- **`build` only builds.** It starts no request, writes nothing and may run at any time.
- **An answer to a question that was replaced is dropped**, and its call is ended where that is possible. The screen shows
  the answer to what is chosen now.
- **Colors and text styles come from the theme**, and a size used twice has a name in one place.
- **Long work and blocking calls stay off the UI isolate**, the `...Sync` calls for files among them, or the window stands
  still.
- **A small named widget is better than a comment** that explains a block, and better than a method that returns widgets.

## What the screen says

- **Unknown never looks like good.** A lost connection, a refusal or a missing value is shown as what it is, never as `0`,
  as empty or as everything being fine.
- **A change is shown as done only when it is done**, not when the button was pressed.
- **A button that cannot be used says why, in text**, not only in a tooltip.
- **An error says what happened and what the person can do now**, in their words.
- **Nothing moves under the pointer while something loads.** The place is kept free.
- **Every action works with the keyboard and with a screen reader.** A button with only an icon has a name, and a color is
  never the only sign.
- **A page works in a narrow window and with large text**, without cutting off a name or a path.

## Widget tests

- **A test looks for what a person sees**, by text or by its name for a screen reader, not for a private class.
- **A test whose result depends on the size of the window sets it**, with `devicePixelRatio` 1, and takes it back with
  `addTearDown(tester.view.reset)`.
- **`pumpAndSettle` fails on an animation that never ends**, such as an indeterminate progress indicator, and does not wait
  for work that schedules no frame. Pump until the condition holds, with a limit.
- **A widget test runs on a clock of its own, where a real socket, file or process never answers** outside
  `tester.runAsync`. Prefer a plain `test()` for those, or a stand-in.
- **A stand-in's answer depends on the question**, and it can be late, refuse and fail. One that always says yes hides the
  errors.
- **A golden image is compared only on the system it was made on**, since rendering differs, and its test is skipped by name
  elsewhere. It is renewed only after someone looked at the difference.

## In a real window

- **What only the real app can show is tested in the real app**: the native side, the focus, another window, the start.
- **On Linux such a test runs under `xvfb-run -a`, with `GDK_BACKEND=x11` and without `WAYLAND_DISPLAY`**, or its window can
  still open on the desktop. It has folders of its own for settings and data.
- **Xvfb has no window manager**, so what is shown there about focus and windows is not yet shown for a desktop.
- **A blank screenshot is a failure until its cause is known.**
- **Before a change to a screen is called ready, look at it**, in light and dark, from screenshots if need be. If you cannot,
  say that nobody has.

## Builds and the native side

- **A build for desktop is made on the system it is for.** A change is called ready for the systems it was built and run on,
  and the others are named.
- **The Dart tests of a plugin compile no native code.** Before a change to it is called ready, the example is built and run,
  with the project's check or `flutter test integration_test -d <system>`.
- **What crosses to the native side is checked on both sides.** An error comes back with its cause, and native code calls
  Flutter only on the platform thread.
- **A change to the native side of one system is made on the others too**, or the difference is documented.
- **On Linux, the oldest system the app must run on is the one it is built on**, since it links that system's libraries.
- **A fresh build is `flutter clean`**, never deleting `build/` alone, which leaves the record of finished steps behind.
- **What must not reach users is off in a release build**, by a check of `kReleaseMode`, or of `kDebugMode` where a profile
  build must not have it either. A release build is looked at for it.
