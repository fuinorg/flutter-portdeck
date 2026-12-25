---
name: fuin-dart
description: Rules for Dart code and packages - the analyzer, formatting, types and null safety, async code, dependencies, code generation and publishing on pub.dev. Use before changing Dart code or a pubspec.yaml, together with fuin-code, and with fuin-flutter for an app or a widget.
---

# fuin-dart

## Tools

- **Use the version of Dart or Flutter the project pins.** Where there is an `.fvmrc`, that means `fvm dart` and
  `fvm flutter`, never the one that happens to be on the `PATH`.
- **Resolve the packages before you analyze or format**, in a fresh checkout too. Without them `dart format` ignores the
  settings in `analysis_options.yaml`, the line width among them, and rewraps every file it touches.
- **`dart analyze --fatal-infos` ends without a finding**; without the option an info does not fail `dart analyze`. Where
  the project has a script for it, run the script.
- **A Flutter command, `flutter pub get` among them, can add excludes to `analysis_options.yaml`.** Read its diff and keep
  only what you meant to change.
- **The line width stands in `analysis_options.yaml`**, never in the command.
- **A lint is silenced for one line, with the reason beside it**, never for the whole project to get a change through.

## Code

- **`dynamic` stays at the edge.** What comes from JSON or another program is checked and turned into a type where it
  enters, and a wrong shape is an error that names the field.
- **`!` is only for what the lines before it prove.** Anywhere else the missing value is handled.
- **A missing value stays missing**: it never becomes `0`, an empty text or an empty list on its way.
- **A `Future` is awaited, returned, or given to `unawaited` with its errors handled.** An error nobody waits for is lost.
- **What is opened is closed by whoever opened it**: a subscription, a controller, a timer, a socket, a process, also
  after an error.
- **`catch` names the type it can handle.** An `Error` is a bug in the code and is not caught to go on.
- **Every public member has a brief doc comment** that says what the caller must know.

## Packages

- **The lock file of an app is committed, the one of a library is not.**
- **A proposal for a new package names its publisher, its last release and what it brings along.**
- **What a package imports stands in its own `pubspec.yaml`**, and what only `test/` and `tool/` import stands under
  `dev_dependencies`.
- **What `lib/` exports is the package's API**, and everything else stays in `lib/src/`. A change of an export is judged for
  the version and named in the changelog.
- **A published package uses a package beside it through `pubspec_overrides.yaml`**, while its `pubspec.yaml` names the
  published version. An override for one machine is never committed, nor a lock file that names it.
- **A dependency from Git is pinned to a tag or a commit**, never to a branch.
- **Generated code is made by its generator, never edited.** Where the project commits it, it goes into the same commit as
  its source.

## Publishing on pub.dev

- **A published version is never removed**, only retracted within seven days. Publishing is the maintainer's.
- **The maintainer publishes the first version by hand**; later ones come from a tag, through a workflow that stores no
  password.
- **That workflow runs in a GitHub environment with required reviewers, and pub.dev is set to require it.** GitHub makes a
  missing environment by itself, without any reviewer.
- **Before a release, `dart pub publish --dry-run` ends without a warning** on the commit to be released, with `flutter pub`
  for a package that needs Flutter. Read its list of files for what does not belong there.
- **The lowest versions a package allows are true**: before a release it is analyzed and tested after `dart pub downgrade`
  too.
- **Version, `CHANGELOG.md` and the dependencies between the project's own packages are raised in one commit.**
- **A change that breaks a caller raises the major version**, and the minor one while the version still starts with `0`.
- **A package has a `README.md`, a license, an `example/`, and a description that says what it is for.**
