/// Starts a portlet that an app loads.
library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../message/message.dart';
import 'link.dart';
import 'seen.dart';

/// To be called by `main` of a portlet, with its arguments.
///
/// While nobody sees the portlet it draws nothing, and when the keyboard goes elsewhere it shows no text cursor.
void runPortlet(List<String> arguments, PortletStart start) => runApp(connectPortlet(arguments, start));

/// All of [runPortlet] but drawing.
@visibleForTesting
Widget connectPortlet(List<String> arguments, PortletStart start, {void Function(String)? log}) {
  WidgetsFlutterBinding.ensureInitialized();
  const channel = BasicMessageChannel<String>('portdeck/portal', StringCodec());
  final seen = Seen();
  final link = PortalLink(
    carry: channel.send,
    folder: arguments.elementAtOrNull(0) ?? '',
    data: arguments.elementAtOrNull(1) ?? '',
    log: log,
  );
  final widget = start(link);
  channel.setMessageHandler((json) async {
    if (json == null) return '';
    if (PortalMessage.decode(json, (_) {}) case final message?) seen.heard(message);
    link.receive(json);
    return '';
  });
  link.ready();
  return widget;
}
