part of 'refresh_anim.dart';

// ignore_for_file: cascade_invocations

// ============================================================
// 主题装扮接管：按皮肤 refresh 配置绘制专属下拉刷新
// ============================================================

/// 主题装扮接管下拉刷新时的绘制配置（来自 skin.json 的 refresh 字段）。
class _SkinRefreshSpec {
  const _SkinRefreshSpec({
    required this.motif,
    required this.accent,
    required this.accent2,
    required this.soft,
    required this.dark,
  });

  final String motif;
  final Color accent;
  final Color accent2;
  final Color soft;
  final bool dark;
}

_SkinRefreshSpec _skinSpec(ThemeSkin skin) {
  final map = skin.refresh ?? const <String, dynamic>{};
  Color pick(String key, Color fallback) {
    final v = map[key];
    return v is String ? parseSkinColor(v, fallback: fallback) : fallback;
  }

  return _SkinRefreshSpec(
    motif: map['motif'] is String ? map['motif'] as String : '',
    accent: pick('accent', skin.tailSelected),
    accent2: pick('accent2', skin.tail),
    soft: pick('soft', skin.cardColor),
    dark: skin.isDark,
  );
}

/// 单次绘制共享的上下文（配色 + 进度 + 时钟）。
class _SkinCtx {
  const _SkinCtx({
    required this.spec,
    required this.baseA,
    required this.appear,
    required this.spinT,
    required this.idleT,
    required this.rot,
  });

  final _SkinRefreshSpec spec;

  /// 完成阶段的整体淡出系数（0..1）
  final double baseA;

  /// 下拉时的出现程度
  final double appear;

  /// 刷新阶段耗时（秒），非刷新阶段恒为 0
  final double spinT;

  /// 全局时钟（秒），驱动气泡/闪烁等常驻小动效
  final double idleT;

  /// 母题的旋转角（弧度）
  final double rot;

  Color get accent => spec.accent;
  Color get accent2 => spec.accent2;
  Color get soft => spec.soft;
}

Paint _sp(Color color, double alpha) => Paint()
  ..isAntiAlias = true
  ..color = color.withValues(alpha: _cl(alpha, 0, 1));

Paint _st(
  Color color,
  double alpha,
  double width, {
  StrokeCap cap = StrokeCap.round,
}) => Paint()
  ..isAntiAlias = true
  ..style = PaintingStyle.stroke
  ..strokeCap = cap
  ..strokeJoin = StrokeJoin.round
  ..strokeWidth = width
  ..color = color.withValues(alpha: _cl(alpha, 0, 1));

Path _skinStar4(double r, {double inner = 0.32}) {
  final p = Path();
  for (int i = 0; i < 8; i++) {
    final double a = -math.pi / 2 + i * math.pi / 4;
    final double rr = i.isOdd ? r * inner : r;
    final Offset o = Offset(math.cos(a) * rr, math.sin(a) * rr);
    if (i == 0) {
      p.moveTo(o.dx, o.dy);
    } else {
      p.lineTo(o.dx, o.dy);
    }
  }
  p.close();
  return p;
}

Path _heartPath2(double s) => Path()
  ..moveTo(0, s * 0.55)
  ..cubicTo(-s * 1.05, -s * 0.12, -s * 0.62, -s * 0.95, 0, -s * 0.32)
  ..cubicTo(s * 0.62, -s * 0.95, s * 1.05, -s * 0.12, 0, s * 0.55)
  ..close();

