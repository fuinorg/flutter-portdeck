/// Checks a portlet: its `portlet.json`, and that it needs neither the portal nor another portlet.
///
/// In the package of the portlet: `dart run portdeck_api:check`. It ends with 1 if something is wrong.
library;

import 'dart:io';

import 'package:portdeck_api/checking.dart';
import 'package:portdeck_api/portdeck_api.dart';
import 'package:portdeck_api/src/manifest/icon_font.dart';
import 'package:portdeck_api/src/manifest/independence.dart';

void main(List<String> arguments) {
  final built = arguments.contains('--built');
  final folders = arguments.where((each) => !each.startsWith('-')).toList();
  if (folders.length > 1 || arguments.any((each) => each.startsWith('-') && each != '--built')) {
    stderr.writeln(
      'usage: dart run portdeck_api:check [--built] [folder]\n'
      '--built checks the folder of a finished portlet, which has no packages to look at',
    );
    exitCode = 2;
    return;
  }
  final folder = Directory(folders.firstOrNull ?? '.');
  final file = File('${folder.path}/portlet.json');
  final problems = <Problem>[
    if (file.existsSync())
      ...Manifest.check(file.readAsStringSync(), built: built).problems
    else
      Problem('', 'there is no portlet.json in the folder "${folder.path}"'),
    if (!built) ...[...checkIndependence(folder), ...checkIconFont(folder)],
  ];
  for (final each in problems) {
    (each.isHint ? stdout : stderr).writeln('${each.isHint ? 'Hint' : 'Fault'}: $each');
  }
  if (problems.any((each) => !each.isHint)) {
    exitCode = 1;
  } else {
    stdout.writeln('The portlet is fine.');
  }
}
