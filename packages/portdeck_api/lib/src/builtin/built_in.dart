/// Runs a portlet that is an ordinary dependency of the app instead of a loaded library.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../link/link.dart';

/// A portlet that is part of the app, for platforms that do not allow loading one, for tests, and for parts that come with the
/// portal. Its code is the same as that of a loaded one.
class BuiltInPortlet {
  const BuiltInPortlet({required this.description, required this.start});

  /// Reads the description from an asset, such as `packages/orders/portlet.json`. The package of the portlet has to name
  /// `portlet.json` under `assets` in its `pubspec.yaml`.
  static Future<BuiltInPortlet> fromAsset(String asset, PortletStart start) async =>
      BuiltInPortlet(description: await rootBundle.loadString(asset), start: start);

  /// The text of its `portlet.json`.
  final String description;
  final PortletStart start;
}

/// A running one, seen from the portal: the counterpart of the C interface of a loaded portlet. Messages are JSON there as well,
/// and never arrive at once, so nothing behaves differently.
class BuiltInRun {
  /// Starts the portlet. [heard] gets its messages, beginning with `ready`.
  BuiltInRun(PortletStart start, {required this._heard, String data = '', void Function(String)? log}) {
    _link = PortalLink(carry: (json) => scheduleMicrotask(() => _heard(json)), data: data, log: log);
    view = start(_link);
    _link.ready();
  }

  final void Function(String json) _heard;
  late final PortalLink _link;

  /// What the portlet draws. It belongs into the tree from the first opened view on, and stays there while it is hidden.
  late final Widget view;

  void send(String json) => scheduleMicrotask(() => _link.receive(json));
}
