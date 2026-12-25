import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck/portdeck.dart';
import 'package:pub_semver/pub_semver.dart';

import '../loader/support.dart';

void main() {
  const channel = MethodChannel('portdeck/portlets');
  late Directory root;
  final calls = <String>[], log = <String>[];
  String? fault;
  setUp(() {
    root = Directory.systemTemp.createTempSync('portdeck');
    calls.clear();
    log.clear();
    fault = null;
  });
  tearDown(() => root.deleteSync(recursive: true));

  Future<PortalCore> open(WidgetTester tester, {String? icon}) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add('${call.method} ${call.arguments}');
      if (fault case final why?) throw PlatformException(code: 'portlet', message: why);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final app = AppDefinition(id: 'org.example.app', name: 'The app', version: Version(3, 1, 4), icon: icon);
    final core = await tester.runAsync(
      () => PortalCore.open(app: app, base: root, data: root, log: log.add, openStart: false),
    );
    addTearDown(core!.dispose);
    return core;
  }

  testWidgets('the window gets the name, and the Dock the icon beside portal.json', (tester) async {
    await open(tester, icon: 'pictures/icon.png');
    expect(
      plain(calls.single),
      'showApp {id: org.example.app, name: The app, icon: ${plain(root.path)}/pictures/icon.png}',
    );
  });

  testWidgets('an app without an icon keeps the one it was built with', (tester) async {
    await open(tester);
    expect(calls, ['showApp {id: org.example.app, name: The app, icon: null}']);
  });

  testWidgets('an icon that cannot be used is logged, and the app starts', (tester) async {
    fault = 'there is no picture in icon.png';
    await open(tester, icon: 'icon.png');
    expect(log, ['The name or the icon of the app is not shown: there is no picture in icon.png']);
  });

  testWidgets('an app without the font of the icons says so', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMessageHandler('flutter/assets', (_) async => ByteData.sublistView(utf8.encode('[]')));
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));
    await open(tester);
    expect(log.single, contains('uses-material-design: true'));
  });

  testWidgets('the settings say which version of the app runs', (tester) async {
    final core = await open(tester);
    await tester.pumpWidget(Portal(core));
    core.pages.toggleSettings();
    await tester.pump();
    expect(find.text('Version 3.1.4'), findsOneWidget);
  });
}
