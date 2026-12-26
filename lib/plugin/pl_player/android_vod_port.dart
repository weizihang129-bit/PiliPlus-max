import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/plugin/pl_player/playback_recovery.dart';

/// Scope this workaround to the failing DASH origin. Preserve every byte of
/// the signed path and query, including escape case, ordering and duplicates.
abstract final class AndroidVodPort {
  static const _host = 'https://upos-sz-mirrorali.bilivideo.com';
  static const _prefix = '$_host:4483/';

  static String? candidate(String? url) {
    if (url == null || !url.startsWith(_prefix)) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.hasFragment || !uri.path.endsWith('.m4s')) {
      return null;
    }
    return '$_host/${url.substring(_prefix.length)}';
  }

  static bool applies(StreamPair pair) =>
      candidate(pair.video) != null || candidate(pair.audio) != null;

  // Track choices can differ on the same origin. Store no URLs or tokens.
  static final _clock = Stopwatch()..start();
  static final _preferUntil = <bool, Duration>{};
  static int _network = 0;

  static void resetNetwork() {
    _network++;
    _preferUntil.clear();
  }

  static Future<bool> _readRange(String url, Set<HttpClient> clients) async {
    final client = HttpClient()
      ..badCertificateCallback = null
      ..autoUncompress = false
      ..userAgent = BrowserUa.pc;
    clients.add(client);
    Future<bool> read() async {
      final request = await client.getUrl(Uri.parse(url));
      request.followRedirects = false;
      request.headers
        ..set(HttpHeaders.refererHeader, HttpString.baseUrl)
        ..set(HttpHeaders.rangeHeader, 'bytes=0-1023');
      final response = await request.close();
      if (response.statusCode != HttpStatus.partialContent ||
          response.headers
                  .value(HttpHeaders.contentRangeHeader)
                  ?.startsWith('bytes 0-') !=
              true) {
        return false;
      }
      return (await response.first).isNotEmpty;
    }

    try {
      return await read().timeout(const Duration(milliseconds: 2200));
    } catch (_) {
      return false;
    } finally {
      if (clients.remove(client)) client.close(force: true);
    }
  }

  /// Probe both tracks independently, only on the affected Android origin.
  /// A failed probe must never remove an existing media track.
  static Future<StreamPair> resolve(
    StreamPair pair, {
    required bool Function() active,
    Future<bool> Function(String)? probe,
  }) async {
    final network = _network;
    Future<String?> select(String? original, {required bool audio}) async {
      final alternate = candidate(original);
      if (original == null || alternate == null || !active()) return original;
      final preferred = (_preferUntil[audio] ?? Duration.zero) > _clock.elapsed;
      final first = preferred ? alternate : original;
      final second = preferred ? original : alternate;
      final clients = <HttpClient>{};
      final result = Completer<String>();
      var failures = 0;
      Timer? hedge;

      Future<void> attempt(String url) async {
        if (result.isCompleted) return;
        if (!active()) {
          result.complete(original);
          return;
        }
        bool ok;
        try {
          ok = await (probe?.call(url) ?? _readRange(url, clients));
        } catch (_) {
          ok = false;
        }
        if (result.isCompleted) return;
        if (!active()) {
          result.complete(original);
        } else if (ok) {
          if (network == _network) {
            if (url == original) {
              _preferUntil.remove(audio);
            } else if (!preferred) {
              _preferUntil[audio] = _clock.elapsed + const Duration(minutes: 2);
            }
          }
          result.complete(url);
        } else if (++failures == 2) {
          result.complete(original);
        } else if (hedge?.isActive == true) {
          hedge!.cancel();
          unawaited(attempt(second));
        }
      }

      // Fast paths use just one request. Never wait out a stalled TLS connect
      // before checking the other port, or pick a response solely on speed.
      hedge = Timer(
        const Duration(milliseconds: 150),
        () => unawaited(attempt(second)),
      );
      unawaited(attempt(first));
      try {
        return await result.future;
      } finally {
        hedge.cancel();
        for (final client in clients) {
          client.close(force: true);
        }
        clients.clear();
      }
    }

    final (video, audio) = await (
      select(pair.video, audio: false),
      select(pair.audio, audio: true),
    ).wait;
    return (video: video!, audio: audio);
  }
}