/// 入口：绘制皮肤专属下拉刷新（圆托 + 进度环 + 母题）。
///
/// 调用前外层已 save + translate 到中心；本函数内部再做一次 save/restore，
/// 负责完成阶段的放大淡出与绘制缩放。
void _paintSkinRefresh(
  Canvas canvas,
  Size size,
  double s,
  RefreshAnimPhase phase,
  double progress,
  double doneP,
  double refreshT,
  double now,
  _SkinRefreshSpec spec,
) {
  final double p = _cl(progress, 0, 1);
  final double dp = _cl(doneP, 0, 1);
  final bool isDone = phase == RefreshAnimPhase.done;
  final double doneAlpha = isDone ? 1 - dp : 1.0;
  final double badgeA =
      (phase == RefreshAnimPhase.pull
          ? _easeOutCubic(_cl(p / 0.28, 0, 1))
          : 1.0) *
      doneAlpha;
  if (badgeA <= 0.004) return;
  final double doneScale = isDone ? 1 + 0.07 * dp : 1.0;

  canvas.save();
  try {
    canvas.scale(doneScale, doneScale);

    // ---- 圆托：浅色=乳白玻璃 + 强调色细环；深色=深色玻璃 + 强调色环 ----
    final double rr = size.shortestSide / 2 - 0.6;
    canvas.drawCircle(
      const Offset(0, 1.6),
      rr - 0.8,
      Paint()
        ..color = Colors.black.withValues(
          alpha: (spec.dark ? 0.4 : 0.2) * badgeA,
        )
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 3.4),
    );
    if (spec.dark) {
      final Color top = Color.lerp(
        const Color(0xFF1A2030),
        spec.accent2,
        0.26,
      )!;
      final Color bottom = Color.lerp(
        const Color(0xFF0B0F17),
        spec.accent2,
        0.08,
      )!;
      canvas.drawCircle(
        Offset.zero,
        rr,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(0, -rr * 0.35),
            rr * 1.35,
            <Color>[
              top.withValues(alpha: 0.97 * badgeA),
              bottom.withValues(alpha: 0.98 * badgeA),
            ],
            const <double>[0, 1],
          ),
      );
      canvas.drawCircle(
        Offset.zero,
        rr - 0.45,
        _st(spec.accent, 0.62 * badgeA, 1.2),
      );
    } else {
      final Color c0 = Color.lerp(Colors.white, spec.soft, 0.18)!;
      final Color c1 = Color.lerp(Colors.white, spec.soft, 0.46)!;
      canvas.drawCircle(
        Offset.zero,
        rr,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, -rr),
            Offset(0, rr),
            <Color>[
              c0.withValues(alpha: 0.97 * badgeA),
              c1.withValues(alpha: 0.97 * badgeA),
            ],
          ),
      );
      canvas.drawCircle(
        Offset.zero,
        rr - 0.45,
        _st(Colors.white, 0.85 * badgeA, 0.9),
      );
      canvas.drawCircle(
        Offset.zero,
        rr - 1.2,
        _st(spec.accent, 0.42 * badgeA, 1.1),
      );
    }

    // ---- 母题（49 单位坐标空间，中心为原点） ----
    canvas.scale(s, s);
    final double spinT =
        (phase == RefreshAnimPhase.refresh || phase == RefreshAnimPhase.done)
        ? refreshT / 1000
        : 0.0;
    final double rot = spinT > 0
        ? 0.5 + spinT * 1.9
        : _pow(p, 2) * 1.2;
    final ctx = _SkinCtx(
      spec: spec,
      baseA: doneAlpha,
      appear: _easeOutCubic(_cl(p / 0.32, 0, 1)),
      spinT: spinT,
      idleT: now / 1000,
      rot: rot,
    );
    final st = _St(phase, p, dp, refreshT);
    _drawSkinRing(canvas, st, ctx);
    switch (spec.motif) {
      case 'snow_moon':
        _drawSnowMoon(canvas, st, ctx);
      case 'soda':
        _drawSoda(canvas, st, ctx);
      case 'snowflake':
        _drawSnowflake(canvas, st, ctx);
      case 'neko_sun':
        _drawNekoSun(canvas, st, ctx);
      case 'peach':
        _drawPeach(canvas, st, ctx);
      case 'citrus_wave':
        _drawCitrusWave(canvas, st, ctx);
      case 'magic':
        _drawMagicSkin(canvas, st, ctx);
      case 'crimson_moon':
        _drawCrimsonMoon(canvas, st, ctx);
      case 'butterfly':
        _drawButterfly(canvas, st, ctx);
      case 'feather':
        _drawFeather(canvas, st, ctx);
      case 'melon':
        _drawMelon(canvas, st, ctx);
      case 'paw':
        _drawPaw(canvas, st, ctx);
      default:
        _drawSkinFallback(canvas, st, ctx);
    }
  } finally {
    canvas.restore();
  }
}

/// 公共进度环：下拉蓄力 / 刷新旋转双弧 / 完成收尾。
void _drawSkinRing(Canvas canvas, _St st, _SkinCtx ctx) {
  const double r = 19.4;
  final double p = st.progress;
  final double base = ctx.baseA * ctx.appear;
  canvas.drawCircle(
    Offset.zero,
    r,
    _st(ctx.accent, base * 0.16, 1.6, cap: StrokeCap.butt),
  );
  if (p <= 0.002 && !st.isArmed) return;
  final rect = Rect.fromCircle(center: Offset.zero, radius: r);
  if (st.isRefresh || (st.isDone && st.doneP < 1)) {
    final double spin = ctx.spinT * 4.4;
    final double arcLen = _tau * (0.40 + 0.09 * math.sin(ctx.spinT * 5.4));
    canvas.drawArc(
      rect,
      spin,
      arcLen,
      false,
      _st(ctx.accent, ctx.baseA * 0.95, 2.1),
    );
    canvas.drawArc(
      rect,
      -spin * 1.3 - _tau * 0.18,
      _tau * 0.2,
      false,
      _st(ctx.accent2, ctx.baseA * 0.8, 1.5),
    );
  } else if (!st.isDone) {
    final double sweep = _tau * _cl(p, 0, 1) * 0.98;
    if (sweep > 0.03) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        sweep,
        false,
        _st(ctx.accent, base * 0.95, 2.1),
      );
    }
  }
}

/// 未知母题兜底：主题色心形 + 轻呼吸。
void _drawSkinFallback(Canvas canvas, _St st, _SkinCtx ctx) {
  final double a = ctx.baseA * ctx.appear;
  if (a <= 0.002) return;
  final double pulse = 1 + 0.06 * math.sin(ctx.idleT * 4.0);
  canvas.save();
  canvas.scale(pulse, pulse);
  canvas.drawPath(
    _heartPath2(13.0),
    Paint()
      ..isAntiAlias = true
      ..shader = ui.Gradient.linear(
        const Offset(-8, -10),
        const Offset(8, 10),
        <Color>[
          ctx.accent2.withValues(alpha: a),
          ctx.accent.withValues(alpha: a),
        ],
      ),
  );
  canvas.drawPath(_heartPath2(4.6), _sp(Colors.white, a * 0.3));
  canvas.restore();
}

