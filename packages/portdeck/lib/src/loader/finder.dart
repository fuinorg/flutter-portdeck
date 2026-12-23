/// Finds the portlets in the folders of the app and picks the version of each that is used.
library;

import 'dart:io';

import 'package:portdeck_api/checking.dart';
import 'package:portdeck_api/portdeck_api.dart';

import '../trust/trust.dart';

/// A version of a portlet in its folder.
class InstalledPortlet {
  const InstalledPortlet(this.manifest, this.folder, {this.isBuiltIn = false});
  final Manifest manifest;
  final Directory folder;

  /// Part of the app; [folder] then means nothing.
  final bool isBuiltIn;

  String get library => '${folder.path}/${manifest.library}';
}

/// A folder that is not used, with the reasons in words.
class LeftOut {
  const LeftOut(this.folder, this.reasons, [this.manifest]);
  final Directory folder;
  final List<String> reasons;

  /// Null if `portlet.json` cannot be read.
  final Manifest? manifest;

  @override
  String toString() =>
      '${manifest == null ? folder.path : '${manifest!.id} ${manifest!.version}'}: ${reasons.join('; ')}';
}

/// What the folders hold: the version used of each portlet, the older ones the person can go back to, and what is left out.
class Found {
  const Found({required this.used, required this.older, required this.newest, required this.leftOut});
  final List<InstalledPortlet> used;

  /// Fitting versions older than the one used, the newest first, by `id`.
  final Map<String, List<InstalledPortlet>> older;

  /// The newest fitting version where the one used is an older one, by `id`.
  final Map<String, InstalledPortlet> newest;
  final List<LeftOut> leftOut;
}

/// Looks in [folders] for portlets: folders with a `portlet.json`, one or two levels down, as in `<id>/<version>/`.
///
/// Of each portlet the newest version is used that fits and for which [isSkipped] is false. [whyUnfit] gives the reason why
/// one does not fit. [judge] says who made it, or why it must not start. If two trusted makers use the same `id`, neither is used.
Found findPortlets({
  required Iterable<Directory> folders,
  required String? Function(Manifest) whyUnfit,
  required bool Function(Manifest) isSkipped,
  required Verdict Function(Directory folder) judge,
}) {
  final leftOut = <LeftOut>[];
  final fitting = <String, List<InstalledPortlet>>{};
  final makers = <String, Set<String>>{};
  for (final folder in portletFolders(folders)) {
    final checked = _read(folder);
    final manifest = checked.value;
    if (manifest == null) {
      leftOut.add(LeftOut(folder, [for (final each in checked.faults) '$each']));
      continue;
    }
    final portlet = InstalledPortlet(manifest, folder);
    final (:maker, why: whyUntrusted) = judge(folder);
    if (whyUntrusted != null) {
      // First of all, and it counts for nothing else: a stranger must not keep a trusted portlet with this id from starting.
      leftOut.add(LeftOut(folder, [whyUntrusted], manifest));
      continue;
    }
    // Also of one that does not fit: two makers with one id are a mistake in any case.
    (makers[manifest.id] ??= {}).add(maker ?? '');
    final same = fitting[manifest.id] ??= [];
    final twin = same.where((each) => each.manifest.version == manifest.version).firstOrNull;
    final why = twin != null
        ? 'the same version is already in ${twin.folder.path}'
        : File(portlet.library).existsSync()
        ? whyUnfit(manifest)
        : 'the file "${manifest.library}" is missing';
    if (why == null) {
      same.add(portlet);
    } else {
      leftOut.add(LeftOut(folder, [why], manifest));
    }
  }

  final used = <InstalledPortlet>[];
  final older = <String, List<InstalledPortlet>>{};
  final newest = <String, InstalledPortlet>{};
  for (final MapEntry(key: id, value: versions) in fitting.entries) {
    if (makers[id]!.length > 1) {
      final names = [for (final each in makers[id]!) '"${each.length > 8 ? each.substring(0, 8) : each}"']
          .join(' and ');
      for (final each in versions) {
        leftOut.add(LeftOut(each.folder, ['different makers use the id "$id", with the keys $names'], each.manifest));
      }
      continue;
    }
    versions.sort((a, b) => b.manifest.version.compareTo(a.manifest.version));
    // Should all be skipped, the newest is better than none.
    final at = versions.indexWhere((each) => !isSkipped(each.manifest));
    if (versions.isEmpty) continue;
    final chosen = at < 0 ? 0 : at;
    used.add(versions[chosen]);
    older[id] = versions.sublist(chosen + 1);
    if (chosen > 0) newest[id] = versions.first;
  }
  used.sort((a, b) => a.manifest.id.compareTo(b.manifest.id));
  return Found(used: used, older: older, newest: newest, leftOut: leftOut);
}

Checked<Manifest> _read(Directory folder) {
  try {
    return Manifest.check(File('${folder.path}/portlet.json').readAsStringSync(), built: true);
  } on FileSystemException catch (error) {
    return Checked(null, [Problem('', 'portlet.json cannot be read: ${error.message}')]);
  }
}

/// The folders with a `portlet.json` in [folders].
Iterable<Directory> portletFolders(Iterable<Directory> folders) => folders.expand(_portletFolders);

Iterable<Directory> _portletFolders(Directory folder) sync* {
  for (final each in _below(folder)) {
    if (File('${each.path}/portlet.json').existsSync()) {
      yield each;
    } else {
      yield* _below(each).where((version) => File('${version.path}/portlet.json').existsSync());
    }
  }
}

List<Directory> _below(Directory folder) => folder.existsSync()
    ? (folder.listSync().whereType<Directory>().toList()..sort((a, b) => a.path.compareTo(b.path)))
    : const [];
