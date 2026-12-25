import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck/portdeck.dart';
import 'package:portdeck_api/portdeck_api.dart';

import '../loader/support.dart';

Address at(String text) => Address.tryParse(text)!;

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

  Future<void> start(WidgetTester tester, {Map<String, Object?> app = const {}}) async {
    core = startPortal(root, native, log: log.add, app: app);
    addTearDown(core.dispose);
    await tester.pumpWidget(Portal(core, key: UniqueKey()));
    await tester.pump();
  }

  Future<void> tell(WidgetTester tester, String name, PortletMessage message) async {
    native.tell('org.a.$name', message.encode());
    await tester.pump();
    await tester.pump();
  }

  Future<void> go(WidgetTester tester, String address) async {
    core.navigation.go(at(address));
    await tester.pump();
    await tester.pump();
  }

  Future<void> press(WidgetTester tester, String tooltip) async {
    await tester.tap(find.byTooltip(tooltip));
    await tester.pump();
    await tester.pump();
  }

  bool isOn(WidgetTester tester, String tooltip) =>
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, tooltip == 'Back' ? Icons.arrow_back : Icons.arrow_forward),
          )
          .onPressed !=
      null;

  /// The portlet and the address shown.
  String shown() => '${core.pages.current?.id} ${core.pages.address}';

  group('a link', () {
    testWidgets('leads to the page of another portlet, with the whole address', (tester) async {
      await start(tester);
      await go(tester, 'one:all');
      await tell(tester, 'one', OpenMessage(address: at('two:7?section=payments')));
      expect(native.calls, contains('open org.a.two page two:7?section=payments'));
      expect(shown(), 'org.a.two two:7?section=payments');
    });

    testWidgets('to a place is followed again on the same page', (tester) async {
      await start(tester);
      await go(tester, 'one:7?section=a');
      native.calls.clear();
      await tell(tester, 'one', OpenMessage(address: at('one:7?section=a')));
      expect(native.calls, ['send org.a.one {"type":"show","address":"one:7?section=a"}']);
    });

    testWidgets('that leads nowhere can be asked for, and says so if it is followed', (tester) async {
      await start(tester);
      await go(tester, 'one:all');
      await tell(tester, 'one', const CanOpenMessage(kind: 'two'));
      await tell(tester, 'one', const CanOpenMessage(kind: 'machine'));
      expect(native.calls.where((each) => each.contains('canOpenAnswer')), [
        'send org.a.one {"type":"canOpenAnswer","kind":"two","can":true}',
        'send org.a.one {"type":"canOpenAnswer","kind":"machine","can":false}',
      ]);
      expect(core.portlets['org.a.two']!.state.value, PortletState.notStarted, reason: 'to ask loads nothing');
      await tell(tester, 'one', OpenMessage(address: at('machine:1')));
      expect(find.text('No part of this app opens "machine".'), findsOneWidget);
      expect(shown(), 'org.a.one one:all');
    });

    testWidgets('of a portlet in the background is not followed', (tester) async {
      await start(tester);
      await go(tester, 'one:all');
      await go(tester, 'two:all');
      await tell(tester, 'one', OpenMessage(address: at('one:7')));
      expect(shown(), 'org.a.two two:all');
      expect(log.single, contains('org.a.one may not open "one:7"'));
    });
  });

  group('back and forward', () {
    testWidgets('go over all portlets', (tester) async {
      await start(tester);
      expect((isOn(tester, 'Back'), isOn(tester, 'Forward')), (false, false));
      await go(tester, 'one:1');
      await go(tester, 'two:2');
      await go(tester, 'one:3');
      await press(tester, 'Back');
      expect(shown(), 'org.a.two two:2');
      await press(tester, 'Back');
      expect(shown(), 'org.a.one one:1');
      expect((isOn(tester, 'Back'), isOn(tester, 'Forward')), (false, true));
      await press(tester, 'Forward');
      await press(tester, 'Forward');
      expect(shown(), 'org.a.one one:3');
      expect(isOn(tester, 'Forward'), isFalse);
    });

    testWidgets('know the steps the person makes inside of a portlet', (tester) async {
      await start(tester);
      await go(tester, 'one:all');
      await tell(tester, 'one', PlaceMessage(address: at('one:all'), title: 'All'));
      await tell(tester, 'one', PlaceMessage(address: at('one:7'), title: 'Number 7'));
      await press(tester, 'Back');
      expect(native.calls.last, 'send org.a.one {"type":"show","address":"one:all"}');
      expect(isOn(tester, 'Back'), isFalse);
    });

    testWidgets('take another word for the same page, or another place on it, for no step', (tester) async {
      await start(tester);
      await go(tester, 'one:all');
      await tell(tester, 'one', PlaceMessage(address: at('one:list'), title: 'All'));
      await tell(tester, 'one', PlaceMessage(address: at('one:list?row=9'), title: 'All'));
      expect(isOn(tester, 'Back'), isFalse);
      await go(tester, 'two:all');
      await press(tester, 'Back');
      expect(shown(), 'org.a.one one:list?row=9');
    });

    testWidgets('a new step forgets what was forward', (tester) async {
      await start(tester);
      await go(tester, 'one:1');
      await go(tester, 'one:2');
      await press(tester, 'Back');
      await go(tester, 'two:3');
      expect(isOn(tester, 'Forward'), isFalse);
      await press(tester, 'Back');
      expect(shown(), 'org.a.one one:1');
    });

    testWidgets('back leads from the settings to the page they hide', (tester) async {
      await start(tester);
      await go(tester, 'one:1');
      await press(tester, 'Settings');
      await press(tester, 'Back');
      expect(core.pages.showsSettings, isFalse);
      expect(shown(), 'org.a.one one:1');
    });

    testWidgets('an address that belongs to another portlet is no step', (tester) async {
      await start(tester);
      await go(tester, 'one:1');
      await tell(tester, 'one', PlaceMessage(address: at('one:1'), title: 'x'));
      await tell(tester, 'one', PlaceMessage(address: at('two:1'), title: 'x'));
      expect(isOn(tester, 'Back'), isFalse);
      expect(log.single, contains('not an address of its own'));
    });
  });

  group('while a portlet is asked whether its page may go', () {
    /// `one` shows `one:2`, with `one:1` before it, and does not answer by itself.
    Future<void> visit(WidgetTester tester) async {
      await start(tester);
      await go(tester, 'one:1');
      await go(tester, 'one:2');
    }

    Future<void> mayLeave(WidgetTester tester) => tell(tester, 'one', const LeaveAnswer(open: []));

    testWidgets('and the person goes elsewhere, a late answer to back changes nothing', (tester) async {
      await visit(tester);
      native.silent.add('org.a.one');
      core.navigation.back();
      await go(tester, 'two:all');
      await mayLeave(tester);
      expect(shown(), 'org.a.two two:all');
      core.navigation.back();
      await tester.pump();
      expect(shown(), 'org.a.one one:2');
    });

    testWidgets('and the person goes elsewhere, a late answer to forward changes nothing', (tester) async {
      await visit(tester);
      await press(tester, 'Back');
      native.silent.add('org.a.one');
      core.navigation.forward();
      await go(tester, 'two:all');
      await mayLeave(tester);
      expect(shown(), 'org.a.two two:all');
      expect(core.navigation.canGoForward, isFalse);
    });

    testWidgets('and it moves on itself, as after saving something new, back leads where it did', (tester) async {
      await visit(tester);
      await tell(tester, 'one', PlaceMessage(address: at('one:2'), title: 'One'));
      native.silent.add('org.a.one');
      core.navigation.back();
      await tell(tester, 'one', PlaceMessage(address: at('one:4711'), title: 'One'));
      await mayLeave(tester);
      expect(shown(), 'org.a.one one:1');
      expect(core.navigation.canGoBack, isFalse);
    });

    testWidgets('and it moves on itself, forward still leads where it did', (tester) async {
      await visit(tester);
      await press(tester, 'Back');
      await tell(tester, 'one', PlaceMessage(address: at('one:1'), title: 'One'));
      native.silent.add('org.a.one');
      core.navigation.forward();
      await tell(tester, 'one', PlaceMessage(address: at('one:4711'), title: 'One'));
      await mayLeave(tester);
      expect(shown(), 'org.a.one one:2');
      expect(core.navigation.canGoForward, isFalse);
    });

    testWidgets('a second step meanwhile does not take the first one away', (tester) async {
      await visit(tester);
      native.silent.add('org.a.one');
      core.navigation.back();
      core.navigation.go(at('one:3'));
      await mayLeave(tester);
      expect(shown(), 'org.a.one one:1');
    });
  });

  group('the first page', () {
    Future<void> first(WidgetTester tester) async {
      core.start();
      await tester.pump();
      await tester.pump();
    }

    testWidgets('is the first of the menu if the app names none', (tester) async {
      await start(
        tester,
        app: {
          'menu': ['org.a.two'],
        },
      );
      await first(tester);
      expect(shown(), 'org.a.two two:all');
    });

    testWidgets('is that of the app, and after a restart the last one', (tester) async {
      await start(tester, app: {'start': 'one:welcome'});
      await first(tester);
      expect(shown(), 'org.a.one one:welcome');
      await go(tester, 'two:all');
      await tell(tester, 'two', PlaceMessage(address: at('two:all'), title: 'All'));
      await tell(tester, 'two', PlaceMessage(address: at('two:9?row=3'), title: 'Number 9'));

      await start(tester, app: {'start': 'one:welcome'});
      await first(tester);
      expect(shown(), 'org.a.two two:9?row=3');
    });

    testWidgets('is not that of a portlet that is gone', (tester) async {
      await start(tester);
      await go(tester, 'two:9');
      Directory('${root.path}/portlets/org.a.two').deleteSync(recursive: true);
      core = startPortal(root, native, log: log.add, app: {'start': 'one:welcome'});
      Directory('${root.path}/portlets/org.a.two').deleteSync(recursive: true);
      final without = PortalCore.of(
        core.app,
        Portlets.find(
          app: core.app,
          base: root,
          data: root,
          log: log.add,
          native: native,
          flutterVersion: '3.47.2',
          release: true,
          judge: trustAll,
        ),
        data: root,
        log: log.add,
      )..start();
      addTearDown(core.dispose);
      addTearDown(without.dispose);
      expect(without.pages.address, at('one:welcome'));
    });

    testWidgets('that no portlet opens is named, and the first of the menu shown', (tester) async {
      await start(tester, app: {'start': 'orders:all'});
      await first(tester);
      expect(shown(), 'org.a.one one:all');
      expect(find.text('The start page "orders:all" is missing: no part of this app opens "orders".'), findsOneWidget);
    });

    testWidgets('comes from a readable file only', (tester) async {
      File('${root.path}/portal/last_page')
        ..createSync(recursive: true)
        ..writeAsStringSync('no address');
      await start(tester);
      await first(tester);
      expect(shown(), 'org.a.one one:all');
    });
  });
}
