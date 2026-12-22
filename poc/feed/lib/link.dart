import 'dart:convert';

import 'package:flutter/services.dart';

/// The module's side of the messages with whatever host shows it; silent where the app runs alone.
class HostLink {
  HostLink(void Function(Map<String, dynamic>) heard) {
    _channel.setMessageHandler((text) async {
      if (text != null) heard(jsonDecode(text) as Map<String, dynamic>);
      return '';
    });
    send({'type': 'listening'});
  }
  static const _channel = BasicMessageChannel<String>('poc/host', StringCodec());
  void send(Map<String, Object> message) => _channel.send(jsonEncode(message));
}
