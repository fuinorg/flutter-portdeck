/// The example app checking itself, with both portlets loaded: see `example/check.sh`. It clicks in its own window, so the
/// portlets get the presses as from a person. The places in their pages are measured, since the app cannot look into them.
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitType, ImageByteFormat;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:portdeck/portdeck.dart';
import 'package:portdeck_api/portdeck_api.dart';

import 'main.dart' show appFolder, dataOf, home, readDefinition;

const _orders = 'org.example.orders', _machines = 'org.example.machines';

late final PortalCore _core;
final _heard = <(String, PortletMessage)>[];
var _faults = 0;
final _picture = GlobalKey();

void _log(String line) => File('${home.path}/log').writeAsStringSync('$line\n', mode: FileMode.append, flush: true);

Future<void> _expect(String what, bool Function() good) async {
  final watch = Stopwatch()..start();
  while (!good() && watch.elapsed < const Duration(seconds: 8)) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  final ok = good();
  if (!ok) _faults++;
  _log('${ok ? 'ok   ' : 'FAULT'} $what');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final app = readDefinition(home).value!;
  _core = await PortalCore.open(app: app, base: home, data: dataOf(app), builtIn: [inbox], log: _log);
  for (final each in _core.portlets.all) {
    each.messages.listen((message) => _heard.add((each.id, message)));
  }
  runApp(RepaintBoundary(key: _picture, child: Portal(_core)));
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => unawaited(Platform.environment['PORTDECK_CHECK'] == 'again' ? _again() : _first()),
  );
}

/// Presses in the window, through the runner that `check.sh` puts in.
Future<void> _press(Offset at) async {
  await const MethodChannel('check/input').invokeMethod('event', [at.dx, at.dy]);
  await Future<void>.delayed(const Duration(milliseconds: 250));
}

/// Presses at a place on the page of a loaded portlet. The portlet names its page before it has drawn it, and says nothing
/// afterwards; until then a click still goes to the page before. No person is that fast.
Future<void> _pressOnPage(double x, double y) async {
  await Future<void>.delayed(const Duration(milliseconds: 500));
  await _press(_inPage(x, y));
}

/// Whether a color such as "#ffb74d" is about [color]; the system changes it a little on its way to the screen.
bool _near(String text, int color) {
  final other = int.tryParse(text.replaceFirst('#', ''), radix: 16);
  return other != null && [0, 8, 16].every((bits) => ((other >> bits & 255) - (color >> bits & 255)).abs() <= 48);
}

/// The button that opens the settings, at the upper right.
Offset get _settings {
  final window = WidgetsBinding.instance.platformDispatcher.views.first;
  return Offset(window.physicalSize.width / window.devicePixelRatio - 24, TitleLine.height / 2);
}

/// A place in the page of a portlet, measured from its upper left corner.
Offset _inPage(double x, double y) => Offset(280 + x, TitleLine.height + y);

