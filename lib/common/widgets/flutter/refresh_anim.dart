import 'dart:math' as math;
import 'dart:typed_data' show Float64List;
import 'dart:ui' as ui;

import 'package:PiliPlus/models/common/refresh_anim_style.dart';
import 'package:PiliPlus/models/theme_skin.dart';
import 'package:PiliPlus/utils/theme_skin_utils.dart';
import 'package:material_ui/material_ui.dart';

part 'refresh_anim_styles.dart';
part 'refresh_anim_styles2.dart';
part 'refresh_anim_skin.dart';

/// 下拉刷新动画的阶段（与 [RefreshAnimView] 配合）
enum RefreshAnimPhase { pull, hold, refresh, done }

const double _tau = math.pi * 2;

double _cl(double x, double a, double b) => x < a ? a : (x > b ? b : x);

double _pow(double x, num e) => math.pow(x, e).toDouble();

double _easeOutCubic(double x) => 1 - _pow(1 - x, 3);

double _easeOutBack(double x) {
  const double c1 = 1.70158;
  const double c3 = c1 + 1;
  return 1 + c3 * _pow(x - 1, 3) + c1 * _pow(x - 1, 2);
}

// ---------------- 颜色解析（缓存） ----------------
final Map<String, Color> _colorCache = <String, Color>{};

Color _c(String s) {
  final cached = _colorCache[s];
  if (cached != null) return cached;
  final col = _parseColor(s);
  _colorCache[s] = col;
  return col;
}

Color _parseColor(String s) {
  final v = s.trim();
  if (v.startsWith('#')) {
    var h = v.substring(1);
    if (h.length == 3) {
      h = '${h[0]}${h[0]}${h[1]}${h[1]}${h[2]}${h[2]}';
    }
    if (h.length == 6) h = 'ff$h';
    return Color(int.tryParse(h, radix: 16) ?? 0xFFFFFFFF);
  }
  if (v.startsWith('rgb')) {
    final int open = v.indexOf('(');
    final int close = v.lastIndexOf(')');
    if (open > 0 && close > open) {
      final parts = v.substring(open + 1, close).split(',');
      if (parts.length >= 3) {
        final r = int.tryParse(parts[0].trim()) ?? 0;
        final g = int.tryParse(parts[1].trim()) ?? 0;
        final b = int.tryParse(parts[2].trim()) ?? 0;
        final a = parts.length >= 4
            ? (double.tryParse(parts[3].trim()) ?? 1.0)
            : 1.0;
        return Color.fromARGB((_cl(a, 0, 1) * 255).round(), r, g, b);
      }
    }
  }
  return const Color(0xFF000000);
}

// ---------------- 渐变描述 ----------------
class _Grad {
  _Grad.linear(double ax, double ay, double bx, double by)
    : kind = 0,
      x0 = ax,
      y0 = ay,
      x1 = bx,
      y1 = by,
      r0 = 0,
      r1 = 0,
      rot = 0;
  _Grad.radial(double ax, double ay, double ar0, double bx, double by, double br1)
    : kind = 1,
      x0 = ax,
      y0 = ay,
      r0 = ar0,
      x1 = bx,
      y1 = by,
      r1 = br1,
      rot = 0;
  _Grad.conic(double a)
    : kind = 2,
      x0 = 0,
      y0 = 0,
      x1 = 0,
      y1 = 0,
      r0 = 0,
      r1 = 0,
      rot = a;

  final int kind;
  final double x0, y0, r0, x1, y1, r1, rot;
  final List<double> stops = <double>[];
  final List<Color> colors = <Color>[];

  void addColorStop(double s, String color) {
    stops.add(_cl(s, 0, 1));
    colors.add(_c(color));
  }
}

// ---------------- Canvas 2D 风格封装 ----------------
class _CvState {
  const _CvState(
    this.fill,
    this.stroke,
    this.lineWidth,
    this.lineCap,
    this.lineJoin,
    this.blur,
    this.glowColor,
    this.ga,
    this.dash,
  );
  final Object fill;
  final Object stroke;
  final double lineWidth;
  final StrokeCap lineCap;
  final StrokeJoin lineJoin;
  final double blur;
  final Color glowColor;
  final double ga;
  final List<double> dash;
}

/// 把网页预览里用到的 Canvas 2D 子集映射到 Flutter Canvas，
/// 各款式绘制函数可以近乎逐行照搬原型。
class _Cv {
  _Cv(this.c);

