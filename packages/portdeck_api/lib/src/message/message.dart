/// The messages between portal and portlet.
library;

import 'dart:convert';

import '../check/field_reader.dart';
import '../check/problem.dart';
import '../manifest/address.dart';
import '../manifest/menu.dart';
import '../theme/look.dart';
import 'event.dart';

/// The version of what portal and portlet say to each other.
///
/// It goes up only when a change breaks older portlets. A portal does not start a portlet built for a higher version. A new
/// message or a new optional field needs no new version, since the other side ignores what it does not know.
const int apiVersion = 1;

/// One message. On its way it is a JSON object with the field `type`.
sealed class Message {
  const Message();

  String get type;
  Map<String, Object?> get fields => const {};

  String encode() => jsonEncode({'type': type, ...fields});
}

/// A message the portal sends.
sealed class PortalMessage extends Message {
  const PortalMessage();

  /// Reads what a portlet received. Null for a message it does not know or cannot read; [log] then gets the reason.
  static PortalMessage? decode(String text, void Function(String) log) => _decode(text, _fromPortal, log);
}

/// A message a portlet sends.
sealed class PortletMessage extends Message {
  const PortletMessage();

  /// Reads what the portal received. Null for a message it does not know or cannot read; [log] then gets the reason.
  static PortletMessage? decode(String text, void Function(String) log) => _decode(text, _fromPortlet, log);
}

/// Why the person leaves: for another page, or since the app closes.
enum LeaveReason { page, app }

/// `list`: a menu item with a list below it is opened: which entries are there now?
final class ListMessage extends PortalMessage {
  const ListMessage({required this.name, this.values = const {}});
  final String name;
  final Map<String, String> values;

  @override
  String get type => 'list';

  @override
  Map<String, Object?> get fields => {'name': name, 'values': values};
}

/// What a view of a portlet shows.
enum ViewKind { page, settings, help }

/// `view`: a view was opened, for this kind and, for a page, this address. The portlet draws it from now on.
final class ViewMessage extends PortalMessage {
  const ViewMessage({required this.kind, this.address});
  final ViewKind kind;
  final Address? address;

  @override
  String get type => 'view';

  @override
  Map<String, Object?> get fields => {'kind': kind.name, 'address': ?address?.toString()};
}

/// `show`: show this address in the page view.
final class ShowMessage extends PortalMessage {
  const ShowMessage({required this.address});
  final Address address;

  @override
  String get type => 'show';

  @override
  Map<String, Object?> get fields => {'address': '$address'};
}

/// `shown`: the view is seen.
final class ShownMessage extends PortalMessage {
  const ShownMessage();

  @override
  String get type => 'shown';
}

/// `hidden`: the view is not seen. It draws nothing and keeps its state.
final class HiddenMessage extends PortalMessage {
  const HiddenMessage();

  @override
  String get type => 'hidden';
}

/// `canOpenAnswer`: whether any portlet opens addresses of this kind; the answer to [CanOpenMessage].
final class CanOpenAnswer extends PortalMessage {
  const CanOpenAnswer({required this.kind, required this.can});
  final String kind;
  final bool can;

  @override
  String get type => 'canOpenAnswer';

  @override
  Map<String, Object?> get fields => {'kind': kind, 'can': can};
}

/// `mayLeave`: may the person leave? The portlet answers with [LeaveAnswer].
final class MayLeaveMessage extends PortalMessage {
  const MayLeaveMessage({required this.reason});
  final LeaveReason reason;

  @override
  String get type => 'mayLeave';

  @override
  Map<String, Object?> get fields => {'reason': reason.name};
}

/// `save`: save what is open. The portlet answers with [LeftMessage].
final class SaveMessage extends PortalMessage {
  const SaveMessage();

  @override
  String get type => 'save';
}

/// `discard`: discard what is open. The portlet answers with [LeftMessage].
final class DiscardMessage extends PortalMessage {
  const DiscardMessage();

  @override
  String get type => 'discard';
}

/// `theme`: the values of a [Look], at the start and at every change.
final class ThemeMessage extends PortalMessage {
  const ThemeMessage({this.values = const {}});
  final Map<String, Object?> values;

