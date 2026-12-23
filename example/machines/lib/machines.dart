/// The portlet "Machines". It starts with the app, since it tells when a machine is too hot.
library;

import 'package:flutter/material.dart';
import 'package:portdeck_api/portlet.dart';

const _id = 'org.example.machines';

class Machine {
  Machine(this.number, this.name, this.degrees);
  final String number, name;
  int degrees;

  static const tooHot = 70;
}

class Machines extends ChangeNotifier {
  Machines(this._portal) {
    _tell();
    for (final each in all) {
      if (each.degrees >= Machine.tooHot) _warn(each);
    }
  }

  final PortalLink _portal;
  final all = [Machine('m7', 'Build box', 82), Machine('m8', 'Press', 41)];
  var fahrenheit = false;

  Machine? operator [](String number) => all.where((each) => each.number == number).firstOrNull;

  String temperature(int degrees) => fahrenheit ? '${degrees * 9 ~/ 5 + 32} °F' : '$degrees °C';

  void useFahrenheit(bool use) {
    fahrenheit = use;
    notifyListeners();
  }

  /// The menu follows the machines, also while it is open.
  void _tell() {
    _portal
      ..send(ValueMessage(name: 'total', value: all.length))
      ..send(
        ItemsMessage(
          name: 'machines',
          entries: [
            for (final each in all) {'machine': each.number, 'name': each.name},
          ],
        ),
      );
  }

  /// Sets up a new one, and tells whoever wants to know.
  void add() {
    final machine = Machine('m${all.length + 7}', 'Robot ${all.length - 1}', 20);
    all.add(machine);
    _tell();
    _portal.send(
      PublishMessage(
        event: Event(
          type: 'org.example.machine.added',
          source: _id,
          subject: machine.number,
          data: {'id': machine.number, 'name': machine.name},
        ),
      ),
    );
    notifyListeners();
  }

  void _warn(Machine machine) => _portal.send(
    PublishMessage(
      event: Note(
        title: '${machine.name} is hot',
        icon: 'device_thermostat',
        urgency: Urgency.high,
        text:
            '**${machine.degrees} °C**, more than ${Machine.tooHot} °C. '
            '[Show the temperature](machine:${machine.number}?section=temperature)',
        sections: const [
          NoteSection(title: 'What happens next', icon: 'info', text: ':warning: The machine stops at 90 °C.'),
        ],
        actions: const [NoteAction(label: 'Cool it', does: 'cool', icon: 'ac_unit')],
      ).event(source: _id, subject: 'hot-${machine.number}'),
    ),
  );

  void pressed(({String subject, String does}) press) {
    final machine = this[press.subject.replaceFirst('hot-', '')];
    if (machine == null || press.does != 'cool') return;
    machine.degrees = 35;
    _portal.send(
      PublishMessage(
        event: Note.goneEvent(source: _id, subject: press.subject),
      ),
    );
    notifyListeners();
  }
}

Widget startMachines(PortalLink portal) {
  final machines = Machines(portal);
  portal.onMessage = (message) {
    switch (message) {
      case ListMessage(name: 'machines'):
        machines._tell();
      case EventMessage(:final event):
        if (Note.pressed(event, _id) case final press?) machines.pressed(press);
      default:
    }
  };
  portal.shown.addListener(() {
    if (portal.shown.value.address case final address?) {
      final machine = address.kind == 'machine' ? machines[address.what] : null;
      portal.send(PlaceMessage(address: address, title: machine?.name ?? 'Machines'));
    }
  });

  return PortalLook(
    look: portal.look,
    builder: (context, theme) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: Scaffold(
        body: ListenableBuilder(
          listenable: Listenable.merge([portal.shown, machines]),
          builder: (context, _) => switch (portal.shown.value) {
            (kind: ViewKind.settings, address: _) => SwitchListTile(
              title: const Text('Temperatures in Fahrenheit'),
              value: machines.fahrenheit,
              onChanged: machines.useFahrenheit,
            ),
            (kind: _, address: Address(kind: 'machine', :final what, :final place)) => _MachinePage(
              key: ValueKey(what),
              machines: machines,
              machine: machines[what],
              section: place,
            ),
            _ => _MachineList(portal: portal, machines: machines),
          },
        ),
      ),
    ),
  );
}

class _MachineList extends StatelessWidget {
  const _MachineList({required this.portal, required this.machines});
  final PortalLink portal;
  final Machines machines;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(8),
    children: [
      for (final each in machines.all)
        ListTile(
          title: Text(each.name),
          subtitle: Text(machines.temperature(each.degrees)),
          onTap: () => portal.open(Address.tryParse('machine:${each.number}')!),
        ),
      Padding(
        padding: const EdgeInsets.all(8),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(onPressed: machines.add, child: const Text('Set up a machine')),
        ),
      ),
    ],
  );
}

class _MachinePage extends StatefulWidget {
  const _MachinePage({super.key, required this.machines, required this.machine, required this.section});
  final Machines machines;
  final Machine? machine;

  /// The place on the page an address names.
  final String section;

  @override
  State<_MachinePage> createState() => _MachinePageState();
}

class _MachinePageState extends State<_MachinePage> {
  final _temperature = GlobalKey();

  @override
  void initState() {
    super.initState();
    _show();
  }

  @override
  void didUpdateWidget(_MachinePage old) {
    super.didUpdateWidget(old);
    if (old.section != widget.section) _show();
  }

  void _show() {
    if (widget.section != 'section=temperature') return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_temperature.currentContext case final place?) Scrollable.ensureVisible(place);
    });
  }

  @override
  Widget build(BuildContext context) {
    final machine = widget.machine;
    if (machine == null) return const Center(child: Text('There is no such machine.'));
    final large = Theme.of(context).textTheme.titleLarge;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(machine.name, style: large),
          for (var hour = 24; hour > 0; hour--)
            ListTile(dense: true, title: Text('$hour ${hour == 1 ? 'hour' : 'hours'} ago: it ran')),
          Text('Temperature', key: _temperature, style: large),
          Text(
            '${widget.machines.temperature(machine.degrees)}${machine.degrees >= Machine.tooHot ? ', too hot' : ''}',
          ),
        ],
      ),
    );
  }
}
