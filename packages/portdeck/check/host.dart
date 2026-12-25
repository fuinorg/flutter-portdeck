// The app of the check: the portal, to try by hand. With PORTDECK_CHECK it checks by itself
// and ends; the last line in the log says how it went. PORTDECK_HOME is the folder with `portal.json`.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show AppExitType;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:portdeck/portdeck.dart';
import 'package:portdeck_api/portlet.dart';

const listWidth = 320.0;
final home = Directory(Platform.environment['PORTDECK_HOME']!);
final logFile = File('${home.path}/log');
void log(String line) => logFile.writeAsStringSync('$line\n', mode: FileMode.append, flush: true);

late final PortalCore core;
Portlets get portlets => core.portlets;
PortalTheme get look => core.theme;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final checked = AppDefinition.check(File('${home.path}/portal.json').readAsStringSync());
  core = await PortalCore.open(
    builtIn: [inside, inbox],
    app: checked.value!,
    base: home,
    data: Directory('${home.path}/data'),
    openStart: Platform.environment['PORTDECK_CHECK'] == null,
    log: log,
  );
  runApp(Platform.environment['PORTDECK_CHECK'] == null ? Portal(core) : const CheckApp());
}

/// What the portlet that is part of the app speaks through.
late final PortalLink insideLink;

/// What the operating system shows of this app.
Future<List<String>> alerts() async {
  if (!Platform.isWindows) return (await input.invokeListMethod<String>('alerts'))!;
  const script = r'''
[Console]::OutputEncoding = [Text.Encoding]::UTF8
[void][Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
foreach ($each in [Windows.UI.Notifications.ToastNotificationManager]::History.GetHistory('org.example.check')) {
  @($each.Content.GetElementsByTagName('text') | ForEach-Object { $_.InnerText }) -join ': '
}''';
  final got = await Process.run('powershell', ['-NoProfile', '-Command', script], stdoutEncoding: utf8);
  if (got.exitCode != 0) log('FAULT reading the notifications: ${got.stderr}');
  return const LineSplitter().convert(got.stdout as String);
}

const input = MethodChannel('check/input');

/// A portlet that is part of the app, beside the loaded ones.
final inside = BuiltInPortlet(
  description:
      '{"id": "org.example.inside", "name": "Inside", "version": "1.0.0", "api": 1, '
      '"menu": {"id": "inside", "label": "Inside", "icon": "home", "opens": "inside:all"}, '
      '"opens": [{"address": "inside", "view": "page"}], '
      '"sends": ["${Note.type}", "${Note.goneType}"]}',
  start: (portal) {
    insideLink = portal;
    return PortalLook(
      look: portal.look,
      builder: (context, theme) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: Scaffold(
          body: SizedBox(
            height: 80,
            child: TextField(
              decoration: const InputDecoration(labelText: 'A field inside the app'),
              onChanged: (text) => portal.send(ValueMessage(name: 'typed', value: text)),
            ),
          ),
        ),
      ),
    );
  },
);

class CheckApp extends StatefulWidget {
  const CheckApp({super.key});
  @override
  State<CheckApp> createState() => _CheckAppState();
}

class _CheckAppState extends State<CheckApp> {
  final heard = <String, List<PortletMessage>>{};

  /// What the fields of the portal and the portlet held after each change.
  final typed = <String>[];

  /// Whether the field of the portlet has the cursor, as it said last.
  Object? cursor;
  final field = FocusNode();
  final cover = PageCover(core.pages);

