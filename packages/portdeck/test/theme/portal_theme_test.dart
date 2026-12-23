import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck/portdeck.dart';
import 'package:portdeck_api/portdeck_api.dart';

import '../loader/support.dart';

void main() {
  late Directory root;
  late FakeNative native;
  setUp(() {
    root = Directory.systemTemp.createTempSync('portdeck');
    native = FakeNative();
  });
  tearDown(() => root.deleteSync(recursive: true));

  (Portlets, PortalTheme) start(Map<String, Object?> theme) {
    writePortlet(Directory('${root.path}/portlets'), 'org.a.one', '1.0.0');
    writePortlet(Directory('${root.path}/portlets'), 'org.a.two', '1.0.0');
    final app = AppDefinition.check(
      jsonEncode({
        'id': 'org.example.app',
        'name': 'App',
        'version': '1.0.0',
        'portlets': {
          'folders': ['portlets'],
        },
        'theme': theme,
      }),
    ).value!;
    final portlets = Portlets.find(
      app: app,
      base: root,
      data: root,
      log: fail,
      native: native,
      flutterVersion: '3.47.2',
      release: true,
      judge: trustAll,
    );
    final look = PortalTheme(app, portlets);
    addTearDown(look.dispose);
    return (portlets, look);
  }

  /// The looks that were sent to a portlet.
  List<Look> sent(String id) => [
    for (final each in native.calls)
      if (each.startsWith('send $id '))
        Look.of((PortalMessage.decode(each.substring('send $id '.length), fail)! as ThemeMessage).values),
  ];

  testWidgets('a portlet gets the look of the app before its view', (tester) async {
    final (portlets, _) = start({'color': '#aa3300', 'font': 'Georgia', 'textSize': 1.2, 'brightness': 'dark'});
    await portlets['org.a.one']!.openView(ViewKind.page, null, Rect.zero);
    expect(native.calls.map((each) => each.split(' ').first), ['load', 'send', 'open']);
    expect(sent('org.a.one').single, const Look(color: 0xffaa3300, font: 'Georgia', textSize: 1.2, dark: true));
  });

  testWidgets('a change reaches all that run, and starts no other', (tester) async {
    final (portlets, look) = start({'brightness': 'light'});
    await portlets['org.a.one']!.start();
    look.brightness = AppBrightness.dark;
    look.textSize = 1.5;
    expect(sent('org.a.one').map((each) => (each.dark, each.textSize)), [(false, 1), (true, 1), (true, 1.5)]);
    expect(sent('org.a.two'), isEmpty);
    expect(portlets['org.a.two']!.state.value, PortletState.notStarted);

    await portlets['org.a.two']!.start();
    expect(sent('org.a.two').single, look.value, reason: 'it gets the look of now, not that of the start');
  });

  testWidgets('one that ran before the look was there gets it as well', (tester) async {
    final (portlets, _) = start({});
    await portlets['org.a.one']!.start();
    native.calls.clear();
    final app = AppDefinition.check('{"id": "org.example.app", "name": "App", "version": "1.0.0"}').value!;
    addTearDown(PortalTheme(app, portlets).dispose);
    expect(sent('org.a.one'), hasLength(1));
  });

  testWidgets('by default it goes with the system, until the person chooses', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final (_, look) = start({});
    expect(look.value.dark, isTrue);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    expect(look.value.dark, isFalse);
    look.brightness = AppBrightness.light;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    expect(look.value.dark, isFalse);
  });

  testWidgets('the text size stays in its limits', (tester) async {
    final (_, look) = start({});
    look.textSize = 100;
    expect(look.textSize, Look.maxTextSize);
  });
}