// ---------- 1. 星夜雪町：金色新月 + 六颗四角雪星 ----------
void _drawSnowMoon(Canvas canvas, _St st, _SkinCtx ctx) {
  final double a = ctx.baseA * ctx.appear;
  if (a <= 0.002) return;
  final double t = ctx.idleT;
  final double breathe = 1 + 0.04 * math.sin(t * 2.6);
  canvas.drawCircle(
    Offset.zero,
    16.5,
    Paint()
      ..shader = ui.Gradient.radial(
        Offset.zero,
        16.5,
        <Color>[
          ctx.accent.withValues(alpha: 0.18 * a),
          ctx.accent.withValues(alpha: 0),
        ],
      ),
  );
  final double starRot = ctx.rot * 0.55;
  for (int i = 0; i < 6; i++) {
    final double ang = starRot + i * _tau / 6;
    final double tw = 0.5 + 0.5 * math.sin(t * 3.1 + i * 1.9);
    final Offset pos = Offset(math.cos(ang) * 14.6, math.sin(ang) * 14.6);
    final double size = (i.isEven ? 3.0 : 2.2) * (0.8 + 0.3 * tw);
    canvas.save();
    canvas.translate(pos.dx, pos.dy);
    canvas.rotate(ang + math.pi / 2);
    canvas.drawPath(
      _skinStar4(size * breathe),
      _sp(i % 3 == 0 ? ctx.soft : ctx.accent2, a * (0.45 + 0.5 * tw)),
    );
    canvas.restore();
  }
  final moon = Path.combine(
    PathOperation.difference,
    Path()
      ..addOval(
        Rect.fromCircle(center: const Offset(-1.3, -0.4), radius: 11.0),
      ),
    Path()
      ..addOval(Rect.fromCircle(center: const Offset(4.2, -3.6), radius: 9.4)),
  );
  canvas.drawPath(
    moon,
    Paint()
      ..isAntiAlias = true
      ..shader = ui.Gradient.linear(
        const Offset(-10, -10),
        const Offset(7, 10),
        <Color>[
          Color.lerp(ctx.accent, Colors.white, 0.35)!.withValues(alpha: a),
          ctx.accent.withValues(alpha: a),
        ],
      ),
  );
  canvas.drawCircle(
    const Offset(-6.2, 3.8),
    1.0,
    _sp(Color.lerp(ctx.accent, Colors.black, 0.18)!, a * 0.3),
  );
  canvas.drawCircle(const Offset(-8.2, -2.0), 0.85, _sp(ctx.soft, a * 0.5));
}

// ---------- 2. 薄荷汽水：薄荷叶 + 上升气泡 ----------
void _drawSoda(Canvas canvas, _St st, _SkinCtx ctx) {
  final double a = ctx.baseA * ctx.appear;
  if (a <= 0.002) return;
  final double t = ctx.idleT;
  const xs = <double>[-11.6, 11.2, -8.6, 12.4, -12.4, 9.0];
  for (int i = 0; i < xs.length; i++) {
    final double ph = (t * 0.42 + i * 0.29) % 1.0;
    final double y = 12.5 - ph * 26;
    final double r = 1.1 + (i % 3) * 0.55;
    final double fade = math.sin(ph * math.pi);
    final Offset pos = Offset(xs[i] + math.sin(t * 2.1 + i) * 1.3, y);
    canvas.drawCircle(pos, r, _sp(ctx.accent2, a * (0.28 + 0.3 * fade)));
    canvas.drawCircle(pos, r, _st(ctx.accent, a * (0.35 + 0.45 * fade), 0.85));
    canvas.drawCircle(
      pos + Offset(-r * 0.3, -r * 0.3),
      r * 0.25,
      _sp(ctx.soft, a * (0.5 + 0.4 * fade)),
    );
  }
  canvas.save();
  canvas.rotate(-0.32 + 0.1 * math.sin(t * 1.7));
  final leaf = Path()
    ..moveTo(0, 12.2)
    ..quadraticBezierTo(-11.4, 4.6, 0.4, -12.6)
    ..quadraticBezierTo(11.0, 4.6, 0, 12.2)
    ..close();
  canvas.drawPath(
    leaf,
    Paint()
      ..isAntiAlias = true
      ..shader = ui.Gradient.linear(
        const Offset(-8, 10),
        const Offset(6, -12),
        <Color>[
          ctx.accent.withValues(alpha: a),
          ctx.accent2.withValues(alpha: a),
        ],
      ),
  );
  final mid = Path()
    ..moveTo(0, 10.4)
    ..quadraticBezierTo(0.9, 0, 0.2, -10.6);
  canvas.drawPath(mid, _st(ctx.soft, a * 0.85, 1.0));
  for (int i = 0; i < 3; i++) {
    final double y0 = 5.6 - i * 4.4;
    final double w = 4.4 - i * 0.8;
    canvas.drawPath(
      Path()
        ..moveTo(0.2, y0)
        ..quadraticBezierTo(-w * 0.6, y0 - 0.6, -w, y0 - 2.6),
      _st(ctx.soft, a * 0.55, 0.8),
    );
    canvas.drawPath(
      Path()
        ..moveTo(0.2, y0)
        ..quadraticBezierTo(w * 0.6, y0 - 0.6, w, y0 - 2.6),
      _st(ctx.soft, a * 0.55, 0.8),
    );
  }
  canvas.drawPath(
    Path()
      ..moveTo(-1.0, 7.4)
      ..quadraticBezierTo(-4.8, 2.0, -2.6, -5.6),
    _st(ctx.soft, a * 0.45, 1.3),
  );
  canvas.restore();
}

