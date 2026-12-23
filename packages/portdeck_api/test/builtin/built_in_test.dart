import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck_api/portlet.dart';

void main() {
  testWidgets('a built-in portlet says, hears and shows the same as a loaded one', (tester) async {
    final said = <PortletMessage>[], heard = <PortalMessage>[];
    late PortalLink link;
    final run = BuiltInRun(
      (portal) {
        link = portal..onMessage = heard.add;
        return ValueListenableBuilder(
          valueListenable: portal.shown,
          builder: (_, now, _) => Text('${now.kind.name} ${now.address}', textDirection: TextDirection.ltr),
        );
      },
      heard: (json) => said.add(PortletMessage.decode(json, fail)!),
      data: 'its data',
    );
    expect(said, isEmpty, reason: 'nothing arrives at once');
    await tester.pumpWidget(run.view);
    expect(said.single, isA<ReadyMessage>());
    expect((link.folder, link.data), ('', 'its data'));

    run.send(ViewMessage(kind: ViewKind.page, address: Address.tryParse('order:7')).encode());
    await tester.pump();
    await tester.pump();
    expect(find.text('page order:7'), findsOneWidget);
    expect(heard.single, isA<ViewMessage>());

    run.send(const MayLeaveMessage(reason: LeaveReason.app).encode());
    await tester.pump();
    expect((said.last as LeaveAnswer).open, isEmpty);
  });
}
