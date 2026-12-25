/// Notifications of the operating system.
library;

import 'package:portdeck_api/portdeck_api.dart';

import '../loader/loader.dart';
import 'navigation.dart';

/// Shows them for portlets, which cannot do it themselves, and leads the person who presses one to its address.
class Alerts {
  Alerts(this._portlets, this._navigation, {required this._log}) {
    for (final portlet in _portlets.all) {
      portlet.messages.listen((message) {
        switch (message) {
          case AlertMessage():
            _show(portlet, message);
          case AlertGoneMessage(:final name):
            _end('${portlet.id}/$name');
          default:
        }
      });
    }
    _portlets.alertPressed = _pressed;
  }

  final Portlets _portlets;
  final Navigation _navigation;
  final void Function(String) _log;

  /// Where a press leads, by the name of the one it is on.
  final _leads = <String, Address>{};

  /// One after the other, so that none is taken away before it is there.
  var _last = Future<void>.value();
  String? _told;

  void _show(Portlet portlet, AlertMessage message) {
    final AlertMessage(:name, :title, :text, :address) = message;
    if (_portlets.openerOf(address.kind) != portlet) {
      return _log('${portlet.id} may not show an alert that leads to "$address", which it does not open');
    }
    _leads['${portlet.id}/$name'] = address;
    _then(() async {
      // The first one may wait long, until the person allows them; its reason may be gone by then.
      if (!identical(_leads['${portlet.id}/$name'], address)) return;
      await _portlets.alert(name: '${portlet.id}/$name', title: title, text: text);
    });
  }

  void _end(String name) {
    if (_leads.remove(name) != null) _then(() => _portlets.endAlert(name));
  }

  void _pressed(String name) {
    final address = _leads[name];
    if (address == null) return;
    // Not every system takes it away by itself.
    _end(name);
    _navigation.go(address);
  }

  void _then(Future<void> Function() act) => _last = _last.then((_) async {
    try {
      await act();
    } on NativeFailure catch (failure) {
      // Once: a system that shows none says so each time.
      if (_told != failure.why) _log('The operating system does not show what is urgent: $failure');
      _told = failure.why;
    }
  });
}
