import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck/portdeck.dart';
import 'package:portdeck_api/checking.dart';

import '../loader/support.dart';

void main() {
  late Directory root, base;
  late FakeNative native;
  late KeyTexts ours, theirs;
  final log = <String>[];
  setUp(() async {
    root = Directory.systemTemp.createTempSync('portdeck');
    base = Directory('${root.path}/app')..createSync();
    native = FakeNative();
    log.clear();
    ours = await newKey();
    theirs = await newKey();
    File('${base.path}/ours.pub').writeAsStringSync('${ours.public}\n');
  });
  tearDown(() => root.deleteSync(recursive: true));

  Future<Directory> portlet(String version, {KeyTexts? key, String id = 'org.a.one', String? at}) async {
    final folder = writePortlet(Directory('${base.path}/portlets'), id, version, at: at);
    if (key != null) await signFolder(folder, readKey(key.private)!);
    return folder;
  }

  /// A start of the app, with the real check.
  Future<Portlets> start({List<String> keys = const ['ours.pub']}) => Portlets.open(
    app: AppDefinition.check(
      jsonEncode({
        'id': 'org.example.app',
        'name': 'App',
        'version': '1.0.0',
        'portlets': {
          'folders': ['portlets'],
          'trustedKeys': keys,
        },
      }),
    ).value!,
    base: base,
    data: root,
    log: log.add,
    native: native,
    flutterVersion: '3.47.2',
    release: true,
  );

  test('a portlet signed with a trusted key starts', () async {
    await portlet('1.0.0', key: ours);
    final portlets = await start();
    expect(portlets.leftOut, isEmpty);
    expect(await portlets.all.single.start(), isTrue);
  });

  group('is not started, with the reason:', () {
    Future<void> refused(String why, {List<String> keys = const ['ours.pub']}) async {
      final portlets = await start(keys: keys);
      expect(portlets.all, isEmpty);
      expect(portlets.leftOut.single.reasons, [why]);
      expect(log.last, contains(why));
    }

    test('one that is not signed', () async {
      await portlet('1.0.0');
      await refused('it is not signed');
    });
    test('one signed with another key', () async {
      await portlet('1.0.0', key: theirs);
      await refused('it is signed with a key this app does not trust');
    });
    test('one with a changed file', () async {
      final folder = await portlet('1.0.0', key: ours);
      File('${folder.path}/module.dylib').writeAsStringSync('other code');
      await refused('it was changed after it was signed');
    });
    test('one with a file more', () async {
      final folder = await portlet('1.0.0', key: ours);
      File('${folder.path}/more.dylib').writeAsStringSync('');
      await refused('it was changed after it was signed');
    });
    test('any, in an app that names no key', () async {
      await portlet('1.0.0', key: ours);
      await refused('this app trusts no key, so it starts no portlet', keys: []);
    });
    test('one whose key the app cannot read', () async {
      await portlet('1.0.0', key: ours);
      File('${base.path}/broken.pub').writeAsStringSync('no key');
      await refused('this app trusts no key, so it starts no portlet', keys: ['broken.pub', 'missing.pub']);
      expect(log, contains(startsWith('"broken.pub" does not hold a public key')));
      expect(log, contains(startsWith('the key "missing.pub" cannot be read')));
    });
  });

  test('one that was changed after the app found it is not loaded', () async {
    final folder = await portlet('1.0.0', key: ours);
    final one = (await start()).all.single;
    File('${folder.path}/module.dylib').writeAsStringSync('other code');
    expect(await one.start(), isFalse);
    expect(one.failure, 'it was changed after it was signed');
    expect(native.calls, isEmpty);
  });

  test('a stranger with the same id does not keep the trusted one from starting, nor takes its place', () async {
    await portlet('1.0.0', key: ours);
    await portlet('9.0.0', key: theirs);
    await portlet('8.0.0');
    final portlets = await start();
    expect('${portlets.all.single.manifest.version}', '1.0.0');
    expect(portlets.leftOut, hasLength(2));
  });

  test('of two trusted makers with one id neither starts', () async {
    File('${base.path}/theirs.pub').writeAsStringSync(theirs.public);
    await portlet('1.0.0', key: ours);
    await portlet('2.0.0', key: theirs);
    final portlets = await start(keys: ['ours.pub', 'theirs.pub']);
    expect(portlets.all, isEmpty);
    expect(portlets.leftOut, hasLength(2));
    expect(portlets.leftOut.first.reasons.single, startsWith('different makers use the id "org.a.one", with the keys'));
  });
}
