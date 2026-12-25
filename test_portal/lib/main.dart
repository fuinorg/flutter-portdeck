import 'package:flutter/material.dart';
import 'package:portdeck_api/portlet.dart';

import 'test_portal.dart';

void main() => runTestPortal(sample);

/// A small portlet that uses most of the API, to see what the test portal does.
final sample = BuiltInPortlet(
  description: """
{
  "id": "org.example.sample",
  "name": "Sample",
  "version": "1.0.0",
  "api": 1,
  "help": true,
  "menu": {
    "id": "sample", "label": "Sample", "icon": "science", "opens": "sample:all",
    "items": [ { "each": "things", "id": "thing/{thing}", "label": "{thing}", "opens": "sample:{thing}" } ]
  },
  "opens": [ { "address": "sample", "view": "page" } ],
  "sends": [ "org.example.sample.pressed" ],
  "listens": [ { "type": "org.example.sample.pressed" } ]
}""",
  start: (portal) {
    var pressed = 0;
    final heard = ValueNotifier('no event yet');
    portal.onMessage = (message) {
      switch (message) {
        case ListMessage(:final name):
          portal.send(
            ItemsMessage(
              name: name,
              entries: const [
                {'thing': 'pump'},
                {'thing': 'valve'},
              ],
            ),
          );
        case EventMessage(:final event):
          heard.value = 'heard ${event.data} from ${event.source}';
        default:
      }
    };
    portal.shown.addListener(() {
      if (portal.shown.value case (kind: ViewKind.page, address: final address?)) {
        portal.send(PlaceMessage(address: address, title: 'Sample ${address.what}'));
      }
    });
    return PortalLook(
      look: portal.look,
      builder: (context, theme) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ValueListenableBuilder(
                  valueListenable: portal.shown,
                  builder: (_, now, _) => Text('${now.kind.name} ${now.address ?? ''}'),
                ),
                ValueListenableBuilder(valueListenable: heard, builder: (_, text, _) => Text(text)),
                FilledButton(
                  onPressed: () => portal.send(
                    PublishMessage(
                      event: Event(type: 'org.example.sample.pressed', source: 'org.example.sample', data: ++pressed),
                    ),
                  ),
                  child: const Text('Publish an event'),
                ),
                TextButton(
                  onPressed: () => portal.open(Address.tryParse('machine:m7')!),
                  child: const Text('To another portlet'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  },
);
