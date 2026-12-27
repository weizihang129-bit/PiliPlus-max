import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Keep the commonly used 0.5–2 range on three fifths of the track.
/// Integer units avoid accumulating rounding errors in 0.05 increments.
abstract final class SpeedScale {
  static const stops = [10, 20, 30, 40, 60, 100];

  static int units(double rate) => (rate.clamp(.5, 5.0) * 20).round();

  static int fromPosition(double fraction) {
    final x = fraction.clamp(0.0, 1.0) * 5;
    final i = math.min(x.floor(), 4);
    return stops[i] + ((x - i) * (stops[i + 1] - stops[i])).round();
  }

  static double position(int units) {
    final i = stops.indexWhere((s) => s >= units, 1);
    return (i - 1 + (units - stops[i - 1]) / (stops[i] - stops[i - 1])) / 5;
  }
}

class SpeedMenuButton extends StatelessWidget {
  const SpeedMenuButton({
    super.key,
    this.menuKey,
    required this.current,
    required this.presets,
    required this.onChange,
    this.onCustom,
  });

  final GlobalKey<PopupMenuButtonState<double>>? menuKey;
  final double current;
  final List<double> presets;
  final ValueChanged<double> onChange;
  final VoidCallback? onCustom;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(color: Colors.white, fontSize: 13);
    const inset = EdgeInsets.only(left: 30);
    return PopupMenuButton<double>(
      key: menuKey,
      tooltip: '倍速',
      requestFocus: false,
      initialValue: current,
      color: Colors.black.withValues(alpha: 0.8),
      itemBuilder: (_) => [
        if (onCustom != null)
          PopupMenuItem<double>(
            height: 35,
            padding: inset,
            onTap: onCustom,
            child: const Text('自定义', style: style),
          ),
        for (final speed in presets)
          PopupMenuItem<double>(
            height: 35,
            padding: inset,
            value: speed,
            onTap: () => onChange(speed),
            child: Text('${speed}X', style: style, semanticsLabel: '$speed倍速'),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Text('${current}X', style: style, semanticsLabel: '$current倍速'),
      ),
    );
  }
}

class SpeedPanel extends StatefulWidget {
  const SpeedPanel({
    super.key,
    required this.initial,
    required this.presets,
    required this.accent,
    required this.onChange,
    required this.onClose,
    this.onBackToMenu,
  });

  final double initial;
  final List<double> presets;
  final Color accent;
  final ValueChanged<double> onChange;
  final VoidCallback onClose;
  final VoidCallback? onBackToMenu;

  @override
  State<SpeedPanel> createState() => _SpeedPanelState();
}

class _SpeedPanelState extends State<SpeedPanel> {
  bool custom = false;
  bool dragging = false;
  late int value = SpeedScale.units(widget.initial);
  late double current = widget.initial;

  void change(int units) {
    final next = units.clamp(10, 100);
    if (next / 20 == current) return;
    setState(() {
      value = next;
      current = value / 20;
    });
    widget.onChange(current);
  }

