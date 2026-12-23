/// Passes events from one portlet to those that listen.
library;

import 'package:portdeck_api/portdeck_api.dart';

import '../loader/loader.dart';

/// Knows who listens to what, by the `portlet.json` files, and passes each event on to those alone.
///
/// A portlet that is not loaded gets nothing, since it reads its data when it starts; with `wakes` it is loaded first. The
/// content of events is never logged.
class Events {
  Events(this._portlets, {required this._log}) {
    for (final sender in _portlets.all) {
      sender.messages.listen((message) {
        if (message case PublishMessage(:final event)) _publish(sender, event);
      });
    }
  }

  final Portlets _portlets;
  final void Function(String) _log;

  /// The portlets that listen to a type of event, loaded or not.
  Iterable<Portlet> listenersTo(String type) =>
      _portlets.all.where((each) => each.manifest.listens.any((listening) => listening.type == type));

  void _publish(Portlet sender, Event event) {
    if (event.source != sender.id) {
      _log('refused an event of ${sender.id}: it names "${event.source}" as its source');
      return;
    }
    if (!sender.manifest.sends.contains(event.type)) {
      _log('refused an event of ${sender.id}: its "sends" does not name the type "${event.type}"');
      return;
    }
    for (final listener in listenersTo(event.type)) {
      final wakes = listener.manifest.listens.any((each) => each.type == event.type && each.wakes);
      switch (listener.state.value) {
        case PortletState.notStarted when !wakes:
          break;
        case PortletState.failed:
          _log('${listener.id} did not get the event "${event.type}": ${listener.failure}');
        // One that is still starting gets it as soon as it hears; it may have read its data already.
        case PortletState.notStarted || PortletState.starting || PortletState.running:
          _deliver(listener, event);
      }
    }
  }

  Future<void> _deliver(Portlet listener, Event event) async {
    if (await listener.send(EventMessage(event: event))) return;
    _log(
      '${listener.id} did not get the event "${event.type}"${listener.failure == null ? '' : ': ${listener.failure}'}',
    );
  }
}
