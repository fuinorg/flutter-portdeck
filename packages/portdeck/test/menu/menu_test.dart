import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck/portdeck.dart';
import 'package:portdeck/src/menu/icons.g.dart';
import 'package:portdeck_api/checking.dart';
import 'package:portdeck_api/portdeck_api.dart';

import '../loader/support.dart';

typedef Json = Map<String, Object?>;

/// The example of the design: an item for each project, and members below each.
const organizations = <String, Object?>{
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
        'badge': 'news',
        'items': [
          {
            'id': 'project/{project}/members',
            'label': 'Members of {name}',
            'opens': 'project:{project}?section=members',
          },
        ],
      },
    ],
  },
  'opens': [
    {'address': 'organizations', 'view': 'list'},
    {'address': 'project', 'view': 'project'},
  ],
};

Json simple(String name, [Json more = const {}]) => {
  'menu': {'id': name, 'label': name, 'icon': 'home', 'opens': '$name:all', ...more},
  'opens': [
    {'address': name, 'view': 'x'},
  ],
};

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

  Future<void> start(
    WidgetTester tester,
    Map<String, Json> portlets, {
    List<String> menu = const [],
    double height = 600,
  }) async {
    tester.view
      ..physicalSize = Size(1000, height)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    portlets.forEach(
      (name, more) => writePortlet(Directory('${root.path}/portlets'), 'org.a.$name', '1.0.0', more: more),
    );
    final app = AppDefinition.check(
      jsonEncode({
        'id': 'org.example.app',
        'name': 'App',
        'version': '1.0.0',
        'menu': menu,
        'portlets': {
          'folders': ['portlets'],
        },
      }),
    ).value!;
    core = PortalCore.of(
      app,
      Portlets.find(
        app: app,
        base: root,
        data: root,
        log: log.add,
        native: native,
        flutterVersion: '3.47.2',
        release: true,
        judge: trustAll,
      ),
      log: log.add,
    );
    addTearDown(core.dispose);
    await tester.pumpWidget(Portal(core));
    await tester.pump();
  }

  Future<void> tell(WidgetTester tester, String name, PortletMessage message) async {
    native.tell('org.a.$name', message.encode());
    await tester.pump();
    await tester.pump();
  }

  ItemsMessage projects(List<String> names) => ItemsMessage(
    name: 'projects',
    entries: [
      for (final each in names) {'project': each.toLowerCase(), 'name': each},
    ],
  );

  Future<void> press(WidgetTester tester, String what) async {
    await tester.tap(find.byTooltip(what).evaluate().isEmpty ? find.text(what) : find.byTooltip(what));
    await tester.pump();
    await tester.pump();
  }

  /// The texts of the menu from top to bottom.
  List<String> shown(WidgetTester tester) {
    final texts = find.descendant(of: find.byType(MenuView), matching: find.byType(Text)).evaluate().toList()
      ..sort(
        (a, b) =>
            tester.getTopLeft(find.byWidget(a.widget)).dy.compareTo(tester.getTopLeft(find.byWidget(b.widget)).dy),
      );
    return [for (final each in texts) (each.widget as Text).data!];
  }

  Iterable<String> asked(String name) =>
      native.calls.where((each) => each.startsWith('send org.a.$name {"type":"list"'));

  testWidgets('all main items are there at the start, in the order of the app, and nothing is loaded', (tester) async {
    await start(
      tester,
      {'one': simple('one'), 'two': simple('two'), 'three': simple('three'), 'silent': {}},
      menu: ['org.a.two', '---', 'org.a.one'],
    );
    expect(shown(tester), ['two', 'one', 'three']);
    expect(find.descendant(of: find.byType(MenuView), matching: find.byType(Divider)), findsOneWidget);
    expect(native.calls, isEmpty);
  });

  testWidgets('an item for each entry of a list, on several levels, asked for each time it opens', (tester) async {
    await start(tester, {'org': organizations});
    await press(tester, 'Open Organizations');
    expect(shown(tester), ['Organizations', 'Loading …']);
    expect(asked('org'), ['send org.a.org {"type":"list","name":"projects","values":{}}']);
    await tell(tester, 'org', projects(['Website', 'Shop']));
    expect(shown(tester), ['Organizations', 'Website', 'Shop']);
    await press(tester, 'Open Shop');
    expect(shown(tester), ['Organizations', 'Website', 'Shop', 'Members of Shop']);
    await press(tester, 'Members of Shop');
    expect(native.calls, contains('open org.a.org page project:shop?section=members'));

    await press(tester, 'Close Organizations');
    expect(shown(tester), ['Organizations']);
    await press(tester, 'Open Organizations');
    expect(asked('org'), hasLength(2));
    expect(shown(tester), [
      'Organizations',
      'Website',
      'Shop',
      'Members of Shop',
    ], reason: 'the old ones stay meanwhile');
  });

  testWidgets('a press on an item opens its page and what is below it', (tester) async {
    await start(tester, {'org': organizations});
    await press(tester, 'Organizations');
    expect(native.calls, contains('open org.a.org page organizations:all'));
    expect(asked('org'), hasLength(1));
  });

  testWidgets('an error is shown in words, and what was there stays', (tester) async {
    await start(tester, {'org': organizations});
    await press(tester, 'Open Organizations');
    await tell(tester, 'org', const ItemsMessage(name: 'projects', error: 'no network'));
    expect(shown(tester), ['Organizations', 'no network']);
    await tell(tester, 'org', projects(['Shop']));
    expect(shown(tester), ['Organizations', 'Shop']);
    await tell(tester, 'org', const ItemsMessage(name: 'projects', error: 'no network'));
    expect(shown(tester), ['Organizations', 'Shop', 'no network']);
  });

  testWidgets('a portlet that cannot start is named as the error', (tester) async {
    native.failure = 'no such library';
    await start(tester, {'org': organizations});
    await press(tester, 'Open Organizations');
    expect(shown(tester), ['Organizations', 'no such library']);
  });

  testWidgets('a change leaves open items, selection and place', (tester) async {
    final names = [for (var at = 10; at < 40; at++) 'P$at'];
    await start(tester, {'org': organizations}, height: 400);
    await press(tester, 'Open Organizations');
    await tell(tester, 'org', projects(names));
    await tester.drag(find.byType(MenuView), const Offset(0, -500));
    await tester.pump();
    await press(tester, 'Open P20');
    await press(tester, 'P20');
    final place = tester.getTopLeft(find.text('P20'));
    expect(core.menu.selected!.label, 'P20');

    await tell(tester, 'org', projects(['New', 'Newer', ...names.where((each) => each != 'P12')]));
    expect(tester.getTopLeft(find.text('P20')), place);
    expect(find.text('Members of P20'), findsOneWidget);
    expect(core.menu.selected!.label, 'P20');
    expect(core.pages.notice, isNull);
    expect(native.calls.where((each) => each.contains('"show"')), isEmpty);
  });

  testWidgets('if the item of the page disappears, the nearest above is opened, with the reason', (tester) async {
    await start(tester, {'org': organizations});
    await press(tester, 'Open Organizations');
    await tell(tester, 'org', projects(['Website', 'Shop']));
    await press(tester, 'Open Shop');
    await press(tester, 'Members of Shop');
    native.calls.clear();
    await tell(tester, 'org', projects(['Website']));
    expect(native.calls, contains('send org.a.org {"type":"show","address":"organizations:all"}'));
    expect(find.text('"Members of Shop" is no longer there.'), findsOneWidget);
    expect(core.menu.selected!.label, 'Organizations');
    await tester.tap(find.byTooltip('Close'));
    await tester.pump();
    expect(find.textContaining('no longer there'), findsNothing);
  });

  testWidgets('the selection follows the page, also to a place on it and to one without an item', (tester) async {
    await start(tester, {'org': organizations});
    await press(tester, 'Organizations');
    await tell(tester, 'org', projects(['Shop']));
    PlaceMessage at(String address) => PlaceMessage(address: Address.tryParse(address)!, title: 'x');
    await tell(tester, 'org', at('project:shop?section=news'));
    expect(core.menu.selected!.label, 'Shop');
    await tell(tester, 'org', at('project:unknown'));
    expect(core.menu.selected!.label, 'Organizations');
    expect(core.pages.notice, isNull, reason: 'the portlet went there itself');
  });

  testWidgets('numbers and marks come from the portlet or from the entry, and go again', (tester) async {
    await start(tester, {'org': organizations});
    await press(tester, 'Open Organizations');
    await tell(tester, 'org', const ValueMessage(name: 'total', value: 7));
    expect(shown(tester), containsAll(['Organizations', '7']));
    await tell(
      tester,
      'org',
      const ItemsMessage(
        name: 'projects',
        entries: [
          {'project': 'shop', 'name': 'Shop', 'news': '!'},
        ],
      ),
    );
    expect(find.widgetWithText(Badge, '!'), findsOneWidget);
    await tell(tester, 'org', const ValueMessage(name: 'total'));
    expect(find.text('7'), findsNothing);
  });

  group('an item for the menu of another portlet', () {
    const disks = <String, Object?>{
      'menu': [
        {'id': 'disk/{id}', 'label': 'Disks of {id}', 'opens': 'disk:{id}', 'parent': 'project:{id}'},
        {'id': 'all', 'label': 'All disks', 'opens': 'disk:all', 'parent': 'organizations:all'},
      ],
      'opens': [
        {'address': 'disk', 'view': 'x'},
      ],
    };

    testWidgets('stands below that one, with its values', (tester) async {
      await start(tester, {'org': organizations, 'disks': disks});
      expect(shown(tester), ['Organizations']);
      await press(tester, 'Open Organizations');
      await tell(tester, 'org', projects(['Shop']));
      await press(tester, 'Open Shop');
      expect(shown(tester), ['Organizations', 'Shop', 'Members of Shop', 'Disks of shop', 'All disks']);
      await press(tester, 'Disks of shop');
      expect(native.calls, contains('open org.a.disks page disk:shop'));
    });

    testWidgets('stands at the top without that portlet, if it needs none of its values', (tester) async {
      await start(tester, {'disks': disks});
      expect(shown(tester), ['All disks']);
    });
  });

  testWidgets('"order" goes before the order of the file', (tester) async {
    Json item(String name, [int? order]) => {'id': name, 'label': name, 'opens': 'one:$name', 'order': order};
    await start(tester, {
      'one': simple('one', {
        'startsOpen': true,
        'items': [item('b', 2), item('c', 1), item('a'), item('d')],
      }),
    });
    expect(shown(tester), ['one', 'a', 'd', 'c', 'b']);
  });

  testWidgets('an item that starts open reads its list at the start', (tester) async {
    await start(tester, {
      'org': {
        ...organizations,
        'menu': {...organizations['menu']! as Json, 'startsOpen': true},
      },
    });
    expect(asked('org'), hasLength(1));
  });

  testWidgets('a portlet can change its menu; a faulty change leaves it as it was', (tester) async {
    await start(tester, {'one': simple('one')});
    await press(tester, 'one');
    final item = {'id': 'one', 'label': 'Renamed', 'icon': 'home', 'opens': 'one:all'};
    await tell(tester, 'one', MenuMessage(definition: item));
    expect(shown(tester), ['Renamed']);
    await tell(tester, 'one', MenuMessage(definition: {...item, 'label': 'Broken', 'opens': 'nowhere'}));
    expect(shown(tester), ['Renamed']);
    expect(
      log.single,
      'org.a.one: the menu stays as it was: menu.opens: "nowhere" must be an address, such as "order:4711"',
    );
  });

  testWidgets('an item nobody opens is not offered', (tester) async {
    await start(tester, {
      'one': simple('one', {
        'startsOpen': true,
        'items': [
          {'id': 'a', 'label': 'To nowhere', 'opens': 'machine:1'},
        ],
      }),
    });
    expect(shown(tester), ['one']);
    expect(log.where((each) => each.contains('left out: no portlet opens "machine"')), hasLength(1));
  });

  testWidgets('an unknown icon is a neutral one', (tester) async {
    await start(tester, {
      'one': simple('one', {'icon': 'broom'}),
      'two': simple('two', {'icon': 'delete'}),
    });
    expect(find.byIcon(Icons.circle_outlined), findsOneWidget);
    expect(find.byIcon(Icons.delete), findsOneWidget);
  });

  test('the names that are checked are those that can be drawn', () => expect(iconNames, portalIcons.keys.toSet()));
}
