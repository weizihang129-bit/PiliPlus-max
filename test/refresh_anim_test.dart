import 'package:PiliPlus/common/widgets/flutter/refresh_anim.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('refresh anim styles paint all phases without exceptions', (
    tester,
  ) async {
    final cases = <(int, RefreshAnimPhase, double, double)>[
      for (int s = 1; s <= 9; s++) ...[
        (s, RefreshAnimPhase.pull, 0.65, 0.0),
        (s, RefreshAnimPhase.hold, 1.0, 0.0),
        (s, RefreshAnimPhase.refresh, 1.0, 0.0),
        (s, RefreshAnimPhase.done, 1.0, 0.42),
      ],
    ];
    for (final (style, phase, p, d) in cases) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 49,
                height: 49,
                child: RefreshAnimView(
                  style: style,
                  phase: phase,
                  progress: p,
                  doneP: d,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        tester.takeException(),
        isNull,
        reason: 'style=$style phase=$phase',
      );
    }
    await tester.pumpWidget(const SizedBox());
  });
}