// ---------- 3. 初雪白蓝：六出雪晶 ----------
void _drawSnowflake(Canvas canvas, _St st, _SkinCtx ctx) {
  final double a = ctx.baseA * ctx.appear;
  if (a <= 0.002) return;
  final double breathe = 1 + 0.035 * math.sin(ctx.idleT * 3.0);
  canvas.drawCircle(
    Offset.zero,
    16.8,
    Paint()
      ..shader = ui.Gradient.radial(
        Offset.zero,
        16.8,
        <Color>[
          ctx.accent2.withValues(alpha: 0.22 * a),
          ctx.accent2.withValues(alpha: 0),
        ],
      ),
  );
  final mainPaint = _st(ctx.accent, a * 0.95, 2.0);
  final branchPaint = _st(ctx.accent2, a * 0.95, 1.5);
  canvas.save();
  canvas.rotate(ctx.rot * 1.1);
  canvas.scale(breathe, breathe);
  for (int i = 0; i < 6; i++) {
    canvas.save();
    canvas.rotate(i * _tau / 6);
    canvas.drawLine(const Offset(0, -1.5), const Offset(0, -13.8), mainPaint);
    for (final int side in const <int>[1, -1]) {
      const double sin60 = 0.8660254;
      const double cos60 = 0.5;
      canvas.drawLine(
        const Offset(0, -6.6),
        Offset(side * sin60 * 4.2, -6.6 - cos60 * 4.2),
        branchPaint,
      );
      canvas.drawLine(
        const Offset(0, -10.0),
        Offset(side * sin60 * 2.6, -10.0 - cos60 * 2.6),
        branchPaint,
      );
    }
    canvas.drawCircle(const Offset(0, -13.8), 1.1, _sp(ctx.accent, a));
    canvas.restore();
  }
  final hex = Path();
  for (int i = 0; i < 6; i++) {
    final double ang = -math.pi / 2 + i * _tau / 6;
    final Offset o = Offset(math.cos(ang) * 3.0, math.sin(ang) * 3.0);
    if (i == 0) {
      hex.moveTo(o.dx, o.dy);
    } else {
      hex.lineTo(o.dx, o.dy);
    }
  }
  hex.close();
  canvas.drawPath(hex, _sp(ctx.accent, a * 0.95));
  canvas.drawCircle(Offset.zero, 1.35, _sp(ctx.soft, a));
  canvas.restore();
}

// ---------- 4. 暖阳猫耳：暖阳圆脸 + 猫耳 ----------
void _drawNekoSun(Canvas canvas, _St st, _SkinCtx ctx) {
  final double a = ctx.baseA * ctx.appear;
  if (a <= 0.002) return;
  final double t = ctx.idleT;
  final double pulse = st.isArmed ? 0.5 + 0.5 * math.sin(t * 4.6) : 0.0;
  // 外圈光线（顶部留给猫耳）
  final double rayRot = ctx.rot * 0.8;
  for (int i = 0; i < 12; i++) {
    final double ang = rayRot + i * _tau / 12;
    if (math.sin(ang) < -0.62) continue;
    final double r1 = 14.2 + (i.isEven ? 1.5 : 0.6) + 0.6 * pulse;
    final Offset d = Offset(math.cos(ang), math.sin(ang));
    canvas.drawLine(
      d * 12.4,
      d * r1,
      _st(ctx.accent, a * (0.55 + 0.3 * pulse), 1.7),
    );
  }
  final ink = Color.lerp(ctx.accent, const Color(0xFF3A1E08), 0.72)!;
  Path ear(double sgn) => Path()
    ..moveTo(sgn * 10.2, -3.0)
    ..lineTo(sgn * 8.8, -13.8)
    ..lineTo(sgn * 2.4, -8.8)
    ..close();
  canvas.drawPath(ear(-1), _sp(ctx.accent, a));
  canvas.drawPath(ear(1), _sp(ctx.accent, a));
  canvas.drawPath(
    Path()
      ..moveTo(-8.0, -5.0)
      ..lineTo(-7.9, -11.0)
      ..lineTo(-4.6, -8.2)
      ..close(),
    _sp(ctx.accent2, a * 0.9),
  );
  canvas.drawPath(
    Path()
      ..moveTo(8.0, -5.0)
      ..lineTo(7.9, -11.0)
      ..lineTo(4.6, -8.2)
      ..close(),
    _sp(ctx.accent2, a * 0.9),
  );
  // 暖阳圆脸
  canvas.drawCircle(
    const Offset(0, 0.8),
    10.2,
    Paint()
      ..isAntiAlias = true
      ..shader = ui.Gradient.radial(
        const Offset(-3.0, -2.6),
        13.5,
        <Color>[
          Color.lerp(ctx.accent, Colors.white, 0.3)!.withValues(alpha: a),
          ctx.accent.withValues(alpha: a),
        ],
      ),
  );
  // 眯眼笑
  final eye = _st(ink, a * 0.9, 1.6);
  canvas.drawArc(
    Rect.fromCircle(center: const Offset(-4.1, 0.6), radius: 1.85),
    math.pi * 1.08,
    math.pi * 0.84,
    false,
    eye,
  );
  canvas.drawArc(
    Rect.fromCircle(center: const Offset(4.1, 0.6), radius: 1.85),
    math.pi * 1.08,
    math.pi * 0.84,
    false,
    eye,
  );
  // 腮红
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(-6.4, 3.6), width: 3.2, height: 1.9),
    _sp(ctx.accent2, a * 0.72),
  );
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(6.4, 3.6), width: 3.2, height: 1.9),
    _sp(ctx.accent2, a * 0.72),
  );
  // 鼻子 + 嘴
  canvas.drawPath(
    Path()
      ..moveTo(-1.1, 2.7)
      ..lineTo(1.1, 2.7)
      ..lineTo(0, 3.9)
      ..close(),
    _sp(ink, a * 0.85),
  );
  final mouth = _st(ink, a * 0.8, 1.1);
  canvas.drawArc(
    Rect.fromCircle(center: const Offset(-1.05, 4.1), radius: 1.05),
    -0.1,
    math.pi * 0.62,
    false,
    mouth,
  );
  canvas.drawArc(
    Rect.fromCircle(center: const Offset(1.05, 4.1), radius: 1.05),
    math.pi * 0.48,
    math.pi * 0.62,
    false,
    mouth,
  );
  // 胡须
  final whisker = _st(ink, a * 0.5, 0.9);
  for (final int sgn in const <int>[-1, 1]) {
    canvas.drawLine(Offset(sgn * 8.2, 2.2), Offset(sgn * 12.6, 1.4), whisker);
    canvas.drawLine(Offset(sgn * 8.0, 4.2), Offset(sgn * 12.2, 5.0), whisker);
  }
}

