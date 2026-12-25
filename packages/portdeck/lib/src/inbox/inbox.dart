/// The inbox, a portlet that comes with the portal.
///
/// It is written like any other portlet and uses nothing of the portal but the list of icons.
library;

import 'package:flutter/material.dart';
import 'package:portdeck_api/portlet.dart';

import 'inbox_list.dart';
import 'inbox_view.dart';
import 'note_text.dart';

const inboxId = 'org.fuin.portdeck.inbox';

/// One list for the notifications of all portlets. An app takes it with `PortalCore.open(builtIn: [inbox], ...)`; without it the
/// notifications reach nobody, and the portlets need no change. An app may also bring a portlet of its own that listens to them.
const inbox = BuiltInPortlet(description: _description, start: _start);

const _description =
    """
{
  "id": "$inboxId",
  "name": "Inbox",
  "version": "1.0.0",
  "api": 1,
  "start": "with-app",
  "menu": { "id": "inbox", "label": "Inbox", "icon": "inbox", "opens": "inbox:all", "count": "open" },
  "opens": [ { "address": "inbox", "view": "list" } ],
  "sends": [ "${Note.actionType}" ],
  "listens": [
    { "type": "${Note.type}", "wakes": true },
    { "type": "${Note.goneType}" }
  ]
}""";

/// The portal shows a place on a page each time, also if the page is there already.
const _again = '?again';

Widget _start(PortalLink portal) {
  final list = InboxList(log: (text) => debugPrint('Inbox: $text'));
  portal.onMessage = (message) {
    switch (message) {
      case EventMessage(:final event):
        list.receive(event);
      // Not only when the address changes: the person may have folded the notification since.
      case ViewMessage(:final address?) || ShowMessage(:final address):
        final text = '$address';
        if (!text.endsWith(_again)) {
          portal.send(PlaceMessage(address: address, title: 'Inbox'));
          if (address.what != 'all') list.unfold(address.what);
          return;
        }
        final plain = text.substring(0, text.length - _again.length);
        portal.send(PlaceMessage(address: Address.tryParse(plain)!, title: 'Inbox'));
        // Not `what`: the number of a notification may have a question mark in it.
        list.unfold(plain.substring('${address.kind}:'.length));
      default:
    }
  };

  var told = 0;
  list.addListener(() {
    final open = list.entries.length;
    if (open == told) return;
    told = open;
    portal.send(ValueMessage(name: 'open', value: open == 0 ? null : open));
  });

  final alerted = <String>{};
  list.addListener(() {
    final urgent = {
      for (final each in list.entries)
        if (each.note.urgency == Urgency.high) each.name: each.note,
    };
    for (final MapEntry(key: name, value: note) in urgent.entries) {
      // Once, not at each change: a number in it may change every second.
      if (!alerted.add(name)) continue;
      final address = Address.tryParse('inbox:$name$_again')!;
      portal.send(AlertMessage(name: name, title: note.title, text: firstWords(note.text), address: address));
    }
    for (final name in alerted.difference(urgent.keys.toSet())) {
      alerted.remove(name);
      portal.send(AlertGoneMessage(name: name));
    }
  });

  return InboxView(
    portal: portal,
    list: list,
    press: (entry, action) {
      list.press(entry, action);
      portal.send(
        PublishMessage(
          event: Event(
            type: Note.actionType,
            source: inboxId,
            subject: entry.subject,
            data: {'portlet': entry.source, 'does': action.does},
          ),
        ),
      );
    },
  );
}