  Widget button(String label, Widget child, VoidCallback? tap, double width) =>
      SizedBox(
        width: width,
        height: 44,
        child: Semantics(
          button: true,
          label: label,
          enabled: tap != null,
          excludeSemantics: true,
          onTap: tap,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: tap,
            child: Center(
              child: Opacity(opacity: tap == null ? .4 : 1, child: child),
            ),
          ),
        ),
      );

  Widget step(int delta) => button(
    delta < 0 ? '降低0.05倍' : '提高0.05倍',
    CircleAvatar(
      radius: 12,
      backgroundColor: Colors.white12,
      child: Icon(
        delta < 0 ? Icons.remove : Icons.add,
        color: Colors.white,
        size: 17,
      ),
    ),
    value + delta < 10 || value + delta > 100
        ? null
        : () => change(value + delta),
    36,
  );

  Widget track() => LayoutBuilder(
    builder: (context, box) {
      final span = math.max(1.0, box.maxWidth - 20);
      final x = SpeedScale.position(value) * span;
      void update(double dx) =>
          change(SpeedScale.fromPosition((dx - 10) / span));
      void release() => setState(() => dragging = false);
      return Semantics(
        label: '自定义倍速',
        value: '$current倍',
        increasedValue: value == 100 ? null : '${(value + 1) / 20}倍',
        decreasedValue: value == 10 ? null : '${(value - 1) / 20}倍',
        onIncrease: value == 100 ? null : () => change(value + 1),
        onDecrease: value == 10 ? null : () => change(value - 1),
        excludeSemantics: true,
        child: GestureDetector(
          key: const ValueKey('speed-track'),
          behavior: HitTestBehavior.opaque,
          onTapUp: (e) => update(e.localPosition.dx),
          onHorizontalDragStart: (e) {
            setState(() => dragging = true);
            update(e.localPosition.dx);
          },
          onHorizontalDragUpdate: (e) => update(e.localPosition.dx),
          onHorizontalDragEnd: (_) => release(),
          onHorizontalDragCancel: release,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 10,
                right: 10,
                top: 16,
                child: Container(height: 3, color: Colors.white30),
              ),
              Positioned(
                left: 10,
                width: x,
                top: 16,
                child: Container(height: 3, color: widget.accent),
              ),
              for (int i = 0; i < 6; i++)
                Positioned(
                  left: span * i / 5,
                  width: 20,
                  top: 16,
                  child: Column(
                    children: [
                      const SizedBox.square(
                        dimension: 3,
                        child: ColoredBox(color: Colors.white54),
                      ),
                      const SizedBox(height: 5),
                      if (span >= 98 || i.isEven || i == 5)
                        Text(
                          const ['0.5', '1', '1.5', '2', '3', '5'][i],
                          style: const TextStyle(fontSize: 10),
                        ),
                    ],
                  ),
                ),
              Positioned(
                left: x + 3,
                top: 10,
                child: CircleAvatar(radius: 7, backgroundColor: widget.accent),
              ),
              if (dragging)
                Positioned(
                  bottom: 51,
                  left: (x - 18).clamp(0.0, math.max(0.0, box.maxWidth - 56)),
                  child: Container(
                    width: 56,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      '${current.toStringAsFixed(2)}×',
                      style: TextStyle(
                        color: widget.accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );

  Widget presets(double width) {
    final entries = widget.presets.where((s) => s.isFinite && s > 0).toList();
    final columns = math.max(1, ((width - 80) / 48).floor());
    final rows = entries.length > columns ? 2 : 1;
    return SizedBox(
      height: rows * 40.0,
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Wrap(
                children: [
                  for (final rate in entries)
                    SizedBox(
                      width: (width - 80) / columns,
                      height: 40,
                      child: button(
                        '$rate倍',
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '$rate×',
                            style: TextStyle(
                              color: rate == current
                                  ? widget.accent
                                  : Colors.white,
                            ),
                          ),
                        ),
                        () {
                          widget.onChange(rate);
                          widget.onClose();
                        },
                        48,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(
            height: 25,
            child: VerticalDivider(width: 8, color: Colors.white24),
          ),
          button(
            '自定义',
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.tune, size: 15, color: widget.accent),
                const SizedBox(width: 4),
                const Text('自定义'),
              ],
            ),
            () => setState(() => custom = true),
            72,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth >= 500;
      final showSlider = custom || widget.onBackToMenu != null;
      final w = math.min(
        box.maxWidth,
        showSlider ? (wide ? 360.0 : 284.0) : (wide ? 520.0 : 304.0),
      );
      return MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.1,
        child: Material(
          color: const Color(0xDC101217),
          borderRadius: BorderRadius.circular(10),
          child: DefaultTextStyle(
            style: const TextStyle(fontSize: 13, color: Colors.white),
            child: SizedBox(
              width: w,
              child: showSlider
                  ? SizedBox(
                      height: 48,
                      child: Row(
                        children: [
                          button(
                            '返回常用倍速',
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.chevron_left,
                                  size: 19,
                                  color: Colors.white,
                                ),
                                if (wide)
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text('$current×'),
                                    ),
                                  ),
                              ],
                            ),
                            widget.onBackToMenu ??
                                () => setState(() => custom = false),
                            wide ? 70 : 28,
                          ),
                          step(-1),
                          Expanded(child: track()),
                          step(1),
                          button(
                            '恢复原速',
                            const Text('原速'),
                            () => change(20),
                            42,
                          ),
                        ],
                      ),
                    )
                  : presets(w),
            ),
          ),
        ),
      );
    },
  );
}
