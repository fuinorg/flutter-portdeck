/// Keeps a fault while drawing inside the portlet it happens in.
library;

import 'package:flutter/material.dart';

/// Shows a card instead of [child] if something in it cannot be built, laid out or painted. A press on "Load again" builds it
/// anew. `PortalLook` has one, so a portlet need not make its own; it may, for a part of its page.
///
/// It is for faults while drawing alone. An error in a callback changes nothing on the screen, and a crash ends the app.
class FaultGuard extends StatefulWidget {
  const FaultGuard({super.key, required this.child, this.theme});
  final Widget child;

  /// For the card, where no theme stands above.
  final ThemeData? theme;

  @override
  State<FaultGuard> createState() => _FaultGuardState();
}

class _FaultGuardState extends State<FaultGuard> {
  static final _guards = <_FaultGuardState>{};
  static ErrorWidgetBuilder? _usualWidget;
  static void Function(FlutterErrorDetails)? _usualReport;

  Object? _fault;
  var _attempt = 0;

  @override
  void initState() {
    super.initState();
    if (_guards.isEmpty) {
      _usualWidget = ErrorWidget.builder;
      _usualReport = FlutterError.onError;
      ErrorWidget.builder = (details) => _Broken(details, _usualWidget!);
      FlutterError.onError = _reported;
    }
    _guards.add(this);
  }

  @override
  void dispose() {
    _guards.remove(this);
    if (_guards.isEmpty) {
      ErrorWidget.builder = _usualWidget!;
      FlutterError.onError = _usualReport;
    }
    super.dispose();
  }

  /// A fault while laying out or painting leaves no widget behind, only this report. It names the render object it happened in,
  /// and the nearest guard around that one shows the card.
  static void _reported(FlutterErrorDetails details) {
    _usualReport?.call(details);
    final context = details.context?.toString() ?? '';
    if (!RegExp(r'^during (performResize|performLayout|paint)\(\)').hasMatch(context)) return;
    final object = details.informationCollector?.call().map((each) => each.value).whereType<RenderObject>().firstOrNull;
    for (var at = object; at != null; at = at.parent) {
      // Of several around the same render object, the innermost was made last.
      final guard = _guards.where((each) => each._fault == null && each.context.findRenderObject() == at).lastOrNull;
      if (guard != null) return guard._failed(details.exception);
    }
  }

  void _failed(Object fault) {
    // Not now: the frame in which it happened is not done.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _fault == null) {
        setState(() => _fault = fault);
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _again() => setState(() {
    _fault = null;
    _attempt++;
  });

  @override
  Widget build(BuildContext context) {
    final fault = _fault;
    if (fault == null) {
      return _Scope(
        this,
        child: KeyedSubtree(key: ValueKey(_attempt), child: widget.child),
      );
    }
    final theme = widget.theme ?? Theme.of(context);
    return Directionality(
      textDirection: Directionality.maybeOf(context) ?? TextDirection.ltr,
      child: Theme(
        data: theme,
        child: Material(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline, size: 40, color: theme.colorScheme.error),
                  const SizedBox(height: 12),
                  Text('This cannot be shown.', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text('$fault', maxLines: 6, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: _again, child: const Text('Load again')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lets what is broken find the guard above it.
class _Scope extends InheritedWidget {
  const _Scope(this.guard, {required super.child});
  final _FaultGuardState guard;

  @override
  bool updateShouldNotify(_Scope old) => false;
}

/// Stands for one frame where something could not be built.
class _Broken extends StatelessWidget {
  const _Broken(this.details, this.usual);
  final FlutterErrorDetails details;
  final ErrorWidgetBuilder usual;

  @override
  Widget build(BuildContext context) {
    final guard = context.getInheritedWidgetOfExactType<_Scope>()?.guard;
    if (guard == null) return usual(details);
    guard._failed(details.exception);
    return const SizedBox();
  }
}
