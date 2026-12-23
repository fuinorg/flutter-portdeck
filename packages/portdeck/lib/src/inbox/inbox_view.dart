/// Draws the inbox.
library;

import 'package:flutter/material.dart';
import 'package:portdeck_api/portlet.dart';

import '../menu/icons.g.dart';
import 'inbox_list.dart';
import 'note_text.dart';

class InboxView extends StatelessWidget {
  const InboxView({super.key, required this.portal, required this.list, required this.press});
  final PortalLink portal;
  final InboxList list;
  final void Function(InboxEntry entry, NoteAction action) press;

  @override
  Widget build(BuildContext context) => PortalLook(
    look: portal.look,
    builder: (context, theme) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: Scaffold(
        body: ListenableBuilder(
          listenable: list,
          builder: (context, _) {
            final entries = list.entries;
            if (entries.isEmpty) return const Center(child: Text('Nothing to show.'));
            // All at once, not only those in view: an address may ask for any of them.
            return SingleChildScrollView(
              padding: const EdgeInsets.all(8),
              child: Column(
                children: [
                  for (final entry in entries)
                    _Entry(key: ValueKey(entry.name), portal: portal, list: list, entry: entry, press: press),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
}

class _Entry extends StatelessWidget {
  const _Entry({super.key, required this.portal, required this.list, required this.entry, required this.press});
  final PortalLink portal;
  final InboxList list;
  final InboxEntry entry;
  final void Function(InboxEntry entry, NoteAction action) press;

  @override
  Widget build(BuildContext context) {
    if (list.wanted == entry.name && entry.isOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted || list.wanted != entry.name) return;
        list.wanted = null;
        Scrollable.ensureVisible(context, duration: const Duration(milliseconds: 200));
      });
    }
    final note = entry.note;
    final colors = Theme.of(context).colorScheme;
    final urgent = note.urgency == Urgency.high;
    final color = switch (note.urgency) {
      Urgency.high => colors.error,
      Urgency.normal => colors.primary,
      Urgency.low => colors.outline,
    };
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Fold(
            icon: note.icon,
            iconColor: color,
            title: note.title,
            open: entry.isOpen,
            // Not by color alone.
            mark: urgent ? 'Urgent' : null,
            after: TimeOfDay.fromDateTime(entry.arrived).format(context),
            onTap: () => list.toggle(entry),
          ),
          if (entry.isOpen) ...[
            if (note.text.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: NoteText(text: note.text, portal: portal),
              ),
            for (final section in note.sections) ...[
              _Fold(
                icon: section.icon,
                iconColor: colors.onSurfaceVariant,
                title: section.title,
                open: entry.isSectionOpen(section),
                onTap: () => list.toggleSection(entry, section),
              ),
              if (entry.isSectionOpen(section))
                Padding(
                  padding: const EdgeInsets.fromLTRB(52, 0, 16, 12),
                  child: NoteText(text: section.text, portal: portal),
                ),
            ],
            if (note.actions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final action in note.actions)
                      FilledButton.tonalIcon(
                        icon: action.icon == null ? null : Icon(portalIcons[action.icon] ?? Icons.circle_outlined),
                        label: Text(action.label),
                        onPressed: entry.isPressed(action) ? null : () => press(entry, action),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// A row that opens and closes what is below it.
class _Fold extends StatelessWidget {
  const _Fold({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.open,
    required this.onTap,
    this.mark,
    this.after,
  });
  final String? icon, mark, after;
  final Color iconColor;
  final String title;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    expanded: open,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(
              icon == null ? Icons.notifications_none : portalIcons[icon] ?? Icons.circle_outlined,
              color: iconColor,
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(title)),
            if (mark != null) ...[
              const SizedBox(width: 8),
              Text(
                mark!,
                style: TextStyle(color: iconColor, fontWeight: FontWeight.bold),
              ),
            ],
            if (after != null) ...[
              const SizedBox(width: 8),
              Text(after!, style: Theme.of(context).textTheme.labelMedium),
            ],
            const SizedBox(width: 8),
            Icon(open ? Icons.expand_less : Icons.expand_more),
          ],
        ),
      ),
    ),
  );
}
