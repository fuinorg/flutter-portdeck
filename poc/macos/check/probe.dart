// The Dart code of the check, built twice: as the host and as a module. Each says over `poc/host` whose code it is.
// The host loads modules and writes what it hears to the file POC_CHECK_LOG.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const role = String.fromEnvironment('ROLE');
const _link = BasicMessageChannel<String>('poc/host', StringCodec());
const _modules = MethodChannel('poc/modules');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Before runApp: a module without a view has no widgets to do this in.
  _link.setMessageHandler((text) async {
    final message = jsonDecode(text!) as Map<String, dynamic>;
    if (message['type'] == 'ping') {
      _say({'type': 'pong', 'role': role, 'view': WidgetsBinding.instance.platformDispatcher.views.length});
    }
    return '';
  });
  _say({'type': 'listening'});
  _say({'type': 'role', 'role': role});
  if (role == 'host') _lead();
  if (WidgetsBinding.instance.platformDispatcher.views.isNotEmpty) runApp(const Probe());
}

void _say(Map<String, Object> message) => _link.send(jsonEncode(message));

void _log(String line) {
  final at = Platform.environment['POC_CHECK_LOG'];
  if (at != null) File(at).writeAsStringSync('$line\n', mode: FileMode.append, flush: true);
}

/// Writes what this code itself saw: the host into the log, a module to the host.
void _report(Map<String, Object> message) =>
    role == 'host' ? _log('host ${jsonEncode(message)}') : _say(message);

/// POC_CHECK_LOAD is a list of `folder` or `folder:headless`, separated by commas.
Future<void> _lead() async {
  _modules.setMethodCallHandler((call) async => _log('${call.arguments['id']} ${call.method} ${call.arguments['text']}'));
  await _modules.invokeMethod('insets', {'left': 640.0, 'top': 0.0, 'right': 0.0, 'bottom': 0.0});
  for (final each in (Platform.environment['POC_CHECK_LOAD'] ?? '').split(',')) {
    if (each.isEmpty) continue;
    final parts = each.split(':');
    final folder = parts.first, headless = parts.length > 1;
    final id = '${folder.split('/').last}${headless ? '-headless' : ''}';
    await _modules.invokeMethod('load', {
      'id': id,
      'directory': folder,
      'library': '$folder/module.dylib',
      'headless': headless,
    });
    void send(Map<String, Object> message) => _modules.invokeMethod('send', {'id': id, 'json': jsonEncode(message)});
    send({'type': 'shown', 'shown': true});
    send({'type': 'ping'});
    if (!headless) await _modules.invokeMethod('show', {'id': id});
    await Future<void>.delayed(const Duration(seconds: 2));
  }
  _log('host loaded all');
}

class Probe extends StatelessWidget {
  const Probe({super.key});

  Widget _field(int number) => SizedBox(
    height: 80,
    child: Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (has) => _report({'type': 'focus', 'field': number, 'has': has}),
      child: TextField(
        decoration: InputDecoration(labelText: '$role field $number', border: const OutlineInputBorder()),
        onChanged: (text) => _report({'type': 'text', 'field': number, 'text': text}),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Scaffold(body: Column(children: [_field(1), _field(2)])),
  );
}
