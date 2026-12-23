import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck/portdeck.dart';
import 'package:portdeck_api/portdeck_api.dart';

import '../loader/support.dart';

const one = 'org.a.one', two = 'org.a.two';

void main() {
  late Directory root;
  late FakeNative native;
  late PortalCore core;
  setUp(() {
    root = Directory.systemTemp.createTempSync('portdeck');
    native = FakeNative();
  });
  tearDown(() => root.deleteSync(recursive: true));

  Future<void> start(WidgetTester tester) async {
    core = startPortal(root, native);
    addTearDown(core.dispose);
    await tester.pumpWidget(Portal(core));
    await tester.pump();
  }

  Future<void> go(WidgetTester tester, String address) async {
    core.navigation.go(Address.tryParse(address)!);
    await tester.pumpAndSettle();
  }

  AppExitResponse? answer;

  /// What the system does when the person closes the app.
  Future<void> close(WidgetTester tester) async {
    answer = null;
    tester.binding.handleRequestAppExit().then((each) => answer = each);
    await tester.pump();
    await tester.pump();
  }

  Future<void> press(WidgetTester tester, String button) async {
    await tester.tap(find.text(button));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Iterable<String> told(String type) => native.calls.where((each) => each.endsWith('{"type":"$type"}'));

  group('closing the app', () {
    testWidgets('goes through at once if nothing is open, and asks all that run', (tester) async {
      await start(tester);
      await go(tester, 'one:1');
      await close(tester);
      expect(answer, AppExitResponse.exit);
      expect(native.asked, ['{"type":"mayLeave","reason":"app"}']);
      expect(core.portlets[two]!.state.value, PortletState.notStarted);
    });

    testWidgets('shows everything open in one dialog, also of the page behind, and hides the page', (tester) async {
      await start(tester);
      await go(tester, 'one:1');
      await go(tester, 'two:1');
      native.open.addAll({
        one: ['Order 4711 is not saved'],
        two: ['Machine m7 is not saved', 'Machine m8 is not saved'],
      });
      native.calls.clear();
      await close(tester);
      expect(find.text('Not saved yet'), findsOneWidget);
      for (final text in ['one', 'two', 'Order 4711', 'Machine m7', 'Machine m8']) {
        expect(find.descendant(of: find.byType(AlertDialog), matching: find.textContaining(text)), findsOneWidget);
      }
      expect(native.calls, contains('show $two false'));
      expect(answer, isNull);
    });

    testWidgets('Cancel changes nothing, and the app stays', (tester) async {
      await start(tester);
      await go(tester, 'one:1');
      native.open[one] = ['Order 4711 is not saved'];
      await close(tester);
      await press(tester, 'Cancel');
      expect(answer, AppExitResponse.cancel);
      expect([...told('save'), ...told('discard')], isEmpty);
      expect(native.open, isNotEmpty);
    });

    testWidgets('Save saves, then closes', (tester) async {
      await start(tester);
      await go(tester, 'one:1');
      native.open[one] = ['Order 4711 is not saved'];
      await close(tester);
      await press(tester, 'Save');
      expect(answer, AppExitResponse.exit);
      expect(native.open, isEmpty);
      expect(told('save'), hasLength(1));
    });

    testWidgets('Discard gives up, then closes', (tester) async {
      await start(tester);
      await go(tester, 'one:1');
      native.open[one] = ['Order 4711 is not saved'];
      await close(tester);
      await press(tester, 'Discard');
      expect(answer, AppExitResponse.exit);
      expect((told('discard').length, told('save').length), (1, 0));
    });

    testWidgets('stays and names the reason if saving fails; what was saved is not asked again', (tester) async {
      await start(tester);
      await go(tester, 'one:1');
      await go(tester, 'two:1');
      native.open.addAll({
        one: ['Order 4711 is not saved'],
        two: ['Machine m7 is not saved'],
      });
      native.errors[one] = 'the disk is full';
      await close(tester);
      await press(tester, 'Save');
      expect(answer, isNull);
      expect(find.text('the disk is full'), findsOneWidget);
      expect(find.textContaining('Machine m7'), findsNothing);
      await press(tester, 'Discard');
      expect(answer, AppExitResponse.exit);
      expect(told('discard'), ['send $one {"type":"discard"}']);
    });

    testWidgets('names a portlet that does not answer, and can close anyway', (tester) async {
      await start(tester);
      await go(tester, 'one:1');
      native.silent.add(one);
      await close(tester);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('one does not answer. What is open there may be lost.'), findsOneWidget);
      await press(tester, 'Close anyway');
      expect(answer, AppExitResponse.exit);
    });

    testWidgets('one that does not answer does not keep the others from saving', (tester) async {
      await start(tester);
      await go(tester, 'one:1');
      await go(tester, 'two:1');
      native.silent.add(one);
      native.open[two] = ['Machine m7 is not saved'];
      await close(tester);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 500));
      await press(tester, 'Save and close anyway');
      expect(answer, AppExitResponse.exit);
      expect(told('save'), ['send $two {"type":"save"}']);
    });

    testWidgets('one that falls silent while it saves is named, and the app stays', (tester) async {
      await start(tester);
      await go(tester, 'one:1');
      native.open[one] = ['Order 4711 is not saved'];
      await close(tester);
      await tester.pumpAndSettle();
      native.silent.add(one);
      await press(tester, 'Save');
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await tester.pump(const Duration(seconds: 30));
      await tester.pump(const Duration(milliseconds: 500));
      expect(answer, isNull);
      expect(find.textContaining('one does not answer'), findsOneWidget);
      await press(tester, 'Close anyway');
      expect(answer, AppExitResponse.exit);
    });

    testWidgets('a second time while the question is there does nothing', (tester) async {
      await start(tester);
      await go(tester, 'one:1');
      native.open[one] = ['Order 4711 is not saved'];
      await close(tester);
      await close(tester);
      expect(answer, AppExitResponse.cancel);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
    });
  });

  group('another page', () {
    testWidgets('of the same portlet asks it first; Cancel stays, also in the history', (tester) async {
      await start(tester);
      await go(tester, 'one:1');
      await go(tester, 'one:2');
      native.open[one] = ['Order 2 is not saved'];
      core.navigation.back();
      await tester.pumpAndSettle();
      expect(native.asked.last, '{"type":"mayLeave","reason":"page"}');
      await press(tester, 'Cancel');
      expect(core.pages.address, Address.tryParse('one:2'));
      core.navigation.back();
      await tester.pumpAndSettle();
      await press(tester, 'Discard');
      await tester.pumpAndSettle();
      expect(core.pages.address, Address.tryParse('one:1'));
      expect(core.navigation.canGoForward, isTrue);
    });

    testWidgets('of another portlet, or another place on the page, asks nobody, since nothing is lost', (tester) async {
      await start(tester);
      await go(tester, 'one:1');
      native.open[one] = ['Order 1 is not saved'];
      await go(tester, 'one:1?section=b');
      await go(tester, 'two:1');
      await go(tester, 'one:1?section=b');
      expect(native.asked, isEmpty);
      expect(find.byType(AlertDialog), findsNothing);
      expect('${core.pages.current!.id} ${core.pages.address}', 'org.a.one one:1?section=b');
    });

    // From two, while one behind it shows page 1 with something open.
    final ways = <String, Future<void> Function(WidgetTester)>{
      'a link': (tester) async => native.tell(two, OpenMessage(address: Address.tryParse('one:2')!).encode()),
      'the menu': (tester) => tester.tap(find.descendant(of: find.byType(MenuView), matching: find.text('one'))),
      'back': (tester) => tester.tap(find.byTooltip('Back')),
    };
    ways.forEach((way, act) {
      testWidgets('of a portlet in the background asks that one, by $way', (tester) async {
        await start(tester);
        await go(tester, 'one:before');
        await go(tester, 'two:1');
        // The person was on page 1 of the first portlet last, and back leads to the page before it.
        await go(tester, 'one:before');
        core.portlets[one]!.heard(PlaceMessage(address: Address.tryParse('one:before')!, title: 'x').encode());
        await go(tester, 'two:1');
        native.tell(one, PlaceMessage(address: Address.tryParse('one:1')!, title: 'Order 1').encode());
        native.open[one] = ['Order 1 is not saved'];
        native.calls.clear();
        native.asked.clear();
        final (back, forward) = (core.navigation.canGoBack, core.navigation.canGoForward);

        await act(tester);
        await tester.pumpAndSettle();
        expect(native.asked, ['{"type":"mayLeave","reason":"page"}']);
        expect(find.textContaining('Order 1 is not saved'), findsOneWidget);
        await press(tester, 'Cancel');
        await tester.pumpAndSettle();
        expect('${core.pages.current!.id} ${core.pages.address}', 'org.a.two two:1');
        expect((core.navigation.canGoBack, core.navigation.canGoForward), (back, forward));
        expect(native.calls.where((each) => each.contains('"show"')), isEmpty, reason: 'its page is as it was');

        await act(tester);
        await tester.pumpAndSettle();
        await press(tester, 'Save');
        await tester.pumpAndSettle();
        expect(core.pages.current!.id, one);
        expect(native.calls.where((each) => each.contains('"show"')), hasLength(1));
      });
    });
  });
}
