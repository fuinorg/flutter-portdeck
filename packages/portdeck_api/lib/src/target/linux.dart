/// A portlet for Linux, for the processor of this computer. It needs what Flutter itself needs to build for Linux.
library;

import 'dart:ffi' show Abi;
import 'dart:io';

import 'target.dart';

class LinuxTarget extends BuildTarget {
  LinuxTarget();

  static const _missing = 'On Debian and Ubuntu it comes with: sudo apt install clang pkg-config libgtk-3-dev';

  final _processor = switch (Abi.current()) {
    Abi.linuxX64 => 'x64',
    Abi.linuxArm64 => 'arm64',
    final other => throw BuildStop('Fault: a portlet cannot be built on $other yet'),
  };

  @override
  String get platform => 'linux';

  @override
  String get library => 'module.so';

  @override
  List<String> get assemble => [
    '-dTargetPlatform=linux-$_processor',
    '-dTreeShakeIcons=true',
    'release_bundle_linux-${_processor}_assets',
  ];

  @override
  String get hookManifest => 'flutter_assets/NativeAssetsManifest.json';

  @override
  Future<List<String>> fill(BuildPlaces places, {required String id}) async {
    final (flutter: _, :work, :package, :folder) = places;
    // Flutter leaves its library and headers in the package it builds, as for an app.
    final engine = Directory('linux/flutter/ephemeral');
    final gtk = await runForBuild('pkg-config', ['--cflags', '--libs', 'gtk+-3.0', 'epoxy'], missing: _missing);
    await runForBuild('clang++', [
      '-shared',
      '-fPIC',
      '-std=c++17',
      '-O2',
      '-Wall',
      '-fvisibility=hidden', '${package.path}/linux/portlet_shell.cc', '-o', '${folder.path}/$library', //
      '-I${engine.path}', '-L${engine.path}', '-lflutter_linux_gtk', ...gtk.trim().split(RegExp(r'\s+')),
    ], missing: _missing);
    // A portlet needs no `linux/` folder, so none stays behind.
    engine.deleteSync(recursive: true);
    for (final each in [engine.parent, engine.parent.parent]) {
      if (each.listSync().isEmpty) each.deleteSync();
    }
    for (final each in ['lib', 'flutter_assets']) {
      await runForBuild('cp', ['-R', '${work.path}/$each', '${folder.path}/$each']);
    }
    return ['lib', 'flutter_assets', library];
  }
}
