import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portdeck_api/portlet.dart';

/// Lays out only if it may.
class _Layout extends SingleChildLayoutDelegate {
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => throw StateError('no layout');
  @override
  bool shouldRelayout(_Layout old) => true;
}

class _Paint extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) => throw StateError('no paint');
  @override
  bool shouldRepaint(_Paint old) => true;
}

void main() {
  /// A part that counts presses, and breaks when it is told to.
  Widget part(String name, ValueNotifier<bool> broken) => ValueListenableBuilder(
    valueListenable: broken,
    builder: (context, now, _) => now ? throw StateError('$name is broken') : _Counter(name),
  );

  final again = find.text('Load again');

  testWidgets('a part that cannot be built shows a card; menu and other parts go on', (tester) async {
    final left = ValueNotifier(false), right = ValueNotifier(false);
    var menu = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              TextButton(onPressed: () => menu++, child: const Text('Menu')),
              Expanded(child: FaultGuard(child: part('left', left))),
              Expanded(child: FaultGuard(child: part('right', right))),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('right 0'));
    left.value = true;
    await tester.pump();
    expect('${tester.takeException()}', contains('left is broken'));
    await tester.pump();
    expect(find.text('This cannot be shown.'), findsOneWidget);
    expect(find.text('Bad state: left is broken'), findsOneWidget);
    await tester.tap(find.text('Menu'));
    await tester.tap(find.text('right 1'));
    await tester.pump();
    expect(menu, 1);
    expect(find.text('right 2'), findsOneWidget, reason: 'it kept its state and goes on');

    // Still broken, then not any more.
    await tester.tap(again);
    await tester.pump();
    expect(tester.takeException(), isNotNull);
    await tester.pump();
    expect(again, findsOneWidget);
    left.value = false;
    await tester.tap(again);
    await tester.pump();
    expect(find.text('left 0'), findsOneWidget);
    expect(again, findsNothing);
  });

  testWidgets('the nearest guard shows the card', (tester) async {
    final broken = ValueNotifier(false);
    await tester.pumpWidget(
      MaterialApp(
        home: FaultGuard(
          child: Column(
            children: [
              const Text('around it'),
              Expanded(child: FaultGuard(child: part('inner', broken))),
            ],
          ),
        ),
      ),
    );
    broken.value = true;
    await tester.pump();
    tester.takeException();
    await tester.pump();
    expect(again, findsOneWidget);
    expect(find.text('around it'), findsOneWidget);
  });

  for (final (what, widget) in [
    ('laid out', CustomSingleChildLayout(delegate: _Layout(), child: const SizedBox())),
    ('painted', CustomPaint(painter: _Paint(), size: const Size(10, 10))),
  ]) {
    testWidgets('a portlet that cannot be $what shows the card, in the look of the app', (tester) async {
      await tester.pumpWidget(
        PortalLook(
          look: ValueNotifier(const Look(dark: true)),
          builder: (context, theme) => MaterialApp(
            theme: theme,
            home: Center(child: widget),
          ),
        ),
      );
      expect(tester.takeException(), isNotNull);
      await tester.pump();
      expect(again, findsOneWidget);
      expect(Theme.of(tester.element(again)).brightness, Brightness.dark);
    });
  }

  testWidgets('of several parts, the one that cannot be painted shows the card', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Row(
          children: [
            Expanded(
              child: FaultGuard(
                child: CustomPaint(painter: _Paint(), size: const Size(10, 10)),
              ),
            ),
            const Expanded(child: FaultGuard(child: Text('right'))),
          ],
        ),
      ),
    );
    expect(tester.takeException(), isNotNull);
    await tester.pump();
    expect(find.text('right'), findsOneWidget);
    expect(again, findsOneWidget);
  });

  testWidgets('text that does not fit is no fault that takes the page away', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: FaultGuard(
          child: Center(
            child: SizedBox(width: 50, child: Row(children: [Container(width: 90)])),
          ),
        ),
      ),
    );
    expect('${tester.takeException()}', contains('overflowed'));
    await tester.pump();
    expect(again, findsNothing);
  });

  testWidgets('what stands beside no guard is shown as usual', (tester) async {
    final broken = ValueNotifier(false);
    await tester.pumpWidget(
      MaterialApp(
        home: Column(
          children: [
            const Expanded(child: FaultGuard(child: Text('guarded'))),
            Expanded(child: part('free', broken)),
          ],
        ),
      ),
    );
    broken.value = true;
    await tester.pump();
    tester.takeException();
    await tester.pump();
    expect(find.byType(ErrorWidget), findsOneWidget);
    expect(find.text('guarded'), findsOneWidget);
  });
}

class _Counter extends StatefulWidget {
  const _Counter(this.name);
  final String name;
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  var count = 0;
  @override
  Widget build(BuildContext context) =>
      TextButton(onPressed: () => setState(() => count++), child: Text('${widget.name} $count'));
}
