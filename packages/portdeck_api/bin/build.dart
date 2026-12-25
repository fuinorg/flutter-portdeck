/// Builds a portlet for macOS: a folder that an app can load, without building the app or the portal again.
///
/// In the package of the portlet, which has a `portlet.json` and a `lib/main.dart`: `dart run portdeck_api:build`.
/// It needs Apple's command line tools and builds for Apple silicon, with the Flutter whose `dart` runs it.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:portdeck_api/checking.dart';
import 'package:portdeck_api/portdeck_api.dart' show Manifest;
import 'package:portdeck_api/src/manifest/icon_font.dart';
import 'package:portdeck_api/src/manifest/independence.dart';
import 'package:portdeck_api/src/trust/key_files.dart';

const _usage = """
usage: dart run portdeck_api:build [--key file] [--output folder] [--with file]...
--key     the private key to sign with, see portdeck_api:key; an app starts no portlet without a signature it trusts
--output  where the portlet goes, as <id>/<version>; build/portdeck if not given
--with    another library the portlet opens itself, such as its backend; it is copied beside the portlet's own""";

class _Stop implements Exception {
  const _Stop(this.why, [this.code = 1]);
  final String why;
  final int code;
}

Future<void> main(List<String> arguments) async {
  try {
    await _build(arguments);
  } on _Stop catch (stop) {
    stderr.writeln(stop.why);
    exitCode = stop.code;
  }
}

Future<void> _build(List<String> arguments) async {
  var output = 'build/portdeck';
  final libraries = <File>[];
  List<int>? privateKey;
  for (var at = 0; at < arguments.length; at += 2) {
    if (at + 1 == arguments.length) throw const _Stop(_usage, 2);
    final value = arguments[at + 1];
    switch (arguments[at]) {
      case '--key':
        final (:key, :fault) = readPrivateKey(File(value));
        if (key == null) throw _Stop('Fault: $fault');
        privateKey = key;
      case '--output':
        output = value;
      case '--with':
        libraries.add(File(value));
      default:
        throw const _Stop(_usage, 2);
    }
  }
  for (final each in libraries) {
    if (!each.existsSync()) throw _Stop('Fault: there is no file "${each.path}"');
  }

  final description = File('portlet.json');
  if (!description.existsSync()) throw const _Stop('Fault: there is no portlet.json in this folder');
  final checked = Manifest.check(description.readAsStringSync());
  final here = Directory.current;
  _tell([...checked.problems, ...checkIndependence(here), ...findNativePlugins(here), ...checkIconFont(here)]);
  final manifest = checked.value!;

  final flutter = _flutterRoot();
  final version =
      (jsonDecode(File('$flutter/bin/cache/flutter.version.json').readAsStringSync()) as Map)['frameworkVersion']
          as String;

  final work = Directory('build/portdeck_work')..createSync(recursive: true);
  stdout.writeln('Building ${manifest.id} ${manifest.version} with Flutter $version ...');
  await _run('$flutter/bin/flutter', [
    'assemble',
    '--no-version-check',
    '--output=${work.path}',
    '-dTargetPlatform=darwin',
    '-dDarwinArchs=arm64',
    '-dTargetFile=lib/main.dart',
    '-dBuildMode=release',
    '-dTreeShakeIcons=true',
    'release_macos_bundle_flutter_assets',
  ]);

  final folder = Directory('$output/${manifest.id}/${manifest.version}');
  if (folder.existsSync()) folder.deleteSync(recursive: true);
  folder.createSync(recursive: true);

  const library = 'module.dylib';
  final sources = await _nativeSources();
  await _run('xcrun', [
    'clang++',
    '-dynamiclib',
    '-arch',
    'arm64',
    '-mmacosx-version-min=12.0',
    '-std=c++17',
    '-O2',
    '-Wall',
    '-fobjc-arc', //
    '-fvisibility=hidden', '$sources/portlet_shell.mm', '-o', '${folder.path}/$library',
    '-F${work.path}', '-framework', 'FlutterMacOS', '-framework', 'Cocoa', '-framework', 'QuartzCore',
    '-install_name', '@rpath/${manifest.id}.dylib',
  ]);
  _tell(_hookLibraries('${work.path}/App.framework'));
  await _run('ditto', ['${work.path}/App.framework', '${folder.path}/App.framework']);
  final files = ['App.framework', library];
  for (final each in libraries) {
    final name = each.uri.pathSegments.last;
    if (files.contains(name)) throw _Stop('Fault: the name "$name" is taken by the portlet itself');
    each.copySync('${folder.path}/$name');
    files.add(name);
  }
  // Without a certificate: macOS on Apple silicon loads no code that has no signature at all.
  for (final each in files) {
    await _run('codesign', ['--force', '--sign', '-', '${folder.path}/$each']);
  }

  final json = jsonDecode(description.readAsStringSync()) as Map<String, Object?>;
  final built = const JsonEncoder.withIndent('  ').convert({...json, 'flutter': version, 'library': library});
  File('${folder.path}/portlet.json').writeAsStringSync('$built\n');
  _tell(Manifest.check(built, built: true).faults);
  if (privateKey != null) {
    await signFolder(folder, privateKey);
    if ((await checkFolder(folder)).fault case final fault?) throw _Stop('Fault: $fault');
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
  if (problems.any((each) => !each.isHint)) throw const _Stop('The portlet was not built.');
}

/// The Flutter this `dart` belongs to: `bin/cache/dart-sdk/bin/dart` in its folder.
String _flutterRoot() {
  final dart = File(Platform.resolvedExecutable);
  final root = dart.parent.parent.parent.parent.parent.path;
  if (File('$root/bin/cache/flutter.version.json').existsSync()) return root;
  throw const _Stop('Fault: this dart does not belong to a Flutter; run it with the dart in the bin folder of Flutter');
}

Future<String> _nativeSources() async {
  final uri = await Isolate.resolvePackageUri(Uri.parse('package:portdeck_api/portdeck_api.dart'));
  return File.fromUri(uri!.resolve('../macos')).path;
}

/// Libraries that come with packages through Dart's build hooks. Flutter looks for them in the app, not in the portlet.
List<Problem> _hookLibraries(String app) {
  final file = File('$app/Resources/flutter_assets/NativeAssetsManifest.json');
  if (!file.existsSync()) return const [];
  final assets = (jsonDecode(file.readAsStringSync()) as Map)['native-assets'] as Map? ?? const {};
  return [
    for (final each in assets.values.expand((each) => (each as Map).keys))
      Problem('$each', 'is a native library that is not found in a portlet; calls to it fail', isHint: true),
  ];
}

Future<void> _run(String program, List<String> arguments) async {
  final ProcessResult result;
  try {
    result = await Process.run(program, arguments);
  } on ProcessException {
    throw _Stop('Fault: "$program" is missing. Apple\'s command line tools come with: xcode-select --install');
  }
  if (result.exitCode != 0) {
    throw _Stop('${result.stdout}${result.stderr}\nFault: "$program ${arguments.first}" failed');
  }
}
