import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck_api/portlet.dart';

void main() {
  const look = Look(color: 0xffaa3300, dark: true, font: 'Georgia', textSize: 1.5);

  test('arrives as it was sent', () {
    final message = PortalMessage.decode(ThemeMessage(values: look.values).encode(), fail)! as ThemeMessage;
    expect(Look.of(message.values), look);
    expect(jsonDecode(jsonEncode(const Look().values)), {'color': 0xff006a6a, 'dark': false, 'textSize': 1});
  });

  test('takes what makes sense and leaves the rest as usual', () {
    expect(Look.of({'color': 'red', 'dark': 1, 'font': '', 'textSize': 0, 'corners': 'round'}), const Look());
    expect(Look.of({'textSize': 99, 'dark': true}), const Look(dark: true));
  });

  test('becomes a theme', () {
    final theme = themeOf(look);
    expect(theme.brightness, Brightness.dark);
    expect(theme.colorScheme, ColorScheme.fromSeed(seedColor: const Color(0xffaa3300), brightness: Brightness.dark));
    expect(theme.textTheme.bodyMedium!.fontFamily, 'Georgia');
  });

  testWidgets('a change reaches theme and text size of everything below', (tester) async {
    final changing = ValueNotifier(const Look());
    late ThemeData theme;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: PortalLook(
          look: changing,
          builder: (context, now) => MaterialApp(
            theme: now,
            home: Builder(
              builder: (context) {
                theme = Theme.of(context);
                return const Text('A', style: TextStyle(fontSize: 10));
              },
            ),
          ),
        ),
      ),
    );
    double scaled() => MediaQuery.textScalerOf(tester.element(find.text('A'))).scale(10);
    expect((theme.brightness, scaled()), (Brightness.light, 20), reason: 'the size of the system stays');
    changing.value = look;
    await tester.pumpAndSettle();
    expect((theme.brightness, scaled()), (Brightness.dark, 30));
  });
}
