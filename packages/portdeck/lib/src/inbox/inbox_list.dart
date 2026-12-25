/// The notifications there are now.
library;

import 'package:flutter/foundation.dart';
import 'package:portdeck_api/portdeck_api.dart';

/// A notification in the list.
class InboxEntry {
  InboxEntry._(this.source, this.subject, this.arrived, this._place);

  /// The `id` of the portlet it is from, and its number there. Both together are its [name].
  final String source, subject;
  final DateTime arrived;

  /// Counts the arrivals, since two can have the same time.
  final int _place;
  late Note note;

  String get name => '$source/$subject';

  /// Whether the details are seen. It stays when the notification changes.
  var isOpen = false;

  /// By title, whether a section is open.
  final _sections = <String, bool>{};
  final _pressed = <String>{};

  bool isSectionOpen(NoteSection section) => _sections[section.title] ?? section.open;

  /// Whether a button waits for what the sender says to it.
  bool isPressed(NoteAction action) => _pressed.contains(action.does);
}

class InboxList extends ChangeNotifier {
  InboxList({required this._log});
  final void Function(String) _log;
  final _entries = <String, InboxEntry>{};
  var _arrivals = 0;

  /// The most urgent first, and of equally urgent ones the newest.
  List<InboxEntry> get entries => _entries.values.toList()
    ..sort((a, b) {
      final urgency = b.note.urgency.index.compareTo(a.note.urgency.index);
      return urgency != 0 ? urgency : b._place.compareTo(a._place);
    });

  /// The one an address asked for last, until it was brought into view.
  String? wanted;

  void receive(Event event) {
    final subject = event.subject;
    if (subject == null) return _log('ignored "${event.type}" of ${event.source}: it has no subject');
    final name = '${event.source}/$subject';
    switch (event.type) {
      case Note.goneType:
        if (_entries.remove(name) == null) return;
      case Note.type:
        final checked = Note.check(event.data);
        final note = checked.value;
        if (note == null) return _log('ignored a notification of ${event.source}: ${checked.faults.join('; ')}');
        // A changed one keeps its time, and what the person opened.
        final entry = _entries[name] ??= InboxEntry._(event.source, subject, DateTime.now(), _arrivals++);
        entry
          ..note = note
          .._pressed.clear();
        if (wanted == name) entry.isOpen = true;
      default:
        return;
    }
    notifyListeners();
  }

  void toggle(InboxEntry entry) {
    entry.isOpen = !entry.isOpen;
    notifyListeners();
  }

  void toggleSection(InboxEntry entry, NoteSection section) {
    entry._sections[section.title] = !entry.isSectionOpen(section);
    notifyListeners();
  }

  /// Opens the notification with this name, also one that comes later.
  void unfold(String name) {
    wanted = name;
    _entries[name]?.isOpen = true;
    notifyListeners();
  }

  /// The button stays off until the sender sends the notification again, or takes it away.
  void press(InboxEntry entry, NoteAction action) {
    entry._pressed.add(action.does);
    notifyListeners();
  }
}
