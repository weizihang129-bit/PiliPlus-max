import 'dart:async';

import 'package:PiliPlus/plugin/pl_player/android_vod_port.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(AndroidVodPort.resetNetwork);
  const host = 'https://upos-sz-mirrorali.bilivideo.com';
  const path = '/upgcxcode/01/2-30064.m4s?x=a%2bb&x=a%2Bb&port=:4483';
  const v = '$host:4483$path';
  const a = '$host:4483/upgcxcode/01/2-30280.m4s?sig=123';
  const pair = (video: v, audio: a);

  test('only the exact HTTPS origin and DASH extension qualify', () {
    expect(AndroidVodPort.candidate(v), '$host$path');
    for (final other in [
      null,
      '$host$path',
      '$host:4483@other.test$path',
      '$host.test:4483$path',
      '$host:4483/a.mp4',
      '$host:4483/a.m4s#fragment',
      'http://upos-sz-mirrorali.bilivideo.com:4483$path',
      'https://other.example:4483$path',
    ]) {
      expect(AndroidVodPort.candidate(other), isNull);
    }
  });

  test(
    'independent audio and video checks, preserve successful tracks exactly',
    () async {
      for (final bad in [
        {v},
        {a},
        {v, a},
        <String>{},
      ]) {
        AndroidVodPort.resetNetwork();
        final calls = <String>[];
        final next = await AndroidVodPort.resolve(
          pair,
          active: () => true,
          probe: (s) async {
            calls.add(s);
            return !bad.contains(s);
          },
        );
        expect(next.video, bad.contains(v) ? '$host$path' : v);
        expect(next.audio, bad.contains(a) ? a.replaceFirst(':4483/', '/') : a);
        expect(calls.length, 2 + bad.length);
      }
    },
  );

  test(
    'ordinary streams never trigger probes, missing audio stays absent',
    () async {
      const plain = (video: '$host$path', audio: null);
      expect(AndroidVodPort.applies(plain), isFalse);
      expect(
        await AndroidVodPort.resolve(
          plain,
          active: () => true,
          probe: (_) => fail('probe'),
        ),
        plain,
      );
    },
  );

  test('preserve originals if both ports fail, with no retry loop', () async {
    int calls = 0;
    expect(
      await AndroidVodPort.resolve(
        pair,
        active: () => true,
        probe: (_) async {
          calls++;
          return false;
        },
      ),
      pair,
    );
    expect(calls, 4);
  });

  test('page changed while waiting does not start fallback probes', () async {
    bool active = true;
    final pending = Completer<bool>();
    final urls = <String>[];
    final result = AndroidVodPort.resolve(
      pair,
      active: () => active,
      probe: (url) {
        urls.add(url);
        return pending.future;
      },
    );
    expect(urls, [v, a]);
    active = false;
    pending.complete(false);
    expect(await result, pair);
    expect(urls.length, 2);
  });
  testWidgets(
    'slow audio is hedged and the losing result cannot overwrite the winner',
    (tester) async {
      final slow = Completer<bool>();
      final calls = <String>[];
      final alt = AndroidVodPort.candidate(a)!;
      final pending = AndroidVodPort.resolve(
        pair,
        active: () => true,
        probe: (url) {
          calls.add(url);
          return url == a ? slow.future : Future.value(true);
        },
      );
      await tester.pump(const Duration(milliseconds: 149));
      expect(calls, [v, a]);
      await tester.pump(const Duration(milliseconds: 1));
      expect(calls, [v, a, alt]);
      expect(await pending, (video: v, audio: alt));
      slow.complete(true);
      await tester.pump();
      for (final reset in [false, true]) {
        if (reset) AndroidVodPort.resetNetwork();
        calls.clear();
        await AndroidVodPort.resolve(
          pair,
          active: () => true,
          probe: (url) async {
            calls.add(url);
            return true;
          },
        );
        expect(calls, [v, reset ? a : alt]);
      }
    },
  );

  testWidgets('a failed hedge still waits for the valid original', (
    tester,
  ) async {
    final slow = Completer<bool>();
    final pending = AndroidVodPort.resolve(
      (video: v, audio: null),
      active: () => true,
      probe: (url) async {
        if (url == v) return slow.future;
        throw StateError('failed');
      },
    );
    await tester.pump(const Duration(milliseconds: 200));
    slow.complete(true);
    await tester.pump();
    expect(await pending, (video: v, audio: null));
  });

  test('a late success cannot seed preferences on a new network', () async {
    final calls = <String>[];
    await AndroidVodPort.resolve(
      pair,
      active: () => true,
      probe: (url) async {
        if (url == a) AndroidVodPort.resetNetwork();
        return url != a;
      },
    );
    await AndroidVodPort.resolve(
      pair,
      active: () => true,
      probe: (url) async {
        calls.add(url);
        return true;
      },
    );
    expect(calls, [v, a]);
  });
}
