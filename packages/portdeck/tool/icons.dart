/// Writes the list of icon names from the Material icons of this Flutter: the names into portdeck_api, which checks them, and
/// the icons into the portal, which draws them. In `packages/portdeck`: `dart run tool/icons.dart`, after a change of Flutter.
library;

import 'dart:io';

void main() {
  final flutter = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  final source = File('$flutter/packages/flutter/lib/src/material/icons.dart').readAsStringSync();
  final names = [
    for (final match in RegExp(r'static const IconData (\w+) =').allMatches(source))
      // The same pictures in other styles; the portal has one style for all.
      if (!RegExp(r'_(outlined|rounded|sharp)$').hasMatch(match[1]!)) match[1]!,
  ]..sort();
  const head = '// Made by packages/portdeck/tool/icons.dart from the Material icons of Flutter. Do not edit.\n';
  final lines = <String>[];
  var line = '';
  for (final name in names) {
    if (line.length + name.length > 110) {
      lines.add(line);
      line = '';
    }
    line += '$name ';
  }
  lines.add(line.trimRight());
  File('../portdeck_api/lib/src/check/icon_names.g.dart').writeAsStringSync(
    "$head\n/// The names an icon can have in descriptions and notifications.\nfinal Set<String> iconNames = '''\n${lines.join('\n')}'''\n"
    "    .split(RegExp(r'\\s+'))\n    .toSet();\n",
  );
  File('lib/src/menu/icons.g.dart').writeAsStringSync(
    "$head\nimport 'package:flutter/material.dart';\n\nconst portalIcons = <String, IconData>{\n"
    "${names.map((each) => "  '$each': Icons.$each,\n").join()}};\n",
  );
  stdout.writeln('${names.length} icons');
}
