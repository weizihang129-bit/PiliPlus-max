import 'dart:async';

import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/pages/video/widgets/startup_cover.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const cover = ValueKey('cover');
  Widget build(
    Future<void>? frame, {
    int cid = 1,
    bool android = false,
    Stream<Duration>? progress,
  }) => MaterialApp(
    home: StartupCover(
      key: ValueKey(cid),
      guardSlowStart: android,
      firstFrame: frame,
      progress: progress,
      builder: (_) => const SizedBox(key: cover),
    ),
  );
  testWidgets('slow Android resume covers the gap until a late frame', (
    t,
  ) async {
    final frame = Completer<void>();
    await t.pumpWidget(build(frame.future, android: true));
    await t.pump(const Duration(seconds: 10));
    expect(find.byKey(cover), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    frame.complete();
    await t.pumpAndSettle();
    expect(find.byKey(cover), findsNothing);
  });

  testWidgets('missing Android frame still has a bounded fallback', (t) async {
    await t.pumpWidget(build(null, android: true));
    await t.pump(const Duration(seconds: 4));
    await t.pump(const Duration(seconds: 16));
    expect(find.byKey(cover), findsNothing);
  });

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
      await tester.idle();
      await tester.pump();
      final fade = find.ancestor(
        of: find.byKey(cover),
        matching: find.byType(AnimatedOpacity),
      );
      expect(tester.widget<AnimatedOpacity>(fade).opacity, 0);
      expect(
        tester.widget<AnimatedOpacity>(fade).duration,
        const Duration(milliseconds: 120),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.byKey(cover), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 60));
      final transition = find.descendant(
        of: fade,
        matching: find.byType(FadeTransition),
      );
      expect(tester.widget<FadeTransition>(transition).opacity.value, 0);
      // Flutter completes the simulation on the first tick past its duration.
      await tester.pump(const Duration(microseconds: 1));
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
  testWidgets('fast frame cancels the delayed indicator even during fade', (
    tester,
  ) async {
    final frame = Completer<void>();
    await tester.pumpWidget(build(frame.future));
    await tester.pump(const Duration(milliseconds: 790));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    frame.complete();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byKey(cover), findsNothing);
  });

  testWidgets(
    'desktop waits for rendered size and advancing non-buffered playback',
    (tester) async {
      final progress = StreamController<Duration>.broadcast();
      final frame = Completer<void>();
      var picture = false;
      await tester.pumpWidget(
        MaterialApp(
          home: StartupCover(
            firstFrame: frame.future,
            progress: progress.stream,
            hasPicture: () => picture,
            builder: (_) => const SizedBox(key: cover),
          ),
        ),
      );
      frame.complete();
      await tester.pump(const Duration(milliseconds: 799));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      progress.add(const Duration(seconds: 5));
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      picture = true;
      progress.add(Duration.zero);
      await tester.pump();
      expect(find.byKey(cover), findsOneWidget);
      progress.add(const Duration(milliseconds: 100));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(progress.hasListener, isFalse);
      expect(find.byKey(cover), findsNothing);
      await progress.close();
    },
  );

  testWidgets('switching clips detaches stale progress and resets the wait', (
    tester,
  ) async {
    final old = StreamController<Duration>.broadcast();
    await tester.pumpWidget(build(Future.value(), progress: old.stream));
    await tester.pump(const Duration(milliseconds: 750));
    await tester.pumpWidget(build(null, cid: 2));
    old.add(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(old.hasListener, isFalse);
    expect(find.byKey(cover), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await old.close();
  });

  test('never skip the quality wait if the preferred format is missing', () {
    VideoItem track(int id) => VideoItem(
      id: id,
      quality: VideoQuality.fromCode(id),
      baseUrl: 'https://test.invalid/v.m4s',
      codecs: 'avc1',
    );
    final model = PlayUrlModel(
      dash: Dash(video: [track(80), track(32)]),
      supportFormats: [
        FormatItem(quality: 80),
        FormatItem(quality: 64),
        FormatItem(quality: 32),
      ],
      acceptQuality: [80, 64, 32],
    );
    expect(model.missingVideoQualityBelowHighest, 64);
    expect(model.canStartWithoutSupplement(64), isFalse);
    expect(model.canStartWithoutSupplement(null), isFalse);
    expect(model.canStartWithoutSupplement(80), isTrue);
    expect(model.canStartWithoutSupplement(32), isTrue);
    model.dash!.video!.first.baseUrl = null;
    expect(model.canStartWithoutSupplement(80), isFalse);
    model.dash = null;
    expect(model.canStartWithoutSupplement(80), isFalse);
  });
}
