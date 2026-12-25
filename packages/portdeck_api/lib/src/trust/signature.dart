/// The signature of a portlet: who made it, and that nothing in its folder has changed since.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart' show KeyPairType, Signature, SimplePublicKey;
import 'package:cryptography/dart.dart' show DartEd25519;

/// The file in the folder of a portlet that holds the key and the signature.
const signatureFile = 'signature.json';

final _ed25519 = DartEd25519();

/// The two halves of a key as they stand in files: 32 bytes in Base64.
typedef KeyTexts = ({String private, String public});

/// A new key, from the random numbers of the system.
Future<KeyTexts> newKey() async {
  final pair = await _ed25519.newKeyPair();
  return (
    private: base64Encode(await pair.extractPrivateKeyBytes()),
    public: base64Encode((await pair.extractPublicKey()).bytes),
  );
}

/// The bytes of a key file; null if it is none. Spaces and lines around the key do not matter.
List<int>? readKey(String text) {
  try {
    final bytes = base64Decode(text.trim());
    return bytes.length == 32 ? bytes : null;
  } on FormatException {
    return null;
  }
}

/// Signs all files in [folder]. Nothing in it may change afterwards.
Future<void> signFolder(Directory folder, List<int> privateKey) async {
  final pair = await _ed25519.newKeyPairFromSeed(privateKey);
  final public = await pair.extractPublicKey();
  final signature = await _ed25519.sign(_contents(folder), keyPair: pair);
  File('${folder.path}/$signatureFile').writeAsStringSync(
    '${jsonEncode({'key': base64Encode(public.bytes), 'signature': base64Encode(signature.bytes)})}\n',
  );
}

/// Whose key signed [folder], or what is wrong in words. The key alone says nothing: it has to be one that is trusted.
Future<({String? key, String? fault})> checkFolder(Directory folder) async {
  ({String? key, String? fault}) fault(String why) => (key: null, fault: why);
  final file = File('${folder.path}/$signatureFile');
  if (!file.existsSync()) return fault('it is not signed');
  final List<int> key, signature;
  try {
    final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    key = base64Decode(json['key']! as String);
    signature = base64Decode(json['signature']! as String);
  } on Object {
    return fault('its signature cannot be read');
  }
  if (key.length != 32 || signature.length != 64) return fault('its signature cannot be read');
  try {
    final good = await _ed25519.verify(
      _contents(folder),
      signature: Signature(signature, publicKey: SimplePublicKey(key, type: KeyPairType.ed25519)),
    );
    if (good) return (key: base64Encode(key), fault: null);
  } on FileSystemException catch (error) {
    return fault('it cannot be checked: ${error.message}');
  } on _Refused catch (refused) {
    return fault(refused.why);
  }
  return fault('it was changed after it was signed');
}

class _Refused implements Exception {
  const _Refused(this.why);
  final String why;
}

/// What is signed: the path of every file in the folder with the hash of its content, and of every link with its target.
List<int> _contents(Directory folder) {
  // Windows separates the parts of a path in its own way.
  String plain(String path) => Platform.isWindows ? path.replaceAll(r'\', '/') : path;
  final root = plain(folder.path).endsWith('/') ? folder.path : '${folder.path}/';
  final entries = <List<String>>[];
  for (final each in folder.listSync(recursive: true, followLinks: false)) {
    final path = plain(each.path.substring(root.length));
    final name = path.split('/').last;
    // The Finder leaves its notes in every folder somebody looks at; nothing loads them.
    if (path == signatureFile || name == '.DS_Store') continue;
    switch (each) {
      case File():
        entries.add(['file', path, '${sha256.convert(each.readAsBytesSync())}']);
      case Link():
        final target = plain(each.targetSync());
        // What lies outside is not signed.
        if (!_staysInside(path, target)) throw _Refused('the link "$path" leads out of its folder');
        entries.add(['link', path, target]);
    }
  }
  entries.sort((a, b) => a[1].compareTo(b[1]));
  return utf8.encode(jsonEncode(['portdeck signature 1', ...entries]));
}

bool _staysInside(String path, String target) {
  if (target.startsWith('/') || (Platform.isWindows && target.contains(':'))) return false;
  var depth = path.split('/').length - 1;
  for (final step in target.split('/')) {
    if (step == '..') {
      if (--depth < 0) return false;
    } else if (step.isNotEmpty && step != '.') {
      depth++;
    }
  }
  return true;
}
