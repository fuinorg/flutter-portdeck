import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter/material.dart';

import 'link.dart';

const version = String.fromEnvironment('VERSION', defaultValue: '1');
void main() => runApp(const FormModule());

class FormModule extends StatefulWidget {
  const FormModule({super.key});
  @override
  State<FormModule> createState() => _FormModuleState();
}

class _FormModuleState extends State<FormModule> {
  late final HostLink host;
  var dark = false, broken = false;
  var choice = 'Backlog', last = 'nothing yet';

  @override
  void initState() {
    super.initState();
    host = HostLink((message) {
      if (message['type'] == 'theme') setState(() => dark = message['dark'] as bool);
    });
    host.send({'type': 'title', 'title': 'Form, version $version'});
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorSchemeSeed: version == '1' ? Colors.indigo : Colors.deepOrange,
      brightness: dark ? Brightness.dark : Brightness.light,
    ),
    home: Builder(builder: _page),
  );

  DropdownMenu<String> _menu(String label) => DropdownMenu<String>(
    label: Text(label),
    initialSelection: choice,
    onSelected: (value) => setState(() => choice = value!),
    dropdownMenuEntries: [
      for (final state in ['Backlog', 'Analyzed', 'Implementing', 'Review', 'Finished', 'Rejected'])
        DropdownMenuEntry(value: state, label: state),
    ],
  );

  Widget _page(BuildContext context) => Scaffold(
    body: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (broken) Text(throw StateError('a build that fails')),
          Text('Form, version $version', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(
                child: TextField(decoration: InputDecoration(labelText: 'Title', border: OutlineInputBorder())),
              ),
              const SizedBox(width: 12),
              _menu('State'),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: () async {
                  final answer = await showDialog<String>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('A dialog of the module'),
                      content: const TextField(autofocus: true, decoration: InputDecoration(labelText: 'In the dialog')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(context, 'cancelled'), child: const Text('Cancel')),
                        FilledButton(onPressed: () => Navigator.pop(context, 'saved'), child: const Text('Save')),
                      ],
                    ),
                  );
                  setState(() => last = 'dialog ${answer ?? 'dismissed'}');
                },
                child: const Text('Dialog'),
              ),
              OutlinedButton(
                onPressed: () => unawaited(Future<void>.error(StateError('an uncaught error of the module'))),
                child: const Text('Throw'),
              ),
              OutlinedButton(onPressed: () => setState(() => broken = true), child: const Text('Break build')),
              OutlinedButton(
                onPressed: () {
                  final clock = Stopwatch()..start();
                  while (clock.elapsedMilliseconds < 3000) {}
                  setState(() => last = 'blocked 3 s');
                },
                child: const Text('Block 3 s'),
              ),
              OutlinedButton(onPressed: () => exit(7), child: const Text('exit(7)')),
              OutlinedButton(
                onPressed: () => Pointer<Int32>.fromAddress(8).value = 1,
                child: const Text('Crash hard'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text('State: $choice. Last: $last'),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              itemCount: 500,
              itemBuilder: (context, at) => ListTile(dense: true, title: Text('Row ${at + 1}'), onTap: () => setState(() => last = 'row ${at + 1}')),
            ),
          ),
          Align(alignment: Alignment.bottomRight, child: _menu('At the edge')),
        ],
      ),
    ),
  );
}
