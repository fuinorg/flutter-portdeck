/// Notifications: events the inbox shows.
library;

import '../check/field_reader.dart';
import '../check/problem.dart';
import 'event.dart';

/// How urgent a notification is. Urgent ones stand first.
enum Urgency { low, normal, high }

/// A part of the details that opens and closes on its own. [text] is Markdown.
class NoteSection {
  const NoteSection({required this.title, required this.text, this.icon, this.open = false});
  final String title, text;
  final String? icon;

  /// Whether it is open at first.
  final bool open;
}

/// A button. A press hands [does] back to the sender, see [Note.pressed].
class NoteAction {
  const NoteAction({required this.label, required this.does, this.icon});
  final String label, does;
  final String? icon;
}

/// The content of a notification.
///
/// A portlet publishes [event], again when something changed, and [goneEvent] when the reason is gone. It names the types under
/// `sends` in its `portlet.json`. After a restart the inbox is empty, so it publishes again what still holds.
class Note {
  const Note({
    required this.title,
    this.icon,
    this.urgency = Urgency.normal,
    this.text = '',
    this.sections = const [],
    this.actions = const [],
  });

  /// New, or changed if the same sender used the subject before.
  static const type = 'org.fuin.portdeck.notification';

  /// The reason is gone.
  static const goneType = 'org.fuin.portdeck.notification.gone';

  /// A button was pressed.
  static const actionType = 'org.fuin.portdeck.notification.action';

  final String title;
  final String? icon;
  final Urgency urgency;

  /// Markdown: headings, lists, tables, emphasis, code, links and icons as `:name:`. No HTML and no pictures.
  final String text;
  final List<NoteSection> sections;
  final List<NoteAction> actions;

  /// To publish. [subject] is the number of the notification, unique for its sender.
  Event event({required String source, required String subject}) => Event(
    type: type,
    source: source,
    subject: subject,
    data: {
      'title': title,
      'icon': ?icon,
      'urgency': urgency.name,
      if (text.isNotEmpty) 'text': text,
      if (sections.isNotEmpty)
        'sections': [
          for (final each in sections)
            {'title': each.title, 'text': each.text, 'icon': ?each.icon, if (each.open) 'open': true},
        ],
      if (actions.isNotEmpty)
        'actions': [
          for (final each in actions) {'label': each.label, 'does': each.does, 'icon': ?each.icon},
        ],
    },
  );

  static Event goneEvent({required String source, required String subject}) =>
      Event(type: goneType, source: source, subject: subject);

  /// For a portlet that listens to [actionType]: what the person pressed in a notification of [portlet], or null if the event is
  /// for another portlet.
  static ({String subject, String does})? pressed(Event event, String portlet) => switch (event) {
    Event(type: actionType, subject: final subject?, data: {'portlet': final String of, 'does': final String does})
        when of == portlet =>
      (subject: subject, does: does),
    _ => null,
  };

  /// Reads the content of an event.
  static Checked<Note> check(Object? data) {
    final problems = <Problem>[];
    final from = FieldReader.of(data, '', problems);
    if (from == null) return Checked(null, problems);
    final title = from.text('title', needed: true), icon = from.icon('icon');
    final urgency = from.choice('urgency', Urgency.values.map((each) => each.name));
    final text = from.text('text');
    final sections = <NoteSection>[];
    for (final each in from.objects('sections')) {
      final title = each.text('title', needed: true), text = each.text('text', needed: true);
      final icon = each.icon('icon'), open = each.flag('open') ?? false;
      if (title != null && text != null) sections.add(NoteSection(title: title, text: text, icon: icon, open: open));
    }
    final actions = <NoteAction>[];
    for (final each in from.objects('actions')) {
      final label = each.text('label', needed: true), does = each.text('does', needed: true), icon = each.icon('icon');
      if (label != null && does != null) actions.add(NoteAction(label: label, does: does, icon: icon));
    }
    if (title == null) return Checked(null, problems);
    final note = Note(
      title: title,
      icon: icon,
      urgency: Urgency.values.asNameMap()[urgency] ?? Urgency.normal,
      text: text ?? '',
      sections: sections,
      actions: actions,
    );
    return Checked(note, problems);
  }
}
