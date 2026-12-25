/// What building a portlet takes on each system. The command `portdeck_api:build` does the rest.
library;

import 'dart:io';

import 'linux.dart';
import 'macos.dart';
import 'windows.dart';

/// Why a build ends, in words, and with which exit code.
class BuildStop implements Exception {
  const BuildStop(this.why, [this.code = 1]);
  final String why;
  final int code;
}

/// Where a build finds and leaves its files.
typedef BuildPlaces = ({
  /// The Flutter that builds, its root folder.
  String flutter,

  /// What `flutter assemble` left.
  Directory work,

  /// The package `portdeck_api`, with the native sources.
  Directory package,

  /// The finished portlet.
  Directory folder,
});

/// One system a portlet can be built for. A portlet is built on the system it is for.
abstract class BuildTarget {
  const BuildTarget();

  /// The one this computer is, or a stop that says so.
  factory BuildTarget.here() => switch (Platform.operatingSystem) {
    'linux' => LinuxTarget(),
    'macos' => const MacTarget(),
    'windows' => const WindowsTarget(),
    final other => throw BuildStop('Fault: a portlet cannot be built on $other yet'),
  };

  /// As `flutter: plugin: platforms:` names it.
  String get platform;

  /// The file the portal loads.
  String get library;

  /// The arguments of `flutter assemble` that say what to build, the target last.
  List<String> get assemble;

  /// Where Flutter lists the libraries of Dart's build hooks, below [BuildPlaces.work].
  String get hookManifest;

  /// Makes [library] for the portlet [id] and brings the Dart code and the assets into the folder. Answers with the names there.
  Future<List<String>> fill(BuildPlaces places, {required String id});

  /// Last, once all [files] are there: what the system itself asks for before it loads them.
  Future<void> finish(Directory folder, List<String> files) async {}
}

/// Runs a [program] of the build and answers with what it printed; [missing] says how to get it.
Future<String> runForBuild(
  String program,
  List<String> arguments, {
  String? missing,
  Map<String, String>? environment,
}) async {
  final ProcessResult result;
  try {
    result = await Process.run(program, arguments, environment: environment);
  } on ProcessException {
    throw BuildStop('Fault: "$program" is missing.${missing == null ? '' : ' $missing'}');
  }
  if (result.exitCode != 0) {
    throw BuildStop('${result.stdout}${result.stderr}\nFault: "$program ${arguments.firstOrNull ?? ''}" failed');
  }
  return '${result.stdout}';
}
