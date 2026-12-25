import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck/portdeck.dart';
import 'package:portdeck/src/inbox/note_text.dart';
import 'package:portdeck_api/portdeck_api.dart';

import '../loader/support.dart';

const machines = 'org.a.machines';

void main() {
  late Directory root;
  late FakeNative native;
  late PortalCore core;
  final log = <String>[];
  setUp(() {
    root = Directory.systemTemp.createTempSync('portdeck');
    native = FakeNative();
    log.clear();
  });
  tearDown(() => root.deleteSync(recursive: true));

  /// An app with the inbox and a loaded portlet that sends notifications.
  Future<void> start(WidgetTester tester, {bool withInbox = true}) async {
    writePortlet(
      Directory('${root.path}/portlets'),
      machines,
      '1.0.0',
      more: {
        'name': 'Machines',
        'menu': {'id': 'machines', 'label': 'Machines', 'icon': 'home', 'opens': 'machine:all'},
        'opens': [
          {'address': 'machine', 'view': 'x'},
        ],
        'sends': [Note.type, Note.goneType],
        'listens': [
          {'type': Note.actionType, 'wakes': true},
        ],
      },
    );
    final app = AppDefinition.check(
      '{"id": "org.example.app", "name": "App", "version": "1.0.0", "portlets": {"folders": ["portlets"]}}',
    ).value!;
    core = PortalCore.of(
      app,
      Portlets.find(
        app: app,
        base: root,
        data: root,
        builtIn: [if (withInbox) inbox],
        log: log.add,
        native: native,
        flutterVersion: '3.47.2',
        release: true,
        judge: trustAll,
      ),
      log: log.add,
    );
    addTearDown(core.dispose);
    await tester.pumpWidget(Portal(core));
    await core.portlets[machines]!.start();
    await tester.pumpAndSettle();
  }

  Future<void> publish(WidgetTester tester, Event event) async {
    native.tell(machines, PublishMessage(event: event).encode());
    await tester.pumpAndSettle();
  }

  Future<void> notify(WidgetTester tester, String subject, Note note) =>
      publish(tester, note.event(source: machines, subject: subject));

  Future<void> openInbox(WidgetTester tester, [String what = 'all']) async {
    core.navigation.go(Address.tryParse('inbox:$what')!);
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  /// The titles from top to bottom.
  List<String> titles(WidgetTester tester, Iterable<String> all) =>
      all.where((each) => find.text(each).evaluate().isNotEmpty).toList()
        ..sort((a, b) => tester.getTopLeft(find.text(a)).dy.compareTo(tester.getTopLeft(find.text(b)).dy));

  /// Presses the part of a text that is a link.
  Future<void> follow(WidgetTester tester, String link) async {
    await tester.tapOnText(find.textRange.ofSubstring(link));
    await tester.pumpAndSettle();
  }

  const disk = Note(
    title: 'Disk almost full',
    icon: 'storage',
    urgency: Urgency.high,
    text: '**Build box** has only 4 GB left. [Show the disk](machine:m7?section=disk)',
    sections: [
      NoteSection(title: 'Largest folders', text: '| Folder | Size |\n|---|---|\n| cache | 80 GB |', icon: 'folder'),
      NoteSection(title: 'What happens next', text: ':warning: Builds stop at 1 GB.', open: true),
    ],
    actions: [NoteAction(label: 'Clean up', does: 'clean-up', icon: 'cleaning_services')],
  );

  testWidgets('it runs from the start, and the menu shows how many there are', (tester) async {
    await start(tester);
    expect(core.portlets[inboxId]!.state.value, PortletState.running);
    String? count() => core.menu.countOf(
      core.menu.rows.whereType<ItemRow>().map((each) => each.node).firstWhere((each) => each.portlet.id == inboxId),
    );
    expect(count(), isNull);
    await notify(tester, 'a', const Note(title: 'A'));
    await notify(tester, 'b', const Note(title: 'B'));
    expect(count(), '2');
    await publish(tester, Note.goneEvent(source: machines, subject: 'a'));
    await publish(tester, Note.goneEvent(source: machines, subject: 'b'));
    expect(count(), isNull);
    await openInbox(tester);
    expect(find.text('Nothing to show.'), findsOneWidget);
  });

  testWidgets('urgent ones stand first, then the newest; a changed one keeps its place', (tester) async {
    await start(tester);
    await openInbox(tester);
    await notify(tester, '1', const Note(title: 'old'));
    await notify(tester, '2', const Note(title: 'low', urgency: Urgency.low));
    await notify(tester, '3', const Note(title: 'urgent', urgency: Urgency.high));
    await notify(tester, '4', const Note(title: 'new'));
    const all = ['old', 'low', 'urgent', 'new', 'old, changed'];
    expect(titles(tester, all), ['urgent', 'new', 'old', 'low']);
    expect(find.text('Urgent'), findsOneWidget, reason: 'it is not told by color alone');
    await notify(tester, '1', const Note(title: 'old, changed'));
    expect(titles(tester, all), ['urgent', 'new', 'old, changed', 'low']);
  });

  testWidgets('it is folded at first; what was opened stays open when it changes', (tester) async {
    await start(tester);
    await openInbox(tester);
    await notify(tester, 'disk', disk);
    expect(find.text('Clean up'), findsNothing);
    await press(tester, 'Disk almost full');
    expect(find.textContaining('4 GB left', findRichText: true), findsOneWidget);
    expect(
      find.textContaining('Builds stop', findRichText: true),
      findsOneWidget,
      reason: 'this section is open at once',
    );
    expect(find.byIcon(Icons.warning), findsOneWidget);
    expect(find.text('80 GB', findRichText: true), findsNothing);
    await press(tester, 'Largest folders');
    await press(tester, 'What happens next');
    expect(find.text('80 GB', findRichText: true), findsOneWidget);

    await notify(
      tester,
      'disk',
      Note(title: 'Disk full', text: 'No space left.', sections: disk.sections, actions: disk.actions),
    );
    expect(find.textContaining('No space left', findRichText: true), findsOneWidget);
    expect(find.text('80 GB', findRichText: true), findsOneWidget);
    expect(find.textContaining('Builds stop', findRichText: true), findsNothing, reason: 'the person closed it');
  });

  testWidgets('a press goes to the sender; the button is off until the sender says something', (tester) async {
    await start(tester);
    await openInbox(tester);
    await notify(tester, 'disk', disk);
    await press(tester, 'Disk almost full');
    native.calls.clear();
    await press(tester, 'Clean up');
    final sent = native.calls.singleWhere((each) => each.contains('"event"'));
    final event = (jsonDecode(sent.substring('send $machines '.length)) as Map)['event'] as Map;
    expect((event['type'], event['source'], event['subject']), (Note.actionType, inboxId, 'disk'));
    expect(event['data'], {'portlet': machines, 'does': 'clean-up'});

    FilledButton button() =>
        tester.widget(find.ancestor(of: find.text('Clean up'), matching: find.bySubtype<FilledButton>()));
    expect(button().onPressed, isNull);
    await notify(tester, 'disk', disk);
    expect(button().onPressed, isNotNull);
    await publish(tester, Note.goneEvent(source: machines, subject: 'disk'));
    expect(find.text('Disk almost full'), findsNothing);
  });

  testWidgets('an address opens the list with that one unfolded, also if it comes later', (tester) async {
    await start(tester);
    for (var at = 0; at < 30; at++) {
      await notify(tester, 'n$at', Note(title: 'Number $at', text: 'Details of $at'));
    }
    await openInbox(tester, '$machines/n0');
    expect(find.textContaining('Details of', findRichText: true), findsOneWidget);
    expect(tester.getBottomLeft(find.text('Number 0')).dy, lessThan(600), reason: 'it is in view');
    await press(tester, 'Number 0');
    await openInbox(tester, '$machines/n0?top');
    expect(find.textContaining('Details of', findRichText: true), findsOneWidget, reason: 'a place on it does no harm');
    await openInbox(tester, '$machines/later');
    await notify(tester, 'later', const Note(title: 'Later', text: 'Details that came'));
    expect(find.textContaining('Details that came', findRichText: true), findsOneWidget);
  });

  group('a link', () {
    Future<void> withText(WidgetTester tester, String text) async {
      await start(tester);
      await openInbox(tester);
      await notify(tester, 'a', Note(title: 'A', text: text));
      await press(tester, 'A');
      native.calls.clear();
    }

    testWidgets('leads to the place in the portlet', (tester) async {
      await withText(tester, 'See [the disk](machine:m7?section=disk).');
      await follow(tester, 'the disk');
      expect(core.pages.current!.id, machines);
      expect(native.calls, contains('open $machines page machine:m7?section=disk'));
    });

    testWidgets('that leads nowhere is only text', (tester) async {
      await withText(tester, 'See [the order](order:7) and [a file](file:///etc/passwd).');
      expect(find.text('See the order and a file.', findRichText: true), findsOneWidget);
      await follow(tester, 'the order');
      await follow(tester, 'a file');
      expect(core.pages.current!.id, inboxId);
      expect(core.pages.notice, isNull);
      expect(native.calls, isEmpty);
    });

    testWidgets('to the internet shows its target first', (tester) async {
      await withText(tester, 'See [the bank](https://bank.example@other.example/a).');
      await follow(tester, 'the bank');
      expect(find.text('other.example'), findsOneWidget);
      expect(find.text('https://bank.example@other.example/a'), findsOneWidget);
      await press(tester, 'Cancel');
      expect(native.calls, isEmpty);
      await follow(tester, 'the bank');
      await press(tester, 'Open');
      expect(native.calls, ['browse https://bank.example@other.example/a']);
    });
  });

  testWidgets('HTML stays text, and a picture is not loaded', (tester) async {
    await start(tester);
    await openInbox(tester);
    await notify(
      tester,
      'a',
      const Note(title: 'A', text: 'x <b>bold</b> ![a cat](https://example.org/cat.png) :nothing:'),
    );
    await press(tester, 'A');
    expect(find.byType(Image), findsNothing);
    expect(find.text('a cat'), findsOneWidget);
    expect(find.textContaining('<b>', findRichText: true), findsOneWidget);
    expect(find.textContaining(':nothing:', findRichText: true), findsOneWidget);
  });

  testWidgets('a portlet cannot take away the notification of another', (tester) async {
    await start(tester);
    await openInbox(tester);
    await notify(tester, 'a', const Note(title: 'A'));
    await publish(tester, Note.goneEvent(source: 'org.a.other', subject: 'a'));
    expect(find.text('A'), findsOneWidget);
    expect(log.last, contains('it names "org.a.other" as its source'));
  });

  group('the operating system', () {
    const name = '$inboxId/$machines/disk';

    testWidgets('shows an urgent one once, until it is gone or not urgent any more', (tester) async {
      await start(tester);
      await notify(tester, 'plain', const Note(title: 'Plain'));
      expect(native.alerts, isEmpty);
      await notify(tester, 'disk', disk);
      expect(native.alerts, {name: ('Disk almost full', 'Build box has only 4 GB left. Show the disk')});
      native.alerts.clear();
      await notify(tester, 'disk', const Note(title: 'Disk full', urgency: Urgency.high));
      expect(native.alerts, isEmpty, reason: 'the person knows already');
      await notify(tester, 'disk', const Note(title: 'Disk half full'));
      await notify(tester, 'disk', disk);
      expect(native.alerts, hasLength(1), reason: 'it became urgent anew');
      await publish(tester, Note.goneEvent(source: machines, subject: 'disk'));
      expect(native.alerts, isEmpty);
    });

    testWidgets('leads to the opened entry, also the second time', (tester) async {
      await start(tester);
      await notify(tester, 'disk', disk);
      expect(core.pages.current, isNull);
      final details = find.textContaining('4 GB left', findRichText: true);
      for (final each in ['first', 'second']) {
        native.pressAlert(name);
        await tester.pumpAndSettle();
        expect(native.alerts, isEmpty);
        expect(core.pages.current!.id, inboxId);
        expect('${core.pages.address}', 'inbox:$machines/disk');
        expect(details, findsOneWidget, reason: each);
        await press(tester, 'Disk almost full');
        expect(details, findsNothing);
        await notify(tester, 'disk', const Note(title: 'Disk almost full'));
        await notify(tester, 'disk', disk);
      }
    });

    testWidgets('leads to one with a question mark in its number', (tester) async {
      await start(tester);
      await notify(tester, 'a?b', disk);
      native.pressAlert('$inboxId/$machines/a?b');
      await tester.pumpAndSettle();
      expect(find.textContaining('4 GB left', findRichText: true), findsOneWidget);
    });

    testWidgets('a press on one that is gone does nothing', (tester) async {
      await start(tester);
      await notify(tester, 'disk', disk);
      await publish(tester, Note.goneEvent(source: machines, subject: 'disk'));
      native.pressAlert(name);
      await tester.pumpAndSettle();
      expect(core.pages.current, isNull);
    });

    testWidgets('that shows none is named once', (tester) async {
      await start(tester);
      native.noAlerts = 'the person does not want any';
      await notify(tester, '1', disk);
      await notify(tester, '2', disk);
      expect(log, ['The operating system does not show what is urgent: the person does not want any']);
    });

    testWidgets('leads to no page of another portlet', (tester) async {
      await start(tester);
      final address = Address.tryParse('inbox:all')!;
      native.tell(machines, AlertMessage(name: 'a', title: 'A', address: address).encode());
      await tester.pumpAndSettle();
      expect(native.alerts, isEmpty);
      expect(log.single, contains('may not show an alert that leads to "inbox:all"'));
    });

    test('gets the first words without Markdown', () {
      expect(
        firstWords('# Title\n\n| a |\n|---|\n\n:warning: **4 GB** left\non `m7`, [see](a:b).\n\nMore'),
        '4 GB left on m7, see.',
      );
      expect(firstWords(''), '');
    });
  });

  testWidgets('an app without the inbox runs, and the portlets need no change', (tester) async {
    await start(tester, withInbox: false);
    await notify(tester, 'disk', disk);
    expect(core.portlets.all.single.id, machines);
    expect(tester.takeException(), isNull);
    expect(log, isEmpty);
  });
}
