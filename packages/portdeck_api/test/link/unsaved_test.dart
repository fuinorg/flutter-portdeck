import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck_api/portlet.dart';
import 'package:portdeck_api/src/link/run.dart';

class _Order implements Unsaved {
  final done = <String>[];
  Object? fault;

  @override
  List<String> open(LeaveReason reason) => ['Order 4711 is not saved (${reason.name})'];

  @override
  Future<void> save() async => fault == null ? done.add('save') : throw fault!;

  @override
  Future<void> discard() async => done.add('discard');
}

void main() {
  test('the link answers for the portlet', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = BasicMessageChannel<String>('portdeck/portal', StringCodec());
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final sent = <String?>[];
    messenger.setMockDecodedMessageHandler<String>(channel, (message) async {
      sent.add(message);
      return '';
    });
    Future<String?> ask(PortalMessage message) async {
      sent.clear();
      await messenger.handlePlatformMessage(channel.name, channel.codec.encodeMessage(message.encode()), (_) {});
      await pumpEventQueue();
      return sent.single;
    }

    late final PortalLink link;
    connectPortlet([], (portal) {
      link = portal;
      return const SizedBox();
    });
    const leave = MayLeaveMessage(reason: LeaveReason.app);
    expect(await ask(leave), '{"type":"leaveAnswer","open":[]}', reason: 'a portlet without input need not care');
    final order = link.unsaved = _Order();
    expect(await ask(leave), '{"type":"leaveAnswer","open":["Order 4711 is not saved (app)"]}');
    expect(await ask(const SaveMessage()), '{"type":"left"}');
    expect(await ask(const DiscardMessage()), '{"type":"left"}');
    expect(order.done, ['save', 'discard']);
    order.fault = 'the disk is full';
    expect(await ask(const SaveMessage()), '{"type":"left","error":"the disk is full"}');
  });
}
