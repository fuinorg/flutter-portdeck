import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck/portdeck.dart';

typedef Json = Map<String, Object?>;

/// The example of the design, with every field.
Json whole() => {
  'id': 'org.example.workshop',
  'name': 'Workshop',
  'version': '1.0.0',
  'icon': 'icon.png',
  'start': 'orders:all',
  'portlets': <String, Object?>{
    'folders': ['portlets'],
    'trustedKeys': ['keys/example.pub'],
  },
  'theme': <String, Object?>{'color': '#006a6a', 'font': 'Georgia', 'textSize': 1.2, 'brightness': 'dark'},
  'menu': ['org.example.orders', 'org.fuin.portdeck.inbox', '---', 'org.example.machines', 'org.example.organizations'],
  'belowMenu': [
    {'id': 'refresh', 'label': 'Refresh', 'icon': 'refresh', 'sends': 'org.fuin.portdeck.refresh'},
  ],
  'toolbar': [
    {'id': 'stop', 'label': 'Stop everything', 'icon': 'back_hand', 'urgent': true, 'sends': 'org.example.stop'},
    {'builtIn': 'search'},
    {'portlets': true},
    {'builtIn': 'options'},
    {'builtIn': 'about'},
  ],
  'context': ['project'],
  'openWith': {'order': 'org.example.orders'},
};

Json first(Json json, String list) => (json[list]! as List).first as Json;

