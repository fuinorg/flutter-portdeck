// A portlet that tells what it hears. The check builds it twice and replaces NAME.
import 'package:flutter/material.dart';
import 'package:portdeck_api/portlet.dart';

const name = 'NAME';

void main(List<String> arguments) => runPortlet(arguments, (portal) {
  final shown = ValueNotifier('no view yet');
  // The engine tells it, and the binding keeps the listener.
  AppLifecycleListener(
    onStateChange: (state) => portal.send(ValueMessage(name: 'state', value: state.name)),
  );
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
      // Something that never stands still, for a portlet that ends while it draws.
      home: Scaffold(body: Center(child: text.contains('turn') ? const CircularProgressIndicator() : Text(text))),
    ),
  );
});
