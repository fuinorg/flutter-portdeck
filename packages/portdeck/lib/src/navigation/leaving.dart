/// The question before unsaved input is lost.
library;

import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:portdeck_api/portdeck_api.dart';

import '../loader/loader.dart';

/// What one portlet has open.
class _Work {
  _Work(this.portlet, this.entries);
  final Portlet portlet;

  /// Null if the portlet does not answer.
  List<String>? entries;

  /// What went wrong with saving or discarding.
  String? error;

  bool get isOpen => entries == null || entries!.isNotEmpty;
}

/// Asks portlets whether the person may leave, and the person what to do with what is open. It also stands between the person and
/// the end of the app.
class Leaving with WidgetsBindingObserver {
  Leaving(
    this._portlets,
    this._navigator, {
    this.patience = const Duration(seconds: 3),
    this.patienceForSaving = const Duration(seconds: 30),
  }) {
    WidgetsBinding.instance.addObserver(this);
  }

  final Portlets _portlets;

  /// Where the question is shown.
  final GlobalKey<NavigatorState> _navigator;

  /// How long a portlet may take to say what is open, and to save it.
  final Duration patience, patienceForSaving;
  var _asking = false;

  void dispose() => WidgetsBinding.instance.removeObserver(this);

  @override
  Future<AppExitResponse> didRequestAppExit() async =>
      await mayLeave(LeaveReason.app, _portlets.all) ? AppExitResponse.exit : AppExitResponse.cancel;

  /// Whether nothing is open in [whom], or the person saved or gave it up. Those that do not run have nothing open. False also
  /// while an earlier question is still there.
  Future<bool> mayLeave(LeaveReason reason, Iterable<Portlet> whom) async {
    if (_asking) return false;
    _asking = true;
    try {
      final all = await Future.wait([
        for (final portlet in whom)
          if (portlet.state.value == PortletState.running) _ask(portlet, reason),
      ]);
      final open = all.where((each) => each.isOpen).toList();
      if (open.isEmpty) return true;
      final navigator = _navigator.currentState;
      if (navigator == null || !navigator.mounted) return true;
      return await showDialog<bool>(
            context: navigator.context,
            useRootNavigator: false,
            builder: (context) => _Question(this, reason, open),
          ) ??
          false;
    } finally {
      _asking = false;
    }
  }

  Future<_Work> _ask(Portlet portlet, LeaveReason reason) async {
    final answer = await _exchange<LeaveAnswer>(portlet, MayLeaveMessage(reason: reason), patience);
    return _Work(portlet, answer?.open);
  }

  /// Sends a message and waits for the answer; null if none comes in time.
  Future<T?> _exchange<T extends PortletMessage>(Portlet portlet, PortalMessage message, Duration patience) {
    final answer = portlet.messages
        .where((each) => each is T)
        .cast<T?>()
        .first
        .timeout(patience, onTimeout: () => null);
    portlet.tell(message);
    return answer;
  }

  /// Saves or gives up what is open. What went well is not open any more; the rest has its error.
  Future<void> _settle(List<_Work> open, {required bool save}) => Future.wait([
    for (final work in open)
      if (work.entries != null)
        _exchange<LeftMessage>(
          work.portlet,
          save ? const SaveMessage() : const DiscardMessage(),
          patienceForSaving,
        ).then((left) {
          work.error = left?.error;
          if (left == null) {
            work.entries = null;
          } else if (left.error == null) {
            work.entries = const [];
          }
        }),
  ]);
}

/// One dialog with everything that is open.
class _Question extends StatefulWidget {
  const _Question(this.leaving, this.reason, this.open);
  final Leaving leaving;
  final LeaveReason reason;
  final List<_Work> open;

  @override
  State<_Question> createState() => _QuestionState();
}

class _QuestionState extends State<_Question> {
  late List<_Work> _open = widget.open;
  var _busy = false;

  Iterable<_Work> get _silent => _open.where((each) => each.entries == null);
  Iterable<_Work> get _answering => _open.where((each) => each.entries != null);

  Future<void> _settle({required bool save}) async {
    final knownSilent = _silent.toSet();
    setState(() => _busy = true);
    await widget.leaving._settle(_open, save: save);
    if (!mounted) return;
    final still = _open.where((each) => each.isOpen).toList();
    // The person knew of those that did not answer before, and chose to go on.
    if (still.every(knownSilent.contains)) return Navigator.pop(context, true);
    setState(() {
      _open = still;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final app = widget.reason == LeaveReason.app;
    final anyway = _silent.isEmpty ? '' : (app ? ' and close anyway' : ' and leave anyway');
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text(_answering.isEmpty ? 'No answer' : 'Not saved yet'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final work in _answering) ...[
                Text(work.portlet.manifest.name, style: Theme.of(context).textTheme.titleSmall),
                for (final entry in work.entries!) Text('• $entry'),
                if (work.error case final error?) Text(error, style: TextStyle(color: colors.error)),
                const SizedBox(height: 12),
              ],
              for (final work in _silent)
                Text('${work.portlet.manifest.name} does not answer. What is open there may be lost.'),
              if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
          if (_answering.isEmpty)
            FilledButton(
              onPressed: _busy ? null : () => Navigator.pop(context, true),
              child: Text(app ? 'Close anyway' : 'Leave anyway'),
            )
          else ...[
            TextButton(onPressed: _busy ? null : () => _settle(save: false), child: Text('Discard$anyway')),
            FilledButton(onPressed: _busy ? null : () => _settle(save: true), child: Text('Save$anyway')),
          ],
        ],
      ),
    );
  }
}
