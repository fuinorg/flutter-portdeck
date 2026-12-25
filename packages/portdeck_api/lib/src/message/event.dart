/// An event, the news one portlet has for all that listen.
library;

import '../check/field_reader.dart';
import '../check/names.dart';

/// The envelope. The names of the fields are those of CloudEvents.
class Event {
  const Event({required this.type, required this.source, this.subject, this.time, this.data});

  /// What happened; listeners choose by it.
  final String type;

  /// The `id` of the portlet that sends it, or of the app.
  final String source;

  /// What it is about.
  final String? subject;
  final DateTime? time;

  /// The content, as JSON. The portal does not understand it.
  final Object? data;

  Map<String, Object?> toJson() => {
    'type': type,
    'source': source,
    'subject': ?subject,
    'time': ?time?.toUtc().toIso8601String(),
    'data': ?data,
  };

  static Event? read(FieldReader from) {
    final type = from.text('type', needed: true, form: domainName, formInWords: domainNameInWords);
    final source = from.text('source', needed: true, form: domainName, formInWords: domainNameInWords);
    final subject = from.text('subject'), at = from.text('time');
    final time = at == null ? null : DateTime.tryParse(at);
    if (at != null && time == null) from.fault('time', '"$at" must be a time, such as "2026-01-31T12:00:00Z"');
    if (type == null || source == null) return null;
    return Event(type: type, source: source, subject: subject, time: time, data: from.raw('data'));
  }
}
