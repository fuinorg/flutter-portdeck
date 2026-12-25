/// The portlet's side of the talk with the portal.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../manifest/address.dart';
import '../message/message.dart';
import '../theme/look.dart';
import 'unsaved.dart';

/// The code of a portlet: called once when it starts, also if nobody opened a page yet. What it returns is drawn when a view is
/// opened.
///
/// ```dart
/// void main(List<String> arguments) => runPortlet(arguments, startOrders);
///
/// Widget startOrders(PortalLink portal) {
///   portal.onMessage = (message) { ... };
///   return PortalLook(look: portal.look, builder: (context, theme) => MaterialApp(theme: theme, home: ...));
/// }
/// ```
///
/// The same function serves a portlet that is loaded and one that is built into an app, see `BuiltInPortlet`.
typedef PortletStart = Widget Function(PortalLink portal);

/// What a view of a portlet shows now. The address is null for settings and help.
typedef Shown = ({ViewKind kind, Address? address});

/// A portlet's way to the portal.
class PortalLink {
  /// Made by whoever starts the portlet, with [send] to carry the messages of the portlet as JSON.
  PortalLink({required this._carry, this.folder = '', this.data = '', void Function(String)? log})
    : _log = log ?? debugPrint;

  final void Function(String json) _carry;
  final void Function(String) _log;

  /// The folder of a loaded portlet, with the libraries it brought along; empty for one that is built into an app.
  final String folder;

  /// The folder for the portlet's own data; empty if there is none.
  final String data;

  /// Gets each message of the portal, after the link took what it sees to itself.
  void Function(PortalMessage)? onMessage;

  final _shown = ValueNotifier<Shown>((kind: ViewKind.page, address: null));

  /// What the portlet should show, as the portal said last.
  ValueListenable<Shown> get shown => _shown;

  /// For whoever carries the messages of the portal.
  void receive(String json) {
    final message = PortalMessage.decode(json, _log);
    switch (message) {
      case null:
        return;
      case ThemeMessage(:final values):
        _look.value = Look.of(values);
      case ViewMessage(:final kind, :final address):
        _shown.value = (kind: kind, address: address);
      case ShowMessage(:final address):
        _shown.value = (kind: ViewKind.page, address: address);
      case CanOpenAnswer(:final kind, :final can):
        _questions.remove(kind)?.complete(can);
      default:
        _answer(message);
    }
    onMessage?.call(message);
  }

  /// What would be lost if the person leaves. Without it nothing would, and the portal is told so.
  Unsaved? unsaved;

  void _answer(PortalMessage message) {
    switch (message) {
      case MayLeaveMessage(:final reason):
        send(LeaveAnswer(open: unsaved?.open(reason) ?? const []));
      case SaveMessage():
        _leave(unsaved?.save);
      case DiscardMessage():
        _leave(unsaved?.discard);
      default:
    }
  }

  Future<void> _leave(Future<void> Function()? act) async {
    try {
      await act?.call();
      send(const LeftMessage());
    } on Object catch (error) {
      send(LeftMessage(error: '$error'));
    }
  }

  final _look = ValueNotifier(const Look());

  /// The look of the app, for `PortalLook`. It arrives before the first view opens and changes with the portal.
  ValueListenable<Look> get look => _look;

  final _questions = <String, Completer<bool>>{};

  /// Whether any portlet opens addresses of this kind, such as `order`. A link that leads nowhere should not be offered.
  Future<bool> canOpen(String kind) {
    if (_questions[kind] case final asked?) return asked.future;
    final asked = _questions[kind] = Completer();
    send(CanOpenMessage(kind: kind));
    return asked.future;
  }

  /// Leads the person to another page, of this portlet or of any other.
  void open(Address address) => send(OpenMessage(address: address));

  /// Opens a page of the internet in the browser, once the person agreed to where it leads.
  void browse(Uri url) => send(BrowseMessage(url: url));

  /// What the portlet said while it started; null once it is ready.
  List<PortletMessage>? _early = [];

  /// Sends a message. While the portlet starts it waits, since the portal answers only one that is ready.
  void send(PortletMessage message) => _early == null ? _carry(message.encode()) : _early!.add(message);

  /// For whoever starts the portlet: from here on it hears.
  void ready() {
    final early = _early ?? const [];
    _early = null;
    send(const ReadyMessage());
    early.forEach(send);
  }
}