  @override
  String get type => 'theme';

  @override
  Map<String, Object?> get fields => {'values': values};
}

/// `focus`: the keyboard enters the view, or leaves it.
final class FocusMessage extends PortalMessage {
  const FocusMessage({required this.has});
  final bool has;

  @override
  String get type => 'focus';

  @override
  Map<String, Object?> get fields => {'has': has};
}

/// `event`: an event of a type the portlet listens to.
final class EventMessage extends PortalMessage {
  const EventMessage({required this.event});
  final Event event;

  @override
  String get type => 'event';

  @override
  Map<String, Object?> get fields => {'event': event.toJson()};
}

/// `ready`: the portlet runs and hears messages.
final class ReadyMessage extends PortletMessage {
  const ReadyMessage();

  @override
  String get type => 'ready';
}

/// `drawn`: the view with this number has its first picture. The native side of the portlet sends it.
final class DrawnMessage extends PortletMessage {
  const DrawnMessage({required this.view});
  final int view;

  @override
  String get type => 'drawn';

  @override
  Map<String, Object?> get fields => {'view': view};
}

/// `failed`: the portlet could not start.
final class FailedMessage extends PortletMessage {
  const FailedMessage({required this.reason});
  final String reason;

  @override
  String get type => 'failed';

  @override
  Map<String, Object?> get fields => {'reason': reason};
}

/// `items`: the entries of a list in the menu, as the answer to [ListMessage] and at every change. With [error] they could
/// not be read.
final class ItemsMessage extends PortletMessage {
  const ItemsMessage({required this.name, this.values = const {}, this.entries = const [], this.error});
  final String name;
  final Map<String, String> values;
  final List<Map<String, String>> entries;
  final String? error;

  @override
  String get type => 'items';

  @override
  Map<String, Object?> get fields => {'name': name, 'values': values, 'entries': entries, 'error': ?error};
}

/// `value`: a number or a mark in the menu changed; null takes it away.
final class ValueMessage extends PortletMessage {
  const ValueMessage({required this.name, this.value});
  final String name;
  final Object? value;

  @override
  String get type => 'value';

  @override
  Map<String, Object?> get fields => {'name': name, 'value': value};
}

/// `menu`: the menu itself changed. It has the format of `menu` in `portlet.json`, see [MenuItem.check].
final class MenuMessage extends PortletMessage {
  const MenuMessage({required this.definition});
  final Object? definition;

  @override
  String get type => 'menu';

  @override
  Map<String, Object?> get fields => {'definition': definition};
}

/// `canOpen`: does any portlet open addresses of this kind? The portal answers with [CanOpenAnswer].
final class CanOpenMessage extends PortletMessage {
  const CanOpenMessage({required this.kind});
  final String kind;

  @override
  String get type => 'canOpen';

  @override
  Map<String, Object?> get fields => {'kind': kind};
}

/// `open`: lead the person to this address.
final class OpenMessage extends PortletMessage {
  const OpenMessage({required this.address});
  final Address address;

  @override
  String get type => 'open';

  @override
  Map<String, Object?> get fields => {'address': '$address'};
}

/// `browse`: open a page of the internet in the browser. The portal shows the person where the link leads and asks first.
final class BrowseMessage extends PortletMessage {
  const BrowseMessage({required this.url});
  final Uri url;

  @override
  String get type => 'browse';

  @override
  Map<String, Object?> get fields => {'url': '$url'};
}

/// `alert`: tell the person in a notification of the operating system, also while the app is not in front. A press on it brings the
/// app to the front and leads to [address], which the portlet has to open itself. Another one with the same [name] takes its place.
///
/// It is meant for an inbox. Any other portlet sends a `Note` with a high urgency, and the inbox does the rest.
final class AlertMessage extends PortletMessage {
  const AlertMessage({required this.name, required this.title, this.text = '', required this.address});
  final String name;

  /// Both as they are, without Markdown.
  final String title, text;
  final Address address;

  @override
  String get type => 'alert';

  @override
  Map<String, Object?> get fields => {
    'name': name,
    'title': title,
    if (text.isNotEmpty) 'text': text,
    'address': '$address',
  };
}

