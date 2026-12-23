// A portlet that says who it is and what is typed into it. check.sh replaces the words in capitals.
import 'package:flutter/material.dart';
import 'package:greeting/greeting.dart';
import 'package:portdeck_api/portlet.dart';

const otherKind = 'NAME' == 'one' ? 'two' : 'one';

/// The text in the field, until it is saved.
class Typed implements Unsaved {
  String text = '', saved = '';

  @override
  List<String> open(LeaveReason reason) => text == saved ? const [] : ['"$text" in the field is not saved'];

  @override
  Future<void> save() async => text.contains('fail') ? throw 'a text with "fail" cannot be saved' : saved = text;

  @override
  Future<void> discard() async => text = saved;
}

void main(List<String> arguments) => runPortlet(arguments, start);

Widget start(PortalLink portal) {
  final kind = ValueNotifier(ViewKind.page);
  const id = 'org.example.NAME';
  portal.send(
    PublishMessage(
      event: const Note(
        title: 'The pump of NAME is hot',
        icon: 'device_thermostat',
        urgency: Urgency.high,
        text: '**80 °C** since noon. [Show the pump](NAME:pump) or read [the manual](https://example.org/pump).',
        sections: [
          NoteSection(
            title: 'Last hours',
            icon: 'show_chart',
            text: '| Hour | °C |\n|---|---|\n| 11 | 60 |\n| 12 | 80 |',
          ),
        ],
        actions: [NoteAction(label: 'Cool it', does: 'cool', icon: 'ac_unit')],
      ).event(source: id, subject: 'pump'),
    ),
  );
  portal.onMessage = (message) {
    if (message case EventMessage(:final event) when Note.pressed(event, id) != null) {
      portal.send(
        PublishMessage(
          event: Note.goneEvent(source: id, subject: 'pump'),
        ),
      );
    }
    if (message case ViewMessage(kind: final now)) kind.value = now;
    if (message case ShowMessage(:final address)) {
      portal.send(PlaceMessage(address: address, title: '${address.what} of NAME'));
    }
    if (message case ListMessage(:final name)) {
      const things = ['pump', 'valve', 'motor'];
      portal.send(
        ItemsMessage(
          name: name,
          entries: [
            for (final each in things) {'thing': each, 'name': 'The $each'},
          ],
        ),
      );
    }
    if (message case ViewMessage(address: final address?)) {
      portal.send(PlaceMessage(address: address, title: 'NAME VERSION with $greeting'));
    }
  };
  portal.look.addListener(() {
    final look = portal.look.value;
    portal.send(ValueMessage(name: 'look', value: '${look.dark ? 'dark' : 'light'} ${look.textSize}'));
  });
  final typed = Typed();
  final boom = ValueNotifier(false);
  portal.unsaved = typed;
  final other = portal.canOpen(otherKind);
  final field = FocusNode();
  field.addListener(() => portal.send(ValueMessage(name: 'cursor', value: '${field.hasFocus}')));
  return PortalLook(
    look: portal.look,
    builder: (context, theme) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: Scaffold(
        backgroundColor: theme.colorScheme.surfaceContainerHigh,
        body: Column(
          children: [
            SizedBox(
              height: 80,
              child: TextField(
                focusNode: field,
                decoration: const InputDecoration(labelText: 'A field of the portlet'),
                onChanged: (text) {
                  typed.text = text;
                  boom.value = text == 'boom';
                  portal.send(ValueMessage(name: 'typed', value: text));
                  portal.send(ValueMessage(name: 'typed_count', value: text.length));
                },
              ),
            ),
            // Offered only if there is such a portlet.
            FutureBuilder(
              future: other,
              builder: (_, can) => can.data ?? false
                  ? SizedBox(
                      width: double.infinity,
                      height: 40,
                      child: TextButton(
                        onPressed: () => portal.open(Address.tryParse('$otherKind:pump')!),
                        child: const Text('To the pump of $otherKind'),
                      ),
                    )
                  : const SizedBox(),
            ),
            // To see what a fault while drawing does.
            ValueListenableBuilder(
              valueListenable: boom,
              builder: (_, now, _) => now ? throw StateError('the text is "boom"') : const SizedBox(),
            ),
            Expanded(
              child: Center(
                child: ValueListenableBuilder(
                  valueListenable: kind,
                  builder: (_, now, _) => Text('${now.name} of NAME VERSION with $greeting'),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
