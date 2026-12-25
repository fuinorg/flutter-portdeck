import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck_api/portdeck_api.dart';

void main() {
  test('the API version is the first one', () => expect(apiVersion, 1));

  final address = Address.tryParse('order:4711?section=payments')!;
  final event = Event(
    type: 'org.example.machine.added',
    source: 'org.example.machines',
    subject: 'm7',
    time: DateTime.utc(2026, 1, 31, 12),
    data: {'id': 'm7'},
  );

  group('arrives as it was sent:', () {
    final log = <String>[];
    void same(Message sent, Message? Function(String, void Function(String)) decode) => test(sent.type, () {
      final got = decode(sent.encode(), log.add);
      expect(log, isEmpty);
      expect(got.runtimeType, sent.runtimeType);
      expect(got!.encode(), sent.encode());
      expect(jsonDecode(sent.encode()), containsPair('type', sent.type));
    });

    for (final each in <PortalMessage>[
      const ListMessage(name: 'members', values: {'project': 'website'}),
      ViewMessage(kind: ViewKind.page, address: address),
      const ViewMessage(kind: ViewKind.help),
      ShowMessage(address: address),
      const ShownMessage(),
      const HiddenMessage(),
      const CanOpenAnswer(kind: 'order', can: false),
      const MayLeaveMessage(reason: LeaveReason.app),
      const SaveMessage(),
      const DiscardMessage(),
      const ThemeMessage(values: {'dark': true}),
      const FocusMessage(has: false),
      EventMessage(event: event),
    ]) {
      same(each, PortalMessage.decode);
    }
    for (final each in <PortletMessage>[
      const ReadyMessage(),
      const DrawnMessage(view: 1),
      const FailedMessage(reason: 'no network'),
      const ItemsMessage(
        name: 'projects',
        entries: [
          {'project': 'website', 'name': 'Website'},
        ],
      ),
      const ItemsMessage(name: 'projects', error: 'no network'),
      const ValueMessage(name: 'total', value: 2),
      const ValueMessage(name: 'total'),
      const MenuMessage(definition: {'id': 'a'}),
      const CanOpenMessage(kind: 'order'),
      OpenMessage(address: address),
      BrowseMessage(url: Uri.parse('https://example.org/a?b=c#d')),
      AlertMessage(name: 'a/7', title: 'Disk full', text: 'No space left', address: address),
      AlertMessage(name: 'a/7', title: 'Disk full', address: address),
      const AlertGoneMessage(name: 'a/7'),
      PlaceMessage(address: address, title: 'Order 4711'),
      const LeaveAnswer(open: ['Order 4711 is not saved']),
      const LeftMessage(),
      const LeftMessage(error: 'the disk is full'),
      const LeaveViewMessage(),
      PublishMessage(event: event),
    ]) {
      same(each, PortletMessage.decode);
    }
  });

  test('numbers in an entry become texts', () {
    final got = PortletMessage.decode('{"type": "items", "name": "a", "entries": [{"id": 7, "name": null}]}', fail);
    expect((got! as ItemsMessage).entries, [
      {'id': '7'},
    ]);
  });

  group('is ignored and logged:', () {
    final rules = <String, (String, String)>{
      'an unknown type': ('{"type": "dance"}', 'ignored a message of the unknown type "dance"'),
      'a message of the other side': ('{"type": "show", "address": "a:1"}', 'of the unknown type "show"'),
      'no type': ('{}', 'type: is missing'),
      'no JSON': ('show', 'not valid JSON'),
      'a missing field': ('{"type": "canOpen"}', 'ignored a message of the type "canOpen": kind: is missing'),
      'a field of the wrong kind': ('{"type": "failed", "reason": 7}', 'reason: must be a text'),
      'an address that is none': ('{"type": "open", "address": "orders"}', 'address: must be an address'),
      'a link to a file': (
        '{"type": "browse", "url": "file:///etc/passwd"}',
        'url: must begin with https:// or http://',
      ),
      'a link to a program': ('{"type": "browse", "url": "ssh://host"}', 'url: must begin with https:// or http://'),
      'a value that is a list': ('{"type": "value", "name": "a", "value": []}', 'value: must be a number or a text'),
      'an entry that is a text': ('{"type": "items", "name": "a", "entries": ["b"]}', 'entries[0]: must be an object'),
      'a menu without content': ('{"type": "menu"}', 'definition: is missing'),
      'an event without a source': (
        '{"type": "publish", "event": {"type": "org.example.stop"}}',
        'event.source: is missing',
      ),
      'an event at no time': (
        '{"type": "publish", "event": {"type": "org.example.stop", "source": "org.example.a", "time": "noon"}}',
        'event.time: "noon" must be a time',
      ),
    };
    rules.forEach((name, rule) {
      test(name, () {
        final log = <String>[];
        expect(PortletMessage.decode(rule.$1, log.add), isNull);
        expect(log.single, contains(rule.$2));
      });
    });
  });

  test('a portlet ignores an unknown reason to leave', () {
    final log = <String>[];
    expect(PortalMessage.decode('{"type": "mayLeave", "reason": "lunch"}', log.add), isNull);
    expect(log.single, contains('must be one of page, app'));
  });

  test('an unknown field of a known message does not matter', () {
    expect(PortletMessage.decode('{"type": "canOpen", "kind": "order", "since": 2}', fail), isA<CanOpenMessage>());
  });

  test('the content of a faulty message is not logged', () {
    final log = <String>[];
    PortletMessage.decode('{"type": "publish", "event": {"type": "org.example.stop", "data": "secret"}}', log.add);
    expect(log.single, isNot(contains('secret')));
  });
}