  @override
  void initState() {
    super.initState();
    for (final each in portlets.all) {
      heard[each.id] = [];
      each.messages.listen((message) {
        heard[each.id]!.add(message);
        if (message case ValueMessage(name: 'typed', :final value)) {
          typed.add('${each.id == 'org.example.inside' ? 'inside' : 'portlet'} $value');
        }
        if (message case ValueMessage(name: 'cursor', :final value)) cursor = value;
      });
      each.state.addListener(() => setState(() {}));
    }
    final check = Platform.environment['PORTDECK_CHECK'];
    if (check != null) WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_check(check)));
  }

  Future<void> open(Portlet portlet) async {
    core.navigation.go(address(portlet)!);
    await until(() => portlet.state.value == PortletState.running);
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }

  Address? address(Portlet portlet) => Address.tryParse('${portlet.manifest.opens.first.kind}:all');

  var faults = 0;
  void ok(String what, bool good) {
    log('${good ? 'ok   ' : 'FAULT'} $what');
    if (!good) faults++;
  }

  Future<bool> until(bool Function() done) async {
    final watch = Stopwatch()..start();
    while (!done()) {
      if (watch.elapsed > const Duration(seconds: 8)) return false;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    return true;
  }

  bool says(String id, String title) => heard[id]!.any((each) => each is PlaceMessage && each.title == title);
  int drawn(String id) => heard[id]!.whereType<DrawnMessage>().length;

  Future<void> _check(String part) async {
    const one = 'org.example.one', two = 'org.example.two', broken = 'org.example.broken';
    String version(String id) => '${portlets[id]?.manifest.version}';
    if (part == 'first') {
      ok('the newest version is used', version(one) == '2.0.0');
      ok(
        'one for another Flutter is left out and named',
        portlets.leftOut.any((each) => '$each'.contains('built with Flutter 1.0.0')),
      );
      ok(
        'one of a stranger is left out, though it is newer',
        portlets.leftOut.any((each) => '$each'.contains('does not trust')),
      );
      ok(
        'one that starts with the app runs unopened',
        await until(() => portlets[one]!.state.value == PortletState.running),
      );
      ok('one that does not is not started', portlets[two]!.state.value == PortletState.notStarted);
      await open(portlets[one]!);
      ok('it runs its own code and package', await until(() => says(one, 'one 2.0.0 with greeting 2.0.0')));
      ok('it draws', await until(() => drawn(one) == 1));
      await open(portlets[two]!);
      ok(
        'another runs beside it, with another version of the package',
        await until(() => says(two, 'two 1.0.0 with greeting 1.0.0')),
      );
      ok('it draws as well', await until(() => drawn(two) == 1));
      await open(portlets[one]!);
      ok('the first comes back without a new view', drawn(one) == 1);
      look.brightness = look.value.dark ? AppBrightness.light : AppBrightness.dark;
      look.textSize = 1.5;
      final now = '${look.value.dark ? 'dark' : 'light'} 1.5';
      bool follows(String id) => heard[id]!.any((each) => each is ValueMessage && each.value == now);
      ok('both take a new look, also the hidden one', await until(() => follows(one) && follows(two)));
      final item = core.menu.rows.whereType<ItemRow>().firstWhere((each) => each.node.portlet.id == two).node;
      core.menu.toggle(item);
      bool shows(String label) => core.menu.rows.whereType<ItemRow>().any((each) => each.node.label == label);
      ok('the menu shows the entries the portlet supplies', await until(() => shows('The pump')));
      ok(
        'a broken library fails with the reason',
        !await portlets[broken]!.start() && portlets[broken]!.failure!.contains('its library cannot be loaded'),
      );
      // Others that cannot start have the reason as their name.
      for (final each in portlets.all.where((each) => each.id.startsWith('org.example.wrong'))) {
        ok(
          'it fails in words: ${each.manifest.name}',
          !await each.start() && each.failure!.contains(each.manifest.name),
        );
      }
      final entry = core.menu.rows.whereType<ItemRow>().firstWhere((each) => each.node.portlet.id == inboxId).node;
      // Both portlets run by now, and each has sent one.
      final counted = await until(() => core.menu.countOf(entry) == '2');
      ok('the notifications are counted in the menu: ${core.menu.countOf(entry)}', counted);
      ok('there is a version to go back to', portlets.goBack(one));
    } else if (part == 'keys') {
      await open(portlets[one]!);
      ok('the portlet draws', await until(() => drawn(one) == 1));
      await _keys();
      await _alerts();
    } else if (part == 'back') {
      // On Linux what shows them in the check ends with the app.
      if (!Platform.isLinux) {
        // A portlet that started with the app may have sent one of its own by now.
        final left = [...(await alerts()).where((each) => each.startsWith('Pump'))];
        if (left.isNotEmpty) log('left: $left');
        ok('nothing the app showed in the operating system is left', left.isEmpty);
      }
      ok('after the restart the version before runs', version(one) == '1.0.0');
      await open(portlets[one]!);
      ok('it runs its own code', await until(() => says(one, 'one 1.0.0 with greeting 1.0.0')));
      portlets.useNewest(one);
    } else {
      ok('a new folder is used at the next start', version(one) == '3.0.0');
      await open(portlets[one]!);
      ok('it runs', await until(() => drawn(one) == 1));
    }
    log(faults == 0 ? 'All good.' : '$faults faults.');
    await WidgetsBinding.instance.exitApplication(AppExitType.required);
  }

  /// What is urgent, in the operating system. The last one is left there when the app ends.
  Future<void> _alerts() async {
    const id = 'org.example.inside';
    await open(portlets[id]!);
    void note(String title, {Urgency urgency = Urgency.high}) => insideLink.send(
      PublishMessage(
        event: Note(
          title: title,
          text: 'It is **hot** & loud: 90 < 100 °C.',
          urgency: urgency,
        ).event(source: id, subject: 'pump'),
      ),
    );
    Future<bool> shows(List<String> what) async {
      final watch = Stopwatch()..start();
      // The loaded portlets have some of their own.
      Future<List<String>> pumps() async => [...(await alerts()).where((each) => each.startsWith('Pump'))];
      while ('${await pumps()}' != '$what') {
        if (watch.elapsed > const Duration(seconds: 10)) {
          log('it shows ${await alerts()}');
          return false;
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      return true;
    }

    const words = 'It is hot & loud: 90 < 100 °C.';
    note('Pump <1>');
    ok('the operating system shows what is urgent', await shows(['Pump <1>: $words']));
    await input.invokeMethod('pressAlert', ['org.example.check', '$inboxId/$id/pump']);
    ok('a press leads to its entry', await until(() => '${core.pages.address}' == 'inbox:$id/pump'));
    ok('and takes it away', await shows([]));
    note('Pump', urgency: Urgency.low);
    note('Pump 2');
    ok('it comes again when it is urgent again', await shows(['Pump 2: $words']));
    insideLink.send(
      PublishMessage(
        event: Note.goneEvent(source: id, subject: 'pump'),
      ),
    );
    ok('it goes with its reason', await shows([]));
    note('Pump 3');
    ok('and one is left at the end', await shows(['Pump 3: $words']));
  }

  /// Clicks and types on both sides. The left part of the window is the portal's, the right one the portlet's; each has a field at
  /// the top and is empty at the bottom.
  Future<void> _keys() async {
    final bottom = context.size!.height - 40;
    final portal = [100.0, 40.0], portlet = [listWidth + 100, 40.0];
    final portalEmpty = [100.0, bottom], portletEmpty = [listWidth + 100, bottom];
    Future<void> act(Object what, {bool command = false}) async {
      await input.invokeMethod(command ? 'command' : 'event', what);
      // A key before the field of the loaded portlet has the cursor would be lost, and look like a lost click.
      if (what == portlet && core.pages.current?.id == 'org.example.one' && !await until(() => cursor == 'true')) {
        ok('a click into the field of the portlet gives it the cursor', false);
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }

    Future<void> expectTyped(String what, List<Object> steps, List<String> expected) async {
      typed.clear();
      for (final each in steps) {
        await act(each);
      }
      ok('$what: $typed', '$typed' == '$expected');
    }

    await expectTyped('each field gets its own keys', [portal, 'a', portlet, 'b'], ['portal a', 'portlet b']);
    await expectTyped('a click on an empty place of the portlet, then a key', [portletEmpty, 'x'], []);
    await expectTyped(
      'back to the portal and the other way round',
      [portlet, 'c', portal, 'd'],
      ['portlet bc', 'portal ad'],
    );
    await expectTyped('a click on an empty place of the portal, then a key', [portalEmpty, 'y'], []);
    // The page comes back with its text cursor, so typing goes on without a click.
    await act(portlet);
    await open(portlets['org.example.two']!);
    await until(() => drawn('org.example.two') == 1);
    await open(portlets['org.example.one']!);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await expectTyped('after another page the first goes on with its text and cursor', ['g'], ['portlet bcg']);
    core.pages.cover();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await expectTyped('while the page is hidden no key reaches it', ['x'], []);
    core.pages.uncover();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await expectTyped('and then it goes on', ['h'], ['portlet bcgh']);
    // One text cursor at a time.
    await act(portal);
    ok('with the keyboard in the portal, the portlet has no cursor', cursor == 'false');
    await act(portlet);
    ok('and the other way round', cursor == 'true' && !field.hasFocus);
    await act([listWidth + 200, 100.0]);
    ok('a link leads to another portlet', await until(() => '${core.pages.address}' == 'two:pump'));
    core.navigation.back();
    ok('and back', await until(() => '${core.pages.address}' == 'one:all'));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    // One that is part of the app, and back to a loaded one.
    await open(portlets['org.example.inside']!);
    await expectTyped('a portlet inside the app gets its keys', [portlet, 'x'], ['inside x']);
    await open(portlets['org.example.one']!);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await expectTyped('and the loaded one goes on behind it', [portlet, 'y'], ['portlet bcghy']);
    // The field of the portlet has text that is not saved, so neither way to end the app goes through.
    for (final way in ['quit', 'close']) {
      await input.invokeMethod(way);
      ok('$way asks first', await until(() => core.navigator.currentState!.canPop()));
      core.navigator.currentState!.pop(false);
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    // Command and A selects all where the keyboard is; the next letter replaces it.
    await act(portlet);
    await act('a', command: true);
    await expectTyped('Command and A in the portlet, then a key', ['e'], ['portlet e']);
    await act(portal);
    await act('a', command: true);
    await expectTyped('Command and A in the portal, then a key', ['f'], ['portal f']);
  }

  @override
  Widget build(BuildContext context) => PortalLook(look: look, builder: _app);

  Widget _app(BuildContext context, ThemeData theme) => MaterialApp(
    debugShowCheckedModeBanner: false,
    navigatorKey: core.navigator,
    navigatorObservers: [cover],
    theme: theme,
    home: Scaffold(
      body: Row(
        children: [
          SizedBox(
            width: listWidth,
            child: Column(
              children: [
                SizedBox(
                  height: 80,
                  child: TextField(
                    focusNode: field,
                    decoration: const InputDecoration(labelText: 'A field of the portal'),
                    onChanged: (text) => typed.add('portal $text'),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: PageArea(pages: core.pages, portlets: portlets, theme: look),
          ),
        ],
      ),
    ),
  );
}