/// `alertGone`: the reason of an [AlertMessage] is gone; the operating system takes it away.
final class AlertGoneMessage extends PortletMessage {
  const AlertGoneMessage({required this.name});
  final String name;

  @override
  String get type => 'alertGone';

  @override
  Map<String, Object?> get fields => {'name': name};
}

/// `place`: what is shown now, for the history and the title.
final class PlaceMessage extends PortletMessage {
  const PlaceMessage({required this.address, required this.title});
  final Address address;
  final String title;

  @override
  String get type => 'place';

  @override
  Map<String, Object?> get fields => {'address': '$address', 'title': title};
}

/// `leaveAnswer`: what is open and would be lost, each in words. Nothing means yes.
final class LeaveAnswer extends PortletMessage {
  const LeaveAnswer({this.open = const []});
  final List<String> open;

  @override
  String get type => 'leaveAnswer';

  @override
  Map<String, Object?> get fields => {'open': open};
}

/// `left`: saving or discarding is done, or what went wrong.
final class LeftMessage extends PortletMessage {
  const LeftMessage({this.error});
  final String? error;

  @override
  String get type => 'left';

  @override
  Map<String, Object?> get fields => {'error': ?error};
}

/// `leave`: a key such as Tab leads out of the view.
final class LeaveViewMessage extends PortletMessage {
  const LeaveViewMessage();

  @override
  String get type => 'leave';
}

/// `publish`: something happened that others may want to know.
final class PublishMessage extends PortletMessage {
  const PublishMessage({required this.event});
  final Event event;

  @override
  String get type => 'publish';

  @override
  Map<String, Object?> get fields => {'event': event.toJson()};
}

final _fromPortal = <String, PortalMessage? Function(FieldReader)>{
  'list': (from) {
    final name = from.text('name', needed: true);
    final values = _values(from.map('values'));
    if (name == null) return null;
    return ListMessage(name: name, values: values);
  },
  'view': (from) {
    final kind = ViewKind.values
        .asNameMap()[from.choice('kind', ViewKind.values.map((each) => each.name), needed: true)];
    final address = from.has('address') ? _address(from, 'address') : null;
    if (kind == null) return null;
    return ViewMessage(kind: kind, address: address);
  },
  'show': (from) {
    final address = _address(from, 'address');
    if (address == null) return null;
    return ShowMessage(address: address);
  },
  'shown': (from) => const ShownMessage(),
  'hidden': (from) => const HiddenMessage(),
  'canOpenAnswer': (from) {
    final kind = from.text('kind', needed: true);
    final can = _needed(from, 'can', from.flag('can'));
    if (kind == null || can == null) return null;
    return CanOpenAnswer(kind: kind, can: can);
  },
  'mayLeave': (from) {
    final reason = LeaveReason.values
        .asNameMap()[from.choice('reason', LeaveReason.values.map((each) => each.name), needed: true)];
    if (reason == null) return null;
    return MayLeaveMessage(reason: reason);
  },
  'save': (from) => const SaveMessage(),
  'discard': (from) => const DiscardMessage(),
  'theme': (from) {
    final values = from.map('values') ?? const {};
    return ThemeMessage(values: values);
  },
  'focus': (from) {
    final has = _needed(from, 'has', from.flag('has'));
    if (has == null) return null;
    return FocusMessage(has: has);
  },
  'event': (from) {
    final event = _event(from, 'event');
    if (event == null) return null;
    return EventMessage(event: event);
  },
};

