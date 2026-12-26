import 'dart:async';

import 'package:flutter/widgets.dart';

/// Bound the wait even if the player never attaches or the decoder fails.
/// A late frame from a disposed controller must not dismiss the next cover.
class StartupCover extends StatefulWidget {
  const StartupCover({
    super.key,
    required this.firstFrame,
    required this.builder,
  });

  final Future<void>? firstFrame;
  final WidgetBuilder builder;

  @override
  State<StartupCover> createState() => _StartupCoverState();
}

class _StartupCoverState extends State<StartupCover> {
  Timer? _timeout;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _timeout = Timer(const Duration(seconds: 4), _hide);
    _listen();
  }

  @override
  void didUpdateWidget(StartupCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_timeout != null && widget.firstFrame != oldWidget.firstFrame) {
      _listen();
    }
  }

  void _listen() {
    final generation = ++_generation;
    void finish() {
      if (mounted && generation == _generation) _hide();
    }

    unawaited(
      widget.firstFrame?.then<void>(
        (_) => finish(),
        onError: (Object _) => finish(),
      ),
    );
  }

  void _hide() {
    if (_timeout == null) return;
    _timeout!.cancel();
    setState(() => _timeout = null);
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _timeout == null ? const SizedBox.shrink() : widget.builder(context);
}
