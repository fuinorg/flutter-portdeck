/// Links that lead out of the app.
library;

import 'package:flutter/material.dart';
import 'package:portdeck_api/portdeck_api.dart';

import '../loader/loader.dart';
import '../page/pages.dart';

/// Opens pages of the internet for portlets, which cannot do it themselves. The person sees first where the link leads: the text
/// of a link can say anything.
class Browsing {
  Browsing(this._portlets, Pages pages, this._navigator, {required this._log}) {
    for (final portlet in _portlets.all) {
      portlet.messages.listen((message) {
        if (message case BrowseMessage(:final url)) {
          if (pages.current == portlet) {
            _ask(url);
          } else {
            _log('${portlet.id} may not open "$url", since another portlet has the page');
          }
        }
      });
    }
  }

  final Portlets _portlets;
  final GlobalKey<NavigatorState> _navigator;
  final void Function(String) _log;
  var _asking = false;

  Future<void> _ask(Uri url) async {
    final context = _navigator.currentContext;
    if (context == null || _asking) return;
    _asking = true;
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Open in the browser?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // By itself, since the address may hide it, as in https://bank.example@other.example.
            Text(url.host, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('$url', maxLines: 6, overflow: TextOverflow.ellipsis),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Open')),
        ],
      ),
    );
    _asking = false;
    if (agreed != true) return;
    try {
      await _portlets.browse(url);
    } on NativeFailure catch (error) {
      _log('"$url" could not be opened: ${error.why}');
    }
  }
}
