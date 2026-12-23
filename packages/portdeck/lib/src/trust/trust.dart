/// Decides whose portlets may start.
library;

import 'dart:io';
import 'dart:isolate';

import 'package:portdeck_api/checking.dart';

import '../definition/definition.dart';

/// Who made a portlet, told by a key, or why it must not start.
typedef Verdict = ({String? maker, String? why});

/// Portlets run with all rights of the person, so only those start that are signed with a key the app trusts, and that nobody
/// changed since.
class Trust {
  Trust._(this._keys);

  /// Reads the keys under `trustedKeys` in `portal.json`. [base] is its folder.
  factory Trust.of(AppDefinition app, Directory base, {required void Function(String) log}) {
    final keys = <String>{};
    for (final path in app.trustedKeys) {
      final file = File.fromUri(base.absolute.uri.resolve(path));
      try {
        final text = file.readAsStringSync().trim();
        if (readKey(text) == null) {
          log('"$path" does not hold a public key; portlets signed with it do not start');
        } else {
          keys.add(text);
        }
      } on FileSystemException catch (error) {
        log('the key "$path" cannot be read: ${error.message}; portlets signed with it do not start');
      }
    }
    return Trust._(keys);
  }

  final Set<String> _keys;

  /// The verdicts by the path of the folder. The files are read beside the drawing thread, so that the window does not stand still.
  Future<Map<String, Verdict>> judge(Iterable<Directory> folders) async {
    final paths = [for (final each in folders) each.path];
    final found = await Isolate.run(() => _check(paths));
    return {for (final (at, path) in paths.indexed) path: _judge(found[at])};
  }

  static Future<List<({String? key, String? fault})>> _check(List<String> paths) =>
      Future.wait(paths.map((each) => checkFolder(Directory(each))));

  Verdict _judge(({String? key, String? fault}) found) {
    final (:key, :fault) = found;
    if (key == null) return (maker: null, why: fault);
    if (_keys.contains(key)) return (maker: key, why: null);
    return (
      maker: null,
      why: _keys.isEmpty
          ? 'this app trusts no key, so it starts no portlet'
          : 'it is signed with a key this app does not trust',
    );
  }
}
