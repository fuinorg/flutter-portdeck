import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck_api/portdeck_api.dart';

typedef Json = Map<String, Object?>;

Json main_([Json? more]) => {'id': 'a', 'label': 'A', 'icon': 'home', 'opens': 'a:all', ...?more};
Json withItems(List<Object?> items) => main_({'items': items});

List<String> faults(Object? menu) => [for (final each in MenuItem.check(menu).faults) '$each'];

void main() {
  group('is taken:', () {
    final good = <String, Object?>{
      'a main item': main_(),
      'a group that opens nothing itself': withItems([
        {
          'id': 'b',
          'label': 'B',
          'items': [
            {'id': 'c', 'label': 'C', 'opens': 'c:1'},
          ],
        },
      ]),
      'a value of the parent address': [
        {'id': 'disk/{id}', 'label': 'Disks', 'opens': 'disk:{id}', 'parent': 'machine:{id}'},
      ],
      'a main item and one below another portlet': [
        main_(),
        {'id': 'b', 'label': 'B', 'opens': 'b:1', 'parent': 'machine:all'},
      ],
      'no items at all': <Object?>[],
    };
    good.forEach((name, menu) {
      test(name, () {
        expect(faults(menu), isEmpty);
        expect(MenuItem.check(menu).value, isNotNull);
      });
    });
  });

  group('is refused:', () {
    final rules = <String, (Object?, String)>{
      'nothing': (null, 'menu: is missing'),
      'a text': ('a', 'menu: must be an object in braces'),
      'a second main item': (
        [
          main_(),
          main_({'id': 'b'}),
        ],
        'menu[1].parent: is missing: a portlet has one main item',
      ),
      'a main item without a label': (main_({'label': null}), 'menu.label: is missing'),
      'a main item without an icon': (main_({'icon': null}), 'menu.icon: is missing'),
      'a main item without a page': (main_({'opens': null}), 'menu.opens: is missing: a press on the main item'),
      'a main item for each entry': (main_({'each': 'list', 'id': '{x}'}), 'menu.each: is not for the main item'),
      'an item that leads nowhere': (
        withItems([
          {'id': 'b', 'label': 'B'},
        ]),
        'menu.items[0].opens: is missing: the item leads nowhere',
      ),
      'an item that leads nowhere, with an empty list': (
        withItems([
          {'id': 'b', 'label': 'B', 'items': <Object?>[]},
        ]),
        'menu.items[0].opens: is missing: the item leads nowhere',
      ),
      'an item to no address': (main_({'opens': 'everything'}), 'menu.opens: "everything" must be an address'),
      'the same id twice': (
        withItems([
          {'id': 'a', 'label': 'B', 'opens': 'b:1'},
        ]),
        'menu.items[0].id: "a" is used by another item',
      ),
      'the same id for each entry': (
        withItems([
          {'id': 'b', 'label': '{n}', 'opens': 'b:{n}', 'each': 'list'},
        ]),
        'menu.items[0].id: "b" would be the same for every entry of "list"',
      ),
      'a value nobody supplies': (
        withItems([
          {'id': 'b', 'label': 'B', 'opens': 'b:{n}'},
        ]),
        'menu.items[0].opens: "{n}" gets no value',
      ),
      'a value without a name': (
        withItems([
          {'id': '{n}', 'label': '{}', 'opens': 'b:{n}', 'each': 'list'},
        ]),
        'menu.items[0].label: "{}" must hold a name',
      ),
      'an open brace': (main_({'label': 'A {b'}), 'menu.label: "A {b" has a brace without its other one'),
      'a parent further down': (
        withItems([
          {'id': 'b', 'label': 'B', 'opens': 'b:1', 'parent': 'c:1'},
        ]),
        'menu.items[0].parent: is only for an item at the top',
      ),
      'a parent that is no address': (main_({'parent': 'machines'}), 'menu.parent: "machines" must be an address'),
      'order as a text': (main_({'order': 'first'}), 'menu.order: must be a whole number'),
    };
    rules.forEach((name, rule) {
      test(name, () {
        expect(faults(rule.$1), contains(startsWith(rule.$2)));
        expect(MenuItem.check(rule.$1).value, isNull);
      });
    });
  });
}
