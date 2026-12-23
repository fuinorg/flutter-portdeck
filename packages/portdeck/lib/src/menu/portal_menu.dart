/// The one menu for all portlets: what stands in it now.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:portdeck_api/portdeck_api.dart';

import '../definition/definition.dart';
import '../loader/loader.dart';
import '../navigation/navigation.dart';
import '../page/pages.dart';

/// An item as it stands in the menu, with the values of its entry filled in.
class MenuNode {
  MenuNode._(this.portlet, this.item, this.key, this.label, this.address, this._values, this.above);

  /// Whose item it is.
  final Portlet portlet;
  final MenuItem item;

  /// The same as long as the item stays the same, whatever changes around it.
  final String key;
  final String label;

  /// What a press opens; null for an item that only holds others.
  final Address? address;
  final Map<String, String> _values;

  /// The item it stands below.
  final MenuNode? above;
  final below = <MenuNode>[];
  final _lists = <_List>[];

  int get depth => above == null ? 0 : above!.depth + 1;
  bool get canOpen => below.isNotEmpty || _lists.isNotEmpty;
  bool _isBelow(MenuItem other) => item == other || (above?._isBelow(other) ?? false);
}

/// The entries of a list a portlet supplies, for certain values of the items above.
class _List {
  _List(this.portlet, this.name, this.values);
  final Portlet portlet;
  final String name;
  final Map<String, String> values;
  List<Map<String, String>>? entries;
  String? error;
  var asked = false;
}

/// A row of the menu.
sealed class MenuRow {}

class ItemRow extends MenuRow {
  ItemRow(this.node);
  final MenuNode node;
}

/// Says below an open item that its items are being read, or what went wrong.
class StatusRow extends MenuRow {
  StatusRow(this.of, this.error);
  final MenuNode of;

  /// Null while they are being read.
  final String? error;
}

class LineRow extends MenuRow {}

/// Follows the files, the lists and the values of all portlets. Items are the same as before if their `id` is, so what is open,
/// the selection and the place in the list stay when something changes.
class PortalMenu extends ChangeNotifier {
  PortalMenu(this._app, this._portlets, this._pages, this._navigation, {required this._log}) {
    for (final portlet in _portlets.all) {
      _items[portlet.id] = portlet.manifest.menu;
      _numbers[portlet.id] = {};
      portlet.messages.listen((message) => _heard(portlet, message));
      portlet.state.addListener(_build);
    }
    _build();
    for (final node in _nodes.values) {
      if (node.item.startsOpen) _open.add(node.key);
    }
    _pages.addListener(_select);
    // Reading lists starts portlets, and the menu should be seen first.
    if (_open.isNotEmpty) scheduleMicrotask(_build);
  }

  final AppDefinition _app;
  final Portlets _portlets;
  final Pages _pages;
  final Navigation _navigation;
  final void Function(String) _log;

  final _items = <String, List<MenuItem>>{};
  final _numbers = <String, Map<String, Object>>{};
  final _lists = <String, _List>{};
  final _open = <String>{};
  final _said = <String>{};
  var _groups = <List<MenuNode>>[];
  var _nodes = <String, MenuNode>{};
  MenuNode? _selected;

  /// Whether the shown page is just that of [_selected], and not only near it.
  var _exact = false;

  /// The item of the page that is shown, or the nearest there is.
  MenuNode? get selected => _selected;
  bool isOpen(MenuNode node) => _open.contains(node.key);

  /// All rows there are to see, from top to bottom.
  List<MenuRow> get rows {
    final rows = <MenuRow>[];
    void add(MenuNode node) {
      rows.add(ItemRow(node));
      if (!isOpen(node)) return;
      node.below.forEach(add);
      for (final list in node._lists) {
        if (list.error != null || list.entries == null) rows.add(StatusRow(node, list.error));
      }
    }

    for (final group in _groups) {
      if (rows.isNotEmpty) rows.add(LineRow());
      group.forEach(add);
    }
    return rows;
  }

