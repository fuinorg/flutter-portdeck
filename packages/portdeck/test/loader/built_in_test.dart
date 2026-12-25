import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck/portdeck.dart';
import 'package:portdeck_api/portlet.dart';

import 'support.dart';

/// A portlet with a field, that says what it shows.
BuiltInPortlet notes(String name, {void Function(PortalLink)? also}) => BuiltInPortlet(
  description: jsonEncode({
    'id': 'org.a.$name',
    'name': name,
    'version': '1.0.0',
    'api': 1,
    'menu': {'id': name, 'label': name, 'icon': 'home', 'opens': '$name:all'},
    'opens': [
      {'address': name, 'view': 'page'},
    ],
  }),
  start: (portal) {
    also?.call(portal);
    return PortalLook(
      look: portal.look,
      builder: (context, theme) => MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Column(
            children: [
              ValueListenableBuilder(
                valueListenable: portal.shown,
                builder: (_, now, _) => Text('$name shows ${now.address}'),
              ),
              TextField(decoration: InputDecoration(labelText: 'Field of $name')),
            ],
          ),
        ),
      ),
    );
  },
);

void main() {
  late Directory root;
  late FakeNative native;
  late PortalCore core;
  final log = <String>[];
  setUp(() {
    root = Directory.systemTemp.createTempSync('portdeck');
    native = FakeNative();
    log.clear();
  });
  tearDown(() => root.deleteSync(recursive: true));

  Future<void> start(WidgetTester tester, List<BuiltInPortlet> builtIn) async {
    final app = AppDefinition.check(
      '{"id": "org.example.app", "name": "App", "version": "1.0.0", "portlets": {"folders": ["portlets"]}}',
    ).value!;
    core = PortalCore.of(
      app,
      Portlets.find(
        app: app,
        base: root,
        data: root,
        builtIn: builtIn,
        log: log.add,
        native: native,
        judge: trustAll,
        // As a debug build on a platform that loads nothing.
        release: false,
      ),
      log: log.add,
    );
    addTearDown(core.dispose);
    await tester.pumpWidget(Portal(core));
    await tester.pump();
  }

  Future<void> press(WidgetTester tester, Finder what) async {
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  Finder inMenu(String name) => find.descendant(of: find.byType(MenuView), matching: find.text(name));

  testWidgets('two built-in portlets take turns in the page area and keep what was typed', (tester) async {
    await start(tester, [notes('one'), notes('two')]);
    await press(tester, inMenu('one'));
    expect(find.text('one shows one:all'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'kept');
    await press(tester, inMenu('two'));
    expect(find.text('two shows two:all'), findsOneWidget);
    expect(find.text('one shows one:all'), findsNothing, reason: 'it is hidden');
    await press(tester, inMenu('one'));
    expect(find.text('kept'), findsOneWidget);
    expect(native.calls, isEmpty);
    expect(log, isEmpty);
  });

  testWidgets('links, look and settings work as with a loaded one', (tester) async {
    late PortalLink one;
    await start(tester, [notes('one', also: (portal) => one = portal), notes('two')]);
    await press(tester, inMenu('one'));
    one.open(Address.tryParse('two:7')!);
    await tester.pumpAndSettle();
    expect(find.text('two shows two:7'), findsOneWidget);
    await press(tester, find.byTooltip('Settings'));
    expect(find.text('two shows two:7'), findsNothing);
    await press(tester, find.text('Dark'));
    await press(tester, find.byTooltip('Back to the page'));
    expect(Theme.of(tester.element(find.text('two shows two:7'))).brightness, Brightness.dark);
  });

  testWidgets('what a portlet asks while it starts is answered', (tester) async {
    bool? can;
    await start(tester, [
      notes('one', also: (portal) => portal.canOpen('two').then((answer) => can = answer)),
      notes('two'),
    ]);
    await press(tester, inMenu('one'));
    expect(can, isTrue);
  });

  testWidgets('what a portlet that starts with the app publishes at once is not lost', (tester) async {
    final app = AppDefinition.check('{"id": "org.example.app", "name": "App", "version": "1.0.0"}').value!;
    final early = BuiltInPortlet(
      description: jsonEncode({
        'id': 'org.a.early',
        'name': 'early',
        'version': '1.0.0',
        'api': 1,
        'start': 'with-app',
        'sends': [Note.type],
      }),
      start: (portal) {
        portal.send(
          PublishMessage(
            event: const Note(title: 'Hello').event(source: 'org.a.early', subject: '1'),
          ),
        );
        return const SizedBox();
      },
    );
    core = (await tester.runAsync(() async {
      final open = await PortalCore.open(
        app: app,
        base: root,
        data: root,
        builtIn: [early, inbox],
        log: log.add,
        openStart: false,
      );
      // Until all is delivered that was said at the start.
      await pumpEventQueue();
      return open;
    }))!;
    addTearDown(core.dispose);
    await tester.pumpWidget(Portal(core));
    await press(tester, inMenu('Inbox'));
    expect(find.text('Hello'), findsOneWidget);
  });

  testWidgets('a dialog of the portal lies above it, so it stays', (tester) async {
    await start(tester, [notes('one')]);
    await press(tester, inMenu('one'));
    showDialog<void>(
      context: core.navigator.currentContext!,
      builder: (_) => const AlertDialog(title: Text('A question')),
    );
    await tester.pumpAndSettle();
    expect(find.text('A question'), findsOneWidget);
    expect(find.text('one shows one:all'), findsOneWidget);
  });

  testWidgets('one that throws at its start has failed with the reason, and the rest goes on', (tester) async {
    await start(tester, [notes('one', also: (_) => throw StateError('no data')), notes('two')]);
    await press(tester, inMenu('one'));
    expect(find.text('one cannot be shown: it did not start: Bad state: no data'), findsOneWidget);
    await press(tester, inMenu('two'));
    expect(find.text('two shows two:all'), findsOneWidget);
  });

  testWidgets('a faulty description and a second one with the id are left out', (tester) async {
    await start(tester, [
      notes('one'),
      notes('one'),
      BuiltInPortlet(description: '{"id": "one"}', start: (_) => const SizedBox()),
    ]);
    expect(core.portlets.all, hasLength(1));
    expect(core.portlets.leftOut.map((each) => each.reasons.first), [
      'its id is used twice',
      startsWith('api: is missing'),
    ]);
  });
}
