import 'dart:async';

typedef StreamPair = ({String video, String? audio});
typedef StreamOptions = ({List<String> video, List<String> audio});

typedef RecoverySource = ({
  StreamOptions options,
  bool Function() active,
  Future<StreamOptions?> Function() refresh,
  void Function(StreamPair pair) selected,
});

/// Select only intact URLs supplied for the current rendition. Prefer a new
/// host on standard TLS. Never transplant another CDN's signature or port.
StreamPair? alternateStreams(
  StreamPair current,
  StreamOptions options, {
  required bool fresh,
}) {
  String? pick(String old, List<String> urls) {
    final host = Uri.tryParse(old)?.host;
    String? sameHost;
    bool available = false;
    for (final value in urls) {
      final uri = Uri.tryParse(value);
      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty ||
          uri.port != 443 ||
          uri.hasFragment) {
        continue;
      }
      if (uri.host != host) return value;
      if (value != old) sameHost ??= value;
      available |= value == old;
    }
    return sameHost ?? (fresh && !available ? null : old);
  }

  final video = pick(current.video, options.video);
  final audio = current.audio;
  final sound = audio == null || audio.isEmpty
      ? audio
      : pick(audio, options.audio);
  if (video == null || (audio != null && audio.isNotEmpty && sound == null)) {
    return null;
  }
  final pair = (video: video, audio: sound);
  return pair == current ? null : pair;
}

/// One instance per opened VOD. No periodic timer during normal playback.
/// A new source, pause, seek or page transition invalidates outstanding work.
class PlaybackRecovery {
  PlaybackRecovery({
    required this.current,
    required this.options,
    required this.refresh,
    required this.eligible,
    required this.buffering,
    required this.position,
    required this.reopen,
    required this.onFailure,
    required this.isCurrent,
    this.onEvent,
  });

  StreamPair current;
  StreamOptions options;
  final Future<StreamOptions?> Function() refresh;
  final bool Function() eligible;
  final bool Function() buffering;
  final bool Function() isCurrent;
  final Duration Function() position;
  final Future<void> Function(StreamPair, Duration) reopen;
  final void Function() onFailure;
  final void Function(String)? onEvent;

  Timer? _timer;
  bool _errorPending = false;
  int _generation = 0;
  bool _disposed = false;
  bool _busy = false;
  bool _backupTried = false;
  bool _refreshed = false;
  bool _stopped = false;
  Duration _resume = Duration.zero;
  Duration? _progressStart;
  Duration? _previous;

  void cancel() {
    _generation++;
    _timer?.cancel();
    _timer = null;
    _errorPending = false;
    _busy = false;
  }

  void dispose() {
    _disposed = true;
    cancel();
  }

  void seek(Duration target) {
    cancel();
    _resume = target;
    _previous = _progressStart = null;
  }

  void progress(Duration value) {
    if (_disposed) return;
    final last = _previous;
    _previous = value;
    if (value > Duration.zero) _resume = value;
    if (!_backupTried && !_refreshed) return;
    if (last == null ||
        value < last ||
        value - last > const Duration(seconds: 3)) {
      _progressStart = value;
    }
    _progressStart ??= value;
    if (value - _progressStart! >= const Duration(seconds: 15)) {
      _backupTried = _refreshed = _stopped = false;
      _progressStart = null;
      onEvent?.call('stable');
    }
  }

  void watch({bool error = false}) {
    if (_disposed || _stopped || _busy || !isCurrent()) {
      return;
    }
    // An explicit transport failure may shorten the initial startup wait.
    // Repeated error notifications must never push the deadline back.
    if (_timer != null && (!error || _errorPending)) return;
    _timer?.cancel();
    _errorPending = error;
    final token = _generation;
    final baseline = position();
    _timer = Timer(Duration(seconds: error ? 4 : 9), () {
      _timer = null;
      _errorPending = false;
      if (!_valid(token) || !eligible()) return;
      if (position() != baseline) {
        if (buffering()) watch();
        return;
      }
      unawaited(_recover(token, baseline));
    });
  }

  bool _valid(int token) => !_disposed && token == _generation && isCurrent();

  Future<void> _recover(int token, Duration baseline) async {
    _busy = true;
    try {
      StreamPair? next;
      if (!_backupTried) {
        _backupTried = true;
        next = alternateStreams(current, options, fresh: false);
      }
      if (next == null && !_refreshed) {
        _refreshed = true;
        onEvent?.call('request');
        final updated = await refresh().timeout(const Duration(seconds: 10));
        if (!_valid(token) || !eligible() || position() != baseline) return;
        if (updated != null) {
          options = updated;
          next = alternateStreams(current, updated, fresh: true);
        }
      }
      if (next == null) {
        _stop();
        return;
      }
      if (!_valid(token) || !eligible() || position() != baseline) return;
      current = next;
      // A failed open reports zero. Retain the pre-failure playback point.
      if (baseline > Duration.zero) _resume = baseline;
      _progressStart = null;
      onEvent?.call(_refreshed ? 'fresh' : 'backup');
      await reopen(next, _resume);
    } catch (_) {
      if (_valid(token) && eligible() && position() == baseline && _refreshed) {
        _stop();
      }
    } finally {
      if (_valid(token)) {
        _busy = false;
        if (!_stopped && eligible()) watch();
      }
    }
  }

  void _stop() {
    _stopped = true;
    onEvent?.call('exhausted');
    onFailure();
  }
}
