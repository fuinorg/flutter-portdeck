/// Checks the app definition: `dart run portdeck:check [portal.json]`. It ends with 1 if something is wrong.
///
/// It does not look at the portlets, since the app can be described without them.
library;

import 'dart:io';

import 'package:portdeck/src/definition/definition.dart';
import 'package:portdeck_api/checking.dart';

void main(List<String> arguments) {
  if (arguments.length > 1 || arguments.any((each) => each.startsWith('-'))) {
    stderr.writeln('usage: dart run portdeck:check [portal.json]');
    exitCode = 2;
    return;
  }
  final file = File(arguments.firstOrNull ?? 'portal.json');
  final problems = <Problem>[];
  if (!file.existsSync()) {
    problems.add(Problem('', 'there is no file "${file.path}"'));
  } else {
    final checked = AppDefinition.check(file.readAsStringSync());
    problems.addAll(checked.problems);
    if (checked.value case final app?) {
      String at(String path) => file.absolute.uri.resolve(path).toFilePath();
      for (final (field, path) in [
        ('icon', app.icon),
        for (final key in app.trustedKeys) ('portlets.trustedKeys', key),
      ]) {
        if (path != null && !File(at(path)).existsSync()) problems.add(Problem(field, 'there is no file "$path"'));
      }
      for (final path in app.folders) {
        if (Directory(at(path)).existsSync()) continue;
        problems.add(Problem('portlets.folders', 'there is no folder "$path" yet', isHint: true));
      }
    }
  }
  for (final each in problems) {
    (each.isHint ? stdout : stderr).writeln('${each.isHint ? 'Hint' : 'Fault'}: $each');
  }
  if (problems.any((each) => !each.isHint)) {
    exitCode = 1;
  } else {
    stdout.writeln('The app definition is fine.');
  }
}