  /// The page of the first item, for the start of an app that names none.
  Address? get firstPage => _groups.expand((each) => each).map((each) => each.address).nonNulls.firstOrNull;

  /// The number and the mark beside an item. An entry of a list brings its own; else the portlet said them.
  String? countOf(MenuNode node) => _number(node, node.item.count);
  String? badgeOf(MenuNode node) => _number(node, node.item.badge);
  String? _number(MenuNode node, String? name) =>
      name == null ? null : node._values[name] ?? _numbers[node.portlet.id]![name]?.toString();

  /// Opens or closes what is below an item. Each time it opens, its lists are read again.
  void toggle(MenuNode node) {
    if (!_open.remove(node.key)) {
      _open.add(node.key);
      for (final list in node._lists) {
        list.asked = false;
      }
    }
    _build();
  }

  /// A press: opens the page of the item, and what is below it. True if there is a page.
  bool press(MenuNode node) {
    final address = node.address;
    if (address == null) {
      toggle(node);
      return false;
    }
    if (node.canOpen && !isOpen(node)) toggle(node);
    return _navigation.go(address);
  }

  void _heard(Portlet portlet, PortletMessage message) {
    switch (message) {
      case ItemsMessage(:final name, :final values, :final entries, :final error):
        final list = _list(portlet, name, values);
        list.error = error;
        // What was there before is better than nothing.
        if (error == null) list.entries = entries;
      case ValueMessage(:final name, :final value):
        final numbers = _numbers[portlet.id]!;
        value == null ? numbers.remove(name) : numbers[name] = value;
      case MenuMessage(:final definition):
        final checked = MenuItem.check(definition);
        if (checked.value case final items?) {
          _items[portlet.id] = items;
        } else {
          _log('${portlet.id}: the menu stays as it was: ${checked.faults.join('; ')}');
          return;
        }
      default:
        return;
    }
    _build();
  }

  _List _list(Portlet portlet, String name, Map<String, String> values) {
    final sorted = values.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
    final key = [portlet.id, name, for (final each in sorted) '${each.key}=${each.value}'].join('\n');
    return _lists[key] ??= _List(portlet, name, values);
  }

  /// Makes the tree anew from all that is known, and asks for the lists of open items that nobody asked for yet.
  void _build() {
    final before = _selected, wasExact = _exact;
    _nodes = {};
    _groups = [
      for (final group in _app.arrange(_portlets.all.map((each) => each.id)))
        [for (final id in group) ..._top(_portlets[id]!)],
    ]..removeWhere((each) => each.isEmpty);
    for (final node in _nodes.values.toList()) {
      if (!isOpen(node)) continue;
      node._lists.forEach(_ask);
    }
    _find();
    if (before != null && wasExact && !_nodes.containsKey(before.key)) _lost(before);
    notifyListeners();
  }

  void _ask(_List list) {
    if (list.portlet.state.value == PortletState.failed) {
      list.error ??= list.portlet.failure;
      return;
    }
    if (list.asked) return;
    list.asked = true;
    list.portlet.send(ListMessage(name: list.name, values: list.values));
  }

  /// The main item of a portlet, and those of its items whose place is with a portlet that is not there.
  Iterable<MenuNode> _top(Portlet portlet) sync* {
    for (final item in _items[portlet.id]!) {
      final parent = item.parent == null ? null : Address.tryParse(item.parent!);
      if (parent != null && _portlets.openerOf(parent.kind) != null) continue;
      if (_node(portlet, item, const {}, null) case final node?) yield node;
    }
  }

