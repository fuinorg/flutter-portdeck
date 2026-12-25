import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck/portdeck.dart';
import 'package:portdeck_api/portdeck_api.dart';

import '../loader/support.dart';

void main() {
  late Directory root;
  late FakeNative native;
  late PortalCore core;
  setUp(() {
    root = Directory.systemTemp.createTempSync('portdeck');
    native = FakeNative();
  });
  tearDown(() => root.deleteSync(recursive: true));

  Future<void> start(
    WidgetTester tester, {
    Size size = const Size(1000, 600),
    Map<String, Object?> more = const {'settings': true, 'help': true},
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    core = startPortal(root, native, more: more);
    addTearDown(core.dispose);
    await tester.pumpWidget(Portal(core));
    await tester.pump();
  }

  /// What the native side was asked since the last time, without the looks.
  List<String> calls() {
    final now = native.calls.where((each) => !each.contains('"theme"')).toList();
    native.calls.clear();
    return now;
  }

  void place(String id, String address, String title) =>
      native.tell(id, PlaceMessage(address: Address.tryParse(address)!, title: title).encode());

  testWidgets('a page opens beside the menu and gives its title', (tester) async {
    await start(tester);
    expect(find.text('The app'), findsOneWidget);
    await tester.tap(find.text('one'));
    await tester.pump();
    expect(calls(), [
      'load org.a.one 1.0.0',
      'open org.a.one page one:all',
      'send org.a.one {"type":"shown"}',
      'focus org.a.one',
      'send org.a.one {"type":"focus","has":true}',
    ]);
    place('org.a.one', 'one:7', 'Number 7');
    await tester.pump();
    expect(find.text('Number 7'), findsOneWidget);
  });

  testWidgets('another takes its place, and the first comes back as it was left', (tester) async {
    await start(tester);
    await core.pages.open(core.portlets['org.a.one']!);
    place('org.a.one', 'one:7', 'Number 7');
    calls();
    await core.pages.open(core.portlets['org.a.two']!);
    expect(calls().where((each) => each.contains('one')), ['show org.a.one false', 'send org.a.one {"type":"hidden"}']);
    calls();
    await core.pages.open(core.portlets['org.a.one']!);
    final now = calls();
    expect(now.where((each) => each.contains('two')), ['show org.a.two false', 'send org.a.two {"type":"hidden"}']);
    expect(now.where((each) => each.contains('one')), [
      'place org.a.one 720',
      'show org.a.one true',
      'send org.a.one {"type":"shown"}',
      'focus org.a.one',
      'send org.a.one {"type":"focus","has":true}',
    ], reason: 'it is not told to show anything else');
    expect(core.pages.title, 'Number 7');
  });

  testWidgets('one that was slow to start does not push itself in front', (tester) async {
    await start(tester);
    native.answers = false;
    final slow = core.pages.open(core.portlets['org.a.one']!);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    native.answers = true;
    await core.pages.open(core.portlets['org.a.two']!);
    calls();
    native.tell('org.a.one', const ReadyMessage().encode());
    await slow;
    expect(calls(), ['open org.a.one page null', 'show org.a.one false', 'send org.a.one {"type":"hidden"}']);
    expect(core.pages.current!.id, 'org.a.two');
  });

  testWidgets('a view that opens before the window is laid out gets its place', (tester) async {
    core = startPortal(root, native);
    addTearDown(core.dispose);
    final one = core.portlets['org.a.one']!;
    native.answers = false;
    final opening = core.pages.open(one);
    await tester.pumpWidget(Portal(core));
    await tester.pump();
    final slow = native.slowView = Completer();
    native.tell(one.id, const ReadyMessage().encode());
    await tester.pump();
    core.pages.area = const Rect.fromLTWH(280, 44, 500, 400);
    slow.complete();
    await opening;
    expect(native.calls, contains('place org.a.one 500'));
  });

  testWidgets('one that cannot start says why, and the rest goes on', (tester) async {
    await start(tester);
    native.failure = 'no such library';
    await tester.tap(find.text('one'));
    await tester.pumpAndSettle();
    expect(find.text('one cannot be shown: no such library'), findsOneWidget);
    native.failure = null;
    await tester.tap(find.text('two'));
    await tester.pumpAndSettle();
    expect(find.textContaining('cannot be shown'), findsNothing);
  });

  testWidgets('another address in the same portlet is shown in its view', (tester) async {
    await start(tester);
    final one = core.portlets['org.a.one']!;
    await core.pages.open(one, address: Address.tryParse('one:1'));
    calls();
    await core.pages.open(one, address: Address.tryParse('one:2'));
    expect(calls(), ['send org.a.one {"type":"show","address":"one:2"}']);
    await core.pages.open(one, address: Address.tryParse('one:2'));
    expect(calls(), isEmpty);
  });

  testWidgets('help is behind the same button for each portlet and leads back to the page', (tester) async {
    await start(tester);
    final help = find.widgetWithIcon(IconButton, Icons.help_outline);
    await core.pages.open(core.portlets['org.a.two']!);
    await tester.pump();
    expect(tester.widget<IconButton>(help).onPressed, isNull, reason: 'this one has none');
    await core.pages.open(core.portlets['org.a.one']!);
    place('org.a.one', 'one:7', 'Number 7');
    await tester.pump();
    calls();
    await tester.tap(help);
    await tester.pump();
    expect(calls(), ['send org.a.one {"type":"view","kind":"help"}']);
    expect(find.text('one: help'), findsOneWidget);
    await tester.tap(help);
    await tester.pump();
    expect(calls(), ['send org.a.one {"type":"view","kind":"page","address":"one:7"}']);
    expect(find.text('Number 7'), findsOneWidget);
  });

  testWidgets('a dialog of the portal hides the page until it is gone', (tester) async {
    await start(tester);
    await core.pages.open(core.portlets['org.a.one']!);
    await tester.pump();
    calls();
    final dialog = showDialog<void>(
      context: tester.element(find.byType(PageArea)),
      builder: (context) => const AlertDialog(title: Text('A question')),
    );
    await tester.pumpAndSettle();
    expect(calls(), ['show org.a.one false', 'send org.a.one {"type":"hidden"}']);
    Navigator.of(tester.element(find.text('A question'))).pop();
    await tester.pump();
    expect(calls(), isEmpty, reason: 'it still fades out');
    await tester.pumpAndSettle();
    await dialog;
    expect(calls(), containsAllInOrder(['show org.a.one true', 'send org.a.one {"type":"shown"}']));
  });

  testWidgets('only the side with the keyboard keeps a text cursor', (tester) async {
    await start(tester);
    await core.pages.open(core.portlets['org.a.one']!);
    native.moveKeyboard('org.a.one');
    calls();
    native.moveKeyboard(null);
    expect(calls(), ['send org.a.one {"type":"focus","has":false}']);

    final button = tester.element(find.byIcon(Icons.settings_outlined));
    Focus.of(button).requestFocus();
    await tester.pump();
    final node = FocusManager.instance.primaryFocus!;
    expect(node, isNot(isA<FocusScopeNode>()));
    native.moveKeyboard('org.a.one');
    await tester.pump();
    expect(node.hasPrimaryFocus, isFalse);
  });

  group('the settings', () {
    testWidgets('hide the page, and the same button leads back', (tester) async {
      await start(tester);
      await core.pages.open(core.portlets['org.a.one']!);
      await tester.pump();
      calls();
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pump();
      expect(calls().first, 'show org.a.one false');
      expect(find.text('Settings'), findsWidgets);
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pump();
      expect(calls(), contains('show org.a.one true'));
    });

    testWidgets('change the look of all', (tester) async {
      await start(tester);
      core.pages.toggleSettings();
      await tester.pump();
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(core.theme.value.dark, isTrue);
      expect(Theme.of(tester.element(find.text('Dark'))).brightness, Brightness.dark);
      await tester.drag(find.byType(Slider), const Offset(400, 0));
      expect(core.theme.textSize, greaterThan(1.2));
    });

    testWidgets('name each portlet that is left out, with the reason', (tester) async {
      final folder = Directory('${root.path}/portlets');
      writePortlet(folder, 'org.a.old', '1.2.0', more: {'flutter': '1.0.0'});
      final broken = writePortlet(folder, 'org.a.broken', '1.0.0');
      File('${broken.path}/portlet.json').writeAsStringSync('none');
      await start(tester, size: const Size(1000, 1200));
      core.pages.toggleSettings();
      await tester.pump();
      String reason(String title) {
        final text = find.byWidgetPredicate((each) => each is Text && plain(each.data ?? '') == plain(title));
        expect(text, findsOneWidget);
        final tile = find.ancestor(of: text, matching: find.byType(ListTile));
        return (tester.widget<ListTile>(tile).subtitle! as Text).data!;
      }

      expect(reason('org.a.old 1.2.0'), allOf(startsWith('Not used: '), contains('built with Flutter 1.0.0')));
      expect(reason(broken.path), allOf(startsWith('Not used: '), contains('not valid JSON')));
    });

    testWidgets('open those of a portlet that has some', (tester) async {
      await start(tester);
      core.pages.toggleSettings();
      await tester.pump();
      await tester.tap(find.widgetWithText(TextButton, 'Settings'));
      await tester.pump();
      expect(calls(), contains('open org.a.one settings null'));
      expect(find.text('one: settings'), findsOneWidget);
    });

    testWidgets('lead back to the version before, and let it be undone', (tester) async {
      writePortlet(Directory('${root.path}/portlets'), 'org.a.one', '0.9.0');
      await start(tester);
      core.pages.toggleSettings();
      await tester.pump();
      await tester.tap(find.text('Go back to version 0.9.0'));
      await tester.pump();
      expect(find.text('Version 0.9.0 runs from the next start of the app on.'), findsOneWidget);
      await tester.tap(find.text('Stay with version 1.0.0'));
      await tester.pump();
      expect(find.textContaining('from the next start'), findsNothing);
      await tester.tap(find.text('Go back to version 0.9.0'));

      // The next start of the app.
      core = startPortal(root, native);
      addTearDown(core.dispose);
      expect('${core.portlets['org.a.one']!.manifest.version}', '0.9.0');
      await tester.pumpWidget(Portal(core, key: UniqueKey()));
      core.pages.toggleSettings();
      await tester.pump();
      await tester.tap(find.text('Use version 1.0.0'));
      await tester.pump();
      expect(find.text('Version 1.0.0 runs from the next start of the app on.'), findsOneWidget);
    });
  });

  testWidgets('in a narrow window the page has 390 points, and the menu is in a drawer that hides it', (tester) async {
    await start(tester, size: const Size(390, 700));
    expect(find.text('one'), findsNothing);
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('one'));
    await tester.pumpAndSettle();
    final now = calls();
    expect(now.take(2), ['load org.a.one 1.0.0', 'open org.a.one page one:all']);
    expect(
      now.last,
      'send org.a.one {"type":"focus","has":true}',
      reason: 'the page is seen once the drawer is closed',
    );
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    expect(calls().first, 'show org.a.one false');
    expect(tester.takeException(), isNull);
  });

  testWidgets('only the page shown follows the size of the window at once', (tester) async {
    await start(tester);
    await core.pages.open(core.portlets['org.a.one']!);
    await core.pages.open(core.portlets['org.a.two']!);
    await tester.pump();
    calls();
    tester.view.physicalSize = const Size(1100, 600);
    await tester.pump();
    expect(calls(), ['place org.a.two 820']);
  });
}
