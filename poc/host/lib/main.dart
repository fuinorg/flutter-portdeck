import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const Host());

const _modules = MethodChannel('poc/modules');
const _menu = 250.0, _bar = 44.0;

/// One configured module: what its `module.json` says, and how it stands. The host knows no more of it.
class Module {
  Module(this.directory, Map<String, dynamic> map)
    : id = map['id'] as String,
      name = map['name'] as String,
      library = map['library'] as String,
      icon = map['icon'] as String;
  final String directory, id, name, library, icon;
  bool loaded = false;
  int count = 0;
  String? title, took, problem;
}

class Host extends StatefulWidget {
  const Host({super.key});
  @override
  State<Host> createState() => _HostState();
}

class _HostState extends State<Host> {
  var modules = <Module>[];
  Module? shown;
  var dark = false;
  var memory = '';
  final keys = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    _modules.setMethodCallHandler(_told);
    _modules.invokeMethod('insets', {'left': _menu, 'top': _bar, 'right': 0.0, 'bottom': 0.0});
    _find();
    Timer.periodic(const Duration(seconds: 1), (_) => _measure());
  }

  void _find() {
    final at = Platform.environment['POC_MODULES'] ?? '${File(Platform.resolvedExecutable).parent.parent.path}/modules';
    final found = <Module>[];
    for (final each in Directory(at).listSync().whereType<Directory>().toList()..sort((a, b) => a.path.compareTo(b.path))) {
      final file = File('${each.path}/module.json');
      if (!file.existsSync()) continue;
      final module = Module(each.path, jsonDecode(file.readAsStringSync()) as Map<String, dynamic>);
      found.add(modules.where((old) => old.id == module.id && old.loaded).firstOrNull ?? module);
    }
    setState(() => modules = found);
  }

  void _measure() => setState(() => memory = 'Memory ${ProcessInfo.currentRss ~/ (1024 * 1024)} MB in use');

  Future<void> _told(MethodCall call) async {
    final of = modules.where((each) => each.id == call.arguments['id']).firstOrNull;
    if (of == null) return;
    final text = call.arguments['text'] as String;
    setState(() {
      if (call.method == 'ready') {
        of.took = text;
      } else {
        final message = jsonDecode(text) as Map<String, dynamic>;
        switch (message['type']) {
          case 'count':
            of.count = message['count'] as int;
          case 'title':
            of.title = message['title'] as String;
          case 'failed':
            of.problem = message['reason'] as String;
        }
      }
    });
  }

  void _send(Module to, Map<String, Object> message) =>
      _modules.invokeMethod('send', {'id': to.id, 'json': jsonEncode(message)});

  Future<void> _open(Module module) async {
    if (!module.loaded) {
      try {
        await _modules.invokeMethod('load', {
          'id': module.id,
          'directory': module.directory,
          'library': '${module.directory}/${module.library}',
        });
        module.loaded = true;
        module.problem = null;
        _send(module, {'type': 'theme', 'dark': dark});
      } on PlatformException catch (error) {
        module.problem = error.message;
      }
    }
    if (shown case final before? when before != module && before.loaded) _send(before, {'type': 'shown', 'shown': false});
    if (module.loaded) _send(module, {'type': 'shown', 'shown': true});
    await _modules.invokeMethod('show', {'id': module.id});
    setState(() => shown = module);
  }

  Future<void> _close(Module module) async {
    await _modules.invokeMethod('close', {'id': module.id});
    setState(() {
      module
        ..loaded = false
        ..count = 0
        ..title = null
        ..took = null;
      shown = null;
    });
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    navigatorKey: keys,
    theme: ThemeData(colorSchemeSeed: Colors.teal, brightness: dark ? Brightness.dark : Brightness.light),
    home: Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: _menu, child: _side(context)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: _bar, child: _head()),
                Expanded(child: Center(child: Text(shown?.problem ?? 'Choose a module on the left.'))),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _head() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            shown == null ? 'Host' : '${shown!.title ?? shown!.name}${shown!.took == null ? '' : '   first load ${shown!.took} ms'}',
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (shown?.loaded ?? false) TextButton(onPressed: () => _close(shown!), child: const Text('Close module')),
      ],
    ),
  );

  Widget _side(BuildContext context) => Material(
    color: dark ? const Color(0xff1d2b2a) : const Color(0xffdcefec),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(padding: EdgeInsets.all(14), child: Text('Module trial', style: TextStyle(fontSize: 18))),
        for (final module in modules)
          ListTile(
            selected: module == shown,
            leading: Image.file(File('${module.directory}/${module.icon}'), width: 24, height: 24),
            title: Text(module.name),
            subtitle: Text(module.loaded ? 'loaded' : 'not loaded'),
            trailing: module.count == 0 ? null : Badge(label: Text('${module.count}')),
            onTap: () => _open(module),
          ),
        const Spacer(),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 14),
          child: TextField(decoration: InputDecoration(labelText: 'A field of the host')),
        ),
        SwitchListTile(
          title: const Text('Dark'),
          value: dark,
          onChanged: (value) {
            setState(() => dark = value);
            for (final each in modules.where((each) => each.loaded)) {
              _send(each, {'type': 'theme', 'dark': value});
            }
          },
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            TextButton(onPressed: _find, child: const Text('Find again')),
            TextButton(
              onPressed: () => showDialog<void>(
                context: keys.currentContext!,
                builder: (context) => AlertDialog(
                  title: const Text('A dialog of the host'),
                  content: const Text('It stands in the middle of the window, where the module is drawn too.'),
                  actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
                ),
              ),
              child: const Text('Host dialog'),
            ),
          ],
        ),
        Padding(padding: const EdgeInsets.all(14), child: Text(memory)),
      ],
    ),
  );
}
