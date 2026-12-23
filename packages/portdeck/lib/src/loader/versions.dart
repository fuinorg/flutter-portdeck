/// Which versions of portlets the person does not want.
library;

import 'dart:convert';
import 'dart:io';

/// The versions the person went back from, kept in a file of the portal. A newer one than these is used again.
class SkippedVersions {
  SkippedVersions(this._file, {required void Function(String) log}) {
    if (!_file.existsSync()) return;
    try {
      final json = jsonDecode(_file.readAsStringSync()) as Map<String, Object?>;
      _skipped = {for (final MapEntry(:key, :value) in json.entries) key: (value! as List).cast<String>().toSet()};
    } on Object catch (error) {
      log('the skipped versions in ${_file.path} cannot be read and are forgotten: $error');
    }
  }

  final File _file;
  var _skipped = <String, Set<String>>{};

  bool isSkipped(String id, String version) => _skipped[id]?.contains(version) ?? false;

  void skip(String id, String version) {
    (_skipped[id] ??= {}).add(version);
    _write();
  }

  void forget(String id) {
    if (_skipped.remove(id) != null) _write();
  }

  void _write() {
    _file.parent.createSync(recursive: true);
    // Written beside and moved, so that a crash leaves no half file.
    final json = jsonEncode({for (final MapEntry(:key, :value) in _skipped.entries) key: value.toList()});
    (File('${_file.path}.new')..writeAsStringSync(json)).renameSync(_file.path);
  }
}
