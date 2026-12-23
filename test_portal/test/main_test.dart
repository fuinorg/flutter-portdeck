import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck_api/portlet.dart';
import 'package:portdeck_test_portal/main.dart';
import 'package:portdeck_test_portal/test_portal.dart';

void main() {
  Future<Session> start(WidgetTester tester, [BuiltInPortlet? portlet]) async {
    tester.view
      ..physicalSize = const Size(1200, 1400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final session = Session(portlet ?? sample);
    await tester.pumpWidget(TestPortal(session: session));
    await tester.pumpAndSettle();
    return session;
  }

  Future<void> press(WidgetTester tester, String button) async {
    await tester.tap(find.text(button));
    await tester.pumpAndSettle();
  }

  List<String> said(Session session, Side side) => [
    for (final each in session.record)
      if (each.side == side) each.text,
  ];

  testWidgets('a portlet runs alone and gets the look and a view as in an app', (tester) async {
    final session = await start(tester);
    expect(find.text('page sample:all'), findsOneWidget);
    expect(find.text('Title: Sample all'), findsOneWidget);
    expect(said(session, Side.portlet).first, '{"type":"ready"}');
    expect(said(session, Side.note), isEmpty);
  });

  testWidgets('each message of the portal has a button, and its answer is recorded', (tester) async {
    final session = await start(tester);
    // The button, the message it sends, and the answer.
    for (final (button, sent, answer) in [
      ('Show', '{"type":"show","address":"sample:all"}', null),
      ('Help', '{"type":"view","kind":"help"}', null),
      (
        'View',
        '{"type":"view","kind":"page","address":"sample:all"}',
        '{"type":"place","address":"sample:all","title":"Sample all"}',
      ),
      ('Seen', '{"type":"shown"}', null),
      ('Hidden', '{"type":"hidden"}', null),
      ('Keyboard', '{"type":"focus","has":true}', null),
      ('No keyboard', '{"type":"focus","has":false}', null),
      ('List things', '{"type":"list","name":"things","values":{}}', '"thing":"valve"'),
      ('Another page?', '{"type":"mayLeave","reason":"page"}', '{"type":"leaveAnswer","open":[]}'),
      ('Close the app?', '{"type":"mayLeave","reason":"app"}', '{"type":"leaveAnswer","open":[]}'),
      ('Save', '{"type":"save"}', '{"type":"left"}'),
      ('Discard', '{"type":"discard"}', '{"type":"left"}'),
      ('Dark', '"dark":true', null),
      ('Text 150 %', '"textSize":1.5', null),
    ]) {
      session.clear();
      await press(tester, button);
      expect(said(session, Side.portal).single, contains(sent), reason: button);
      if (answer != null) expect(said(session, Side.portlet).single, contains(answer), reason: button);
    }
    expect(Theme.of(tester.element(find.text('Publish an event'))).brightness, Brightness.dark);
  });

  testWidgets('events are recorded with sender and listeners, and arrive', (tester) async {
    final session = await start(tester);
    await press(tester, 'Publish an event');
    expect(said(session, Side.note), [
      'event "org.example.sample.pressed" from org.example.sample, heard by org.example.sample',
    ]);
    expect(find.text('heard 1 from org.example.sample'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Content'), '{"id": 7}');
    await press(tester, 'Send event');
    expect(find.text('heard {id: 7} from org.example.other'), findsOneWidget);
  });

  testWidgets('a link to another portlet is recorded, since there is none here', (tester) async {
    final session = await start(tester);
    await press(tester, 'To another portlet');
    expect(said(session, Side.note).single, '"machine:m7" leads to another portlet');
  });

  test('what the portal would refuse is named', () async {
    late PortalLink portal;
    final session = Session(
      BuiltInPortlet(
        description: sample.description,
        start: (link) {
          portal = link;
          return const SizedBox();
        },
      ),
    );
    Event event(String type, String source) => Event(type: type, source: source);
    portal
      ..send(PublishMessage(event: event('org.example.sample.pressed', 'org.example.other')))
      ..send(PublishMessage(event: event('org.example.unnamed', 'org.example.sample')))
      ..send(PlaceMessage(address: Address.tryParse('machine:1')!, title: 'x'))
      ..send(const MenuMessage(definition: {'id': 'a'}));
    await pumpEventQueue();
    final notes = said(session, Side.note);
    expect(notes[0], 'refused: the source must be "org.example.sample"');
    expect(notes[1], 'refused: "sends" in portlet.json does not name "org.example.unnamed"');
    expect(notes[2], contains('not an address of this portlet'));
    expect(notes[3], startsWith('menu, fault: menu.label: is missing'));
  });

  testWidgets('a portlet that cannot run says why', (tester) async {
    final session = await start(tester, BuiltInPortlet(description: '{"api": 1}', start: (_) => const SizedBox()));
    expect(find.textContaining('does not run'), findsOneWidget);
    expect(said(session, Side.note).first, startsWith('portlet.json, fault: id: is missing'));
    final broken = Session(BuiltInPortlet(description: sample.description, start: (_) => throw StateError('no data')));
    expect(said(broken, Side.note).single, 'the portlet did not start: Bad state: no data');
  });
}
