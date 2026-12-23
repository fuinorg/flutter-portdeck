import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck_api/src/manifest/icon_font.dart';

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('portdeck'));
  tearDown(() => folder.deleteSync(recursive: true));

  List<String> found(String pubspec) {
    File('${folder.path}/pubspec.yaml').writeAsStringSync(pubspec);
    return [for (final each in checkIconFont(folder)) '$each'];
  }

  test('a portlet with the font of the icons is fine', () {
    expect(found('name: orders\nflutter:\n  uses-material-design: true\n'), isEmpty);
  });

  test('one without it gets a hint', () {
    for (final each in [
      '',
      'flutter:\n  uses-material-design: false\n',
      'flutter:\n  # uses-material-design: true\n',
    ]) {
      expect(found('name: orders\n$each').single, contains('are drawn as boxes'), reason: each);
    }
  });
}
