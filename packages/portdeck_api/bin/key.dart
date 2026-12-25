/// Makes a key to sign portlets with: `dart run portdeck_api:key <file>`.
///
/// The file gets the private key and stays with the maker, outside of any repository. `<file>.pub` gets the public one, for the
/// apps that trust this maker: it goes under `trustedKeys` in `portal.json`.
library;

import 'dart:io';

import 'package:portdeck_api/checking.dart';
import 'package:portdeck_api/src/trust/key_files.dart';

Future<void> main(List<String> arguments) async {
  if (arguments.length != 1 || arguments.single.startsWith('-')) {
    stderr.writeln('usage: dart run portdeck_api:key <file>');
    exitCode = 2;
    return;
  }
  final file = File(arguments.single);
  if (whyNotHere(file) case final why?) {
    stderr.writeln('Fault: $why');
    exitCode = 1;
    return;
  }
  final key = await newKey();
  file.createSync(recursive: true);
  // Before the key is in it, so that nobody else can read it even for a moment.
  final locked = Platform.isWindows
      ? Process.runSync('icacls', [
          file.absolute.path.replaceAll('/', r'\'),
          '/inheritance:r',
          '/grant:r',
          '$_person:F',
        ])
      : Process.runSync('chmod', ['600', file.path]);
  if (locked.exitCode != 0) {
    file.deleteSync();
    stderr.writeln('Fault: the file cannot be kept from others: ${locked.stderr}');
    exitCode = 1;
    return;
  }
  file.writeAsStringSync('${key.private}\n');
  File('${file.path}.pub').writeAsStringSync('${key.public}\n');
  stdout.writeln('Private, for you alone: ${file.path}\nPublic, for the apps:   ${file.path}.pub');
}

/// As Windows names the person who is signed in.
String get _person => '${Platform.environment['USERDOMAIN']}\\${Platform.environment['USERNAME']}';
