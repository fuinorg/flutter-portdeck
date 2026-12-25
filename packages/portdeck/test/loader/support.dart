import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:portdeck/portdeck.dart';
import 'package:portdeck/src/trust/trust.dart';
import 'package:portdeck_api/portdeck_api.dart';

/// A path with the separators of macOS and Linux, also on Windows.
String plain(String path) => Platform.isWindows ? path.replaceAll(r'\', '/') : path;

/// Writes a built portlet as the build does: `<root>/<id>/<version>/`.
Directory writePortlet(
  Directory root,
  String id,
  String version, {
  Map<String, Object?> more = const {},
  bool library = true,
  String? at,
}) {
  final folder = Directory('${root.path}/${at ?? '$id/$version'}')..createSync(recursive: true);
  File('${folder.path}/portlet.json').writeAsStringSync(
    jsonEncode({
      'id': id,
      'name': id,
      'version': version,
      'api': 1,
      'flutter': '3.47.2',
      'library': 'module.dylib',
      ...more,
    }),
  );
  if (library) File('${folder.path}/module.dylib').writeAsStringSync('');
  return folder;
}

/// Notes what it is asked, and lets the test speak for the portlets.
class FakeNative implements NativePortlets {
  final calls = <String>[];
  final data = <String, String>{};
  String? failure;
  bool answers = true;

  /// Until it completes, no view is there.
  Completer<void>? slowView;
  late void Function(String id, String json) tell;

  late void Function(String? id) moveKeyboard;

  @override
  set keyboardMoved(void Function(String? id) moved) => moveKeyboard = moved;

  @override
  Future<void> focusView(String id) async => calls.add('focus $id');

  @override
  Future<void> browse(Uri url) async => calls.add('browse $url');

  @override
  Future<void> showApp({required String id, required String name, String? icon}) async => calls.add('app $name $icon');

  /// What the operating system shows, by name, and why it does not.
  final alerts = <String, (String title, String text)>{};
  String? noAlerts;
  late void Function(String name) pressAlert;

  @override
  set alertPressed(void Function(String name) pressed) => pressAlert = pressed;

  @override
  Future<void> alert({required String name, required String title, required String text}) async {
    if (noAlerts case final why?) throw NativeFailure(why);
    alerts[name] = (title, text);
  }

  @override
  Future<void> endAlert(String name) async => alerts.remove(name);

  @override
  set heard(void Function(String id, String json) heard) => tell = heard;

  @override
  Future<void> load({required String id, required String folder, required String library, required String data}) async {
    calls.add('load $id ${plain(folder).split('/').last}');
    this.data[id] = data;
    if (failure case final why?) throw NativeFailure(why);
    if (answers) tell(id, const ReadyMessage().encode());
  }

  @override
  Future<void> send(String id, String json) async {
    if (json.startsWith('{"type":"mayLeave"')) {
      asked.add(json);
      if (silent.contains(id)) return;
      // Never at once: a real answer comes after what is going on now.
      await null;
      return tell(id, LeaveAnswer(open: open[id] ?? const []).encode());
    }
    calls.add('send $id $json');
    if (json == '{"type":"save"}' || json == '{"type":"discard"}') {
      if (silent.contains(id)) return;
      final error = json.contains('save') ? errors[id] : null;
      if (error == null) open.remove(id);
      tell(id, LeftMessage(error: error).encode());
    }
  }

  /// What the portlets have open, who does not answer, and whose saving fails.
  final open = <String, List<String>>{};
  final silent = <String>{};
  final errors = <String, String>{};
  final asked = <String>[];

  @override
  Future<int> openView(String id, ViewKind kind, Address? address, Rect area) async {
    calls.add('open $id ${kind.name} $address');
    await slowView?.future;
    return 1;
  }

  @override
  Future<void> placeView(String id, Rect area) async => calls.add('place $id ${area.width.round()}');

  @override
  Future<void> showView(String id, {required bool shown}) async => calls.add('show $id $shown');

  @override
  Future<void> closeView(String id) async => calls.add('close $id');
}

/// A portal with the portlets `org.a.one` and `org.a.two`, and the native side [native]. [more] goes into the file of `one`.
PortalCore startPortal(
  Directory root,
  FakeNative native, {
  Map<String, Object?> more = const {},
  void Function(String)? log,
  Map<String, Object?> app = const {},
}) {
  Map<String, Object?> file(String name) => {
    'name': name,
    'menu': {'id': name, 'label': name, 'icon': 'home', 'opens': '$name:all'},
    'opens': [
      {'address': name, 'view': 'page'},
    ],
  };
  writePortlet(Directory('${root.path}/portlets'), 'org.a.one', '1.0.0', more: {...file('one'), ...more});
  writePortlet(Directory('${root.path}/portlets'), 'org.a.two', '1.0.0', more: file('two'));
  final definition = AppDefinition.check(
    jsonEncode({
      'id': 'org.example.app',
      'name': 'The app',
      'version': '1.0.0',
      'portlets': {
        'folders': ['portlets'],
      },
      ...app,
    }),
  ).value!;
  final note = log ?? (_) {};
  return PortalCore.of(
    definition,
    Portlets.find(
      app: definition,
      base: root,
      data: root,
      log: note,
      native: native,
      flutterVersion: '3.47.2',
      release: true,
      judge: trustAll,
    ),
    log: note,
    data: root,
  );
}

/// Takes the field `maker` for the key, in place of a signature.
Verdict trustAll(Directory folder) {
  final json = jsonDecode(File('${folder.path}/portlet.json').readAsStringSync()) as Map<String, Object?>;
  return (maker: json['maker'] as String? ?? 'A', why: null);
}
