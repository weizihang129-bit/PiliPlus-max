import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Keep the poster visible through player setup, without delaying playback.
class StartupCover extends StatefulWidget {
  const StartupCover({
    super.key,
    required this.firstFrame,
    required this.builder,
    this.progress,
    this.hasPicture,
    this.guardSlowStart = false,
  });

  final bool guardSlowStart;
  final Future<void>? firstFrame;
  final WidgetBuilder builder;
  // A recycled texture or a desktop resize can signal readiness too early.
  final Stream<Duration>? progress;
  final bool Function()? hasPicture;

  @override
  State<StartupCover> createState() => _StartupCoverState();
}

class _StartupCoverState extends State<StartupCover> {
  late Timer _timeout;
  late final Timer _delay;
  StreamSubscription<Duration>? _positions;
  int _generation = 0;
  bool _slow = false;
  bool _fading = false;
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    // A slow network resume can exceed four seconds before any frame exists.
    // Retain a bounded escape for missing callbacks or a stalled decoder.
    _timeout = Timer(const Duration(seconds: 4), () {
      if (!widget.guardSlowStart || widget.hasPicture?.call() == true) {
        _hide();
        return;
      }
      _timeout = Timer(const Duration(seconds: 16), _hide);
    });
    _delay = Timer(const Duration(milliseconds: 800), () {
      setState(() => _slow = true);
    });
    _listen();
  }

  @override
  void didUpdateWidget(StartupCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_hidden && !_fading && widget.firstFrame != oldWidget.firstFrame) {
      _listen();
    }
  }

  void _listen() {
    final generation = ++_generation;
    unawaited(_positions?.cancel());
    _positions = null;
    final frame = widget.firstFrame;
    if (frame == null) return;
    bool current() => mounted && generation == _generation;
    bool ready = false;
    bool advanced = widget.progress == null;
    void check() {
      if (!current() || !ready || !advanced) return;
      _cancel();
      setState(() => _fading = true);
    }

    void failed(Object error) {
      if (current()) _hide();
    }

    _positions = widget.progress?.listen((position) {
      if (!current() || position <= Duration.zero) return;
      if (widget.hasPicture?.call() == false) return;
      advanced = true;
      check();
    }, onError: failed);
    unawaited(
      frame.then<void>((_) {
        ready = true;
        check();
      }, onError: failed),
    );
  }

  void _cancel() {
    _generation++;
    _delay.cancel();
    _timeout.cancel();
    unawaited(_positions?.cancel());
    _positions = null;
  }

  void _hide() {
    _cancel();
    setState(() => _hidden = true);
  }

  @override
  void dispose() {
    _cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_hidden) return const SizedBox.shrink();
    return AnimatedOpacity(
      opacity: _fading ? 0 : 1,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      onEnd: _hide,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.builder(context),
          if (_slow && !_fading)
            const Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black54,
                ),
                child: Padding(
                  padding: EdgeInsets.all(9),
                  child: SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                      semanticsLabel: '视频加载中',
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
