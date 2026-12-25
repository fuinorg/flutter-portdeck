import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck_api/portdeck_api.dart';

typedef Json = Map<String, Object?>;

/// A portlet that uses every field.
Json whole() => {
  'id': 'org.example.organizations',
  'name': 'Organizations',
  'version': '1.2.0',
  'api': 1,
  'flutter': '3.47.2',
  'library': 'module.dylib',
  'maker': 'Example',
  'license': 'Apache-2.0',
  'website': 'https://example.org',
  'start': 'with-app',
  'settings': true,
  'help': true,
  'menu': {
    'id': 'organizations',
    'label': 'Organizations',
    'icon': 'domain',
    'opens': 'organizations:all',
    'count': 'total',
    'items': [
      {
        'each': 'projects',
        'id': 'project/{project}',
        'label': '{name}',
        'opens': 'project:{project}',
        'startsOpen': true,
        'order': 2,
        'items': [
          {'id': 'project/{project}/members', 'label': 'Members', 'opens': 'project:{project}?section=members'},
        ],
      },
    ],
  },
  'opens': [
    {'address': 'organizations', 'view': 'list'},
    {'address': 'project', 'view': 'project'},
  ],
  'actions': [
    {'id': 'add', 'label': 'Add', 'icon': 'add', 'place': 'toolbar', 'opens': 'project:new'},
    {'id': 'check', 'label': 'Check', 'place': 'search', 'does': 'check-all'},
  ],
  'sends': ['org.example.machine.added'],
  'listens': [
    {'type': 'org.example.stop', 'wakes': true},
  ],
  'offers': [
    {'service': 'org.example.connection', 'version': '1.4.0'},
  ],
  'needs': [
    {'service': 'org.example.login', 'version': '^1.2.0'},
  ],
};

List<String> faults(Json json, {bool built = true}) => [
  for (final each in Manifest.check(jsonEncode(json), built: built).faults) '$each',
];

