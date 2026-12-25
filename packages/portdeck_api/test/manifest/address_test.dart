import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck_api/portdeck_api.dart';

void main() {
  test('has a kind, what to show and a place', () {
    final address = Address.tryParse('order:4711?section=payments')!;
    expect((address.kind, address.what, address.place), ('order', '4711', 'section=payments'));
    expect('$address', 'order:4711?section=payments');
    expect(address, Address.tryParse('order:4711?section=payments'));
    expect(address, isNot(Address.tryParse('order:4711')));
  });

  test('what to show may hold anything but a question mark', () {
    expect(Address.tryParse('inbox:org.example.machines/disk:m7')!.what, 'org.example.machines/disk:m7');
  });

  for (final text in ['', 'order', 'order:', 'order:?a=b', ':4711', 'Order:1', 'my order:1']) {
    test('"$text" is none', () => expect(Address.tryParse(text), isNull));
  }
}
