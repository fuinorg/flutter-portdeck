/// The packages a package uses, as pub wrote them down.
library;

import 'dart:convert';
import 'dart:io';

import '../check/problem.dart';

/// A package that is used, directly or not. [way] names the packages that led to it, such as `orders > tools > intl`.
typedef UsedPackage = ({String name, String way, Uri? root});

/// All packages the package in [folder] uses, or the [Problem] that keeps from finding out. `pub get` must have run there.
///
/// [forTests] also follows what only its tests use.
({List<UsedPackage> packages, Problem? problem}) usedPackages(Directory folder, {bool forTests = true}) {
  ({List<UsedPackage> packages, Problem? problem}) unknown(Problem problem) => (packages: const [], problem: problem);
  final pubspec = File('${folder.path}/pubspec.yaml');
  final name = pubspec.existsSync()
      ? RegExp(r'^name:\s*(\w+)', multiLine: true).firstMatch(pubspec.readAsStringSync())?.group(1)
      : null;
  if (name == null) return unknown(const Problem('pubspec.yaml', 'is missing or has no name'));
  final tool = _toolFolder(folder);
  if (tool == null) return unknown(const Problem('', 'the packages are not known yet; run "flutter pub get" first'));

  final graph = <String, Map<String, Object?>>{
    for (final each in _packages(File('${tool.path}/package_graph.json'))) each['name'] as String: each,
  };
  final roots = <String, Uri>{
    for (final each in _packages(File('${tool.path}/package_config.json')))
      each['name'] as String: tool.absolute.uri.resolve('${each['rootUri']}/'),
  };
  if (!graph.containsKey(name)) {
    return unknown(Problem('', 'pub does not know the package "$name"; run "flutter pub get" again'));
  }

  List<String> uses(String package, String field) => [...?(graph[package]?[field] as List<Object?>?)?.cast<String>()];
  final ways = {name: name};
  final open = [name];
  while (open.isNotEmpty) {
    final package = open.removeLast();
    for (final next in [
      ...uses(package, 'dependencies'),
      if (package == name && forTests) ...uses(package, 'devDependencies'),
    ]) {
      if (ways.containsKey(next)) continue;
      ways[next] = '${ways[package]} > $next';
      open.add(next);
    }
  }
  ways.remove(name);
  return (
    packages: [for (final MapEntry(:key, :value) in ways.entries) (name: key, way: value, root: roots[key])],
    problem: null,
  );
}

/// `.dart_tool` with the packages, in [folder] or, for a pub workspace, in one above it.
Directory? _toolFolder(Directory folder) {
  for (var at = folder.absolute; ; at = at.parent) {
    final tool = Directory('${at.path}/.dart_tool');
    if (File('${tool.path}/package_graph.json').existsSync()) return tool;
    if (at.parent.path == at.path) return null;
  }
}

Iterable<Map<String, Object?>> _packages(File file) =>
    ((jsonDecode(file.readAsStringSync()) as Map<String, Object?>)['packages'] as List<Object?>).cast();