void main() {
  test('reads every field', () {
    final checked = AppDefinition.check(jsonEncode(whole()));
    expect(checked.problems.join('\n'), '');
    final app = checked.value!;
    expect((app.id, app.name, '${app.version}', app.icon), ('org.example.workshop', 'Workshop', '1.0.0', 'icon.png'));
    expect('${app.start}', 'orders:all');
    expect((app.folders.single, app.trustedKeys.single), ('portlets', 'keys/example.pub'));
    expect((app.color, app.font, app.textSize, app.brightness), (0xff006a6a, 'Georgia', 1.2, AppBrightness.dark));
    expect(app.belowMenu.single.sends, 'org.fuin.portdeck.refresh');
    expect(app.toolbar.first, isA<Control>().having((each) => each.urgent, 'urgent', isTrue));
    expect(app.toolbar.skip(1), [BuiltIn.search, isA<PortletActions>(), BuiltIn.options, BuiltIn.about]);
    expect(app.context, ['project']);
    expect(app.openWith, {'order': 'org.example.orders'});
  });

  test('an app that names no portlet is fine', () {
    final checked = AppDefinition.check('{"id": "org.example.a", "name": "A", "version": "1.0.0"}');
    expect(checked.problems, isEmpty);
    expect(checked.value!.start, isNull);
  });

  group('is refused:', () {
    final rules = <String, (void Function(Json), String)>{
      for (final field in ['id', 'name', 'version'])
        'without $field': ((json) => json.remove(field), '$field: is missing'),
      'an id that is no domain': (
        (json) => json['id'] = 'workshop',
        'id: "workshop" must be a domain written backwards',
      ),
      'a version with two numbers': (
        (json) => json['version'] = '1.0',
        'version: "1.0" must be a version with three numbers, such as "1.2.0"',
      ),
      'a start that is no address': ((json) => json['start'] = 'orders', 'start: "orders" must be an address, such as'),
      'folders as a text': (
        (json) => (json['portlets']! as Json)['folders'] = 'portlets',
        'portlets.folders: must be a list in brackets',
      ),
      'a key that is no text': (
        (json) => (json['portlets']! as Json)['trustedKeys'] = [1],
        'portlets.trustedKeys[0]: 1 must be a text',
      ),
      'a color by name': (
        (json) => (json['theme']! as Json)['color'] = 'teal',
        'theme.color: "teal" must be a color such as "#006a6a"',
      ),
      'a text size that nobody can read': (
        (json) => (json['theme']! as Json)['textSize'] = 0.1,
        'theme.textSize: must be from 0.5 to 3.0',
      ),
      'a text size in words': (
        (json) => (json['theme']! as Json)['textSize'] = 'large',
        'theme.textSize: must be a number',
      ),
      'an unknown brightness': (
        (json) => (json['theme']! as Json)['brightness'] = 'dim',
        'theme.brightness: "dim" must be one of system, light, dark',
      ),
      'a menu entry that is no id': (
        (json) => json['menu'] = ['org.example.orders', '--'],
        'menu[1]: "--" must be the id of a portlet, such as "org.example.machines", or "---" for a line',
      ),
      'a portlet twice in the menu': (
        (json) => json['menu'] = ['org.example.orders', '---', 'org.example.orders'],
        'menu[2]: "org.example.orders" stands in the menu twice',
      ),
      'a control without an event': (
        (json) => first(json, 'belowMenu').remove('sends'),
        'belowMenu[0].sends: is missing',
      ),
      'a control without an icon': ((json) => first(json, 'belowMenu').remove('icon'), 'belowMenu[0].icon: is missing'),
      'a control that sends no type': (
        (json) => first(json, 'toolbar')['sends'] = 'stop',
        'toolbar[0].sends: "stop" must be a domain written backwards',
      ),
      'two controls with one id': (
        (json) => first(json, 'toolbar')['id'] = 'refresh',
        'toolbar[0].id: "refresh" is used by another control',
      ),
      'an unknown button of the portal': (
        (json) => json['toolbar'] = [
          {'builtIn': 'print'},
        ],
        'toolbar[0].builtIn: "print" must be one of search, options, about',
      ),
      'a button of the portal twice': (
        (json) => json['toolbar'] = [
          {'builtIn': 'search'},
          {'builtIn': 'search'},
        ],
        'toolbar[1].builtIn: stands in the toolbar twice',
      ),
      'the actions twice': (
        (json) => json['toolbar'] = [
          {'portlets': true},
          {'portlets': true},
        ],
        'toolbar[1].portlets: stands in the toolbar twice',
      ),
      'a button of two kinds': (
        (json) => first(json, 'toolbar')['builtIn'] = 'search',
        'toolbar[0]: must have exactly one of builtIn, sends or portlets',
      ),
      'a button of no kind': (
        (json) => json['toolbar'] = [
          {'label': 'Stop'},
        ],
        'toolbar[0]: must have exactly one of builtIn, sends or portlets',
      ),
      'portlets that are not true': (
        (json) => json['toolbar'] = [
          {'portlets': false},
        ],
        'toolbar[0].portlets: must be true',
      ),
      'openWith for no kind': (
        (json) => json['openWith'] = {'order:1': 'org.example.orders'},
        'openWith.order:1: the name before the colon must be a word in lower case',
      ),
      'openWith to no portlet': (
        (json) => json['openWith'] = {'order': 'orders'},
        'openWith.order: "orders" must be a domain written backwards',
      ),
    };
    rules.forEach((name, rule) {
      test(name, () {
        final json = whole();
        rule.$1(json);
        final checked = AppDefinition.check(jsonEncode(json));
        expect(checked.faults.map((each) => '$each'), [startsWith(rule.$2)]);
        expect(checked.value, isNull);
      });
    });

    test('text that is not JSON', () {
      expect('${AppDefinition.check('{').faults.single}', startsWith('the file is not valid JSON'));
    });
  });

  test('an unknown field is a hint, with its place', () {
    final checked = AppDefinition.check(jsonEncode(whole()..['theme'] = {'colour': '#006a6a'}));
    expect('${checked.hints.single}', 'theme.colour: is not a known field and is ignored');
    expect(checked.value, isNotNull);
  });

  group('the order of the menu', () {
    List<List<String>> arranged(List<String> menu, List<String> installed) =>
        AppDefinition.check(jsonEncode(whole()..['menu'] = menu)).value!.arrange(installed);

    test('is that of the file, with lines between groups', () {
      expect(arranged(['org.a.b', '---', 'org.a.c'], ['org.a.c', 'org.a.b']), [
        ['org.a.b'],
        ['org.a.c'],
      ]);
    });
    test('has unnamed portlets at the end', () {
      expect(arranged(['org.a.b'], ['org.a.x', 'org.a.b', 'org.a.c']), [
        ['org.a.b', 'org.a.x', 'org.a.c'],
      ]);
    });
    test('skips a name without a portlet, and a line that separates nothing', () {
      expect(arranged(['---', 'org.a.x', '---', 'org.a.b', '---', '---', 'org.a.y', '---'], ['org.a.b']), [
        ['org.a.b'],
      ]);
    });
    test('is empty without portlets', () => expect(arranged(['org.a.b', '---'], []), isEmpty));
  });
}
