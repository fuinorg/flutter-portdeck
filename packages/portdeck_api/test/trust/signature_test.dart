import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck_api/checking.dart';
import 'package:portdeck_api/src/trust/key_files.dart';

void main() {
  late Directory root, folder;
  late KeyTexts key;
  setUp(() async {
    root = Directory.systemTemp.createTempSync('portdeck');
    folder = Directory('${root.path}/portlet')..createSync();
    File('${folder.path}/portlet.json').writeAsStringSync('{}');
    File('${folder.path}/module.dylib').writeAsBytesSync([1, 2, 3]);
    // As in a framework of macOS.
    File('${folder.path}/App.framework/Versions/A/App')
      ..createSync(recursive: true)
      ..writeAsStringSync('code');
    Link('${folder.path}/App.framework/Versions/Current').createSync('A');
    Link('${folder.path}/App.framework/App').createSync('Versions/Current/App');
    key = await newKey();
    await signFolder(folder, readKey(key.private)!);
  });
  tearDown(() => root.deleteSync(recursive: true));

  File file(String name) => File('${folder.path}/$name');

  test('what was signed says whose key it is', () async {
    expect(await checkFolder(folder), (key: key.public, fault: null));
  });

  test('it holds at another place, and with the notes of the Finder', () async {
    final there = folder.renameSync('${root.path}/elsewhere');
    File('${there.path}/App.framework/.DS_Store').writeAsStringSync('notes');
    expect((await checkFolder(there)).key, key.public);
  });

  test('the signature is Ed25519 as others know it', () {
    // The first test vector of RFC 8032: the public half of a known private key.
    final private = base64Encode([
      for (final match in RegExp('..').allMatches('9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60'))
        int.parse(match[0]!, radix: 16),
    ]);
    return signFolder(folder, readKey(private)!).then((_) async {
      final public = base64Decode((await checkFolder(folder)).key!);
      expect(
        public.map((each) => each.toRadixString(16).padLeft(2, '0')).join(),
        'd75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a',
      );
    });
  });

  group('is refused:', () {
    const changed = 'it was changed after it was signed';
    final rules = <String, (void Function(), String)>{
      'without a signature': (() => file(signatureFile).deleteSync(), 'it is not signed'),
      'a signature that is none': (() => file(signatureFile).writeAsStringSync('{}'), 'its signature cannot be read'),
      'a changed library': (() => file('module.dylib').writeAsBytesSync([1, 2, 4]), changed),
      'a changed description': (() => file('portlet.json').writeAsStringSync('{ }'), changed),
      'changed code in the framework': (() => file('App.framework/Versions/A/App').writeAsStringSync('Code'), changed),
      'a file more': (() => file('App.framework/Versions/A/more').writeAsStringSync(''), changed),
      'a file less': (() => file('module.dylib').deleteSync(), changed),
      'a file with another name': (() => file('module.dylib').renameSync('${folder.path}/Module2.dylib'), changed),
      'a link to other code': (
        () {
          file('App.framework/Versions/B/App')
            ..createSync(recursive: true)
            ..writeAsStringSync('code');
          Link('${folder.path}/App.framework/Versions/Current').updateSync('B');
        },
        changed,
      ),
      'a link in place of a file, with the same content': (
        () {
          file('module.dylib').deleteSync();
          File('${root.path}/other').writeAsBytesSync([1, 2, 3]);
          Link('${folder.path}/module.dylib').createSync('../other');
        },
        'the link "module.dylib" leads out of its folder',
      ),
      if (Platform.isWindows)
        'a link to another place by its full path': (
          () {
            file('module.dylib').deleteSync();
            File('${root.path}/other').writeAsBytesSync([1, 2, 3]);
            Link('${folder.path}/module.dylib').createSync('${root.path}/other');
          },
          'the link "module.dylib" leads out of its folder',
        ),
      'the key of another in the signature': (
        () {
          final json = jsonDecode(file(signatureFile).readAsStringSync()) as Map<String, Object?>;
          json['key'] = base64Encode(List.filled(32, 7));
          file(signatureFile).writeAsStringSync(jsonEncode(json));
        },
        changed,
      ),
    };
    rules.forEach((name, rule) {
      test(name, () async {
        rule.$1();
        expect(await checkFolder(folder), (key: null, fault: rule.$2));
      });
    });
  });

  group('a private key', () {
    test('is not taken from a repository, nor written into one', () {
      Directory('${root.path}/repository/.git').createSync(recursive: true);
      final inside = File('${root.path}/repository/keys/mine')..createSync(recursive: true);
      inside.writeAsStringSync(key.private);
      expect(readPrivateKey(inside).fault, contains('lies in the Git repository'));
      expect(whyNotHere(File('${root.path}/repository/keys/new')), contains('would lie in the Git repository'));
      // A worktree of Git has a file of this name.
      Directory('${root.path}/worktree').createSync();
      File('${root.path}/worktree/.git').writeAsStringSync('gitdir: x');
      expect(whyNotHere(File('${root.path}/worktree/new')), isNotNull);
    });
    test('is not written over another', () {
      final there = File('${root.path}/mine')..writeAsStringSync(key.private);
      expect(whyNotHere(there), contains('is there already'));
      expect(whyNotHere(File('${root.path}/new')), isNull);
      expect(readPrivateKey(there).key, readKey(key.private));
    });
    test('has 32 bytes', () {
      expect(
        [
          readKey(''),
          readKey('abc'),
          readKey(base64Encode([1, 2])),
        ],
        [null, null, null],
      );
      expect(readKey(' ${key.public}\n'), hasLength(32));
    });
  });
}
