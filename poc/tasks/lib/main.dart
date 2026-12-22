import 'package:flutter/material.dart';

import 'backend.dart';
import 'link.dart';

/// The host's side gives the module's own folder as the one argument.
void main(List<String> args) => runApp(TasksModule(args.single));

class TasksModule extends StatefulWidget {
  const TasksModule(this.directory, {super.key});
  final String directory;
  @override
  State<TasksModule> createState() => _TasksModuleState();
}

/// Shows what its backend in Rust tells; the host only hears how many tasks came while it was not shown.
class _TasksModuleState extends State<TasksModule> with SingleTickerProviderStateMixin {
  late final HostLink host;
  late final Backend backend;
  late final AnimationController turning;
  var dark = false, shown = true, unseen = 0, note = 'Nothing asked yet';
  final tasks = <Map<String, dynamic>>[];

  @override
  void initState() {
    super.initState();
    turning = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();
    host = HostLink((message) {
      switch (message['type']) {
        case 'theme':
          setState(() => dark = message['dark'] as bool);
        case 'shown':
          shown = message['shown'] as bool;
          if (shown) host.send({'type': 'count', 'count': unseen = 0});
      }
    });
    backend = Backend(widget.directory, (told) {
      setState(() {
        if (told['note'] case final String text) note = text;
        if (told['task'] case final Map<String, dynamic> task) {
          final at = tasks.indexWhere((each) => each['id'] == task['id']);
          if (at >= 0) {
            tasks[at] = task;
          } else {
            tasks.insert(0, task);
            if (!shown) host.send({'type': 'count', 'count': ++unseen});
          }
        }
      });
    });
  }

  @override
  void dispose() {
    turning.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: Colors.deepOrange, brightness: dark ? Brightness.dark : Brightness.light),
    home: Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              spacing: 8,
              children: [
                // Stands still when the window does.
                RotationTransition(turns: turning, child: const Icon(Icons.settings)),
                Expanded(child: Text('Backend in Rust, ${tasks.length} tasks. $note')),
                FilledButton(onPressed: backend.add, child: const Text('Add')),
                OutlinedButton(onPressed: backend.work, child: const Text('Work 3 s')),
                OutlinedButton(onPressed: backend.panic, child: const Text('Panic')),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              children: [
                for (final task in tasks)
                  ListTile(title: Text(task['title'] as String), trailing: Text(task['state'] as String)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
