import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'link.dart';

void main() => runApp(const FeedModule());

class FeedModule extends StatefulWidget {
  const FeedModule({super.key});
  @override
  State<FeedModule> createState() => _FeedModuleState();
}

/// Follows its own service over TCP on 127.0.0.1; the host only hears how many entries came while it was not shown.
class _FeedModuleState extends State<FeedModule> {
  late final HostLink host;
  var dark = false, shown = true, unseen = 0, standing = 'connecting';
  var entries = <Map<String, dynamic>>[];
  Socket? socket;

  @override
  void initState() {
    super.initState();
    host = HostLink((message) {
      switch (message['type']) {
        case 'theme':
          setState(() => dark = message['dark'] as bool);
        case 'shown':
          shown = message['shown'] as bool;
          if (shown) host.send({'type': 'count', 'count': unseen = 0});
      }
    });
    unawaited(_follow());
  }

  Future<void> _follow() async {
    final file = File(Platform.environment['POC_FEED_PORT_FILE'] ?? '');
    while (mounted) {
      try {
        final open = socket = await Socket.connect(InternetAddress.loopbackIPv4, int.parse(file.readAsStringSync()));
        setState(() => standing = 'connected');
        await for (final line in open.cast<List<int>>().transform(utf8.decoder).transform(const LineSplitter())) {
          final told = jsonDecode(line) as Map<String, dynamic>;
          setState(() {
            if (told['all'] case final List<dynamic> all) entries = all.cast();
            if (told['entry'] case final Map<String, dynamic> entry) {
              final at = entries.indexWhere((each) => each['id'] == entry['id']);
              if (at >= 0) {
                entries[at] = entry;
              } else {
                entries.insert(0, entry);
                if (!shown) host.send({'type': 'count', 'count': ++unseen});
              }
            }
          });
        }
      } on IOException {
        // tried again below
      }
      if (!mounted) return;
      setState(() => standing = 'the service does not answer, trying again');
      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }

  @override
  void dispose() {
    socket?.destroy();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: Colors.green, brightness: dark ? Brightness.dark : Brightness.light),
    home: Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(child: Text('Service: $standing, ${entries.length} entries')),
                FilledButton(onPressed: () => socket?.writeln('add'), child: const Text('Ask the service for one more')),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              children: [
                for (final entry in entries)
                  ListTile(title: Text(entry['title'] as String), trailing: Text(entry['state'] as String)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
