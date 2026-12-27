import 'package:PiliPlus/plugin/pl_player/widgets/speed_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('竖屏单列菜单首行自定义，微调后返回原菜单，预设顺序不变', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final menu = GlobalKey<PopupMenuButtonState<double>>();
    const presets = [.25, .5, .75, 1.0, 1.25, 1.5, 1.75, 2.0, 3.0];
    final rates = <double>[];
    bool editing = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, refresh) => SizedBox(
              height: 210,
              child: Stack(
                alignment: Alignment.bottomRight,
                children: [
                  SpeedMenuButton(
                    menuKey: menu,
                    current: rates.lastOrNull ?? 1,
                    presets: presets,
                    onChange: rates.add,
                    onCustom: () => refresh(() => editing = true),
                  ),
                  if (editing)
                    SpeedPanel(
                      initial: 1,
                      presets: presets,
                      accent: Colors.blue,
                      onChange: rates.add,
                      onClose: () => refresh(() => editing = false),
                      onBackToMenu: () {
                        refresh(() => editing = false);
                        menu.currentState!.showButtonMenu();
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final track = find.byKey(const ValueKey('speed-track'));
    await tester.tap(find.text('1.0X'));
    await tester.pumpAndSettle();
    expect(track, findsNothing);
    final rows = find.byType(PopupMenuItem<double>);
    expect(rows, findsNWidgets(presets.length + 1));
    expect(
      find.descendant(of: rows.first, matching: find.text('自定义')),
      findsOneWidget,
    );
    final first = tester.getRect(rows.first);
    for (int i = 0; i < presets.length; i++) {
      final row = rows.at(i + 1);
      expect(tester.widget<PopupMenuItem<double>>(row).value, presets[i]);
      expect(tester.getRect(row).left, first.left);
      expect(
        tester.getRect(row).top,
        greaterThan(tester.getRect(rows.at(i)).top),
      );
    }
    await tester.tap(find.text('自定义'));
    await tester.pumpAndSettle();
    expect(rows, findsNothing);
    expect(track, findsOneWidget);
    expect(rates, isEmpty);
    await tester.tap(find.bySemanticsLabel('提高0.05倍'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('返回常用倍速'));
    await tester.pumpAndSettle();
    expect(track, findsNothing);
    expect(rows, findsNWidgets(presets.length + 1));
    await tester.tap(find.text('1.25X'));
    await tester.pumpAndSettle();
    expect(rates, [1.05, 1.25]);
    expect(rows, findsNothing);
    expect(tester.takeException(), isNull);
  });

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
