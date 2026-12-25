/// Signs finished portlets: `dart run portdeck_api:sign --key <file> <folder>...`. `build --key` does it at once.
library;

import 'dart:io';

import 'package:portdeck_api/checking.dart';
import 'package:portdeck_api/src/trust/key_files.dart';

Future<void> main(List<String> arguments) async {
  if (arguments.length < 3 || arguments.first != '--key') {
    stderr.writeln('usage: dart run portdeck_api:sign --key <file> <folder>...');
    exitCode = 2;
    return;
  }
  final (:key, :fault) = readPrivateKey(File(arguments[1]));
  if (key == null) {
    stderr.writeln('Fault: $fault');
    exitCode = 1;
    return;
  }
  for (final each in arguments.skip(2)) {
    final folder = Directory(each);
    if (!File('$each/portlet.json').existsSync()) {
      stderr.writeln('Fault: "$each" is no portlet');
      exitCode = 1;
      continue;
    }
    await signFolder(folder, key);
    if ((await checkFolder(folder)).fault case final fault?) {
      stderr.writeln('Fault: "$each": $fault');
      exitCode = 1;
    } else {
      stdout.writeln('Signed: $each');
    }
  }
}
