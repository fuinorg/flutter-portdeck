/// The one place that sets colors, brightness and text size for all.
library;

import 'package:flutter/widgets.dart';
import 'package:portdeck_api/portdeck_api.dart';

import '../definition/definition.dart';
import '../loader/loader.dart';

/// The look of the whole app. The portal draws itself with it, and each running portlet gets it: once it hears, before it
/// has a view, and at every change.
class PortalTheme extends ValueNotifier<Look> with WidgetsBindingObserver {
  PortalTheme(AppDefinition app, this._portlets)
    : _brightness = app.brightness,
      super(
        Look(
          color: app.color ?? const Look().color,
          font: app.font,
          textSize: app.textSize,
          dark: _isDark(app.brightness),
        ),
      ) {
    WidgetsBinding.instance.addObserver(this);
    for (final portlet in _portlets.all) {
      if (portlet.state.value == PortletState.running) portlet.tell(_message);
      portlet.messages.listen((message) {
        if (message is ReadyMessage) portlet.tell(_message);
      });
    }
    addListener(() {
      for (final portlet in _portlets.all) {
        portlet.tell(_message);
      }
    });
  }

  final Portlets _portlets;
  AppBrightness _brightness;

  ThemeMessage get _message => ThemeMessage(values: value.values);

  static bool _isDark(AppBrightness brightness) => switch (brightness) {
    AppBrightness.light => false,
    AppBrightness.dark => true,
    AppBrightness.system => WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark,
  };

  AppBrightness get brightness => _brightness;
  set brightness(AppBrightness brightness) {
    _brightness = brightness;
    _change(dark: _isDark(brightness));
  }

  /// See [Look.textSize]. It stays within what a portlet takes.
  double get textSize => value.textSize;
  set textSize(double size) => _change(textSize: size.clamp(Look.minTextSize, Look.maxTextSize));

  void _change({bool? dark, double? textSize}) => value = Look(
    color: value.color,
    font: value.font,
    dark: dark ?? value.dark,
    textSize: textSize ?? value.textSize,
  );

  @override
  void didChangePlatformBrightness() => _change(dark: _isDark(_brightness));

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
