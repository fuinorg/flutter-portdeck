import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck/portdeck.dart';
import 'package:portdeck_api/portdeck_api.dart';

import '../loader/support.dart';

const added = 'org.example.machine.added';

void main() {
  late Directory root;
  late FakeNative native;
  late Portlets portlets;
  late Events events;
  final log = <String>[];

  setUp(() {
    root = Directory.systemTemp.createTempSync('portdeck');
    native = FakeNative();
    log.clear();
    void portlet(String name, Map<String, Object?> more) =>
        writePortlet(Directory('${root.path}/portlets'), 'org.a.$name', '1.0.0', more: more);
    List<Object> listens(String type, {bool wakes = false}) => [
      {'type': type, 'wakes': wakes},
    ];
    portlet('sender', {
      'sends': [added],
    });
    portlet('listener', {'listens': listens(added)});
    portlet('sleeper', {'listens': listens(added, wakes: true)});
    portlet('other', {'listens': listens('org.example.machine.removed', wakes: true)});
    portlets = Portlets.find(
      app: AppDefinition.check(
        '{"id": "org.example.app", "name": "App", "version": "1.0.0", "portlets": {"folders": ["portlets"]}}',
      ).value!,
      base: root,
      data: root,
      log: log.add,
      native: native,
      flutterVersion: '3.47.2',
      release: true,
      judge: trustAll,
    );
    events = Events(portlets, log: log.add);
  });
  tearDown(() => root.deleteSync(recursive: true));

  Portlet named(String name) => portlets['org.a.$name']!;

  Future<void> publish(Event event, {String from = 'sender'}) async {
    await named(from).start();
    native.tell('org.a.$from', PublishMessage(event: event).encode());
    await pumpEventQueue();
  }

  const event = Event(type: added, source: 'org.a.sender', subject: 'm7', data: {'secret': 'abc'});

  /// The events a portlet got.
  List<Map<String, Object?>> got(String name) => [
    for (final each in native.calls)
      if (each.startsWith('send org.a.$name '))
        (jsonDecode(each.substring('send org.a.$name '.length)) as Map)['event'] as Map<String, Object?>,
  ];

  test('those that listen get the event as it is, and no other does', () async {
    await named('listener').start();
    await named('other').start();
    await publish(event);
    expect(got('listener'), [event.toJson()]);
    expect(got('other'), isEmpty);
    expect(got('sender'), isEmpty);
    expect(log, isEmpty);
  });

  test('one that is not loaded gets nothing and stays so; with "wakes" it is loaded first', () async {
    await publish(event);
    expect(named('listener').state.value, PortletState.notStarted);
    expect(native.calls.where((each) => each.contains('sleeper')).map((each) => each.split(' ').first), [
      'load',
      'send',
    ]);
    expect(got('sleeper'), hasLength(1));
    expect(named('other').state.value, PortletState.notStarted);
  });

  test('one that is starting gets the events once it hears, in their order', () async {
    await named('sender').start();
    native.answers = false;
    final starting = named('listener').start();
    await publish(event);
    await publish(const Event(type: added, source: 'org.a.sender', subject: 'm8'));
    expect(got('listener'), isEmpty);
    native.tell('org.a.listener', const ReadyMessage().encode());
    await starting;
    await pumpEventQueue();
    expect(got('listener').map((each) => each['subject']), ['m7', 'm8']);
    native.tell('org.a.sleeper', const ReadyMessage().encode());
  });

  test('an event in the name of another portlet is refused and logged', () async {
    await named('listener').start();
    await publish(const Event(type: added, source: 'org.a.other'));
    expect(got('listener'), isEmpty);
    expect(log.single, 'refused an event of org.a.sender: it names "org.a.other" as its source');
  });

  test('an event of a type the sender does not name is refused and logged', () async {
    await publish(const Event(type: 'org.example.machine.removed', source: 'org.a.sender'));
    expect(got('other'), isEmpty);
    expect(named('other').state.value, PortletState.notStarted);
    expect(log.single, contains('its "sends" does not name the type "org.example.machine.removed"'));
  });

  test('a listener that cannot be loaded is logged, without the content of the event', () async {
    await named('sender').start();
    native.failure = 'no such library';
    await publish(event);
    await publish(event);
    expect(log.where((each) => each.contains('did not get the event')), hasLength(2));
    expect(log.join(), isNot(contains('abc')));
  });

  test('it can be asked who listens', () {
    expect(events.listenersTo(added).map((each) => each.id), ['org.a.listener', 'org.a.sleeper']);
  });
}
