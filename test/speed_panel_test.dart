import 'package:PiliPlus/plugin/pl_player/widgets/speed_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('all 91 speeds round-trip and anchors favor everyday rates', () {
    for (int n = 10; n <= 100; n++) {
      expect(SpeedScale.fromPosition(SpeedScale.position(n)), n);
    }
    expect(SpeedScale.position(40), .6);
    expect(SpeedScale.fromPosition(-1), 10);
    expect(SpeedScale.fromPosition(2), 100);
    expect(SpeedScale.units(1.35), 27);
  });
  for (final width in [272.0, 393.0, 824.0]) {
    testWidgets('preset, drag, bounds, reset and return at $width', (
      tester,
    ) async {
      final values = <double>[];
      int closed = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: width,
              height: 150,
              child: Align(
                alignment: Alignment.bottomRight,
                child: SpeedPanel(
                  initial: 1,
                  presets: const [.5, .75, 1, 1.25, 1.5, 1.75, 2, 3],
                  accent: Colors.amber,
                  onChange: values.add,
                  onClose: () => closed++,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('自定义'));
      await tester.pumpAndSettle();
      final track = find.byKey(const ValueKey('speed-track'));
      expect(track, findsOneWidget);
      await tester.tap(find.bySemanticsLabel('提高0.05倍'));
      await tester.pump();
      expect(values.last, 1.05);
      final gesture = await tester.startGesture(tester.getCenter(track));
      await gesture.moveBy(const Offset(45, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(300, 0));
      await tester.pump();
      expect(values.last, 5);
      expect(find.text('5.00×'), findsOneWidget);
      await gesture.moveBy(const Offset(-650, 0));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(values.last, .5);
      await tester.tap(find.text('原速'));
      await tester.pump();
      expect(values.last, 1.0);
      await tester.tap(find.bySemanticsLabel('返回常用倍速'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1.25×'));
      await tester.pump();
      expect(values.last, 1.25);
      expect(closed, 1);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('custom presets remain scrollable and do not change on open', (
    tester,
  ) async {
    final entries = List.generate(32, (i) => .5 + i * .25);
    double? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 290,
            child: SpeedPanel(
              initial: 6.25,
              presets: entries,
              accent: Colors.amber,
              onChange: (s) => selected = s,
              onClose: () {},
            ),
          ),
        ),
      ),
    );
    expect(selected, isNull);
    await tester.ensureVisible(find.text('6.25×'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('6.25×'));
    expect(selected, 6.25);
  });
}
