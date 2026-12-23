/// One portlet of the running app.
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:portdeck_api/portdeck_api.dart';

import 'finder.dart';
import 'native.dart';

enum PortletState { notStarted, starting, running, failed }

/// A portlet and how it stands. It is loaded at the first [start] and stays loaded until the app ends.
class Portlet {
  Portlet(
    this.installed,
    this._native,
    this._data,
    this._log, {
    this._whyUntrusted,
    this.patience = const Duration(seconds: 15),
  });

  final InstalledPortlet installed;
  final NativePortlets _native;
  final Directory _data;
  final void Function(String) _log;
  final Future<String?> Function()? _whyUntrusted;

  /// How long a portlet may take until it hears.
  final Duration patience;

  final _state = ValueNotifier(PortletState.notStarted);
  final _messages = StreamController<PortletMessage>.broadcast(sync: true);
  Completer<bool>? _started;
  Timer? _waiting;
  String? _failure;
  var _queued = 0;

  Manifest get manifest => installed.manifest;
  String get id => manifest.id;
  ValueListenable<PortletState> get state => _state;

  /// Why it failed, in words.
  String? get failure => _failure;

  /// What the portlet says.
  Stream<PortletMessage> get messages => _messages.stream;

  /// Loads the portlet unless that happened already. True once it hears messages, false if it failed.
  Future<bool> start() {
    if (_started case final started?) return started.future;
    final started = _started = Completer();
    _state.value = PortletState.starting;
    _waiting = Timer(patience, () => _fail('the portlet does not answer'));
    unawaited(_load());
    return started.future;
  }

  Future<void> _load() async {
    try {
      if (_whyUntrusted case final check?) {
        if (await check() case final why?) return _fail(why);
      }
      final data = Directory('${_data.path}/$id')..createSync(recursive: true);
      await _native.load(id: id, folder: installed.folder.path, library: installed.library, data: data.path);
    } on NativeFailure catch (error) {
      _fail(error.why);
    } on FileSystemException catch (error) {
      _fail('its data folder cannot be made: ${error.message}');
    }
  }

  void _fail(String why) {
    // The reason a portlet gave itself is better than what follows from it.
    if (_state.value == PortletState.failed) return;
    _waiting?.cancel();
    _failure = why;
    _log('$id: $why');
    _state.value = PortletState.failed;
    if (!_started!.isCompleted) _started!.complete(false);
  }

  /// For the loader: what came from the native side.
  void heard(String json) {
    final message = PortletMessage.decode(json, (text) => _log('$id: $text'));
    switch (message) {
      case null:
        return;
      case ReadyMessage():
        _waiting?.cancel();
        // A slow portlet may come after all.
        _failure = null;
        _state.value = PortletState.running;
        // Whoever listens speaks first, before the view that may be waiting for the start.
        _messages.add(message);
        if (!_started!.isCompleted) _started!.complete(true);
        return;
      case FailedMessage(:final reason):
        _fail(reason);
      default:
    }
    _messages.add(message);
  }

  /// Sends a message, and starts the portlet first if need be. False if it does not run.
  Future<bool> send(PortalMessage message) => _whenRunning(() => _native.send(id, message.encode()));

  /// Sends a message only if the portlet runs already, at once and before all that waits for its start.
  void tell(PortalMessage message) {
    if (_state.value != PortletState.running) return;
    _native.send(id, message.encode()).catchError((Object error) => _log('$id: $error'));
  }

  /// Opens a view in [area]; the portlet must have none.
  Future<bool> openView(ViewKind kind, Address? address, Rect area) => _whenRunning(() async {
    if (await _native.openView(id, kind, address, area) == 0) throw const NativeFailure('it has a view already');
  });

  Future<bool> placeView(Rect area) => _whenRunning(() => _native.placeView(id, area));
  Future<bool> showView({required bool shown}) => _whenRunning(() => _native.showView(id, shown: shown));
  Future<bool> focusView() => _whenRunning(() => _native.focusView(id));
  Future<bool> closeView() => _whenRunning(() => _native.closeView(id));

  Future<bool> _whenRunning(Future<void> Function() act) async {
    // At once if it runs and nothing waits for the start, else behind what waits. So all keeps its order.
    if (_state.value != PortletState.running || _queued > 0) {
      _queued++;
      final runs = await start();
      _queued--;
      if (!runs && _state.value != PortletState.running) return false;
    }
    try {
      await act();
      return true;
    } on NativeFailure catch (error) {
      _log('$id: ${error.why}');
      return false;
    }
  }
}
