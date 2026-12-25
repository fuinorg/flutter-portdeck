/// The way to the native side, which loads the libraries of portlets and places their views.
library;

import 'package:flutter/services.dart';
import 'package:portdeck_api/portdeck_api.dart';

/// What the native side can do. Tests put their own in its place.
abstract class NativePortlets {
  /// Loads the library and starts the portlet, without a view. An error in words if that fails.
  Future<void> load({required String id, required String folder, required String library, required String data});

  /// Hands over a message as JSON.
  Future<void> send(String id, String json);

  /// Opens a view in [area], above what the portal draws, and shows it. 0 if the portlet has a view already.
  Future<int> openView(String id, ViewKind kind, Address? address, Rect area);

  /// Moves the view. A hidden one takes its new place when it is shown.
  Future<void> placeView(String id, Rect area);
  Future<void> showView(String id, {required bool shown});
  Future<void> closeView(String id);

  /// Gives the keyboard to the view.
  Future<void> focusView(String id);

  /// Opens a page of the internet in the browser of the person.
  Future<void> browse(Uri url);

  /// Gives the window the [name] of the app, and the Dock its [icon], a picture file. Null leaves the one the app was built with.
  /// Windows tells apps apart by the [id] when they show notifications.
  Future<void> showApp({required String id, required String name, String? icon});

  /// Shows a notification of the operating system in place of the one with the same [name]. They are gone when the app ends.
  Future<void> alert({required String name, required String title, required String text});

  /// Takes it away, if it is still there.
  Future<void> endAlert(String name);

  /// To be set once: gets the name of a notification the person pressed. The app is in front then.
  set alertPressed(void Function(String name) pressed);

  /// To be set once: gets each message of a portlet as JSON.
  set heard(void Function(String id, String json) heard);

  /// To be set once: gets the portlet that has the keyboard now, or null for the portal.
  set keyboardMoved(void Function(String? id) moved);
}

/// A failure of the native side, in words.
class NativeFailure implements Exception {
  const NativeFailure(this.why);
  final String why;

  @override
  String toString() => why;
}

/// The plugin of this package, for the portlets the app loads. Its native side differs by system, the calls do not.
class LoadedPortlets implements NativePortlets {
  static const _channel = MethodChannel('portdeck/portlets');

  LoadedPortlets() {
    _channel.setMethodCallHandler((call) async {
      final arguments = call.arguments as Map;
      switch (call.method) {
        case 'message':
          _heard?.call(arguments['id'] as String, arguments['json'] as String);
        case 'keyboard':
          _keyboardMoved?.call(arguments['id'] as String?);
        case 'alertPressed':
          _alertPressed?.call(arguments['name'] as String);
      }
    });
  }

  void Function(String id, String json)? _heard;
  void Function(String? id)? _keyboardMoved;
  void Function(String name)? _alertPressed;

  @override
  set heard(void Function(String id, String json) heard) => _heard = heard;

  @override
  set keyboardMoved(void Function(String? id) moved) => _keyboardMoved = moved;

  @override
  set alertPressed(void Function(String name) pressed) => _alertPressed = pressed;

  Future<T?> _call<T>(String method, Map<String, Object?> arguments) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (error) {
      throw NativeFailure(error.message ?? error.code);
    } on MissingPluginException {
      throw const NativeFailure('this app has no native side of Portdeck');
    }
  }

  Map<String, Object?> _area(Rect area) => {
    'left': area.left,
    'top': area.top,
    'width': area.width,
    'height': area.height,
  };

  @override
  Future<void> load({required String id, required String folder, required String library, required String data}) =>
      _call('load', {'id': id, 'folder': folder, 'library': library, 'data': data});

  @override
  Future<void> send(String id, String json) => _call('send', {'id': id, 'json': json});

  @override
  Future<int> openView(String id, ViewKind kind, Address? address, Rect area) async =>
      await _call<int>('openView', {'id': id, 'kind': kind.name, 'address': address?.toString(), ..._area(area)}) ?? 0;

  @override
  Future<void> placeView(String id, Rect area) => _call('placeView', {'id': id, ..._area(area)});

  @override
  Future<void> showView(String id, {required bool shown}) => _call('showView', {'id': id, 'shown': shown});

  @override
  Future<void> closeView(String id) => _call('closeView', {'id': id});

  @override
  Future<void> focusView(String id) => _call('focusView', {'id': id});

  @override
  Future<void> browse(Uri url) => _call('browse', {'url': '$url'});

  @override
  Future<void> showApp({required String id, required String name, String? icon}) =>
      _call('showApp', {'id': id, 'name': name, 'icon': icon});

  @override
  Future<void> alert({required String name, required String title, required String text}) =>
      _call('alert', {'name': name, 'title': title, 'text': text});

  @override
  Future<void> endAlert(String name) => _call('endAlert', {'name': name});
}
