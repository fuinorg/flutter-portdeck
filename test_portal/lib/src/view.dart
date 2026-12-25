/// Draws the test portal.
library;

import 'package:flutter/material.dart';
import 'package:portdeck_api/portlet.dart';

import 'session.dart';

/// To be called by `main` of an app that tries one portlet.
void runTestPortal(BuiltInPortlet portlet, {String data = ''}) {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(TestPortal(session: Session(portlet, data: data)));
}

class TestPortal extends StatefulWidget {
  const TestPortal({super.key, required this.session});
  final Session session;

  @override
  State<TestPortal> createState() => _TestPortalState();
}

class _TestPortalState extends State<TestPortal> {
  late final _address = TextEditingController(text: _firstAddress());
  final _source = TextEditingController(text: 'org.example.other');
  final _content = TextEditingController(text: '{}');
  late var _type = session.manifest?.listens.firstOrNull?.type;
  var _look = const Look();

  Session get session => widget.session;

  String _firstAddress() => session.manifest?.menu.firstOrNull?.opens ?? '${session.kinds.firstOrNull ?? 'kind'}:all';

  @override
  void initState() {
    super.initState();
    // As the portal does once the portlet hears.
    _setLook(_look);
    session.send(ViewMessage(kind: ViewKind.page, address: Address.tryParse(_address.text)));
  }

  @override
  void dispose() {
    _address.dispose();
    _source.dispose();
    _content.dispose();
    super.dispose();
  }

  void _setLook(Look look) {
    _look = look;
    session.send(ThemeMessage(values: look.values));
  }

  /// Sends something to the address in the field, or notes that there is none.
  void _to(PortalMessage Function(Address) message) {
    final address = Address.tryParse(_address.text);
    address == null ? session.note('"${_address.text}" is not ${Address.inWords}') : session.send(message(address));
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Portdeck test portal',
    debugShowCheckedModeBanner: false,
    home: Scaffold(
      body: ListenableBuilder(
        listenable: session,
        builder: (context, _) => Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: 300, child: _buttons()),
            const VerticalDivider(width: 1),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(padding: const EdgeInsets.all(12), child: Text('Title: ${session.title}')),
                  Expanded(
                    flex: 3,
                    child:
                        session.run?.view ??
                        const Center(child: Text('The portlet does not run; the record says why.')),
                  ),
                  const Divider(height: 1),
                  Expanded(flex: 2, child: _record()),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _buttons() {
    Widget button(String text, VoidCallback press) => OutlinedButton(onPressed: press, child: Text(text));
    Widget send(String text, PortalMessage message) => button(text, () => session.send(message));
    Widget group(String title, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: children),
        ],
      ),
    );
    Widget field(String label, TextEditingController text) => TextField(
      controller: text,
      decoration: InputDecoration(labelText: label, isDense: true),
    );
    final manifest = session.manifest;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(manifest == null ? 'portlet.json has a fault' : '${manifest.name} ${manifest.version}'),
        const SizedBox(height: 12),
        group('Page', [
          field('Address', _address),
          button('View', () => _to((address) => ViewMessage(kind: ViewKind.page, address: address))),
          button('Show', () => _to((address) => ShowMessage(address: address))),
          if (manifest?.hasSettings ?? false) send('Settings', const ViewMessage(kind: ViewKind.settings)),
          if (manifest?.hasHelp ?? false) send('Help', const ViewMessage(kind: ViewKind.help)),
          send('Seen', const ShownMessage()),
          send('Hidden', const HiddenMessage()),
          send('Keyboard', const FocusMessage(has: true)),
          send('No keyboard', const FocusMessage(has: false)),
        ]),
        if (session.lists.isNotEmpty)
          group('Menu', [for (final name in session.lists) send('List $name', ListMessage(name: name))]),
        group('Leaving', [
          send('Another page?', const MayLeaveMessage(reason: LeaveReason.page)),
          send('Close the app?', const MayLeaveMessage(reason: LeaveReason.app)),
          send('Save', const SaveMessage()),
          send('Discard', const DiscardMessage()),
        ]),
        group('Look', [
          button(_look.dark ? 'Light' : 'Dark', () => _setLook(Look(dark: !_look.dark, textSize: _look.textSize))),
          for (final size in const [1.0, 1.5])
            button('Text ${(size * 100).round()} %', () => _setLook(Look(dark: _look.dark, textSize: size))),
        ]),
        if (_type != null)
          group('Events', [
            DropdownButton<String>(
              isExpanded: true,
              value: _type,
              items: [for (final each in manifest!.listens) DropdownMenuItem(value: each.type, child: Text(each.type))],
              onChanged: (type) => setState(() => _type = type),
            ),
            field('Source', _source),
            field('Content', _content),
            button(
              'Send event',
              () => session.publish(Event(type: _type!, source: _source.text, data: Session.contentOf(_content.text))),
            ),
          ]),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Links to other portlets lead somewhere'),
          value: session.linksLead,
          onChanged: (lead) => setState(() => session.linksLead = lead),
        ),
      ],
    );
  }

  Widget _record() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          const SizedBox(width: 12),
          const Expanded(child: Text('Record, the newest first')),
          TextButton(onPressed: session.clear, child: const Text('Clear')),
        ],
      ),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          children: [
            for (final entry in session.record.reversed)
              Text(
                '${entry.time.toIso8601String().substring(11, 23)}  '
                '${switch (entry.side) {
                  Side.portal => 'portal  →',
                  Side.portlet => 'portlet ←',
                  Side.note => '         ',
                }}  ${entry.text}',
                style: const TextStyle(fontFamily: 'Menlo', fontSize: 12),
              ),
          ],
        ),
      ),
    ],
  );
}
