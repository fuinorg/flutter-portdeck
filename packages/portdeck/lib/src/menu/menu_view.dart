/// Draws the menu.
library;

import 'package:flutter/material.dart';

import 'icons.g.dart';
import 'portal_menu.dart';

/// The menu as a list. All rows have the same height, so that the rows seen stay where they are when others come or go above.
class MenuView extends StatefulWidget {
  const MenuView({super.key, required this.menu, this.onPage});
  final PortalMenu menu;

  /// Called when a press led to a page.
  final VoidCallback? onPage;

  @override
  State<MenuView> createState() => _MenuViewState();
}

class _MenuViewState extends State<MenuView> {
  static const _usualHeight = 44.0;
  final _scroll = ScrollController();
  late var _rows = widget.menu.rows;
  var _height = _usualHeight;

  @override
  void initState() {
    super.initState();
    widget.menu.addListener(_changed);
  }

  @override
  void didUpdateWidget(MenuView old) {
    super.didUpdateWidget(old);
    if (old.menu == widget.menu) return;
    old.menu.removeListener(_changed);
    widget.menu.addListener(_changed);
    _rows = widget.menu.rows;
  }

  @override
  void dispose() {
    widget.menu.removeListener(_changed);
    _scroll.dispose();
    super.dispose();
  }

  static String? _key(MenuRow row) => row is ItemRow ? row.node.key : null;

  void _changed() {
    final before = _rows, now = widget.menu.rows;
    if (_scroll.hasClients && _scroll.offset > 0) {
      // The first row seen that is still there keeps its place.
      for (var at = _scroll.offset ~/ _height; at < before.length; at++) {
        final key = _key(before[at]);
        final then = key == null ? -1 : now.indexWhere((each) => _key(each) == key);
        if (then < 0) continue;
        if (then != at) _scroll.position.correctPixels(_scroll.offset + (then - at) * _height);
        break;
      }
    }
    setState(() => _rows = now);
  }

  @override
  Widget build(BuildContext context) {
    _height = MediaQuery.textScalerOf(context).scale(_usualHeight).clamp(_usualHeight, double.infinity);
    return ListView.builder(
      controller: _scroll,
      itemExtent: _height,
      itemCount: _rows.length,
      itemBuilder: (context, at) => switch (_rows[at]) {
        ItemRow(:final node) => _item(context, node),
        StatusRow(:final of, :final error) => _status(context, of, error),
        LineRow() => const Divider(),
      },
    );
  }

  EdgeInsets _indent(int depth) => EdgeInsets.only(left: 12.0 + 16 * depth, right: 8);

  Widget _status(BuildContext context, MenuNode of, String? error) => Padding(
    padding: _indent(of.depth + 1),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Tooltip(
        message: error ?? '',
        child: Text(
          error ?? 'Loading …',
          overflow: TextOverflow.ellipsis,
          style: error == null ? null : TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ),
    ),
  );

  Widget _item(BuildContext context, MenuNode node) {
    final menu = widget.menu;
    final colors = Theme.of(context).colorScheme;
    final selected = menu.selected?.key == node.key, open = menu.isOpen(node);
    final count = menu.countOf(node), badge = menu.badgeOf(node);
    return Semantics(
      key: ValueKey(node.key),
      button: true,
      selected: selected,
      expanded: node.canOpen ? open : null,
      child: Material(
        color: selected ? colors.secondaryContainer : Colors.transparent,
        child: InkWell(
          onTap: () {
            if (menu.press(node)) widget.onPage?.call();
          },
          child: Padding(
            padding: _indent(node.depth),
            child: Row(
              children: [
                if (node.item.icon case final icon?) ...[
                  // A name nobody knows shows a neutral picture.
                  Icon(portalIcons[icon] ?? Icons.circle_outlined, size: 20),
                  const SizedBox(width: 12),
                ],
                Expanded(child: Text(node.label, overflow: TextOverflow.ellipsis)),
                if (badge != null) ...[const SizedBox(width: 6), Badge(label: Text(badge))],
                if (count != null) ...[
                  const SizedBox(width: 8),
                  Text(count, style: Theme.of(context).textTheme.labelMedium),
                ],
                if (node.canOpen)
                  IconButton(
                    icon: Icon(open ? Icons.expand_less : Icons.expand_more),
                    tooltip: open ? 'Close ${node.label}' : 'Open ${node.label}',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => menu.toggle(node),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
