import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck_api/portlet.dart';
import 'package:portdeck_api/src/link/run.dart';

void main() {
  test('says that it is ready, hears messages and logs what it does not know', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = BasicMessageChannel<String>('portdeck/portal', StringCodec());
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final sent = <String?>[], heard = <PortalMessage>[], log = <String>[];
    messenger.setMockDecodedMessageHandler<String>(channel, (message) async {
      sent.add(message);
      return '';
    });
    Future<void> tell(String text) =>
        messenger.handlePlatformMessage(channel.name, channel.codec.encodeMessage(text), (_) {});

    late final PortalLink link;
    connectPortlet(['the folder', 'its data'], (portal) {
      link = portal..onMessage = heard.add;
      portal.send(const ValueMessage(name: 'open', value: 1));
      return const SizedBox();
    }, log: log.add);
    expect((link.folder, link.data), ('the folder', 'its data'));
    expect(sent, [
      '{"type":"ready"}',
      '{"type":"value","name":"open","value":1}',
    ], reason: 'the portal answers only one that is ready');

    await tell('{"type":"view","kind":"page","address":"order:1"}');
    await tell('{"type":"dance"}');
    expect((heard.single as ViewMessage).address, Address.tryParse('order:1'));
    expect(log.single, contains('dance'));
    expect(link.shown.value, (kind: ViewKind.page, address: Address.tryParse('order:1')));

    sent.clear();
    final answers = Future.wait([link.canOpen('order'), link.canOpen('order'), link.canOpen('machine')]);
    expect(sent, ['{"type":"canOpen","kind":"order"}', '{"type":"canOpen","kind":"machine"}']);
    await tell('{"type":"canOpenAnswer","kind":"machine","can":false}');
    await tell('{"type":"canOpenAnswer","kind":"order","can":true}');
    expect(await answers, [true, true, false]);

    expect(link.look.value, const Look());
    await tell('{"type":"theme","values":{"dark":true}}');
    expect(link.look.value, const Look(dark: true));
  });
}
