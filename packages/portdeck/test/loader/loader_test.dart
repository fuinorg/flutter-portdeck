import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck/portdeck.dart';
import 'package:portdeck_api/portdeck_api.dart';

import 'support.dart';

void main() {
  late Directory root;
  late FakeNative native;
  final log = <String>[];
  setUp(() {
    root = Directory.systemTemp.createTempSync('portdeck');
    native = FakeNative();
    log.clear();
  });
  tearDown(() => root.deleteSync(recursive: true));

  Directory folder([String name = 'portlets']) => Directory('${root.path}/$name');

  /// A start of the app.
  Portlets start({Map<String, Object?> app = const {}, String? flutter = '3.47.2', bool release = true}) =>
      Portlets.find(
        app: AppDefinition.check(
          jsonEncode({
            'id': 'org.example.app',
            'name': 'App',
            'version': '1.0.0',
            'portlets': {
              'folders': ['portlets', 'more'],
            },
            ...app,
          }),
        ).value!,
        base: root,
        data: Directory('${root.path}/data'),
        log: log.add,
        native: native,
        flutterVersion: flutter,
        release: release,
        judge: trustAll,
      );

  List<String> used(Portlets portlets) => [for (final each in portlets.all) '${each.id} ${each.manifest.version}'];

  group('which version is used:', () {
    test('the newest, by number and not by letter', () {
      for (final version in ['1.2.0', '1.10.0', '1.9.0']) {
        writePortlet(folder(), 'org.a.one', version);
      }
      final portlets = start();
      expect(used(portlets), ['org.a.one 1.10.0']);
      expect(portlets.leftOut, isEmpty);
      expect(portlets.versionBefore('org.a.one'), '1.9.0');
    });

    test('the newest that fits; the one that does not is named with the reason', () {
      writePortlet(folder(), 'org.a.one', '1.0.0');
      writePortlet(folder(), 'org.a.one', '2.0.0', more: {'flutter': '3.50.0'});
      final portlets = start();
      expect(used(portlets), ['org.a.one 1.0.0']);
      expect(
        '${portlets.leftOut.single}',
        'org.a.one 2.0.0: the portlet was built with Flutter 3.50.0, the app with Flutter 3.47.2',
      );
      expect(log.single, startsWith('left out org.a.one 2.0.0'));
    });

    test('of all folders of the app, also without a folder for the version', () {
      writePortlet(folder(), 'org.a.one', '1.0.0');
      writePortlet(folder('more'), 'org.a.one', '1.1.0', at: 'one');
      writePortlet(folder('elsewhere'), 'org.a.one', '9.0.0');
      expect(used(start()), ['org.a.one 1.1.0']);
    });

    test('the person goes back at the next start, and forward again', () {
      writePortlet(folder(), 'org.a.one', '1.0.0');
      writePortlet(folder(), 'org.a.one', '2.0.0');
      final first = start();
      expect(first.goBack('org.a.one'), isTrue);
      expect(used(first), ['org.a.one 2.0.0'], reason: 'the running app does not change');
      final second = start();
      expect(used(second), ['org.a.one 1.0.0']);
      expect(second.goBack('org.a.one'), isFalse, reason: 'there is no older one');
      second.useNewest('org.a.one');
      expect(used(start()), ['org.a.one 2.0.0']);
    });

    test('a version newer than the one gone back from is used', () {
      writePortlet(folder(), 'org.a.one', '1.0.0');
      writePortlet(folder(), 'org.a.one', '2.0.0');
      start().goBack('org.a.one');
      writePortlet(folder(), 'org.a.one', '2.0.1');
      expect(used(start()), ['org.a.one 2.0.1']);
    });

    test('the skipped one if the older one is gone', () {
      writePortlet(folder(), 'org.a.one', '1.0.0');
      final newer = writePortlet(folder(), 'org.a.one', '2.0.0');
      start().goBack('org.a.one');
      Directory('${folder().path}/org.a.one/1.0.0').deleteSync(recursive: true);
      expect(newer.existsSync(), isTrue);
      expect(used(start()), ['org.a.one 2.0.0']);
    });

    test('a broken file of skipped versions is forgotten', () {
      writePortlet(folder(), 'org.a.one', '1.0.0');
      File('${root.path}/data/portal/skipped_versions.json')
        ..createSync(recursive: true)
        ..writeAsStringSync('[1');
      expect(used(start()), ['org.a.one 1.0.0']);
      expect(log.single, contains('cannot be read'));
    });
  });

  group('is left out:', () {
    List<String> reasons(Portlets portlets) {
      expect(portlets.all, isEmpty);
      return [for (final each in portlets.leftOut) ...each.reasons];
    }

    test('a faulty portlet.json', () {
      writePortlet(folder(), 'org.a.one', '1.0.0', more: {'name': ''});
      expect(reasons(start()), ['name: must not be empty']);
    });
    test('one for a newer portal', () {
      writePortlet(folder(), 'org.a.one', '1.0.0', more: {'api': 2});
      expect(reasons(start()).single, startsWith('api: the portlet needs version 2 of the portlet API'));
    });
    test('one without its library', () {
      writePortlet(folder(), 'org.a.one', '1.0.0', library: false);
      expect(reasons(start()), ['the file "module.dylib" is missing']);
    });
    test('the same version a second time', () {
      writePortlet(folder(), 'org.a.one', '1.0.0');
      writePortlet(folder('more'), 'org.a.one', '1.0.0');
      final portlets = start();
      expect(used(portlets), ['org.a.one 1.0.0']);
      expect(portlets.leftOut.single.reasons.single, startsWith('the same version is already in '));
    });
    test('both of two makers with one id', () {
      writePortlet(folder(), 'org.a.one', '1.0.0', more: {'maker': 'A'});
      writePortlet(folder('more'), 'org.a.one', '2.0.0', more: {'maker': 'B'});
      expect(reasons(start()), List.filled(2, 'different makers use the id "org.a.one", with the keys "A" and "B"'));
    });
    test('all in a debug build', () {
      writePortlet(folder(), 'org.a.one', '1.0.0');
      expect(reasons(start(release: false)), ['portlets run only in a release build of the app']);
    });
    test('all if the app does not know its Flutter', () {
      writePortlet(folder(), 'org.a.one', '1.0.0');
      expect(reasons(start(flutter: null)), ['the app does not know its version of Flutter']);
    });
  });

  test('without a folder there is no portlet', () => expect(start().all, isEmpty));

  test('the portlets stand in the order of the menu', () {
    for (final id in ['org.a.a', 'org.a.b', 'org.a.c']) {
      writePortlet(folder(), id, '1.0.0');
    }
    expect(
      used(
        start(
          app: {
            'menu': ['org.a.c', '---', 'org.a.a'],
          },
        ),
      ),
      ['org.a.c 1.0.0', 'org.a.a 1.0.0', 'org.a.b 1.0.0'],
    );
  });

  group('kinds of address', () {
    Map<String, Object?> opening(String kind) => {
      'opens': [
        {'address': kind, 'view': 'x'},
      ],
    };

    test('lead to the portlet that opens them', () {
      writePortlet(folder(), 'org.a.one', '1.0.0', more: opening('order'));
      final portlets = start();
      expect(portlets.openerOf('order')!.id, 'org.a.one');
      expect(portlets.openerOf('machine'), isNull);
      expect(portlets.problems, isEmpty);
    });

    test('with two openers lead where openWith says', () {
      writePortlet(folder(), 'org.a.one', '1.0.0', more: opening('order'));
      writePortlet(folder(), 'org.a.two', '1.0.0', more: opening('order'));
      final said = start(
        app: {
          'openWith': {'order': 'org.a.two'},
        },
      );
      expect(said.openerOf('order')!.id, 'org.a.two');
      expect(said.problems, isEmpty);
      final unsaid = start();
      expect(unsaid.openerOf('order')!.id, 'org.a.one');
      expect(unsaid.problems.single, startsWith('"order" is opened by org.a.one and org.a.two'));
    });

    test('with a missing portlet in openWith are a problem', () {
      expect(
        start(
          app: {
            'openWith': {'order': 'org.a.two'},
          },
        ).problems.single,
        startsWith('openWith.order: the portlet "org.a.two"'),
      );
    });
  });

  group('a portlet', () {
    test('that starts with the app is loaded at once, any other when it is needed, and only once', () async {
      writePortlet(folder(), 'org.a.one', '1.0.0', more: {'start': 'with-app'});
      writePortlet(folder(), 'org.a.two', '1.0.0');
      final portlets = start()..startWithApp();
      await pumpEventQueue();
      expect(native.calls, ['load org.a.one 1.0.0']);
      expect(portlets['org.a.one']!.state.value, PortletState.running);
      final two = portlets['org.a.two']!;
      expect(two.state.value, PortletState.notStarted);

      await Future.wait([two.send(const ShownMessage()), two.send(const HiddenMessage())]);
      expect(native.calls.skip(1), [
        'load org.a.two 1.0.0',
        'send org.a.two {"type":"shown"}',
        'send org.a.two {"type":"hidden"}',
      ]);
      expect(plain(native.data['org.a.two']!), '${plain(root.path)}/data/portlets/org.a.two');
      expect(Directory(native.data['org.a.two']!).existsSync(), isTrue);
    });

    test('hands on its messages', () async {
      writePortlet(folder(), 'org.a.one', '1.0.0');
      final one = start()['org.a.one']!;
      final heard = <String>[];
      one.messages.listen((each) => heard.add(each.type));
      await one.openView(ViewKind.page, Address.tryParse('order:1'), Rect.zero);
      native.tell('org.a.one', const DrawnMessage(view: 1).encode());
      native.tell('org.a.one', '{"type":"dance"}');
      expect(heard, ['ready', 'drawn']);
      expect(native.calls.last, 'open org.a.one page order:1');
      expect(log.single, 'org.a.one: ignored a message of the unknown type "dance"');
    });

    test('that cannot be loaded has failed, with the reason, and is not tried again', () async {
      writePortlet(folder(), 'org.a.one', '1.0.0');
      native.failure = 'no such library';
      final one = start()['org.a.one']!;
      expect(await one.send(const ShownMessage()), isFalse);
      expect(await one.send(const ShownMessage()), isFalse);
      expect((one.state.value, one.failure), (PortletState.failed, 'no such library'));
      expect(native.calls, hasLength(1));
    });

    test('that does not answer has failed, and runs if it answers later', () {
      writePortlet(folder(), 'org.a.one', '1.0.0');
      native.answers = false;
      final one = start()['org.a.one']!;
      fakeAsync((time) {
        bool? started;
        one.start().then((each) => started = each);
        time.elapse(const Duration(seconds: 14));
        expect(started, isNull);
        time.elapse(const Duration(seconds: 2));
        expect((started, one.failure), (false, 'the portlet does not answer'));
        native.tell('org.a.one', const ReadyMessage().encode());
        expect((one.state.value, one.failure), (PortletState.running, null));
      });
    });
  });

  test('the header of the native side is that of portdeck_api', () {
    const name = 'portdeck_api.h';
    expect(
      File('macos/portdeck/Sources/portdeck/$name').readAsStringSync(),
      File('../portdeck_api/macos/$name').readAsStringSync(),
    );
  });
}
