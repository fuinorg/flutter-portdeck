import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck_api/src/manifest/independence.dart';

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('portdeck'));
  tearDown(() => folder.deleteSync(recursive: true));

  /// Writes what pub writes: [uses] says which package depends on which. [portlets] bring a `portlet.json`.
  void pub(Map<String, List<String>> uses, {List<String> dev = const [], Set<String> portlets = const {}}) {
    File('${folder.path}/pubspec.yaml').writeAsStringSync('name: orders\n');
    for (final each in uses.keys.where((each) => each != 'orders')) {
      Directory('${folder.path}/packages/$each').createSync(recursive: true);
    }
    for (final each in portlets) {
      File('${folder.path}/${each == 'orders' ? '' : 'packages/$each/'}portlet.json').writeAsStringSync('{}');
    }
    void write(String name, List<Object?> packages) => File('${folder.path}/.dart_tool/$name')
      ..createSync(recursive: true)
      ..writeAsStringSync(jsonEncode({'packages': packages}));
    write('package_graph.json', [
      for (final MapEntry(:key, :value) in uses.entries)
        {'name': key, 'dependencies': value, if (key == 'orders') 'devDependencies': dev},
    ]);
    write('package_config.json', [
      for (final each in uses.keys) {'name': each, 'rootUri': each == 'orders' ? '../' : '../packages/$each'},
    ]);
  }

  List<String> found() => [for (final each in checkIndependence(folder)) '$each'];

  test('a portlet that uses the API and other packages is fine, also with its own portlet.json', () {
    pub(
      {
        'orders': ['portdeck_api', 'intl'],
        'portdeck_api': [],
        'intl': [],
      },
      portlets: {'orders'},
    );
    expect(found(), isEmpty);
  });

  test('the portal is refused, also behind another package', () {
    pub({
      'orders': ['tools'],
      'tools': ['portdeck'],
      'portdeck': [],
    });
    expect(found(), ['orders > tools > portdeck: a portlet must not use the portal; "portdeck_api" has all it needs']);
  });

  test('another portlet is refused', () {
    pub(
      {
        'orders': ['machines'],
        'machines': [],
      },
      portlets: {'orders', 'machines'},
    );
    expect(found(), ['orders > machines: a portlet must not use another portlet']);
  });

  test('another portlet is refused for tests as well', () {
    pub({'orders': [], 'machines': []}, dev: ['machines'], portlets: {'machines'});
    expect(found(), hasLength(1));
  });

  test('a package of the same workspace that is not used does not matter', () {
    pub({'orders': [], 'portdeck': []});
    expect(found(), isEmpty);
  });

  group('a plugin', () {
    List<String> hints(String macos, {List<String> dev = const []}) {
      pub({
        'orders': dev.isEmpty ? ['links'] : [],
        'links': [],
      }, dev: dev);
      File('${folder.path}/packages/links/pubspec.yaml').writeAsStringSync(
        'name: links\nflutter:\n  plugin:\n    platforms:\n      ios:\n        pluginClass: Links\n$macos',
      );
      return [for (final each in findNativePlugins(folder, 'macos')) '$each'];
    }

    test('with native code for macOS is a hint', () {
      expect(hints('      macos:\n        pluginClass: Links\n').single, startsWith('orders > links: has native code'));
    });
    test('without it is none', () {
      expect(hints('      macos:\n        dartPluginClass: Links\n'), isEmpty);
      expect(hints('      macos:\n        pluginClass: none\n'), isEmpty);
      expect(hints('      macos:\n        default_package: x\n      windows:\n        pluginClass: Links\n'), isEmpty);
    });
    test('for tests alone does not matter', () {
      expect(hints('      macos:\n        pluginClass: Links\n', dev: ['links']), isEmpty);
    });
  });

  test('without pub get it says so', () {
    File('${folder.path}/pubspec.yaml').writeAsStringSync('name: orders\n');
    expect(found().single, contains('flutter pub get'));
  });

  test('without a pubspec it says so', () => expect(found().single, 'pubspec.yaml: is missing or has no name'));
}
