import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck_api/portlet.dart';
import 'package:portdeck_example_orders/orders.dart';
import 'package:portdeck_test_portal/test_portal.dart';

/// The portlet runs in the test portal, without the other one of the example.
void main() {
  Future<Session> start(WidgetTester tester, {String data = '', bool linksLead = true}) async {
    tester.view
      ..physicalSize = const Size(1200, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final session = Session(
      BuiltInPortlet(description: File('portlet.json').readAsStringSync(), start: startOrders),
      data: data,
    )..linksLead = linksLead;
    await tester.pumpWidget(TestPortal(session: session));
    await tester.pumpAndSettle();
    return session;
  }

  Future<void> show(WidgetTester tester, Session session, String address) async {
    session.send(ShowMessage(address: Address.tryParse(address)!));
    await tester.pumpAndSettle();
  }

  Iterable<String> said(Session session, Side side) =>
      session.record.where((each) => each.side == side).map((each) => each.text);

  testWidgets('portlet.json has nothing to complain about, except that others show machines', (tester) async {
    final session = await start(tester);
    expect(session.manifest!.id, 'org.example.orders');
    expect(said(session, Side.note), isEmpty);
    expect(find.text('Order 4711'), findsOneWidget);
  });

  testWidgets('an order leads to its machine if anybody shows machines', (tester) async {
    final session = await start(tester);
    await show(tester, session, 'order:4711');
    expect(session.title, 'Order 4711');
    await tester.tap(find.text('Made on machine m7'));
    await tester.pumpAndSettle();
    expect(said(session, Side.note).last, '"machine:m7" leads to another portlet');
  });

  testWidgets('without such a portlet the machine is only text', (tester) async {
    final session = await start(tester, linksLead: false);
    await show(tester, session, 'order:4711');
    expect(find.text('Made on machine m7'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Made on machine m7'), findsNothing);
  });

  testWidgets('a note is open until it is saved, and is there after a restart', (tester) async {
    final folder = Directory.systemTemp.createTempSync('orders');
    addTearDown(() => folder.deleteSync(recursive: true));
    final session = await start(tester, data: folder.path);
    await show(tester, session, 'order:4711');
    await tester.enterText(find.widgetWithText(TextField, 'Note'), 'urgent');
    await tester.tap(find.text('Close the app?'));
    await tester.pumpAndSettle();
    expect(said(session, Side.portlet).last, contains('The note to order 4711 is not saved'));
    await tester.runAsync(() async {
      session.send(const SaveMessage());
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(said(session, Side.portlet).last, '{"type":"left"}');

    await tester.pumpWidget(const SizedBox());
    final again = await start(tester, data: folder.path);
    await show(tester, again, 'order:4711');
    expect(find.text('urgent'), findsOneWidget);
  });

  testWidgets('it hears of a new machine', (tester) async {
    final session = await start(tester);
    session.publish(
      const Event(type: 'org.example.machine.added', source: 'org.example.other', data: {'id': 'm9', 'name': 'Robot'}),
    );
    await tester.pumpAndSettle();
    expect(find.text('There is a new machine: Robot'), findsOneWidget);
    expect(said(session, Side.portlet).last, '{"type":"value","name":"news","value":"new"}');
  });

  testWidgets('its pages can be used from a width of 390 points on', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final run = BuiltInRun(startOrders, heard: (_) {});
    await tester.pumpWidget(run.view);
    for (final address in ['orders:all', 'order:4711']) {
      run.send(ViewMessage(kind: ViewKind.page, address: Address.tryParse(address)).encode());
      // Text that does not fit would be an exception.
      await tester.pumpAndSettle();
    }
  });
}
