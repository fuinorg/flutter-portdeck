import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// The stand-in service of the feed module: entries that come and change by themselves, told to whoever is connected.
Future<void> main(List<String> args) async {
  // TCP on this machine alone, never a Unix socket: Windows' driver for those (afunix.sys) can bring the machine down.
  final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final ready = File('${args.single}.new')..writeAsStringSync('${server.port}');
  ready.renameSync(args.single);
  const states = ['waiting', 'running', 'finished'];
  final entries = <Map<String, Object>>[];
  final listeners = <Socket>{};
  void tell(Map<String, Object> entry) {
    for (final each in listeners) {
      each.writeln(jsonEncode({'entry': entry}));
    }
  }

  void add() {
    entries.insert(0, {'id': entries.length + 1, 'title': 'Entry ${entries.length + 1}', 'state': states.first});
    tell(entries.first);
  }

  add();
  Timer.periodic(const Duration(seconds: 4), (_) => add());
  Timer.periodic(const Duration(seconds: 1), (_) {
    final next = entries.reversed.where((each) => each['state'] != states.last).firstOrNull;
    if (next == null) return;
    next['state'] = states[states.indexOf(next['state']! as String) + 1];
    tell(next);
  });
  await for (final socket in server) {
    listeners.add(socket);
    socket.writeln(jsonEncode({'all': entries}));
    socket.done.ignore();
    socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((_) => add(), onDone: () => listeners.remove(socket), onError: (_) => listeners.remove(socket));
  }
}
