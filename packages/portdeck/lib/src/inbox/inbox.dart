/// The inbox, a portlet that comes with the portal.
///
/// It is written like any other portlet and uses nothing of the portal but the list of icons.
library;

import 'package:flutter/material.dart';
import 'package:portdeck_api/portlet.dart';

import 'inbox_list.dart';
import 'inbox_view.dart';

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

Widget _start(PortalLink portal) {
  final list = InboxList(log: (text) => debugPrint('Inbox: $text'));
  portal.onMessage = (message) {
    if (message case EventMessage(:final event)) list.receive(event);
  };

  var told = 0;
  list.addListener(() {
    final open = list.entries.length;
    if (open == told) return;
    told = open;
    portal.send(ValueMessage(name: 'open', value: open == 0 ? null : open));
  });

  portal.shown.addListener(() {
    final address = portal.shown.value.address;
    if (address == null) return;
    portal.send(PlaceMessage(address: address, title: 'Inbox'));
    if (address.what != 'all') list.unfold(address.what);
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