void main() {
  test('reads every field', () {
    final checked = Manifest.check(jsonEncode(whole()), built: true);
    expect(checked.problems.join('\n'), '');
    final manifest = checked.value!;
    expect(manifest.id, 'org.example.organizations');
    expect('${manifest.version}', '1.2.0');
    expect(manifest.start, Start.withApp);
    expect((manifest.hasSettings, manifest.hasHelp), (true, true));
    expect(manifest.menu.single.all.map((each) => each.id), [
      'organizations',
      'project/{project}',
      'project/{project}/members',
    ]);
    expect(manifest.menu.single.items.single.startsOpen, isTrue);
    expect(manifest.opens.last, (kind: 'project', view: 'project'));
    expect(manifest.actions.map((each) => each.opens ?? each.does), ['project:new', 'check-all']);
    expect(manifest.listens.single, (type: 'org.example.stop', wakes: true));
    expect('${manifest.needs.single.version}', '^1.2.0');
  });

  test('a small file is enough, and starts on open', () {
    final checked = Manifest.check('{"id": "org.example.a", "name": "A", "version": "1.0.0", "api": 1}');
    expect(checked.problems, isEmpty);
    expect(checked.value!.start, Start.onOpen);
  });

  group('is refused:', () {
    // What is changed in the whole file, and what the team reads.
    final rules = <String, (void Function(Json), String)>{
      for (final field in ['id', 'name', 'version', 'api', 'flutter', 'library'])
        'without $field': ((json) => json.remove(field), '$field: is missing'),
      'a number as name': ((json) => json['name'] = 7, 'name: must be a text'),
      'an empty name': ((json) => json['name'] = ' ', 'name: must not be empty'),
      'an id that is no domain': (
        (json) => json['id'] = 'machines',
        'id: "machines" must be a domain written backwards and a name, in lower case, such as "org.example.machines"',
      ),
      'an id in upper case': (
        (json) => json['id'] = 'org.example.Machines',
        'id: "org.example.Machines" must be a domain',
      ),
      'a version with two numbers': (
        (json) => json['version'] = '1.2',
        'version: "1.2" must be a version with three numbers, such as "1.2.0"',
      ),
      'an API newer than the portal': (
        (json) => json['api'] = apiVersion + 1,
        'api: the portlet needs version ${apiVersion + 1} of the portlet API, this portal knows versions up to $apiVersion',
      ),
      'API version 0': ((json) => json['api'] = 0, 'api: must be 1 or more'),
      'a library in another folder': (
        (json) => json['library'] = '../other.dylib',
        'library: "../other.dylib" must be a file in the folder of the portlet, without a path',
      ),
      'a website that is none': (
        (json) => json['website'] = 'file:///etc/passwd',
        'website: "file:///etc/passwd" must be an address that begins with https://',
      ),
      'an unknown start': ((json) => json['start'] = 'later', 'start: "later" must be one of with-app, on-open'),
      'a kind that is no word': (
        (json) => opening(json)['address'] = 'a:b',
        'opens[0].address: "a:b" must be a word in lower case, such as "order"',
      ),
      'a kind named twice': (
        (json) => opening(json)['address'] = 'project',
        'opens[1].address: "project" is named twice',
      ),
      'a kind without a view': ((json) => opening(json).remove('view'), 'opens[0].view: is missing'),
      'opens as an object': ((json) => json['opens'] = {}, 'opens: must be a list in brackets'),
      'an opening that is a text': ((json) => json['opens'] = ['order'], 'opens[0]: must be an object in braces'),
      'an action with opens and does': (
        (json) => action(json)['does'] = 'x',
        'actions[0].opens: an action has either "opens" or "does"',
      ),
      'an action without either': (
        (json) => action(json).remove('opens'),
        'actions[0].opens: an action has either "opens" or "does"',
      ),
      'an action at no place': (
        (json) => action(json)['place'] = 'menu',
        'actions[0].place: "menu" must be one of toolbar, search',
      ),
      'an action used twice': (
        (json) => action(json)['id'] = 'check',
        'actions[1].id: "check" is used by another action',
      ),
      'an action to no address': (
        (json) => action(json)['opens'] = 'project',
        'actions[0].opens: "project" must be an address, such as "order:4711"',
      ),
      'an event without a domain': (
        (json) => json['sends'] = ['added'],
        'sends[0]: "added" must be a domain written backwards and a name',
      ),
      'listening to no type': ((json) => json['listens'] = [<String, Object?>{}], 'listens[0].type: is missing'),
      'wakes as a text': (
        (json) => ((json['listens']! as List).single as Json)['wakes'] = 'yes',
        'listens[0].wakes: must be true or false',
      ),
      'an offer in a range': (
        (json) => ((json['offers']! as List).single as Json)['version'] = '^1.0.0',
        'offers[0].version: "^1.0.0" must be a version with three numbers',
      ),
      'a need in no range': (
        (json) => ((json['needs']! as List).single as Json)['version'] = 'new',
        'needs[0].version: "new" must be a range of versions, such as "^1.2.0"',
      ),
    };
    rules.forEach((name, rule) {
      test(name, () {
        final (change, expected) = rule;
        final json = whole();
        change(json);
        expect(faults(json), contains(startsWith(expected)));
        expect(Manifest.check(jsonEncode(json), built: true).value, isNull);
      });
    });

    test('text that is not JSON, with the line', () {
      expect(
        '${Manifest.check('{\n  "id": x\n}').faults.single}',
        startsWith('the file is not valid JSON in line 2: '),
      );
    });

    test('a list instead of an object', () {
      expect('${Manifest.check('[]').faults.single}', 'must be an object in braces');
    });
  });

  test('a newer API is the only reason named', () {
    final json = whole()
      ..['api'] = 9
      ..['start'] = 'a word of version 9';
    expect(faults(json), hasLength(1));
  });

  test('flutter and library may be missing before the build', () {
    final json = whole()
      ..remove('flutter')
      ..remove('library');
    expect(faults(json, built: false), isEmpty);
  });

  test('all faults are named at once', () {
    final json = whole()
      ..remove('name')
      ..['version'] = 'x';
    expect(faults(json), hasLength(2));
  });

  test('an unknown field is a hint and does not refuse the file', () {
    final checked = Manifest.check(jsonEncode(whole()..['colour'] = 'red'), built: true);
    expect('${checked.hints.single}', 'colour: is not a known field and is ignored');
    expect(checked.value, isNotNull);
  });

  test('an unknown icon is a hint', () {
    final json = whole();
    (json['menu']! as Json)['icon'] = 'broom';
    final checked = Manifest.check(jsonEncode(json), built: true);
    expect('${checked.hints.single}', startsWith('menu.icon: "broom" is not a name of a Material icon'));
    expect(checked.value, isNotNull);
  });

  group('the version of Flutter', () {
    Manifest built(String? flutter) => Manifest.check(jsonEncode(whole()..['flutter'] = flutter)).value!;

    test('the same fits', () => expect(built('3.47.2').whyUnfit(flutterVersion: '3.47.2'), isNull));
    test('another does not, and both are named', () {
      expect(
        built('3.47.0').whyUnfit(flutterVersion: '3.47.2'),
        'the portlet was built with Flutter 3.47.0, the app with Flutter 3.47.2',
      );
    });
    test('none does not', () {
      expect(built(null).whyUnfit(flutterVersion: '3.47.2'), contains('does not say which version of Flutter'));
    });
  });

  group('links to kinds the portlet does not open', () {
    Json linking() => whole()
      ..['opens'] = [
        {'address': 'organizations', 'view': 'list'},
      ];

    test('are hints for the team', () {
      final checked = Manifest.check(jsonEncode(linking()), built: true);
      expect(checked.value, isNotNull);
      expect(checked.hints.map((each) => each.at), [
        'menu item "project/{project}"',
        'menu item "project/{project}/members"',
        'action "add"',
      ]);
      expect('${checked.hints.first}', contains('it leads nowhere'));
    });

    test('are dead if no portlet at all opens them', () {
      final one = Manifest.check(jsonEncode(linking())).value!;
      expect(deadLinks([one]), hasLength(3));
      expect(
        '${deadLinks([one]).last}',
        'org.example.organizations, action "add": opens "project:new", but no portlet opens "project"',
      );
      final other = Manifest.check(
        jsonEncode({
          'id': 'org.example.projects',
          'name': 'Projects',
          'version': '1.0.0',
          'api': 1,
          'opens': [
            {'address': 'project', 'view': 'one'},
          ],
        }),
      ).value!;
      expect(deadLinks([one, other]), isEmpty);
    });
  });
}

Json opening(Json json) => (json['opens']! as List).first as Json;
Json action(Json json) => (json['actions']! as List).first as Json;
