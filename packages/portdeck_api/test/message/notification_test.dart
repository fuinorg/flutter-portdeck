import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck_api/portdeck_api.dart';

void main() {
  const note = Note(
    title: 'Disk almost full',
    icon: 'storage',
    urgency: Urgency.high,
    text: '**Build box** has only 4 GB left.',
    sections: [NoteSection(title: 'Largest folders', text: 'cache', icon: 'folder', open: true)],
    actions: [NoteAction(label: 'Clean up', does: 'clean-up', icon: 'cleaning_services')],
  );

  test('arrives as it was published', () {
    final event = note.event(source: 'org.example.machines', subject: 'disk-m7');
    expect((event.type, event.subject), (Note.type, 'disk-m7'));
    final checked = Note.check(event.data);
    expect(checked.problems, isEmpty);
    expect(checked.value!.event(source: 'org.example.machines', subject: 'disk-m7').toJson(), event.toJson());
  });

  test('a title is enough', () {
    final read = Note.check({'title': 'A'}).value!;
    expect((read.urgency, read.text), (Urgency.normal, ''));
    expect([...read.sections, ...read.actions], isEmpty);
  });

  test('faults are named', () {
    List<String> faults(Object? data) => [for (final each in Note.check(data).faults) '$each'];
    expect(faults('text'), ['must be an object in braces']);
    expect(faults({'urgency': 'very'}), ['title: is missing', 'urgency: "very" must be one of low, normal, high']);
    expect(
      faults({
        'title': 'A',
        'sections': [
          {'title': 'B'},
        ],
      }),
      ['sections[0].text: is missing'],
    );
    expect(
      faults({
        'title': 'A',
        'actions': [
          {'label': 'B'},
        ],
      }),
      ['actions[0].does: is missing'],
    );
  });

  test('a press is only for the portlet it names', () {
    Event press(Object? data) =>
        Event(type: Note.actionType, source: 'org.fuin.portdeck.inbox', subject: 'disk-m7', data: data);
    final event = press({'portlet': 'org.example.machines', 'does': 'clean-up'});
    expect(Note.pressed(event, 'org.example.machines'), (subject: 'disk-m7', does: 'clean-up'));
    expect(Note.pressed(event, 'org.example.orders'), isNull);
    expect(Note.pressed(press('x'), 'org.example.machines'), isNull);
  });
}
