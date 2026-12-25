/// Portlets that are part of the app.
library;

import 'package:flutter/material.dart';
import 'package:portdeck_api/portlet.dart';

import 'native.dart';

class _View {
  _View(this.run);
  final BuiltInRun run;
  var opened = 0;
  var shown = false;
}

/// Does for portlets built into the app what the native side does for loaded ones. Their views are widgets of the portal, drawn
/// by [BuiltInViews].
class BuiltInPortlets extends ChangeNotifier implements NativePortlets {
  BuiltInPortlets(this._starts, {required this._log});

  /// The code of each, by the `id`.
  final Map<String, PortletStart> _starts;
  final void Function(String) _log;
  final _views = <String, _View>{};
  void Function(String id, String json)? _heard;

  @override
  set heard(void Function(String id, String json) heard) => _heard = heard;

  // The portal and these portlets share one keyboard.
  @override
  set keyboardMoved(void Function(String? id) moved) {}

  @override
  Future<void> load({required String id, required String folder, required String library, required String data}) async {
    try {
      _views[id] = _View(
        BuiltInRun(
          _starts[id]!,
          heard: (json) => _heard?.call(id, json),
          data: data,
          log: (text) => _log('$id: $text'),
        ),
      );
    } on Object catch (error) {
      throw NativeFailure('it did not start: $error');
    }
  }

  @override
  Future<void> send(String id, String json) async => _views[id]!.run.send(json);

  @override
  Future<int> openView(String id, ViewKind kind, Address? address, Rect area) async {
    final view = _views[id]!;
    if (view.opened > 0) return 0;
    view.run.send(ViewMessage(kind: kind, address: address).encode());
    view
      ..opened = 1
      ..shown = true;
    notifyListeners();
    WidgetsBinding.instance.addPostFrameCallback((_) => _heard?.call(id, const DrawnMessage(view: 1).encode()));
    return 1;
  }

  // The widgets lie in the page area by themselves.
  @override
  Future<void> placeView(String id, Rect area) async {}

  @override
  Future<void> showView(String id, {required bool shown}) async {
    _views[id]!.shown = shown;
    notifyListeners();
  }

  @override
  Future<void> closeView(String id) async {
    _views[id]!
      ..opened = 0
      ..shown = false;
    notifyListeners();
  }

  @override
  Future<void> focusView(String id) async {}

  @override
  Future<void> browse(Uri url) async {}

  @override
  Future<void> showApp({required String id, required String name, String? icon}) async {}

  @override
  Future<void> alert({required String name, required String title, required String text}) async {}

  @override
  Future<void> endAlert(String name) async {}

  @override
  set alertPressed(void Function(String name) pressed) {}
}

/// The opened views of the portlets built into the app, one above the other. A hidden one keeps its state and draws nothing.
class BuiltInViews extends StatelessWidget {
  const BuiltInViews({super.key, required this.portlets});
  final BuiltInPortlets portlets;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: portlets,
    builder: (context, _) => Stack(
      fit: StackFit.expand,
      children: [
        for (final MapEntry(key: id, value: view) in portlets._views.entries)
          if (view.opened > 0)
            Offstage(
              key: ValueKey(id),
              offstage: !view.shown,
              child: TickerMode(
                enabled: view.shown,
                child: ExcludeFocus(excluding: !view.shown, child: view.run.view),
              ),
            ),
      ],
    ),
  );
}