  final Canvas c;

  double ga = 1;
  Object fillStyle = const Color(0xFF000000);
  Object strokeStyle = const Color(0xFF000000);
  double lineWidth = 1;
  StrokeCap lineCap = StrokeCap.butt;
  StrokeJoin lineJoin = StrokeJoin.miter;
  double blur = 0;
  Color glowColor = const Color(0x00000000);
  List<double> dash = const <double>[];
  Path path = Path();
  final List<_CvState> _stack = <_CvState>[];

  void save() {
    _stack.add(
      _CvState(fillStyle, strokeStyle, lineWidth, lineCap, lineJoin, blur, glowColor,
          ga, dash),
    );
    c.save();
  }

  void restore() {
    c.restore();
    if (_stack.isEmpty) return;
    final s = _stack.removeLast();
    fillStyle = s.fill;
    strokeStyle = s.stroke;
    lineWidth = s.lineWidth;
    lineCap = s.lineCap;
    lineJoin = s.lineJoin;
    blur = s.blur;
    glowColor = s.glowColor;
    ga = s.ga;
    dash = s.dash;
  }

  void translate(double x, double y) => c.translate(x, y);
  void rotate(double radians) => c.rotate(radians);
  void scale(double sx, [double? sy]) => c.scale(sx, sy ?? sx);

  void beginPath() => path = Path();
  void moveTo(double x, double y) => path.moveTo(x, y);
  void lineTo(double x, double y) => path.lineTo(x, y);
  void quadraticCurveTo(double cx, double cy, double x, double y) =>
      path.quadraticBezierTo(cx, cy, x, y);
  void bezierCurveTo(
    double c1x,
    double c1y,
    double c2x,
    double c2y,
    double x,
    double y,
  ) => path.cubicTo(c1x, c1y, c2x, c2y, x, y);
  void closePath() => path.close();

  void arc(
    double x,
    double y,
    double r,
    double start,
    double end, {
    bool anticlockwise = false,
  }) {
    double sw = end - start;
    if (anticlockwise) {
      if (sw > 0) sw -= _tau * (sw / _tau).ceil();
    } else {
      if (sw < 0) sw += _tau * ((-sw) / _tau).ceil();
    }
    path.arcTo(Rect.fromCircle(center: Offset(x, y), radius: r), start, sw, false);
  }

