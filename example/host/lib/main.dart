import 'dart:io';

import 'package:flutter/material.dart';
import 'package:portdeck/portdeck.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final checked = readDefinition(home);
  if (checked.value case final app?) {
    runApp(Portal(await PortalCore.open(app: app, base: home, data: dataOf(app), builtIn: [inbox])));
  } else {
    runApp(Mistakes(checked.faults.map((each) => '$each')));
  }
}

/// The folder of the app itself: on macOS a bundle with the program deep inside.
final appFolder = Platform.isMacOS
    ? File(Platform.resolvedExecutable).parent.parent.parent
    : File(Platform.resolvedExecutable).parent;

/// The folder with `portal.json`, `portlets` and `keys`: that in which the app lies. PORTDECK_HOME names another one.
final home = Directory(Platform.environment['PORTDECK_HOME'] ?? appFolder.parent.path);

/// Where apps keep their data.
String get _dataOfApps {
  if (Platform.isWindows) return Platform.environment['LOCALAPPDATA']!;
  final person = Platform.environment['HOME'];
  if (Platform.isMacOS) return '$person/Library/Application Support';
  final named = Platform.environment['XDG_DATA_HOME'] ?? '';
  return named.isEmpty ? '$person/.local/share' : named;
}

/// Where the app keeps its data. PORTDECK_DATA names another folder.
Directory dataOf(AppDefinition app) => Directory(Platform.environment['PORTDECK_DATA'] ?? '$_dataOfApps/${app.id}');

Checked<AppDefinition> readDefinition(Directory home) {
  final file = File('${home.path}/portal.json');
  return file.existsSync()
      ? AppDefinition.check(file.readAsStringSync())
      : Checked(null, [Problem('', 'there is no portal.json in ${home.path}')]);
}

/// Shown instead of the portal if `portal.json` cannot be used.
class Mistakes extends StatelessWidget {
  const Mistakes(this.faults, {super.key});
  final Iterable<String> faults;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Scaffold(body: Center(child: SelectableText('The app cannot start:\n\n${faults.join('\n')}'))),
  );
}
