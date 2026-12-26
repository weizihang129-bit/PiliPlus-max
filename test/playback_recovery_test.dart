import 'dart:async';

import 'package:PiliPlus/plugin/pl_player/playback_recovery.dart';
import 'package:flutter_test/flutter_test.dart';

const v = 'https://a.example/v?sig=first';
const a = 'https://a.example/a';
const backup = 'https://b.example/v?hdnts=x%2by&sig=%2B';
const fresh = 'https://c.example/v?expires=1';
const primary = (video: v, audio: a);
const options = (video: [v, backup], audio: [a]);
const updated = (video: [fresh], audio: [a]);

class Scenario {
  bool active = true;
  bool playing = true;
  bool buffering = true;
  Duration at = const Duration(seconds: 37);
  int requests = 0;
  int failures = 0;
  final opened = <(StreamPair, Duration)>[];
  final pending = Completer<StreamOptions?>();
  late final recovery = PlaybackRecovery(
    current: primary,
    options: options,
    isCurrent: () => active,
    eligible: () => playing,
    buffering: () => buffering,
    position: () => at,
    refresh: () {
      requests++;
      return pending.future;
    },
    reopen: (pair, start) async => opened.add((pair, start)),
    onFailure: () => failures++,
  );
}

void main() {
  const wait = Duration(seconds: 9);
  test('preserve signed URL bytes and prefer TLS 443 over 4483', () {
    expect(
      alternateStreams(primary, (
        video: [v, 'https://a.example:4483/v', 'http://invalid/v', backup],
        audio: [a],
      ), fresh: false),
      (video: backup, audio: a),
    );
  });

  test(
    'never synthesize a URL, drop an audio track or replay identical pair',
    () {
      expect(
        alternateStreams(primary, (video: [v], audio: [a]), fresh: true),
        isNull,
      );
      expect(
        alternateStreams(primary, (video: [fresh], audio: []), fresh: true),
        isNull,
      );
      expect(alternateStreams((video: v, audio: null), updated, fresh: true), (
        video: fresh,
        audio: null,
      ));
      expect(
        alternateStreams(primary, (
          video: [v],
          audio: ['https://c.example/a'],
        ), fresh: false),
        (video: v, audio: 'https://c.example/a'),
      );
    },
  );

  testWidgets('normal advancing position never switches lines', (tester) async {
    final s = Scenario()..buffering = false;
    s.recovery.watch();
    s.at += wait;
    await tester.pump(wait);
    expect(s.opened, isEmpty);
    expect(s.requests, 0);
  });

  testWidgets(
    'midstream stall, duplicate signals, preserve position and cap retries',
    (tester) async {
      final s = Scenario();
      s.recovery
        ..watch()
        ..watch()
        ..watch(error: true);
      await tester.pump(wait);
      expect(s.opened.single, ((video: backup, audio: a), s.at));
      expect(s.requests, 0);
      await tester.pump(wait);
      expect(s.requests, 1);
      s.pending.complete(updated);
      await tester.pump();
      expect(s.opened.last, ((video: fresh, audio: a), s.at));
      await tester.pump(wait);
      s.recovery.watch();
      await tester.pump(const Duration(minutes: 1));
      expect(s.failures, 1);
      expect(s.requests, 1);
      expect(s.opened.length, 2);
    },
  );

  testWidgets('pause, seek, dispose and stale page block queued retries', (
    tester,
  ) async {
    for (final op in ['pause', 'seek', 'leave', 'dispose']) {
      final s = Scenario();
      s.recovery.watch(error: true);
      switch (op) {
        case 'pause':
          s.playing = false;
        case 'seek':
          s.recovery.seek(const Duration(seconds: 73));
        case 'leave':
          s.active = false;
        case 'dispose':
          s.recovery.dispose();
      }
      await tester.pump(wait);
      expect(s.opened, isEmpty, reason: op);
    }
  });

  testWidgets(
    'late response cannot overwrite a new episode, seek, pause or resumed playback',
    (tester) async {
      for (final op in ['pause', 'seek', 'leave', 'progress']) {
        final s = Scenario();
        s.recovery.watch();
        await tester.pump(wait);
        await tester.pump(wait);
        switch (op) {
          case 'pause':
            s.recovery.cancel();
          case 'seek':
            s.recovery.seek(const Duration(seconds: 81));
          case 'leave':
            s.active = false;
          case 'progress':
            s.at += const Duration(seconds: 1);
        }
        s.pending.complete(updated);
        await tester.pump();
        expect(s.opened.length, 1, reason: op);
        expect(s.failures, 0);
        s.recovery.dispose();
      }
    },
  );

  testWidgets('timeout is finite, response after timeout is ignored', (
    tester,
  ) async {
    final s = Scenario();
    s.recovery.watch();
    await tester.pump(wait);
    await tester.pump(wait);
    await tester.pump(const Duration(seconds: 11));
    s.pending.complete(updated);
    await tester.pump();
    expect(s.failures, 1);
    expect(s.opened.length, 1);
  });

  testWidgets('an explicit error shortens the wait only once', (tester) async {
    final s = Scenario();
    s.recovery.watch();
    s.recovery.watch(error: true);
    await tester.pump(const Duration(seconds: 3));
    s.recovery.watch(error: true);
    await tester.pump(const Duration(seconds: 1));
    expect(s.opened.length, 1);
    s.recovery.dispose();
  });

  testWidgets('sustained progress restores the budget for a new outage', (
    tester,
  ) async {
    final s = Scenario();
    s.recovery.watch();
    await tester.pump(wait);
    s.buffering = false;
    for (int i = 0; i < 18; i++) {
      s.at += const Duration(seconds: 1);
      s.recovery.progress(s.at);
      await tester.pump(const Duration(seconds: 1));
    }
    s.buffering = true;
    s.recovery.watch();
    await tester.pump(wait);
    expect(s.opened.length, 2);
    expect(s.opened.last.$2, s.at);
    expect(s.requests, 0);
    s.recovery.dispose();
  });

  testWidgets('a failed backup cannot reset the next attempt to zero', (
    tester,
  ) async {
    final s = Scenario();
    final start = s.at;
    s.recovery.watch();
    await tester.pump(wait);
    s.at = Duration.zero;
    s.recovery.progress(s.at);
    await tester.pump(wait);
    await tester.pump(wait);
    s.pending.complete(updated);
    await tester.pump();
    expect(s.opened.last.$2, start);
    expect(s.opened.last.$1.video, fresh);
    s.recovery.dispose();
  });

  testWidgets('zero at reopen keeps the last known seek target', (
    tester,
  ) async {
    final s = Scenario()..at = Duration.zero;
    s.recovery
      ..seek(const Duration(seconds: 80))
      ..watch(error: true);
    await tester.pump(const Duration(seconds: 4));
    expect(s.opened.single.$2.inSeconds, 80);
    s.recovery.dispose();
  });
}