// ---------- 5. 晚霞蜜桃：蜜桃 + 晚霞弧 ----------
void _drawPeach(Canvas canvas, _St st, _SkinCtx ctx) {
  final double a = ctx.baseA * ctx.appear;
  if (a <= 0.002) return;
  // 晚霞弧
  final double arcRot = ctx.rot * 0.7;
  final r1 = Rect.fromCircle(center: Offset.zero, radius: 15.2);
  canvas.drawArc(r1, arcRot, 1.15, false, _st(ctx.accent2, a * 0.9, 2.0));
  canvas.drawArc(
    r1,
    arcRot + math.pi,
    0.9,
    false,
    _st(ctx.accent, a * 0.6, 1.6),
  );
  canvas.drawArc(
    Rect.fromCircle(center: Offset.zero, radius: 16.6),
    arcRot + 2.2,
    0.55,
    false,
    _st(ctx.accent2, a * 0.45, 1.2),
  );
  // 蜜桃本体（三圆并合）
  final body = Path.combine(
    PathOperation.union,
    Path()
      ..addOval(
        Rect.fromCircle(center: const Offset(-3.5, -1.6), radius: 7.9),
      ),
    Path()
      ..addOval(Rect.fromCircle(center: const Offset(3.5, -1.6), radius: 7.9)),
  );
  final body2 = Path.combine(
    PathOperation.union,
    body,
    Path()..addOval(Rect.fromCircle(center: const Offset(0, 3.9), radius: 8.0)),
  );
  canvas.drawPath(
    body2,
    Paint()
      ..isAntiAlias = true
      ..shader = ui.Gradient.radial(
        const Offset(-3.4, -4.2),
        17.5,
        <Color>[
          ctx.accent2.withValues(alpha: a),
          ctx.accent.withValues(alpha: a),
        ],
        const <double>[0.1, 1.0],
      ),
  );
  // 桃沟
  canvas.drawPath(
    Path()
      ..moveTo(0, -8.6)
      ..quadraticBezierTo(-1.4, -3.2, 0.2, 3.0),
    _st(
      Color.lerp(ctx.accent, const Color(0xFF6E1F3C), 0.45)!,
      a * 0.5,
      1.15,
    ),
  );
  // 高光
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(-5.6, -3.6), width: 4.6, height: 2.6),
    _sp(ctx.soft, a * 0.55),
  );
  // 叶子
  canvas.save();
  canvas.translate(1.2, -9.2);
  canvas.rotate(0.5);
  canvas.drawPath(
    Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(2.2, -4.2, 7.0, -4.6)
      ..quadraticBezierTo(5.6, 0.2, 0, 0)
      ..close(),
    _sp(ctx.accent2, a * 0.95),
  );
  canvas.drawLine(
    const Offset(0.6, -0.4),
    const Offset(5.4, -3.6),
    _st(ctx.soft, a * 0.6, 0.8),
  );
  canvas.restore();
}

// ---------- 6. 海风青橙：橙片 + 海浪线 ----------
void _drawCitrusWave(Canvas canvas, _St st, _SkinCtx ctx) {
  final double a = ctx.baseA * ctx.appear;
  if (a <= 0.002) return;
  final double t = ctx.idleT;
  Path wave(double y, double amp, double phase) {
    final p = Path();
    for (double x = -15.0; x <= 15.0; x += 0.75) {
      final double yy = y + math.sin(x * 0.46 + phase) * amp;
      if (x == -15.0) {
        p.moveTo(x, yy);
      } else {
        p.lineTo(x, yy);
      }
    }
    return p;
  }

  canvas.drawPath(
    wave(12.4, 1.15, t * 2.1),
    _st(ctx.accent, a * 0.42, 1.5),
  );
  canvas.drawPath(
    wave(10.2, 1.15, t * 2.1 + 1.7),
    _st(ctx.accent2, a * 0.9, 1.8),
  );
  // 橙片
  canvas.save();
  canvas.translate(0, -1.6);
  canvas.rotate(ctx.rot * 0.42 + math.sin(t * 1.3) * 0.08);
  canvas.drawCircle(
    Offset.zero,
    10.7,
    _st(ctx.accent, a * 0.95, 2.3, cap: StrokeCap.butt),
  );
  canvas.drawCircle(Offset.zero, 9.2, _sp(ctx.soft, a * 0.96));
  for (int i = 0; i < 6; i++) {
    final double a0 = i * _tau / 6 + 0.11;
    final double a1 = (i + 1) * _tau / 6 - 0.11;
    final wedge = Path()
      ..moveTo(0, 0)
      ..arcTo(
        Rect.fromCircle(center: Offset.zero, radius: 8.3),
        a0,
        a1 - a0,
        false,
      )
      ..close();
    canvas.drawPath(
      wedge,
      Paint()
        ..isAntiAlias = true
        ..shader = ui.Gradient.radial(
          const Offset(-2.4, -2.8),
          9.5,
          <Color>[
            Color.lerp(
              ctx.accent,
              Colors.white,
              0.22,
            )!.withValues(alpha: a * 0.95),
            ctx.accent.withValues(alpha: a * 0.95),
          ],
        ),
    );
  }
  canvas.drawCircle(Offset.zero, 1.15, _sp(ctx.soft, a));
  canvas.drawArc(
    Rect.fromCircle(center: Offset.zero, radius: 8.6),
    -2.4,
    0.9,
    false,
    _st(ctx.soft, a * 0.6, 1.0),
  );
  canvas.restore();
}

