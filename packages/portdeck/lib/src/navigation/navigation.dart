/// Addresses, back and forward, and the question before unsaved input is lost.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:portdeck_api/portdeck_api.dart';

import '../definition/definition.dart';
import '../loader/loader.dart';
import '../page/pages.dart';
import 'leaving.dart';

/// Leads the person from page to page: finds the portlet for an address, keeps where they were, and remembers the last page for
/// the next start.
class Navigation extends ChangeNotifier {
  /// [lastPage] keeps the last address; null keeps none.
  Navigation(this._app, this._portlets, this._pages, this._leaving, {required this._log, this._lastPage}) {
    for (final portlet in _portlets.all) {
      portlet.messages.listen((message) {
        switch (message) {
          case CanOpenMessage(:final kind):
            portlet.tell(CanOpenAnswer(kind: kind, can: _portlets.openerOf(kind) != null));
          case OpenMessage(:final address):
            // One in the background must not take the page away from the person.
            if (_pages.current == portlet) {
              go(address);
            } else {
              _log('${portlet.id} may not open "$address", since another portlet has the page');
            }
          case PlaceMessage(:final address):
            _placed(portlet, address);
          default:
        }
      });
    }
  }

  static const _most = 200;

  final AppDefinition _app;
  final Portlets _portlets;
  final Pages _pages;
  final Leaving _leaving;
  final void Function(String) _log;
  final File? _lastPage;

  final _visited = <Address>[];
  var _at = -1;

  /// Counts the steps, so that one which waited for an answer knows whether another was taken meanwhile.
  var _steps = 0;

  /// Until the portlet said for the first time what it shows for the address.
  var _fresh = false;

  /// In front of the page there may be help or settings; back then leads to the page itself.
  bool get _inFront => _pages.showsSettings || _pages.kind != ViewKind.page;
  bool get canGoBack => _at > 0 || (_at == 0 && _inFront);
  bool get canGoForward => _at < _visited.length - 1;

  /// Shows the page of [address], unless something is open in the page it takes the place of and the person stays. False, and a
  /// word to the person, if no portlet opens it. With [replace] it takes the place of
  /// the page shown now, to which back does not lead any more. [notice] is shown there.
  bool go(Address address, {bool replace = false, String? notice}) {
    if (_portlets.openerOf(address.kind) == null) {
      _log('no portlet opens "$address"');
      _pages.notice = 'No part of this app opens "${address.kind}".';
      return false;
    }
    _leaveFor(address, () {
      if (_at < 0 || (_visited[_at] != address && !replace)) {
        _add(address);
      } else {
        _visited[_at] = address;
      }
    }, notice: notice);
    return true;
  }

  void back() {
    if (!canGoBack) return;
    if (_inFront) return _show();
    _step(_at - 1);
  }

  void forward() {
    if (!canGoForward) return;
    _step(_at + 1);
  }

  /// Goes to a page of the list. The portlet may move on while it is asked, as after saving, and so change the list. The page is
  /// then the one the person saw behind the button, and a new step if it is no longer there.
  void _step(int to) {
    final address = _visited[to];
    _leaveFor(address, () => to < _visited.length && _visited[to] == address ? _at = to : _add(address));
  }

  void _add(Address address) {
    _visited.removeRange(_at + 1, _visited.length);
    _visited.add(address);
    if (_visited.length > _most) _visited.removeAt(0);
    _at = _visited.length - 1;
  }

  /// Does [step] and shows the page. A portlet keeps its page while another one has the area, so nothing is lost by going to
  /// another portlet, or back to a page that still stands. Only if a portlet has to show another page than it does, whether it is
  /// seen now or not, it is asked first. If the person goes elsewhere before the answer, the step is not taken any more.
  void _leaveFor(Address address, void Function() step, {String? notice}) {
    final opener = _portlets.openerOf(address.kind)!, now = _pages.addressOf(opener);
    if (now == null || (now.kind == address.kind && now.what == address.what)) {
      step();
      return _show(notice);
    }
    final steps = _steps;
    _leaving.mayLeave(LeaveReason.page, [opener]).then((may) {
      if (steps != _steps) return;
      if (may) {
        step();
        _show(notice);
      } else if (notice != null) {
        _pages.notice = notice;
      }
    });
  }

  void _show([String? notice]) {
    final address = _visited[_at];
    _steps++;
    _fresh = true;
    _pages.open(_portlets.openerOf(address.kind)!, address: address);
    if (notice != null) _pages.notice = notice;
    _keep();
    notifyListeners();
  }

  /// The portlet says what it shows now, because the portal asked it or the person moved on inside of it.
  void _placed(Portlet portlet, Address address) {
    if (portlet != _pages.current || _pages.kind != ViewKind.page || _at < 0) return;
    if (_portlets.openerOf(address.kind) != portlet) {
      _log('${portlet.id} shows "$address", which is not an address of its own; back does not lead there');
      return;
    }
    final now = _visited[_at];
    if (address == now) {
      _fresh = false;
      return;
    }
    // The same page in other words, or another place on it, is no step of its own.
    if (_fresh || (address.kind == now.kind && address.what == now.what)) {
      _visited[_at] = address;
    } else {
      _add(address);
    }
    _fresh = false;
    _keep();
    notifyListeners();
  }

  void _keep() {
    try {
      _lastPage
        ?..parent.createSync(recursive: true)
        ..writeAsStringSync('${_visited[_at]}');
    } on FileSystemException catch (error) {
      _log('the last page cannot be kept: ${error.message}');
    }
  }

  /// Shows the first page: the last one of the time before, else that of the app definition, else [first].
  void start({Address? first}) {
    String? wrong;
    for (final address in [_readLast(), _app.start, first]) {
      if (address == null) continue;
      if (_portlets.openerOf(address.kind) != null) {
        go(address);
        break;
      }
      if (address == _app.start) {
        wrong = 'The start page "$address" is missing: no part of this app opens "${address.kind}".';
      }
    }
    if (wrong == null) return;
    _log(wrong);
    _pages.notice = wrong;
  }

  Address? _readLast() {
    try {
      if (_lastPage?.existsSync() ?? false) return Address.tryParse(_lastPage!.readAsStringSync());
    } on FileSystemException catch (error) {
      _log('the last page cannot be read: ${error.message}');
    }
    return null;
  }
}
