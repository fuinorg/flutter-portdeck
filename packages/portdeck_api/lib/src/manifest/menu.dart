/// The menu of a portlet, as it stands in `portlet.json` or comes in the message `menu`.
library;

import '../check/field_reader.dart';
import '../check/problem.dart';
import 'address.dart';

/// One item of the menu and what is below it.
///
/// Texts may hold names in braces, such as `project/{project}`. The entries of the list named by [each], of this item or of
/// one above it, supply the values.
class MenuItem {
  const MenuItem({
    required this.id,
    required this.label,
    this.icon,
    this.opens,
    this.items = const [],
    this.each,
    this.parent,
    this.count,
    this.badge,
    this.order,
    this.startsOpen = false,
  });

  final String id, label;
  final String? icon, opens, each, parent, count, badge;
  final List<MenuItem> items;
  final int? order;
  final bool startsOpen;

  /// This item and all below it.
  Iterable<MenuItem> get all => [this, for (final item in items) ...item.all];

  static final _braces = RegExp(r'\{([^{}]*)\}');
  static final _name = RegExp(r'^[a-zA-Z][a-zA-Z0-9_]*$');

  /// Reads the field `menu`: one main item, or a list that also holds items for the menus of other portlets.
  static List<MenuItem> read(FieldReader from) {
    final json = from.raw('menu');
    if (json == null) return const [];
    final ids = <String>{};
    final readers = json is List ? from.objects('menu') : [?from.object('menu')];
    final found = <MenuItem>[];
    var main = 0;
    for (final reader in readers) {
      if (!reader.has('parent') && ++main > 1) {
        reader.fault('parent', 'is missing: a portlet has one main item, each further one stands below another item');
      }
      if (_item(reader, ids, top: true) case final item?) found.add(item);
    }
    return found;
  }

  /// Checks a definition that a running portlet sent. It has the format of the field `menu`.
  static Checked<List<MenuItem>> check(Object? definition) {
    final problems = <Problem>[];
    final reader = FieldReader.of({'menu': definition}, '', problems)!;
    if (definition == null) reader.fault('menu', 'is missing');
    return Checked(read(reader), problems);
  }

  static MenuItem? _item(FieldReader from, Set<String> ids, {bool top = false, bool inEach = false}) {
    final each = from.text('each'), parent = from.text('parent');
    if (parent != null && !top) from.fault('parent', 'is only for an item at the top');
    if (parent != null && Address.tryParse(parent) == null) {
      from.fault('parent', '"$parent" must be ${Address.inWords}');
    }
    if (top && parent == null && each != null) {
      from.fault('each', 'is not for the main item, which is there before the portlet runs');
    }
    final free = inEach || each != null;
    final given = {for (final match in _braces.allMatches(parent ?? '')) match[1]!};

    // A text in which every name in braces can get a value.
    String? pattern(String name, {bool needed = false}) {
      final text = from.text(name, needed: needed);
      if (text == null) return null;
      for (final match in _braces.allMatches(text)) {
        final value = match[1]!;
        if (!_name.hasMatch(value)) {
          from.fault(name, '"{$value}" must hold a name of letters and digits');
        } else if (!free && !given.contains(value)) {
          from.fault(name, '"{$value}" gets no value, since neither this item nor one above it has "each"');
        }
      }
      if (text.replaceAll(_braces, '').contains(RegExp('[{}]'))) {
        from.fault(name, '"$text" has a brace without its other one');
      }
      return text;
    }

    final id = pattern('id', needed: true), label = pattern('label', needed: true), opens = pattern('opens');
    if (id != null && !ids.add(id)) from.fault('id', '"$id" is used by another item');
    if (id != null && each != null && !_braces.hasMatch(id)) {
      from.fault('id', '"$id" would be the same for every entry of "$each"; put a value in braces into it');
    }
    if (opens != null && Address.tryParse(opens) == null) from.fault('opens', '"$opens" must be ${Address.inWords}');
    final icon = from.icon('icon', needed: top && parent == null);
    final items = [for (final below in from.objects('items')) ?_item(below, ids, inEach: free)];
    if (!from.has('opens')) {
      if (top && parent == null) {
        from.fault('opens', 'is missing: a press on the main item opens the page of the portlet');
      } else if (!from.has('items') || (from.raw('items') is List && from.list('items').isEmpty)) {
        from.fault('opens', 'is missing: the item leads nowhere and has no items below it');
      }
    }
    final count = from.text('count'), badge = from.text('badge');
    final order = from.integer('order'), startsOpen = from.flag('startsOpen') ?? false;
    from.finish();
    if (id == null || label == null) return null;
    return MenuItem(
      id: id,
      label: label,
      icon: icon,
      opens: opens,
      items: items,
      each: each,
      parent: parent,
      count: count,
      badge: badge,
      order: order,
      startsOpen: startsOpen,
    );
  }
}