// ---------- 7. 紫夜奇谭：双层魔法环 + 六芒星 ----------
void _drawMagicSkin(Canvas canvas, _St st, _SkinCtx ctx) {
  final double a = ctx.baseA * ctx.appear;
  if (a <= 0.002) return;
  final double t = ctx.idleT;
  canvas.drawCircle(
    Offset.zero,
    12.5,
    Paint()
      ..shader = ui.Gradient.radial(
        Offset.zero,
        12.5,
        <Color>[
          ctx.accent.withValues(alpha: 0.38 * a),
          ctx.accent.withValues(alpha: 0),
        ],
      ),
  );
  final double outerRot = ctx.rot * 0.85;
  for (int i = 0; i < 12; i++) {
    final double s0 = outerRot + i * _tau / 12;
    canvas.drawArc(
      Rect.fromCircle(center: Offset.zero, radius: 15.4),
      s0,
      _tau / 12 * 0.46,
      false,
      _st(ctx.accent, a * 0.85, 1.35, cap: StrokeCap.butt),
    );
  }
  canvas.drawCircle(
    Offset.zero,
    12.4,
    _st(ctx.accent2, a * 0.7, 1.15, cap: StrokeCap.butt),
  );
  canvas.save();
  canvas.rotate(ctx.rot * 0.55);
  final hexPaint = _st(ctx.accent, a * 0.92, 1.35);
  for (int k = 0; k < 2; k++) {
    final p = Path();
    for (int i = 0; i < 3; i++) {
      final double ang = -math.pi / 2 + k * math.pi / 3 + i * _tau / 3;
      final Offset o = Offset(math.cos(ang) * 11.6, math.sin(ang) * 11.6);
      if (i == 0) {
        p.moveTo(o.dx, o.dy);
      } else {
        p.lineTo(o.dx, o.dy);
      }
    }
    p.close();
    canvas.drawPath(p, hexPaint);
  }
  for (int i = 0; i < 6; i++) {
    final double ang = -math.pi / 2 + i * _tau / 6;
    canvas.drawCircle(
      Offset(math.cos(ang) * 11.6, math.sin(ang) * 11.6),
      1.25,
      _sp(ctx.accent2, a * 0.95),
    );
  }
  canvas.restore();
  final double tw = st.isArmed ? 0.5 + 0.5 * math.sin(t * 5.0) : 0.0;
  final double starR = 4.2 * (0.86 + 0.2 * tw);
  canvas.drawPath(_skinStar4(starR), _sp(ctx.soft, a));
  canvas.drawPath(_skinStar4(starR * 0.55), _sp(ctx.accent, a));
  canvas.drawCircle(Offset.zero, 1.1, _sp(ctx.soft, a));
}

// ---------- 8. 墨夜绯月：绯红月轮 + 墨滴绕轨 ----------
void _drawCrimsonMoon(Canvas canvas, _St st, _SkinCtx ctx) {
  final double a = ctx.baseA * ctx.appear;
  if (a <= 0.002) return;
  canvas.drawCircle(
    Offset.zero,
    16.8,
    Paint()
      ..shader = ui.Gradient.radial(
        Offset.zero,
        16.8,
        <Color>[
          ctx.accent.withValues(alpha: 0.2 * a),
          ctx.accent.withValues(alpha: 0),
        ],
      ),
  );
  canvas.drawCircle(Offset.zero, 14.5, _st(ctx.accent2, a * 0.4, 1.0));
  final double orbit = ctx.rot * 0.9;
  for (int i = 0; i < 3; i++) {
    final double ang = orbit + i * _tau / 3;
    final Offset pos = Offset(math.cos(ang) * 14.5, math.sin(ang) * 14.5);
    final Color col = switch (i) {
      0 => ctx.accent2,
      1 => ctx.soft,
      _ => ctx.accent,
    };
    canvas.save();
    canvas.translate(pos.dx, pos.dy);
    canvas.rotate(ang + math.pi / 2);
    canvas.drawPath(
      Path()
        ..moveTo(0, -2.7)
        ..quadraticBezierTo(2.1, 0.2, 0, 2.0)
        ..quadraticBezierTo(-2.1, 0.2, 0, -2.7)
        ..close(),
      _sp(col, a * 0.95),
    );
    canvas.restore();
  }
  final moon = Path.combine(
    PathOperation.difference,
    Path()
      ..addOval(
        Rect.fromCircle(center: const Offset(-1.2, -0.4), radius: 10.8),
      ),
    Path()
      ..addOval(Rect.fromCircle(center: const Offset(4.4, -3.2), radius: 9.2)),
  );
  canvas.drawPath(
    moon,
    Paint()
      ..isAntiAlias = true
      ..shader = ui.Gradient.linear(
        const Offset(-10, -8),
        const Offset(6, 9),
        <Color>[
          Color.lerp(ctx.accent, Colors.white, 0.28)!.withValues(alpha: a),
          Color.lerp(
            ctx.accent,
            const Color(0xFF3A0A18),
            0.35,
          )!.withValues(alpha: a),
        ],
      ),
  );
  canvas.drawArc(
    Rect.fromCircle(center: const Offset(-1.2, -0.4), radius: 8.6),
    1.9,
    1.2,
    false,
    _st(ctx.soft, a * 0.55, 1.1),
  );
}