  void ellipse(
    double x,
    double y,
    double rx,
    double ry,
    double rot, [
    double start = 0,
    double end = _tau,
  ]) {
    final p = Path()
      ..addOval(Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2));
    final double cs = math.cos(rot);
    final double sn = math.sin(rot);
    final m = Float64List.fromList(<double>[
      cs, sn, 0, 0, //
      -sn, cs, 0, 0, //
      0, 0, 1, 0, //
      x, y, 0, 1, //
    ]);
    path.addPath(p.transform(m), Offset.zero);
  }

  void fillRect(double x, double y, double w, double h) {
    path = Path()..addRect(Rect.fromLTWH(x, y, w, h));
    _emit(fillStyle, isStroke: false);
  }

  void fill() {
    _emit(fillStyle, isStroke: false);
  }

  void stroke() {
    _emit(strokeStyle, isStroke: true);
  }

  /// 先画柔光晕（只用 glowColor 的模糊副本），再画清晰的实体；
  /// 对应网页预览里 Canvas 2D 的 shadowColor / shadowBlur：
  /// 阴影在外发光，本体保持锐利。此前把 blur 直接加在本体上导致整体发虚发淡。
  void _emit(Object style, {required bool isStroke}) {
    if (blur > 0 && glowColor.a > 0) {
      final halo = Paint()
        ..isAntiAlias = true
        ..color = glowColor.withValues(alpha: _cl(glowColor.a * ga, 0, 1));
      if (isStroke) {
        halo
          ..style = PaintingStyle.stroke
          ..strokeWidth = lineWidth
          ..strokeCap = lineCap
          ..strokeJoin = lineJoin;
      }
      halo.maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, blur * 0.5);
      _drawPath(path, halo);
    }
    _drawPath(path, _paint(style, isStroke: isStroke));
  }

  void _drawPath(Path p, Paint paint) {
    if (dash.isEmpty) {
      c.drawPath(p, paint);
      return;
    }
    final pat = dash;
    final n = pat.length;
    for (final metric in p.computeMetrics()) {
      double d = 0;
      int i = 0;
      while (d < metric.length) {
        final onLen = pat[(i * 2) % n];
        final offLen = pat[(i * 2 + 1) % n];
        if (onLen > 0) {
          final end = math.min(d + onLen, metric.length);
          if (end > d) {
            c.drawPath(metric.extractPath(d, end), paint);
          }
        }
        if (onLen + offLen <= 0) break;
        d += onLen + offLen;
        i++;
      }
    }
  }

  void clip() {
    c.clipPath(path);
  }

  void setLineDash(List<double> v) => dash = v;

  void glow(String color, double b) {
    glowColor = _c(color);
    blur = b;
  }

  void noGlow() {
    glowColor = const Color(0x00000000);
    blur = 0;
  }

  Paint _paint(Object style, {required bool isStroke}) {
    final p = Paint()..isAntiAlias = true;
    if (style is _Grad) {
      p.shader = _shader(style);
    } else if (style is Color) {
      p.color = style.withValues(alpha: _cl(style.a * ga, 0, 1));
    }
    if (isStroke) {
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = lineWidth
        ..strokeCap = lineCap
        ..strokeJoin = lineJoin;
    }
    return p;
  }

  ui.Shader _shader(_Grad g) {
    final cols = <Color>[
      for (final col in g.colors) col.withValues(alpha: _cl(col.a * ga, 0, 1)),
    ];
    final stops = g.stops.length == cols.length ? g.stops : null;
    switch (g.kind) {
      case 0:
        return ui.Gradient.linear(
          Offset(g.x0, g.y0),
          Offset(g.x1, g.y1),
          cols,
          stops,
        );
      case 1:
        // 同心圆直接用普通径向渐变；Flutter 的 focal 分支要求两圆心不同时为零点
        if (g.x0 == g.x1 && g.y0 == g.y1) {
          return ui.Gradient.radial(
            Offset(g.x1, g.y1),
            g.r1,
            cols,
            stops,
          );
        }
        return ui.Gradient.radial(
          Offset(g.x1, g.y1),
          g.r1,
          cols,
          stops,
          ui.TileMode.clamp,
          null,
          Offset(g.x0, g.y0),
          g.r0,
        );
      default:
        return ui.Gradient.sweep(
          Offset.zero,
          cols,
          stops,
          ui.TileMode.clamp,
          g.rot + math.pi / 2,
          g.rot + math.pi / 2 + _tau,
        );
    }
  }
}

/// 绘制时的状态快照（对应预览脚本里的 st）
class _St {
  const _St(this.phase, this.progress, this.doneP, this.refreshT);
  final RefreshAnimPhase phase;
  final double progress;
  final double doneP;
  final double refreshT;

  bool get isHold => phase == RefreshAnimPhase.hold;
  bool get isRefresh => phase == RefreshAnimPhase.refresh;
  bool get isDone => phase == RefreshAnimPhase.done;
  bool get isArmed =>
      phase == RefreshAnimPhase.hold ||
      phase == RefreshAnimPhase.refresh ||
      phase == RefreshAnimPhase.done;
}

/// 单独渲染某一款动画的组件（下拉刷新指示器与设置页预览共用）。
/// 自带时钟，负责 armed / refresh / done 阶段的动效计时。
class RefreshAnimView extends StatefulWidget {
  const RefreshAnimView({
    super.key,
    required this.style,
    required this.phase,
    required this.progress,
    this.doneP = 0,
  });

  /// 1..9，对应 [RefreshAnimStyle] 下标
  final int style;
  final RefreshAnimPhase phase;
  final double progress;
  final double doneP;

  @override
  State<RefreshAnimView> createState() => _RefreshAnimViewState();
}