final _fromPortlet = <String, PortletMessage? Function(FieldReader)>{
  'ready': (from) => const ReadyMessage(),
  'drawn': (from) {
    final view = from.integer('view', needed: true);
    if (view == null) return null;
    return DrawnMessage(view: view);
  },
  'failed': (from) {
    final reason = from.text('reason', needed: true);
    if (reason == null) return null;
    return FailedMessage(reason: reason);
  },
  'items': (from) {
    final name = from.text('name', needed: true);
    final values = _values(from.map('values'));
    final entries = _entries(from, 'entries');
    final error = from.text('error');
    if (name == null) return null;
    return ItemsMessage(name: name, values: values, entries: entries, error: error);
  },
  'value': (from) {
    final name = from.text('name', needed: true);
    final value = _scalar(from, 'value');
    if (name == null) return null;
    return ValueMessage(name: name, value: value);
  },
  'menu': (from) {
    final definition = _needed(from, 'definition', from.raw('definition'));
    if (definition == null) return null;
    return MenuMessage(definition: definition);
  },
  'canOpen': (from) {
    final kind = from.text('kind', needed: true);
    if (kind == null) return null;
    return CanOpenMessage(kind: kind);
  },
  'open': (from) {
    final address = _address(from, 'address');
    if (address == null) return null;
    return OpenMessage(address: address);
  },
  'browse': (from) {
    final text = from.text('url', needed: true);
    final url = text == null ? null : webAddress(text);
    if (text != null && url == null) from.fault('url', 'must begin with https:// or http://');
    return url == null ? null : BrowseMessage(url: url);
  },
  'alert': (from) {
    final name = from.text('name', needed: true);
    final title = from.text('title', needed: true);
    final text = from.text('text') ?? '';
    final address = _address(from, 'address');
    if (name == null || title == null || address == null) return null;
    return AlertMessage(name: name, title: title, text: text, address: address);
  },
  'alertGone': (from) {
    final name = from.text('name', needed: true);
    if (name == null) return null;
    return AlertGoneMessage(name: name);
  },
  'place': (from) {
    final address = _address(from, 'address');
    final title = from.text('title', needed: true);
    if (address == null || title == null) return null;
    return PlaceMessage(address: address, title: title);
  },
  'leaveAnswer': (from) {
    final open = from.texts('open');
    return LeaveAnswer(open: open);
  },
  'left': (from) {
    final error = from.text('error');
    return LeftMessage(error: error);
  },
  'leave': (from) => const LeaveViewMessage(),
  'publish': (from) {
    final event = _event(from, 'event');
    if (event == null) return null;
    return PublishMessage(event: event);
  },
};

T? _decode<T extends Message>(String text, Map<String, T? Function(FieldReader)> known, void Function(String) log) {
  final problems = <Problem>[];
  final from = FieldReader.parse(text, problems);
  final type = from?.text('type', needed: true);
  final read = known[type];
  if (type != null && read == null) {
    log('ignored a message of the unknown type "$type"');
    return null;
  }
  final message = from == null ? null : read?.call(from);
  if (problems.isEmpty) return message;
  // Not the message itself: it may hold what does not belong into a log.
  log('ignored a message${type == null ? '' : ' of the type "$type"'}: ${problems.join('; ')}');
  return null;
}

/// The address of a page of the internet; null for anything else, such as a file or a program.
Uri? webAddress(String text) {
  final url = Uri.tryParse(text);
  if (url == null || !(url.isScheme('https') || url.isScheme('http')) || url.host.isEmpty) return null;
  return url;
}

T? _needed<T extends Object>(FieldReader from, String name, T? value) {
  if (!from.has(name)) from.fault(name, 'is missing');
  return value;
}

Address? _address(FieldReader from, String name) {
  final text = from.text(name, needed: true);
  final address = text == null ? null : Address.tryParse(text);
  if (text != null && address == null) from.fault(name, 'must be ${Address.inWords}');
  return address;
}

Event? _event(FieldReader from, String name) {
  final reader = from.object(name, needed: true);
  return reader == null ? null : Event.read(reader);
}

/// Values for the names in braces; numbers become texts, null is left out.
Map<String, String> _values(Map<String, Object?>? from) => {
  for (final MapEntry(:key, :value) in (from ?? const {}).entries)
    if (value != null) key: '$value',
};

List<Map<String, String>> _entries(FieldReader from, String name) => [
  for (final (at, each) in from.list(name).indexed)
    if (each is Map<String, Object?>) _values(each) else ..._noEntry(from, '$name[$at]'),
];

List<Map<String, String>> _noEntry(FieldReader from, String name) {
  from.fault(name, 'must be an object in braces');
  return const [];
}

Object? _scalar(FieldReader from, String name) {
  final value = from.raw(name);
  if (value is Map || value is List) from.fault(name, 'must be a number or a text');
  return value;
}
