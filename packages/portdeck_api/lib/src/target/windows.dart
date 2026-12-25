/// A portlet for Windows on x64. It needs the C++ tools of Visual Studio, as every Flutter app for Windows does.
library;

import 'dart:io';

import 'target.dart';

class WindowsTarget extends BuildTarget {
  const WindowsTarget();

  static const _missing = 'The C++ tools come with "Desktop development with C++" of Visual Studio or its Build Tools';

  @override
  String get platform => 'windows';

  @override
  String get library => 'module.dll';

  @override
  List<String> get assemble => const [
    '-dTargetPlatform=windows-x64',
    '-dTreeShakeIcons=true',
    'release_bundle_windows-x64_assets',
  ];

  @override
  String get hookManifest => 'flutter_assets/NativeAssetsManifest.json';

  @override
  Future<List<String>> fill(BuildPlaces places, {required String id}) async {
    final (:flutter, :work, :package, :folder) = places;
    final engine = '$flutter/bin/cache/artifacts/engine/windows-x64-release';
    final at = work.absolute.path;
    // From a file, since the arguments would go through cmd. With this mark the compiler reads the paths as UTF-8.
    File('$at/portlet.rsp').writeAsStringSync(
      '\uFEFF/nologo /LD /std:c++17 /O2 /MT /W4 /EHsc /utf-8 "/I$engine" '
      '"${package.path}/windows/portlet_shell.cc" "/Fo$at/portlet_shell.obj" "/Fe${folder.absolute.path}/$library" '
      '/link "/IMPLIB:$at/module.lib" "$engine/flutter_windows.dll.lib" user32.lib\n',
    );
    final script = File('$at/portlet.cmd')
      ..writeAsStringSync('@call "%PORTDECK_VCVARS%" >nul || exit /b 1\r\n@cl "@%~dp0portlet.rsp"\r\n');
    await runForBuild(script.path, const [], missing: _missing, environment: {'PORTDECK_VCVARS': await _compiler()});
    _copy(Directory('$at/flutter_assets'), '${folder.path}/flutter_assets');
    File('$at/windows/app.so').copySync('${folder.path}/app.so');
    return ['app.so', 'flutter_assets', library];
  }

  /// The file that puts the newest compiler on the path. The installer of Visual Studio knows where it is.
  Future<String> _compiler() async {
    final programs = Platform.environment['ProgramFiles(x86)'] ?? r'C:\Program Files (x86)';
    final ProcessResult found;
    try {
      found = await Process.run('$programs\\Microsoft Visual Studio\\Installer\\vswhere.exe', const [
        '-latest', '-products', '*', '-requires', 'Microsoft.VisualStudio.Component.VC.Tools.x86.x64', //
        '-property', 'installationPath', '-utf8',
      ]);
    } on ProcessException {
      throw const BuildStop('Fault: Visual Studio is missing. $_missing');
    }
    final root = '${found.stdout}'.trim();
    if (root.isEmpty) throw const BuildStop('Fault: the C++ tools of Visual Studio are missing. $_missing');
    return '$root\\VC\\Auxiliary\\Build\\vcvars64.bat';
  }

  void _copy(Directory from, String to) {
    Directory(to).createSync(recursive: true);
    for (final each in from.listSync()) {
      final target = '$to/${each.uri.pathSegments.lastWhere((part) => part.isNotEmpty)}';
      each is Directory ? _copy(each, target) : File(each.path).copySync(target);
    }
  }
}
