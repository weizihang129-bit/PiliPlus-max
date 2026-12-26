import 'dart:async';

import 'package:PiliPlus/pages/video/widgets/startup_cover.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const cover = ValueKey('cover');
  Widget build(Future<void>? frame, {int cid = 1}) => StartupCover(
    key: ValueKey(cid),
    firstFrame: frame,
    builder: (_) => const SizedBox(key: cover),
  );
  testWidgets(
    'cover stays through setup and disappears on the current first frame',
    (tester) async {
      final first = Completer<void>();
      final second = Completer<void>();
      await tester.pumpWidget(build(null));
      expect(find.byKey(cover), findsOneWidget);
      await tester.pumpWidget(build(first.future));
      await tester.pumpWidget(build(second.future));
      first.complete();
      await tester.pump();
      expect(find.byKey(cover), findsOneWidget);
      second.complete();
      await tester.pump();
      await tester.pump();
      expect(find.byKey(cover), findsNothing);
    },
  );
  testWidgets(
    'timeout, page disposal and decoder errors cannot leave a stuck cover',
    (tester) async {
      final stale = Completer<void>();
      await tester.pumpWidget(build(stale.future));
      await tester.pumpWidget(build(null, cid: 2));
      stale.complete();
      await tester.pump(const Duration(milliseconds: 3999));
      expect(find.byKey(cover), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byKey(cover), findsNothing);
      final error = Completer<void>();
      await tester.pumpWidget(build(error.future, cid: 3));
      error.completeError(StateError('no frame'));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(cover), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
