/// Builds a portlet: a folder that an app can load, without building the app or the portal again.
///
/// In the package of the portlet, which has a `portlet.json` and a `lib/main.dart`: `dart run portdeck_api:build`.
/// It builds for the system it runs on, with the Flutter whose `dart` runs it.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:portdeck_api/checking.dart';
import 'package:portdeck_api/portdeck_api.dart' show Manifest;
import 'package:portdeck_api/src/target/target.dart';
import 'package:portdeck_api/src/manifest/icon_font.dart';
import 'package:portdeck_api/src/manifest/independence.dart';
import 'package:portdeck_api/src/trust/key_files.dart';

const _usage = """
usage: dart run portdeck_api:build [--key file] [--output folder] [--with file]...
--key     the private key to sign with, see portdeck_api:key; an app starts no portlet without a signature it trusts
--output  where the portlet goes, as <id>/<version>; build/portdeck if not given
--with    another library the portlet opens itself, such as its backend; it is copied beside the portlet's own""";

Future<void> main(List<String> arguments) async {
  try {
    await _build(arguments);
  } on BuildStop catch (stop) {
    stderr.writeln(stop.why);
    exitCode = stop.code;
  }
}

Future<void> _build(List<String> arguments) async {
  var output = 'build/portdeck';
  final libraries = <File>[];
  List<int>? privateKey;
  for (var at = 0; at < arguments.length; at += 2) {
    if (at + 1 == arguments.length) throw const BuildStop(_usage, 2);
    final value = arguments[at + 1];
    switch (arguments[at]) {
      case '--key':
        final (:key, :fault) = readPrivateKey(File(value));
        if (key == null) throw BuildStop('Fault: $fault');
        privateKey = key;
      case '--output':
        output = value;
      case '--with':
        libraries.add(File(value));
      default:
        throw const BuildStop(_usage, 2);
    }
  }
  for (final each in libraries) {
    if (!each.existsSync()) throw BuildStop('Fault: there is no file "${each.path}"');
  }

  final target = BuildTarget.here();
  final description = File('portlet.json');
  if (!description.existsSync()) throw const BuildStop('Fault: there is no portlet.json in this folder');
  final checked = Manifest.check(description.readAsStringSync());
  final here = Directory.current;
  _tell([
    ...checked.problems,
    ...checkIndependence(here),
    ...findNativePlugins(here, target.platform),
    ...checkIconFont(here),
  ]);
  final manifest = checked.value!;

  final flutter = _flutterRoot();
  final version =
      (jsonDecode(File('$flutter/bin/cache/flutter.version.json').readAsStringSync()) as Map)['frameworkVersion']
          as String;

  final work = Directory('build/portdeck_work')..createSync(recursive: true);
  stdout.writeln('Building ${manifest.id} ${manifest.version} with Flutter $version ...');
  await runForBuild('$flutter/bin/flutter${Platform.isWindows ? '.bat' : ''}', [
    'assemble',
    '--no-version-check',
    '--output=${work.path}',
    '-dTargetFile=lib/main.dart',
    '-dBuildMode=release',
    ...target.assemble,
  ]);

  final folder = Directory('$output/${manifest.id}/${manifest.version}');
  if (folder.existsSync()) folder.deleteSync(recursive: true);
  folder.createSync(recursive: true);

  _tell(_hookLibraries(File('${work.path}/${target.hookManifest}')));
  final files = await target.fill((
    flutter: flutter,
    work: work,
    package: await _package(),
    folder: folder,
  ), id: manifest.id);
  for (final each in libraries) {
    final name = each.uri.pathSegments.last;
    if (files.contains(name)) throw BuildStop('Fault: the name "$name" is taken by the portlet itself');
    each.copySync('${folder.path}/$name');
    files.add(name);
  }
  await target.finish(folder, files);

  final json = jsonDecode(description.readAsStringSync()) as Map<String, Object?>;
  final built = const JsonEncoder.withIndent('  ').convert({...json, 'flutter': version, 'library': target.library});
  File('${folder.path}/portlet.json').writeAsStringSync('$built\n');
  _tell(Manifest.check(built, built: true).faults);
  if (privateKey != null) {
    await signFolder(folder, privateKey);
    if ((await checkFolder(folder)).fault case final fault?) throw BuildStop('Fault: $fault');
  } else {
    stderr.writeln('Hint: the portlet is not signed, so no app will start it; sign it with --key or portdeck_api:sign');
  }
  stdout.writeln('Done: ${folder.path}');
}

/// Prints what was found, and stops if a fault is among it.
void _tell(Iterable<Problem> problems) {
  for (final each in problems) {
    stderr.writeln('${each.isHint ? 'Hint' : 'Fault'}: $each');
  }
  if (problems.any((each) => !each.isHint)) throw const BuildStop('The portlet was not built.');
}

/// The Flutter this `dart` belongs to: `bin/cache/dart-sdk/bin/dart` in its folder.
String _flutterRoot() {
  final dart = File(Platform.resolvedExecutable);
  final root = dart.parent.parent.parent.parent.parent.path;
  if (File('$root/bin/cache/flutter.version.json').existsSync()) return root;
  throw const BuildStop(
    'Fault: this dart does not belong to a Flutter; run it with the dart in the bin folder of Flutter',
  );
}

Future<Directory> _package() async {
  final uri = await Isolate.resolvePackageUri(Uri.parse('package:portdeck_api/portdeck_api.dart'));
  return Directory.fromUri(uri!.resolve('..'));
}

/// Libraries that come with packages through Dart's build hooks. Flutter looks for them in the app, not in the portlet.
List<Problem> _hookLibraries(File file) {
  if (!file.existsSync()) return const [];
  final assets = (jsonDecode(file.readAsStringSync()) as Map)['native-assets'] as Map? ?? const {};
  return [
    for (final each in assets.values.expand((each) => (each as Map).keys))
      Problem('$each', 'is a native library that is not found in a portlet; calls to it fail', isHint: true),
  ];
}