// ---------- 9. 绯白双生：红白蝶翼 ----------
void _drawButterfly(Canvas canvas, _St st, _SkinCtx ctx) {
  final double a = ctx.baseA * ctx.appear;
  if (a <= 0.002) return;
  final double t = ctx.idleT;
  final double flap = st.isArmed
      ? 0.62 + 0.38 * (0.5 + 0.5 * math.cos(t * 5.2))
      : 0.55 + 0.45 * ctx.appear;
  final Color ink = Color.lerp(ctx.accent, const Color(0xFF2A0A12), 0.62)!;

  void drawWings({required bool left}) {
    canvas.save();
    canvas.scale(left ? -flap : flap, 1);
    final upper = Path()
      ..moveTo(0.6, -1.2)
      ..cubicTo(4.2, -11.0, 13.4, -10.8, 13.0, -3.6)
      ..cubicTo(12.6, 1.2, 5.2, 2.2, 0.6, 0.4)
      ..close();
    final lower = Path()
      ..moveTo(0.6, 0.8)
      ..cubicTo(7.4, 1.6, 11.6, 5.4, 9.0, 9.8)
      ..cubicTo(6.0, 12.6, 1.8, 8.0, 0.6, 3.4)
      ..close();
    if (left) {
      final Paint grad = Paint()
        ..isAntiAlias = true
        ..shader = ui.Gradient.linear(
          const Offset(2, -9),
          const Offset(12, 8),
          <Color>[
            Color.lerp(ctx.accent, Colors.white, 0.18)!.withValues(alpha: a),
            ctx.accent.withValues(alpha: a),
          ],
        );
      canvas.drawPath(upper, grad);
      canvas.drawPath(lower, grad);
      canvas.drawPath(upper, _st(ink, a * 0.35, 0.9));
      canvas.drawPath(lower, _st(ink, a * 0.35, 0.9));
      canvas.drawCircle(const Offset(8.2, -5.4), 1.7, _sp(ctx.soft, a * 0.85));
      canvas.drawCircle(const Offset(5.0, 6.0), 1.25, _sp(ctx.soft, a * 0.8));
    } else {
      final Paint grad = Paint()
        ..isAntiAlias = true
        ..shader = ui.Gradient.linear(
          const Offset(2, -9),
          const Offset(12, 8),
          <Color>[
            Colors.white.withValues(alpha: a),
            ctx.soft.withValues(alpha: a),
          ],
        );
      canvas.drawPath(upper, grad);
      canvas.drawPath(lower, grad);
      canvas.drawPath(upper, _st(ctx.accent, a * 0.85, 1.05));
      canvas.drawPath(lower, _st(ctx.accent, a * 0.85, 1.05));
      canvas.drawCircle(
        const Offset(8.2, -5.4),
        1.7,
        _sp(ctx.accent, a * 0.75),
      );
      canvas.drawCircle(const Offset(5.0, 6.0), 1.25, _sp(ctx.accent, a * 0.68));
    }
    canvas.restore();
  }

  drawWings(left: true);
  drawWings(left: false);
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(0, 1.4), width: 2.1, height: 10.6),
    _sp(ink, a * 0.95),
  );
  canvas.drawCircle(const Offset(0, -4.6), 1.45, _sp(ink, a * 0.95));
  final antenna = _st(ink, a * 0.8, 0.95);
  canvas.drawPath(
    Path()
      ..moveTo(-0.4, -5.6)
      ..quadraticBezierTo(-2.4, -8.8, -4.8, -9.6),
    antenna,
  );
  canvas.drawPath(
    Path()
      ..moveTo(0.4, -5.6)
      ..quadraticBezierTo(2.4, -8.8, 4.8, -9.6),
    antenna,
  );
  canvas.drawCircle(const Offset(-4.8, -9.6), 0.8, _sp(ink, a * 0.85));
  canvas.drawCircle(const Offset(4.8, -9.6), 0.8, _sp(ink, a * 0.85));
}

// ---------- 10. 霞光梦境：流光羽 + 飞花 ----------
void _drawFeather(Canvas canvas, _St st, _SkinCtx ctx) {
  final double a = ctx.baseA * ctx.appear;
  if (a <= 0.002) return;
  final double t = ctx.idleT;
  final double orbit = ctx.rot * 0.7;
  for (int i = 0; i < 4; i++) {
    final double ang = orbit + i * _tau / 4;
    final Offset pos = Offset(math.cos(ang) * 14.8, math.sin(ang) * 14.8);
    final double tw = 0.5 + 0.5 * math.sin(t * 3.2 + i * 1.6);
    final double sz = 2.0 + 0.9 * tw;
    canvas.save();
    canvas.translate(pos.dx, pos.dy);
    canvas.rotate(ang + t * 0.8);
    canvas.drawPath(
      _skinStar4(sz, inner: 0.38),
      _sp(i.isEven ? ctx.accent2 : ctx.soft, a * (0.55 + 0.4 * tw)),
    );
    canvas.restore();
  }
  canvas.save();
  canvas.rotate(-0.32 + math.sin(t * 1.5) * 0.1);
  final vane = Path()
    ..moveTo(0, 12.0)
    ..cubicTo(-7.8, 6.2, -8.8, -5.6, 0.6, -13.2)
    ..cubicTo(8.2, -5.4, 7.4, 6.0, 0, 12.0)
    ..close();
  canvas.drawPath(
    vane,
    Paint()
      ..isAntiAlias = true
      ..shader = ui.Gradient.linear(
        const Offset(-4, 10),
        const Offset(3, -13),
        <Color>[
          ctx.accent.withValues(alpha: a * 0.95),
          ctx.soft.withValues(alpha: a * 0.95),
          ctx.accent2.withValues(alpha: a * 0.95),
        ],
        const <double>[0.0, 0.52, 1.0],
      ),
  );
  final barb = _st(Colors.white, a * 0.42, 0.9);
  for (int i = 0; i < 5; i++) {
    final double y0 = 7.2 - i * 3.6;
    final double span = 4.2 - i * 0.45;
    canvas.drawLine(Offset(0.2, y0), Offset(-span, y0 - 3.2), barb);
    canvas.drawLine(Offset(0.2, y0), Offset(span + 0.4, y0 - 3.2), barb);
  }
  final shaft = Path()
    ..moveTo(0.4, 13.4)
    ..quadraticBezierTo(0.9, 0.0, 0.6, -12.6);
  canvas.drawPath(shaft, _st(Colors.white, a * 0.9, 1.15));
  canvas.drawPath(shaft, _st(ctx.accent, a * 0.35, 2.0));
  canvas.restore();
}