class _RefreshAnimViewState extends State<RefreshAnimView>
    with SingleTickerProviderStateMixin {
  static const double _clockSpan = 3600000.0;

  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(hours: 1),
  )..repeat();

  double _refreshStart = 0;
  RefreshAnimPhase? _lastPhase;

  double get _nowMs => _clock.value * _clockSpan;

  @override
  void initState() {
    super.initState();
    _lastPhase = widget.phase;
    if (widget.phase == RefreshAnimPhase.refresh) {
      _refreshStart = _nowMs;
    }
  }

  @override
  void didUpdateWidget(covariant RefreshAnimView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.phase != _lastPhase) {
      if (widget.phase == RefreshAnimPhase.refresh) {
        _refreshStart = _nowMs;
      } else if (widget.phase == RefreshAnimPhase.pull) {
        // 重新开始一轮（预览循环/取消后再次下拉）
        _refreshStart = _nowMs;
      }
      _lastPhase = widget.phase;
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _clock,
      builder: (context, _) {
        final now = _nowMs;
        final double rt =
            (widget.phase == RefreshAnimPhase.refresh ||
                widget.phase == RefreshAnimPhase.done)
            ? now - _refreshStart
            : 0.0;
        return CustomPaint(
          painter: RefreshAnimPainter(
            style: widget.style,
            phase: widget.phase,
            progress: widget.progress,
            doneP: widget.doneP,
            refreshT: rt < 0 ? 0 : rt,
            now: now,
          ),
        );
      },
    );
  }
}

class RefreshAnimPainter extends CustomPainter {
  const RefreshAnimPainter({
    required this.style,
    required this.phase,
    required this.progress,
    required this.doneP,
    required this.refreshT,
    required this.now,
  });

  final int style;
  final RefreshAnimPhase phase;
  final double progress;
  final double doneP;
  final double refreshT;
  final double now;

  @override
  void paint(Canvas canvas, Size size) {
    final double s = size.shortestSide / 49.0;
    if (s <= 0.001 || style <= 0) return;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2);
    if (style == RefreshAnimStyle.skinLinked) {
      // 主题装扮接管：按当前皮肤配置绘制专属母题；皮肤已切走则安静退出
      final skin = ThemeSkinUtils.current;
      if (skin == null) {
        canvas.restore();
        return;
      }
      try {
        _paintSkinRefresh(
          canvas,
          size,
          s,
          phase,
          progress,
          doneP,
          refreshT,
          now,
          _skinSpec(skin),
        );
      } finally {
        canvas.restore();
      }
      return;
    }
    // 深色玻璃圆托：动画多为亮色霓虹/光晕，浮在浅色页面或浅色视频封面上会被吃掉，
    // 加一层深色圆底后在任何内容上都保持清晰，也与原版白色圆盘指示器占位一致。
    final double badgeA = phase == RefreshAnimPhase.pull
        ? _easeOutCubic(_cl(progress / 0.28, 0, 1))
        : 1.0;
    if (badgeA > 0.004) {
      final double rr = size.shortestSide / 2 - 0.6;
      final sh = Paint()
        ..color = Color.fromARGB((0.34 * 255 * badgeA).round(), 0, 0, 0)
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 3.4);
      canvas.drawCircle(const Offset(0, 1.6), rr - 0.8, sh);
      final bg = Paint()
        ..shader = ui.Gradient.radial(
          Offset(0, -rr * 0.35),
          rr * 1.35,
          <Color>[
            Color.fromARGB((242 * badgeA).round(), 0x24, 0x2D, 0x3C),
            Color.fromARGB((248 * badgeA).round(), 0x0B, 0x0F, 0x16),
          ],
          const <double>[0, 1],
        );
      canvas.drawCircle(Offset.zero, rr, bg);
      final rim = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = Color.fromARGB((46 * badgeA).round(), 255, 255, 255);
      canvas.drawCircle(Offset.zero, rr - 0.45, rim);
    }
    canvas.scale(s, s);
    final cv = _Cv(canvas);
    final st = _St(phase, _cl(progress, 0, 1), _cl(doneP, 0, 1), refreshT);
    try {
      switch (style) {
        case 1:
          _drawMagic(cv, st, now);
        case 2:
          _drawSakura(cv, st, now);
        case 3:
          _drawNeon(cv, st, now);
        case 4:
          _drawMeow(cv, st, now);
        case 5:
          _drawWater(cv, st, now);
        case 6:
          _drawFireworks(cv, st, now);
        case 7:
          _drawPixelTv(cv, st, now);
        case 8:
          _drawGalaxy(cv, st, now);
        case 9:
          _drawMechaCore(cv, st, now);
      }
    } finally {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant RefreshAnimPainter oldDelegate) =>
      oldDelegate.style != style ||
      oldDelegate.phase != phase ||
      oldDelegate.progress != progress ||
      oldDelegate.doneP != doneP ||
      oldDelegate.refreshT != refreshT ||
      oldDelegate.now != now;
}
