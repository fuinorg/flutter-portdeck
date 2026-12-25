/// A portlet for macOS on Apple silicon. It needs Apple's command line tools.
library;

import 'dart:io';

import 'target.dart';

class MacTarget extends BuildTarget {
  const MacTarget();

  static const _missing = "Apple's command line tools come with: xcode-select --install";

  @override
  String get platform => 'macos';

  @override
  String get library => 'module.dylib';

  @override
  List<String> get assemble => const [
    '-dTargetPlatform=darwin',
    '-dDarwinArchs=arm64',
    '-dTreeShakeIcons=true',
    'release_macos_bundle_flutter_assets',
  ];

  @override
  String get hookManifest => 'App.framework/Resources/flutter_assets/NativeAssetsManifest.json';

  @override
  Future<List<String>> fill(BuildPlaces places, {required String id}) async {
    final (flutter: _, :work, :package, :folder) = places;
    await runForBuild('xcrun', [
      'clang++',
      '-dynamiclib',
      '-arch',
      'arm64',
      '-mmacosx-version-min=12.0',
      '-std=c++17',
      '-O2',
      '-Wall',
      '-fobjc-arc', //
      '-fvisibility=hidden', '${package.path}/macos/portlet_shell.mm', '-o', '${folder.path}/$library',
      '-F${work.path}', '-framework', 'FlutterMacOS', '-framework', 'Cocoa', '-framework', 'QuartzCore',
      '-install_name', '@rpath/$id.dylib',
    ], missing: _missing);
    await runForBuild('ditto', ['${work.path}/App.framework', '${folder.path}/App.framework']);
    return ['App.framework', library];
  }

  /// Without a certificate: macOS on Apple silicon loads no code that has no signature at all.
  @override
  Future<void> finish(Directory folder, List<String> files) async {
    for (final each in files) {
      await runForBuild('codesign', ['--force', '--sign', '-', '${folder.path}/$each'], missing: _missing);
    }
  }
}