// ---------- 11. 仲夏果味：西瓜片 + 气泡 ----------
void _drawMelon(Canvas canvas, _St st, _SkinCtx ctx) {
  final double a = ctx.baseA * ctx.appear;
  if (a <= 0.002) return;
  final double t = ctx.idleT;
  for (int i = 0; i < 5; i++) {
    final double ang = ctx.rot * 0.6 + i * _tau / 5 + 0.4;
    final double ph = (t * 0.35 + i * 0.21) % 1.0;
    final double rad = 12.8 + 1.6 * math.sin(t * 1.9 + i);
    final Offset pos = Offset(math.cos(ang) * rad, math.sin(ang) * rad);
    final double r = 1.2 + (i % 2) * 0.7;
    canvas.drawCircle(
      pos,
      r,
      _sp(ctx.soft, a * (0.35 + 0.3 * math.sin(ph * math.pi))),
    );
    canvas.drawCircle(pos, r, _st(ctx.accent2, a * 0.75, 0.85));
  }
  canvas.save();
  canvas.translate(0, -1.8);
  canvas.rotate(math.sin(t * 1.4) * 0.07);
  Path semi(double r) {
    final p = Path()..moveTo(r, 0);
    p.arcTo(Rect.fromCircle(center: Offset.zero, radius: r), 0, math.pi, false);
    p.close();
    return p;
  }

  canvas.drawPath(semi(13.0), _sp(ctx.accent2, a));
  canvas.drawPath(semi(12.1), _sp(Color.lerp(Colors.white, ctx.soft, 0.28)!, a));
  canvas.drawPath(
    semi(11.0),
    Paint()
      ..isAntiAlias = true
      ..shader = ui.Gradient.radial(
        const Offset(0, 6.8),
        12.0,
        <Color>[
          Color.lerp(ctx.accent, Colors.white, 0.25)!.withValues(alpha: a),
          ctx.accent.withValues(alpha: a),
        ],
      ),
  );
  final seedPaint = _sp(
    Color.lerp(ctx.accent, Colors.black, 0.62)!,
    a * 0.9,
  );
  const seeds = <List<double>>[
    [-5.4, 4.6],
    [-2.0, 7.2],
    [2.4, 4.2],
    [5.6, 5.0],
    [-0.2, 2.9],
    [1.6, 8.0],
    [-6.6, 1.9],
  ];
  for (final s in seeds) {
    final double x = s[0];
    final double y = s[1];
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(math.atan2(y, x) - math.pi / 2);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 1.7, height: 2.9),
      seedPaint,
    );
    canvas.restore();
  }
  canvas.drawArc(
    Rect.fromCircle(center: Offset.zero, radius: 9.6),
    0.55,
    0.75,
    false,
    _st(ctx.soft, a * 0.42, 1.1),
  );
  canvas.restore();
}

// ---------- 12. 暖橘午眠：猫爪印 ----------
void _drawPaw(Canvas canvas, _St st, _SkinCtx ctx) {
  final double a = ctx.baseA * ctx.appear;
  if (a <= 0.002) return;
  final double t = ctx.idleT;
  final double bounce = st.isArmed ? math.sin(t * 4.8) : 0.0;
  canvas.drawCircle(
    Offset.zero,
    15.8,
    Paint()
      ..shader = ui.Gradient.radial(
        Offset.zero,
        15.8,
        <Color>[
          ctx.accent2.withValues(alpha: 0.34 * a),
          ctx.accent2.withValues(alpha: 0),
        ],
      ),
  );
  canvas.save();
  canvas.translate(0, 0.7 * bounce);
  canvas.scale(1 + 0.04 * bounce, 1 + 0.04 * bounce);
  final padGrad = Paint()
    ..isAntiAlias = true
    ..shader = ui.Gradient.linear(
      const Offset(-6, -6),
      const Offset(5, 10),
      <Color>[
        Color.lerp(ctx.accent, Colors.white, 0.14)!.withValues(alpha: a),
        ctx.accent.withValues(alpha: a),
      ],
    );
  final pad = Path()
    ..moveTo(0, 9.6)
    ..cubicTo(-5.8, 9.6, -8.8, 5.6, -7.8, 1.8)
    ..cubicTo(-7.0, -1.4, -3.4, -1.8, 0, 0.8)
    ..cubicTo(3.4, -1.8, 7.0, -1.4, 7.8, 1.8)
    ..cubicTo(8.8, 5.6, 5.8, 9.6, 0, 9.6)
    ..close();
  canvas.drawPath(pad, padGrad);
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(-2.2, 5.4), width: 5.6, height: 2.6),
    _sp(ctx.soft, a * 0.4),
  );
  const toes = <List<double>>[
    [-9.4, -3.8, -0.36],
    [-3.4, -8.2, -0.12],
    [3.4, -8.2, 0.12],
    [9.4, -3.8, 0.36],
  ];
  for (final toe in toes) {
    canvas.save();
    canvas.translate(toe[0], toe[1]);
    canvas.rotate(toe[2]);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 4.9, height: 6.1),
      padGrad,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(-0.8, -1.4),
        width: 2.0,
        height: 1.5,
      ),
      _sp(ctx.soft, a * 0.45),
    );
    canvas.restore();
  }
  canvas.restore();
  for (int i = 0; i < 2; i++) {
    final double ang = ctx.rot * 0.5 + i * math.pi;
    final Offset pos = Offset(math.cos(ang) * 15.3, math.sin(ang) * 15.3);
    canvas.save();
    canvas.translate(pos.dx, pos.dy);
    canvas.rotate(ang);
    canvas.drawPath(
      _skinStar4(1.8, inner: 0.4),
      _sp(i == 0 ? ctx.soft : ctx.accent2, a * 0.75),
    );
    canvas.restore();
  }
}
