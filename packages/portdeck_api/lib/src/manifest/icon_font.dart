/// Whether the icons of a portlet can be drawn.
library;

import 'dart:io';

import '../check/problem.dart';

/// Hints at a portlet that is built without the font of the Material icons. Flutter says nothing then, and draws boxes.
List<Problem> checkIconFont(Directory folder) {
  final pubspec = File('${folder.path}/pubspec.yaml');
  if (!pubspec.existsSync()) return const []; // Told by the check for packages.
  final there = RegExp(r'^\s+uses-material-design:\s*true\b', multiLine: true).hasMatch(pubspec.readAsStringSync());
  return [
    if (!there)
      const Problem(
        'pubspec.yaml',
        'has no "uses-material-design: true" under "flutter:", so the icons of Material are drawn as boxes',
        isHint: true,
      ),
  ];
}
