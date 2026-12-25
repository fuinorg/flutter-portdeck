/// The look all parts of the app share, as plain values. The portal sends them in the message `theme`.
library;

/// How the app looks. Each portlet makes its own Flutter theme from it, see `PortalLook` in `portlet.dart`.
class Look {
  const Look({this.color = 0xff006a6a, this.dark = false, this.font, this.textSize = 1});

  /// Reads the values of a message. What is missing or makes no sense stays as it is by default, since a portal of another
  /// version may send other values.
  factory Look.of(Map<String, Object?> values) {
    const usual = Look();
    final textSize = values['textSize'];
    return Look(
      color: switch (values['color']) {
        final int color => color,
        _ => usual.color,
      },
      dark: values['dark'] == true,
      font: switch (values['font']) {
        final String font when font.isNotEmpty => font,
        _ => null,
      },
      textSize: textSize is num && textSize >= minTextSize && textSize <= maxTextSize
          ? textSize.toDouble()
          : usual.textSize,
    );
  }

  static const minTextSize = 0.5, maxTextSize = 3.0;

  /// The color all others are derived from, as 0xAARRGGBB.
  final int color;
  final bool dark;

  /// The name of a font of the system or of the portlet; null for the usual one.
  final String? font;

  /// How large text is: 1 is the usual size, 1.5 half as large again.
  final double textSize;

  Map<String, Object?> get values => {'color': color, 'dark': dark, 'font': ?font, 'textSize': textSize};

  @override
  bool operator ==(Object other) =>
      other is Look && other.color == color && other.dark == dark && other.font == font && other.textSize == textSize;

  @override
  int get hashCode => Object.hash(color, dark, font, textSize);

  @override
  String toString() => 'Look($values)';
}
