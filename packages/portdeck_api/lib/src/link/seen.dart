/// What a portlet does by itself when nobody sees it, or when the keyboard is elsewhere.
library;

import 'dart:ui' show channelBuffers;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../message/message.dart';

/// Stops drawing while the view is hidden, and keeps the text cursor for when the keyboard comes back.
class Seen with WidgetsBindingObserver {
  Seen() {
    WidgetsBinding.instance.addObserver(this);
    _tell(AppLifecycleState.hidden);
  }

  var _seen = false;
  FocusNode? _left;

  void heard(PortalMessage message) {
    switch (message) {
      case ViewMessage() || ShownMessage():
        _seen = true;
        _tell(AppLifecycleState.resumed);
      case HiddenMessage():
        _seen = false;
        _tell(AppLifecycleState.hidden);
      case FocusMessage(has: false):
        final now = FocusManager.instance.primaryFocus;
        // A scope alone has the focus when no field has.
        if (now == null || now is FocusScopeNode) return;
        _left = now;
        // Not `unfocus`: that leaves the focus in the view, which then asks for the keyboard again.
        FocusManager.instance.rootScope.requestScopeFocus();
      case FocusMessage(has: true):
        if (_left?.context != null) _left!.requestFocus();
        _left = null;
      default:
    }
  }

  /// The engine reports the state of the whole app, also to a portlet nobody sees.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_seen && (state == AppLifecycleState.resumed || state == AppLifecycleState.inactive)) {
      _tell(AppLifecycleState.hidden);
    }
  }

  // Flutter draws no frames in the state `hidden`. This is the way the engine tells it.
  void _tell(AppLifecycleState state) =>
      channelBuffers.push('flutter/lifecycle', const StringCodec().encodeMessage('$state'), (_) {});
}
