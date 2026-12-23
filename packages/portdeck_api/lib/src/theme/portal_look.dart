/// Makes a Flutter theme from the shared look.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../fault/fault_guard.dart';
import 'look.dart';

/// The theme for [look]. The size of texts is not in it; [PortalLook] sees to that.
ThemeData themeOf(Look look) => ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: Color(look.color),
    brightness: look.dark ? Brightness.dark : Brightness.light,
  ),
  fontFamily: look.font,
);

/// Follows the look of the portal. It stands above the app of the portlet:
///
/// ```dart
/// runApp(PortalLook(look: portal.look, builder: (context, theme) => MaterialApp(theme: theme, home: ...)));
/// ```
class PortalLook extends StatelessWidget {
  const PortalLook({super.key, required this.look, required this.builder, this.guard = true});

  final ValueListenable<Look> look;
  final Widget Function(BuildContext context, ThemeData theme) builder;

  /// Whether a fault while drawing shows a card with "Load again", see `FaultGuard`.
  final bool guard;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: look,
    builder: (context, look, _) {
      final media = MediaQuery.of(context);
      // On top of the size the person set for the whole system.
      final system = media.textScaler.scale(100) / 100;
      return MediaQuery(
        data: media.copyWith(textScaler: TextScaler.linear(system * look.textSize)),
        child: _guarded(themeOf(look)),
      );
    },
  );

  Widget _guarded(ThemeData theme) {
    final child = Builder(builder: (context) => builder(context, theme));
    return guard ? FaultGuard(theme: theme, child: child) : child;
  }
}
