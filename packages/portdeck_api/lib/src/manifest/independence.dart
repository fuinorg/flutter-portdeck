/// Checks that a portlet can be built and run without the portal and without other portlets.
library;

import 'dart:io';

import '../check/problem.dart';
import 'packages.dart';

/// Goes through all packages the package in [folder] uses, directly or not. `pub get` must have run there.
///
/// It fails on `portdeck`, since only `portdeck_api` is allowed, and on a package that brings a `portlet.json`, since that is
/// another portlet.
List<Problem> checkIndependence(Directory folder) {
  final (:packages, :problem) = usedPackages(folder);
  return [
    ?problem,
    for (final (:name, :way, :root) in packages)
      if (name == 'portdeck')
        Problem(way, 'a portlet must not use the portal; "portdeck_api" has all it needs')
      else if (root != null && File.fromUri(root.resolve('portlet.json')).existsSync())
        Problem(way, 'a portlet must not use another portlet'),
  ];
}

/// Hints at plugins with native code for [platform], such as `macos`. The build does not bring them along, so a call to one fails.
List<Problem> findNativePlugins(Directory folder, String platform) => [
  for (final (name: _, :way, :root) in usedPackages(folder, forTests: false).packages)
    if (root != null && _hasNativeCode(File.fromUri(root.resolve('pubspec.yaml')), platform))
      Problem(way, 'has native code, which a portlet cannot bring along yet; calls to it fail', isHint: true),
];

/// Whether `flutter: plugin: platforms:` names for [platform] a `pluginClass`.
bool _hasNativeCode(File pubspec, String platform) {
  if (!pubspec.existsSync()) return false;
  int? depth;
  for (final line in pubspec.readAsLinesSync()) {
    if (line.trim().isEmpty || line.trimLeft().startsWith('#')) continue;
    final indent = line.length - line.trimLeft().length;
    if (depth != null && indent <= depth) depth = null;
    if (depth == null && indent > 0 && line.trim() == '$platform:') depth = indent;
    if (depth != null && RegExp(r'^\s+pluginClass:\s*(?!none\s*$)\S').hasMatch(line)) return true;
  }
  return false;
}
