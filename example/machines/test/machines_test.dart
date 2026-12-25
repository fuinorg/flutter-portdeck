import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck_api/portlet.dart';
import 'package:portdeck_example_machines/machines.dart';
import 'package:portdeck_test_portal/test_portal.dart';

/// The portlet runs in the test portal, without the other one of the example.
void main() {
  Future<Session> start(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(1200, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final session = Session(BuiltInPortlet(description: File('portlet.json').readAsStringSync(), start: startMachines));
    await tester.pumpWidget(TestPortal(session: session));
    await tester.pumpAndSettle();
    return session;
  }

  Iterable<String> said(Session session) =>
      session.record.where((each) => each.side == Side.portlet).map((each) => each.text);

  testWidgets('it tells at its start that a machine is hot, and cools it on request', (tester) async {
    final session = await start(tester);
    expect(said(session), contains(contains('Build box is hot')));
    session.publish(
      const Event(
        type: Note.actionType,
        source: 'org.fuin.portdeck.inbox',
        subject: 'hot-m7',
        data: {'portlet': 'org.example.machines', 'does': 'cool'},
      ),
    );
    await tester.pumpAndSettle();
    expect(said(session).last, contains(Note.goneType));
    expect(find.text('35 °C'), findsOneWidget);
  });

  testWidgets('a new machine is in the menu and is told to others', (tester) async {
    final session = await start(tester);
    session.clear();
    await tester.tap(find.text('Set up a machine'));
    await tester.pumpAndSettle();
    expect(said(session), [
      '{"type":"value","name":"total","value":3}',
      contains('"machine":"m9"'),
      contains('"type":"org.example.machine.added"'),
    ]);
  });

  testWidgets('an address leads to a place that was out of sight', (tester) async {
    final session = await start(tester);
    session.send(ShowMessage(address: Address.tryParse('machine:m7')!));
    await tester.pumpAndSettle();
    final view = tester.getRect(find.byType(SingleChildScrollView).last);
    expect(tester.getTopLeft(find.text('Temperature')).dy, greaterThan(view.bottom));
    session.send(ShowMessage(address: Address.tryParse('machine:m7?section=temperature')!));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Temperature')).dy, lessThan(view.bottom));
  });

  testWidgets('the last entry of the history is one hour ago', (tester) async {
    final session = await start(tester);
    session.send(ShowMessage(address: Address.tryParse('machine:m7')!));
    await tester.pumpAndSettle();
    expect(find.text('2 hours ago: it ran'), findsOneWidget);
    expect(find.text('1 hour ago: it ran'), findsOneWidget);
  });

  testWidgets('its settings hold for all its pages', (tester) async {
    await start(tester);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Temperatures in Fahrenheit'));
    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();
    expect(find.text('105 °F'), findsOneWidget);
  });

  testWidgets('its pages can be used from a width of 390 points on', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final run = BuiltInRun(startMachines, heard: (_) {});
    await tester.pumpWidget(run.view);
    for (final address in ['machines:all', 'machine:m7']) {
      run.send(ViewMessage(kind: ViewKind.page, address: Address.tryParse(address)).encode());
      // Text that does not fit would be an exception.
      await tester.pumpAndSettle();
    }
  });
}
