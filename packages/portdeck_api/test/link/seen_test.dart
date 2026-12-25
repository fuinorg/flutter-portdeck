import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck_api/portlet.dart';
import 'package:portdeck_api/src/link/run.dart';

void main() {
  Future<void> tell(WidgetTester tester, PortalMessage message) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'portdeck/portal',
      const StringCodec().encodeMessage(message.encode()),
      (_) {},
    );
    await tester.pump();
  }

  void quiet(WidgetTester tester) => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<String>(
    const BasicMessageChannel<String>('portdeck/portal', StringCodec()),
    (_) async => '',
  );

  testWidgets('a portlet draws only while it is seen, whatever the app reports', (tester) async {
    quiet(tester);
    connectPortlet([], (_) => const SizedBox());
    bool draws() => SchedulerBinding.instance.framesEnabled;
    await tester.pump();
    expect(draws(), isFalse, reason: 'it starts without a view');
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/lifecycle',
      const StringCodec().encodeMessage('AppLifecycleState.resumed'),
      (_) {},
    );
    await tester.pump();
    expect(draws(), isFalse, reason: 'the app came to the front, not the portlet');
    await tell(tester, const ViewMessage(kind: ViewKind.page));
    expect(draws(), isTrue);
    await tell(tester, const HiddenMessage());
    expect(draws(), isFalse);
    await tell(tester, const ShownMessage());
    expect(draws(), isTrue);
  });

  testWidgets('without the keyboard no field has the cursor; it comes back to where it was', (tester) async {
    quiet(tester);
    connectPortlet([], (_) => const SizedBox());
    await tell(tester, const ShownMessage());
    final field = FocusNode();
    addTearDown(field.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TextField(focusNode: field)),
      ),
    );
    await tell(tester, const FocusMessage(has: true));
    expect(field.hasFocus, isFalse, reason: 'nothing was left');
    field.requestFocus();
    await tester.pump();
    await tell(tester, const FocusMessage(has: false));
    expect(field.hasFocus, isFalse);
    await tell(tester, const FocusMessage(has: true));
    expect(field.hasFocus, isTrue);
  });
}
