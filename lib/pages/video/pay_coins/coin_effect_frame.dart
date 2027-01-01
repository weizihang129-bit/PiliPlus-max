import 'dart:math' show min;

import 'package:flutter/widgets.dart';

/// Keep the effect centred on the coin selector without changing its hit area.
class CoinEffectFrame extends StatelessWidget {
  const CoinEffectFrame({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, box) {
          final width = min(box.maxWidth, 425.0);
          return OverflowBox(
            minWidth: width,
            maxWidth: width,
            minHeight: 0,
            maxHeight: double.infinity,
            child: child,
          );
        },
      ),
    );
  }
}
