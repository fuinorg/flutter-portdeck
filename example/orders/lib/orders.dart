/// The portlet "Orders". An order belongs to a machine, of which it knows no more than the number: a link leads to whoever shows
/// machines, and an event says that there is a new one.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:portdeck_api/portlet.dart';

class Order {
  const Order(this.number, this.what, this.machine);
  final String number, what, machine;
}

const _orders = [Order('4711', 'Bearings', 'm7'), Order('4712', 'Frames', 'm8'), Order('4713', 'Shafts', 'm7')];

/// The notes the person writes to orders, kept in the folder of the portlet.
class Notes extends ChangeNotifier implements Unsaved {
  Notes(String folder) : _file = folder.isEmpty ? null : File('$folder/notes.json') {
    if (_file?.existsSync() ?? false) {
      _saved = (jsonDecode(_file!.readAsStringSync()) as Map).cast();
      _now = {..._saved};
    }
  }

  final File? _file;
  var _saved = <String, String>{};
  var _now = <String, String>{};

  String of(String order) => _now[order] ?? '';
  void write(String order, String text) {
    _now[order] = text;
    notifyListeners();
  }

  bool isOpen(String order) => (_now[order] ?? '') != (_saved[order] ?? '');

  @override
  List<String> open(LeaveReason reason) => [
    for (final order in _now.keys)
      if (isOpen(order)) 'The note to order $order is not saved',
  ];

  @override
  Future<void> save() async {
    await _file?.writeAsString(jsonEncode(_now));
    _saved = {..._now};
    notifyListeners();
  }

  @override
  Future<void> discard() async {
    _now = {..._saved};
    notifyListeners();
  }
}

Widget startOrders(PortalLink portal) {
  final notes = portal.unsaved = Notes(portal.data);
  final news = ValueNotifier<String?>(null);

  portal.onMessage = (message) {
    switch (message) {
      case ListMessage(name: 'orders'):
        portal.send(
          ItemsMessage(
            name: 'orders',
            entries: [
              for (final each in _orders) {'order': each.number},
            ],
          ),
        );
      case EventMessage(event: Event(type: 'org.example.machine.added', data: {'name': final String name})):
        news.value = name;
        portal.send(const ValueMessage(name: 'news', value: 'new'));
      default:
    }
  };
  portal.shown.addListener(() {
    if (portal.shown.value.address case final address?) {
      portal.send(PlaceMessage(address: address, title: address.kind == 'order' ? 'Order ${address.what}' : 'Orders'));
    }
  });
  // Asked once: which portlets there are does not change while the app runs.
  final machinesAreShown = portal.canOpen('machine');

  return PortalLook(
    look: portal.look,
    builder: (context, theme) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: Scaffold(
        body: ValueListenableBuilder(
          valueListenable: portal.shown,
          builder: (context, now, _) => switch (now) {
            (kind: ViewKind.help, address: _) => const Padding(
              padding: EdgeInsets.all(16),
              child: Text('An order says what is made on which machine. A note to it is kept once it is saved.'),
            ),
            (kind: _, address: Address(kind: 'order', :final what)) => _OrderPage(
              key: ValueKey(what),
              order: _orders.where((each) => each.number == what).firstOrNull,
              portal: portal,
              notes: notes,
              linked: machinesAreShown,
            ),
            _ => _OrderList(
              portal: portal,
              news: news,
              machine: now.address == null || now.address!.what == 'all' ? null : now.address!.what,
            ),
          },
        ),
      ),
    ),
  );
}

class _OrderList extends StatelessWidget {
  const _OrderList({required this.portal, required this.news, required this.machine});
  final PortalLink portal;
  final ValueNotifier<String?> news;

  /// Only its orders, if one is named.
  final String? machine;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(8),
    children: [
      ValueListenableBuilder(
        valueListenable: news,
        builder: (context, name, _) => name == null
            ? const SizedBox()
            : Card(
                child: ListTile(
                  leading: const Icon(Icons.new_releases_outlined),
                  title: Text('There is a new machine: $name'),
                  trailing: IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Seen',
                    onPressed: () {
                      news.value = null;
                      portal.send(const ValueMessage(name: 'news'));
                    },
                  ),
                ),
              ),
      ),
      if (machine != null) ListTile(title: Text('Orders for machine $machine')),
      for (final each in _orders)
        if (machine == null || each.machine == machine)
          ListTile(
            title: Text('Order ${each.number}'),
            subtitle: Text(each.what),
            onTap: () => portal.open(Address.tryParse('order:${each.number}')!),
          ),
    ],
  );
}

class _OrderPage extends StatefulWidget {
  const _OrderPage({super.key, required this.order, required this.portal, required this.notes, required this.linked});
  final Order? order;
  final PortalLink portal;
  final Notes notes;
  final Future<bool> linked;

  @override
  State<_OrderPage> createState() => _OrderPageState();
}

class _OrderPageState extends State<_OrderPage> {
  late final _text = TextEditingController(text: widget.order == null ? '' : widget.notes.of(widget.order!.number));

  @override
  void initState() {
    super.initState();
    widget.notes.addListener(_follow);
  }

  /// After "Discard" the field shows again what was saved.
  void _follow() {
    final note = widget.notes.of(widget.order!.number);
    if (note != _text.text) _text.text = note;
  }

  @override
  void dispose() {
    widget.notes.removeListener(_follow);
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order, notes = widget.notes;
    if (order == null) return const Center(child: Text('There is no such order.'));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Order ${order.number}: ${order.what}', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        FutureBuilder(
          future: widget.linked,
          builder: (context, linked) => Align(
            alignment: Alignment.centerLeft,
            child: linked.data ?? false
                ? TextButton(
                    onPressed: () => widget.portal.open(Address.tryParse('machine:${order.machine}')!),
                    child: Text('Made on machine ${order.machine}'),
                  )
                : Text('Made on machine ${order.machine}'),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _text,
          decoration: const InputDecoration(labelText: 'Note', border: OutlineInputBorder()),
          maxLines: 4,
          onChanged: (text) => notes.write(order.number, text),
        ),
        const SizedBox(height: 12),
        ListenableBuilder(
          listenable: notes,
          builder: (context, _) => Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(onPressed: notes.isOpen(order.number) ? notes.save : null, child: const Text('Save')),
          ),
        ),
      ],
    );
  }
}