  MenuNode? _node(Portlet portlet, MenuItem item, Map<String, String> values, MenuNode? above) {
    void skip(String why) {
      // Once is enough; the tree is made anew at every change.
      if (_said.add('${portlet.id} ${item.id} $why')) {
        _log('${portlet.id}: the menu item "${item.id}" is left out: $why');
      }
    }

    final id = _fill(item.id, values), label = _fill(item.label, values);
    final opens = item.opens == null ? null : _fill(item.opens!, values);
    if (id == null || label == null || (item.opens != null && opens == null)) {
      skip('a value in braces is missing');
      return null;
    }
    var address = opens == null ? null : Address.tryParse(opens);
    if (opens != null && address == null) {
      skip('"$opens" is no address');
      return null;
    }
    if (address != null && _portlets.openerOf(address.kind) == null) {
      skip('no portlet opens "${address.kind}"');
      address = null;
    }
    final node = MenuNode._(portlet, item, '${portlet.id} $id', label, address, values, above);
    if (_nodes.containsKey(node.key)) {
      skip('its id is there already');
      return null;
    }
    _nodes[node.key] = node;
    _fillBelow(node);
    // It leads nowhere and holds nothing.
    if (address == null && !node.canOpen) {
      _nodes.remove(node.key);
      return null;
    }
    return node;
  }

  void _fillBelow(MenuNode node) {
    final below = <(Portlet, MenuItem, Map<String, String>)>[
      for (final item in node.item.items) (node.portlet, item, node._values),
      if (node.address case final address?)
        for (final portlet in _portlets.all)
          for (final item in _items[portlet.id]!)
            // Not below itself, also not over other portlets.
            if (item.parent != null && !node._isBelow(item))
              if (_match(item.parent!, '$address') case final values?) (portlet, item, values),
    ];
    // Stable, so items without a number keep the order of the file.
    final sorted = below.indexed.toList()
      ..sort((a, b) {
        final order = (a.$2.$2.order ?? 0).compareTo(b.$2.$2.order ?? 0);
        return order != 0 ? order : a.$1.compareTo(b.$1);
      });
    for (final (_, (portlet, item, values)) in sorted) {
      if (item.each == null) {
        if (_node(portlet, item, values, node) case final child?) node.below.add(child);
        continue;
      }
      final list = _list(portlet, item.each!, values);
      node._lists.add(list);
      for (final entry in list.entries ?? const <Map<String, String>>[]) {
        if (_node(portlet, item, {...values, ...entry}, node) case final child?) node.below.add(child);
      }
    }
  }

  static final _braces = RegExp(r'\{(\w+)\}');

  /// Null if a value is missing.
  static String? _fill(String text, Map<String, String> values) {
    var whole = true;
    final filled = text.replaceAllMapped(_braces, (match) {
      final value = values[match[1]];
      if (value == null) whole = false;
      return value ?? '';
    });
    return whole ? filled : null;
  }

  /// The values with which [pattern], such as `machine:{id}`, is [text]; null if it cannot be.
  static Map<String, String>? _match(String pattern, String text) {
    final names = [for (final match in _braces.allMatches(pattern)) match[1]!];
    final match = RegExp('^${pattern.split(_braces).map(RegExp.escape).join('([^?]+)')}\$').firstMatch(text);
    return match == null ? null : {for (final (at, name) in names.indexed) name: match[at + 1]!};
  }

  void _select() {
    final before = _selected;
    _find();
    if (before?.key != _selected?.key) notifyListeners();
  }

  void _find() {
    final portlet = _pages.current, address = _pages.address;
    _exact = false;
    _selected = null;
    if (portlet == null) return;
    final candidates = _nodes.values.where((each) => each.address != null).toList();
    if (address != null) {
      _selected =
          candidates.where((each) => each.address == address).firstOrNull ??
          candidates
              .where((each) => each.address!.kind == address.kind && each.address!.what == address.what)
              .firstOrNull;
      _exact = _selected != null;
    }
    _selected ??= candidates.where((each) => each.portlet == portlet && each.above == null).firstOrNull;
  }

  /// The item of the shown page is gone: leads to the nearest one above it that is still there.
  void _lost(MenuNode node) {
    if (_pages.kind != ViewKind.page) return;
    final notice = '"${node.label}" is no longer there.';
    for (var above = node.above; above != null; above = above.above) {
      final address = _nodes[above.key]?.address;
      if (address == null) continue;
      _navigation.go(address, replace: true, notice: notice);
      return;
    }
    _pages.notice = notice;
  }
}