/// The middle of a text the portal or the inbox draws.
Offset? _textAt(String text) {
  Offset? found;
  void visit(Element element) {
    final widget = element.widget;
    if (widget is Offstage && widget.offstage) return;
    if (widget is Text && widget.data == text) {
      final box = element.renderObject! as RenderBox;
      found = box.localToGlobal(box.size.center(Offset.zero));
    }
    element.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement!.visitChildren(visit);
  return found;
}

Future<void> _pressText(String text) async {
  await _expect('"$text" is there to press', () => _textAt(text) != null);
  if (_textAt(text) case final at?) await _press(at);
}

Portlet _portlet(String id) => _core.portlets[id]!;
bool _says(String id, bool Function(PortletMessage) what) => _heard.any((each) => each.$1 == id && what(each.$2));
bool _shows(String id, String title) => _core.pages.current?.id == id && _core.pages.title == title;
Iterable<MenuNode> get _items => _core.menu.rows.whereType<ItemRow>().map((each) => each.node);
MenuNode? _item(String label) => _items.where((each) => each.label == label).firstOrNull;

/// Whether the font of the icons is among the [assets] of an app or a portlet.
bool _hasIcons(String assets) => File('$assets/FontManifest.json').readAsStringSync().contains('MaterialIcons');

/// Leaves a picture of what the portal draws in `portal.png` beside the log, for somebody to look at. The area of a loaded portlet
/// is empty in it.
Future<void> _draw() async {
  final image = await (_picture.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
  final bytes = await image.toByteData(format: ImageByteFormat.png);
  File('${home.path}/portal.png').writeAsBytesSync(bytes!.buffer.asUint8List());
}

Future<void> _first() async {
  await _expect('both portlets are loaded from their folders and none is built in, except the inbox', () {
    return _core.portlets.leftOut.isEmpty &&
        !_portlet(_orders).installed.isBuiltIn &&
        !_portlet(_machines).installed.isBuiltIn;
  });
  await _expect(
    'nothing that belongs together is missing: ${_core.portlets.problems}',
    () => _core.portlets.problems.isEmpty,
  );
  await _expect('the page of the app definition is shown first', () => _shows(_orders, 'Orders'));
  await _expect('and drawn', () => _says(_orders, (each) => each is DrawnMessage));
  await _expect('"Machines" runs with the app, before anybody opened it', () {
    return _portlet(_machines).state.value == PortletState.running && _core.pages.current?.id != _machines;
  });
  await _expect(
    'its notification has reached the inbox',
    () => _item('Inbox') != null && _core.menu.countOf(_item('Inbox')!) == '1',
  );

  final (ofApp, ofPortlet) = Platform.isMacOS
      ? ('Contents/Frameworks/App.framework/Resources/flutter_assets', 'App.framework/Resources/flutter_assets')
      : ('data/flutter_assets', 'flutter_assets');
  await _expect('the app and both portlets have the font of the icons', () {
    return _hasIcons('${appFolder.path}/$ofApp') &&
        [_orders, _machines].every((each) => _hasIcons('${_portlet(each).installed.folder.path}/$ofPortlet'));
  });
  final shown = await const MethodChannel('check/input').invokeListMethod<String>('app');
  await _expect('window and Dock or taskbar show the name and the icon of portal.json: $shown', () {
    return shown!.first == _core.app.name && _near(shown.last, 0xffb74d);
  });
  await _press(_settings);
  await _expect('the settings show the version of portal.json', () => _textAt('Version ${_core.app.version}') != null);
  await _press(_settings);

  _core.menu.toggle(_item('Machines')!);
  await _expect('the menu shows an item for each machine', () => _item('Build box') != null && _item('Press') != null);
  _core.menu.toggle(_item('Build box')!);
  await _expect('below a machine "Orders" has an item of its own', () => _item('Orders for it')?.portlet.id == _orders);

  await _draw();

  _core.navigation.go(Address.tryParse('order:4711')!);
  await _expect('an order opens', () => _shows(_orders, 'Order 4711'));
  await _expect('and has drawn', () => _says(_orders, (each) => each is DrawnMessage));
  await _pressOnPage(90, 76);
  await _expect('its link leads to the other portlet', () => _shows(_machines, 'Build box'));
  await _expect('which draws', () => _says(_machines, (each) => each is DrawnMessage));
  _core.navigation.back();
  await _expect('and back', () => _shows(_orders, 'Order 4711'));

  await _pressText('Inbox');
  await _pressText('Build box is hot');
  await _pressText('Cool it');
  await _expect('a button of a notification reaches the loaded portlet, which takes the notification away', () {
    return _core.menu.countOf(_item('Inbox')!) == null;
  });
  await _pressText('Machines');
  await _expect('the last page is the list of machines', () => _shows(_machines, 'Machines'));
  _log(_faults == 0 ? 'All good.' : '$_faults faults.');
  await WidgetsBinding.instance.exitApplication(AppExitType.required);
}

/// A second start. The last page belongs to "Machines", so "Orders" does not run until an event wakes it.
Future<void> _again() async {
  await _expect('after a restart the last page is shown', () => _shows(_machines, 'Machines'));
  await _expect('and drawn', () => _says(_machines, (each) => each is DrawnMessage));
  await _expect('"Orders" is not loaded', () => _portlet(_orders).state.value == PortletState.notStarted);
  _core.menu.toggle(_item('Machines')!);
  await _pressOnPage(60, 152);
  await _expect(
    '"Machines" says that there is a new machine',
    () => _says(_machines, (each) => each is PublishMessage && each.event.type == 'org.example.machine.added'),
  );
  await _expect('the menu shows it at once', () => _item('Robot 1') != null);
  await _expect('the event has loaded "Orders"', () => _portlet(_orders).state.value == PortletState.running);
  await _expect('which marks its item in the menu', () => _core.menu.badgeOf(_item('Orders')!) == 'new');
  _log(_faults == 0 ? 'All good.' : '$_faults faults.');
  await WidgetsBinding.instance.exitApplication(AppExitType.required);
}
