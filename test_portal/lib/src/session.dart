/// The talk between the test portal and one portlet.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:portdeck_api/portlet.dart';

/// Who said something.
enum Side { portal, portlet, note }

/// A line of the record.
class Entry {
  const Entry(this.time, this.side, this.text);
  final DateTime time;
  final Side side;

  /// The message as JSON, or a note in words.
  final String text;
}

/// Runs a portlet and does what the portal does: it answers what the portlet asks and checks what it sends. It knows no other
/// portlet, so it says in the record where one would come in. Tests can use it without its view.
class Session extends ChangeNotifier {
  Session(BuiltInPortlet portlet, {String data = ''}) {
    final checked = Manifest.check(portlet.description);
    for (final each in checked.problems) {
      note('portlet.json, ${each.isHint ? 'hint' : 'fault'}: $each');
    }
    manifest = checked.value;
    if (manifest == null) return;
    try {
      run = BuiltInRun(portlet.start, heard: _heard, data: data, log: (text) => note('the portlet: $text'));
    } on Object catch (error) {
      note('the portlet did not start: $error');
    }
  }

  /// Null if `portlet.json` has a fault; the record says which.
  late final Manifest? manifest;

  /// Null if the portlet did not start.
  BuiltInRun? run;

  final record = <Entry>[];

  /// What the portlet said last about its page.
  String title = '';

  /// Whether other portlets are taken to open every address.
  bool linksLead = true;

  /// The kinds of address this portlet opens.
  Iterable<String> get kinds => manifest?.opens.map((each) => each.kind) ?? const [];

  /// The names of the lists in the menu.
  Iterable<String> get lists => {
    for (final item in manifest?.menu.expand((each) => each.all) ?? const <MenuItem>[]) ?item.each,
  };

  void note(String text) => _add(Side.note, text);

  void _add(Side side, String text) {
    record.add(Entry(DateTime.now(), side, text));
    notifyListeners();
  }

  void clear() {
    record.clear();
    notifyListeners();
  }

  /// Sends a message of the portal.
  void send(PortalMessage message) {
    _add(Side.portal, message.encode());
    run?.send(message.encode());
  }

  /// Sends an event as if another portlet, or this one, had published it. It arrives only if the portlet listens, as in an app.
  void publish(Event event) {
    final listens = manifest?.listens.any((each) => each.type == event.type) ?? false;
    note('event "${event.type}" from ${event.source}, heard by ${listens ? manifest!.id : 'nobody here'}');
    if (listens) send(EventMessage(event: event));
  }

  void _heard(String json) {
    _add(Side.portlet, json);
    final message = PortletMessage.decode(json, note);
    switch (message) {
      case CanOpenMessage(:final kind):
        send(CanOpenAnswer(kind: kind, can: kinds.contains(kind) || linksLead));
      case OpenMessage(:final address):
        if (kinds.contains(address.kind)) {
          send(ShowMessage(address: address));
        } else {
          note('"$address" leads to another portlet');
        }
      case BrowseMessage(:final url):
        note('the portal would ask the person whether to open $url in the browser');
      case AlertMessage(:final title, :final address):
        note(
          kinds.contains(address.kind)
              ? 'the operating system would show "$title"; a press would lead to $address'
              : 'refused: "$address" is not an address of this portlet',
        );
      case PlaceMessage(title: final now, :final address):
        title = now;
        if (!kinds.contains(address.kind)) {
          note('"$address" is not an address of this portlet; back will not lead there');
        }
      case PublishMessage(:final event):
        if (event.source != manifest!.id) {
          note('refused: the source must be "${manifest!.id}"');
        } else if (!manifest!.sends.contains(event.type)) {
          note('refused: "sends" in portlet.json does not name "${event.type}"');
        } else {
          publish(event);
        }
      case MenuMessage(:final definition):
        final problems = MenuItem.check(definition).problems;
        for (final each in problems) {
          note('menu, ${each.isHint ? 'hint' : 'fault'}: $each');
        }
      default:
    }
    notifyListeners();
  }

  /// The content of an event from the text of a field: JSON, or the text itself.
  static Object? contentOf(String text) {
    if (text.trim().isEmpty) return null;
    try {
      return jsonDecode(text);
    } on FormatException {
      return text;
    }
  }
}
