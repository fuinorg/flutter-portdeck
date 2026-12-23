// A portlet that tells what it hears. The check builds it twice and replaces NAME.
import 'package:flutter/material.dart';
import 'package:portdeck_api/portlet.dart';

const name = 'NAME';

void main(List<String> arguments) => runPortlet(arguments, (portal) {
  final shown = ValueNotifier('no view yet');
  portal.onMessage = (message) {
    switch (message) {
      case ListMessage():
        portal.send(
          ItemsMessage(
            name: message.name,
            entries: [
              {'who': name, 'folder': portal.folder, 'data': portal.data},
            ],
          ),
        );
      case ViewMessage(:final kind, :final address):
        shown.value = '$name: ${kind.name} $address';
        portal.send(PlaceMessage(address: address ?? Address.tryParse('probe:none')!, title: shown.value));
      default:
    }
  };
  return ValueListenableBuilder(
    valueListenable: shown,
    builder: (context, text, _) => MaterialApp(
      home: Scaffold(body: Center(child: Text(text))),
    ),
  );
});
