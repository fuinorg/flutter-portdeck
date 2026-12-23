import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck/portdeck.dart';
import 'package:portdeck_example_host/main.dart';

void main() {
  test('portal.json has nothing to complain about', () {
    final checked = readDefinition(Directory.current);
    expect(checked.problems, isEmpty);
    expect(checked.value!.name, 'Workshop');
  });

  testWidgets('the app starts with the portal, also while there are no portlets', (tester) async {
    final folder = Directory.systemTemp.createTempSync('portdeck');
    addTearDown(() => folder.deleteSync(recursive: true));
    final core = (await tester.runAsync(
      () => PortalCore.open(
        app: readDefinition(Directory.current).value!,
        base: folder,
        data: folder,
        builtIn: [inbox],
        log: (_) {},
        openStart: false,
      ),
    ))!;
    addTearDown(core.dispose);
    await tester.pumpWidget(Portal(core));
    expect(find.text('Workshop'), findsOneWidget);
    expect(find.text('Inbox'), findsOneWidget);
  });

  testWidgets('the font of the icons is part of the app', (tester) async {
    expect(await rootBundle.loadString('FontManifest.json'), contains('MaterialIcons'));
  });

  testWidgets('a mistake in portal.json is shown in words', (tester) async {
    await tester.pumpWidget(const Mistakes(['name: is missing']));
    expect(find.textContaining('name: is missing'), findsOneWidget);
  });
}
