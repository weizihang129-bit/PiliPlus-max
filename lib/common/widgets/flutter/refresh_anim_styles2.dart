part of 'refresh_anim.dart';

// ============================================================
// 第二批几何小工具
// ============================================================
void _rrPath(_Cv c, double x, double y, double w, double h, double r) {
  c.beginPath();
  c.moveTo(x + r, y);
  c.lineTo(x + w - r, y);
  c.quadraticCurveTo(x + w, y, x + w, y + r);
  c.lineTo(x + w, y + h - r);
  c.quadraticCurveTo(x + w, y + h, x + w - r, y + h);
  c.lineTo(x + r, y + h);
  c.quadraticCurveTo(x, y + h, x, y + h - r);
  c.lineTo(x, y + r);
  c.quadraticCurveTo(x, y, x + r, y);
  c.closePath();
}

void _star4Path(_Cv c, double x, double y, double r, double inner, double rot) {
  c.save();
  c.translate(x, y);
  c.rotate(rot);
  c.beginPath();
  for (int i = 0; i < 8; i++) {
    final a = i * math.pi / 4 - math.pi / 2;
    final rr = i.isOdd ? r * inner : r;
    final px = math.cos(a) * rr;
    final py = math.sin(a) * rr;
    if (i > 0) {
      c.lineTo(px, py);
    } else {
      c.moveTo(px, py);
    }
  }
  c.closePath();
  c.restore();
}

void _pixelCross(_Cv c, double u) {
  c.fillRect(-u, -u * 0.36, u * 2, u * 0.72);
  c.fillRect(-u * 0.36, -u, u * 0.72, u * 2);
}

const List<String> _pxHeart = <String>[
  '0110110',
  '1111111',
  '1111111',
  '0111110',
  '0011100',
  '0001000',
];

void _drawPixelHeart(_Cv c, double px, String color) {
  c.fillStyle = _c(color);
  for (int r = 0; r < _pxHeart.length; r++) {
    final row = _pxHeart[r];
    for (int q = 0; q < row.length; q++) {
      if (row[q] == '1') {
        c.fillRect((q - 3.5) * px, (r - 2.5) * px, px + 0.25, px + 0.25);
      }
    }
  }
}

void _hexPath(_Cv c, double r, double rot) {
  c.beginPath();
  for (int i = 0; i < 6; i++) {
    final a = rot + i * _tau / 6;
    final x = math.cos(a) * r;
    final y = math.sin(a) * r;
    if (i > 0) {
      c.lineTo(x, y);
    } else {
      c.moveTo(x, y);
    }
  }
  c.closePath();
}

// ============================================================
// H. 像素小电视
// ============================================================
void _drawPixelTv(_Cv c, _St st, double now) {
  final p = st.progress;
  final appear = _easeOutCubic(_cl(p / 0.35, 0, 1));
  final scale =
      _easeOutBack(_cl(p / 0.9, 0, 1)) * (st.isDone ? 1 - 0.16 * st.doneP : 1);
  final alpha = (st.isDone ? 1 - st.doneP : appear) * _cl(p * 4, 0, 1);
  if (alpha <= 0.002) return;
  final refreshing = st.isRefresh || (st.isDone && st.doneP < 1);
  final armed = st.isHold || refreshing;
  final tSec = refreshing ? st.refreshT / 1000 : 0.0;
  final R = 22 * scale;

  c.save();
  c.ga = _cl(alpha, 0, 1);

  // 光晕
  final bg = _Grad.radial(0, 0, 0, 0, 0, R * 3.0);
  bg.addColorStop(0, 'rgba(103,232,249,0.20)');
  bg.addColorStop(0.5, 'rgba(249,168,212,0.11)');
  bg.addColorStop(1, 'rgba(0,0,0,0)');
  c.fillStyle = bg;
  c.beginPath();
  c.arc(0, 0, R * 3.0, 0, _tau);
  c.fill();

  // 环绕像素星
  for (int i = 0; i < 8; i++) {
    final a = i * _tau / 8 + (refreshing ? tSec * 2.0 : _pow(p, 2) * 1.4);
    final rad = R * 1.95 + math.sin(now / 480 + i * 1.3) * 1.6;
    final x = (math.cos(a) * rad / 2).round() * 2.0;
    final y = (math.sin(a) * rad / 2).round() * 2.0;
    c.save();
    c.ga = _cl((i.isOdd ? 0.95 : 0.72) * alpha, 0, 1);
    c.translate(x, y);
    c.rotate(refreshing ? a : 0);
    c.fillStyle = _c(i.isOdd ? '#f9a8d4' : '#67e8f9');
    c.glow(i.isOdd ? '#f472b6' : '#22d3ee', 7);
    _pixelCross(c, (i % 3 == 0 ? 3.2 : 2.2) * (scale > 0.2 ? scale : 0.2));
    c.restore();
  }

  // 机身
  c.save();
  c.translate(
    0,
    refreshing ? -(math.sin(tSec * 4.4)).abs() * 3.0 * scale : 0,
  );
  c.rotate(
    refreshing
        ? math.sin(tSec * 6.2) * 0.085
        : (st.isHold ? math.sin(now / 100) * 0.035 : 0),
  );
  c.scale(scale, scale);

  // 底座小短腿
  c.fillStyle = _c('#7a5646');
  c.fillRect(-14, 14.5, 7, 4.2);
  c.fillRect(7, 14.5, 7, 4.2);

  // 天线
  final wig = refreshing ? math.sin(tSec * 9) * 0.9 : 0.0;
  c.strokeStyle = _c('#8a6248');
  c.lineWidth = 2.0;
  c.lineCap = StrokeCap.round;
  c.beginPath();
  c.moveTo(-7, -14);
  c.lineTo(-14 - wig, -24);
  c.stroke();
  c.beginPath();
  c.moveTo(7, -14);
  c.lineTo(14 + wig, -24);
  c.stroke();
  final blink = armed && (now / 160).floor() % 2 == 0;
  final ants = <(double, double, String)>[
    (-14 - wig, -24, '#f472b6'),
    (14 + wig, -24, '#22d3ee'),
  ];
  for (final (ax, ay, col) in ants) {
    c.save();
    if (blink) c.glow(col, 10);
    c.fillStyle = _c(col);
    c.ga = blink ? 1 : 0.85;
    c.beginPath();
    c.arc(ax, ay, 2.8, 0, _tau);
    c.fill();
    c.restore();
  }

  // 机壳
  final bg2 = _Grad.linear(0, -17, 0, 17);
  bg2.addColorStop(0, '#fffaf0');
  bg2.addColorStop(0.55, '#ffe9c9');
  bg2.addColorStop(1, '#ffd3ad');
  _rrPath(c, -24, -16, 48, 32, 8);
  c.fillStyle = bg2;
  c.fill();
  c.strokeStyle = _c('#8a5a3c');
  c.lineWidth = 2.2;
  c.stroke();
  _rrPath(c, -20, -14, 40, 5, 2.5);
  c.fillStyle = _c('rgba(255,255,255,0.55)');
  c.fill();

  // 屏幕
  _rrPath(c, -18, -10.5, 36, 21, 3);
  c.fillStyle = _c('#141d2a');
  c.fill();
  c.strokeStyle = _c('#40536a');
  c.lineWidth = 1.3;
  c.stroke();

  c.save();
  _rrPath(c, -18, -10.5, 36, 21, 3);
  c.clip();
  final sg = _Grad.linear(0, -10, 0, 10);
  sg.addColorStop(0, 'rgba(56,189,248,0.16)');
  sg.addColorStop(1, 'rgba(244,114,182,0.10)');
  c.fillStyle = sg;
  c.fillRect(-18, -10.5, 36, 21);
  c.fillStyle = _c('rgba(0,0,0,0.20)');
  for (double y = -10; y < 11; y += 3) {
    c.fillRect(-18, y, 36, 1);
  }
  // 滚动光带
  final bandY = -12 + ((now / 900) % 1) * 24;
  final bgd = _Grad.linear(0, bandY - 3, 0, bandY + 3);
  bgd.addColorStop(0, 'rgba(255,255,255,0)');
  bgd.addColorStop(0.5, 'rgba(255,255,255,0.16)');
  bgd.addColorStop(1, 'rgba(255,255,255,0)');
  c.fillStyle = bgd;
  c.fillRect(-18, bandY - 3, 36, 6);

  if (st.isDone) {
    final d = st.doneP;
    final px = 2.0 * (1 - d * 0.22);
    c.glow('#ff7aa8', 10);
    _drawPixelHeart(c, px, '#ff7aa8');
    c.noGlow();
  } else {
    final double lvl;
    if (st.phase == RefreshAnimPhase.pull) {
      lvl = 0.25 + 0.75 * p;
    } else if (st.isHold) {
      lvl = 0.72 + 0.28 * math.sin(now / 90);
    } else {
      final t = st.refreshT / 1000;
      lvl = 0.62 + 0.38 * math.sin(t * 11);
    }
    const cols = ['#67e8f9', '#f9a8d4', '#fde047', '#86efac'];
    const bw = 4.0;
    const gap = 3.0;
    final startX = -(4 * bw + 3 * gap) / 2;
    for (int i = 0; i < 4; i++) {
      final wob =
          0.55 +
          0.45 *
              math.sin(
                (refreshing ? st.refreshT / 1000 * 9 : now / 170) + i * 1.9,
              );
      final rawH = 2.5 + 9.0 * lvl.abs() * (0.45 + 0.55 * wob);
      final h = math.max(2.0, (rawH / 2).round() * 2.0);
      final x = startX + i * (bw + gap);
      c.save();
      c.fillStyle = _c(cols[i]);
      c.glow(cols[i], 6);
      c.fillRect(x.round().toDouble(), (8 - h).round().toDouble(), bw, h);
      c.restore();
    }
    // 底部进度点
    for (int i = 0; i < 3; i++) {
      final on = p > (i + 0.3) / 3.2;
      c.fillStyle = _c(on ? '#e0f2fe' : 'rgba(224,242,254,0.22)');
      c.fillRect(-5 + i * 4, 7.2, 2.2, 2.2);
    }
  }
  c.restore();

  // 完成：像素爱心迸发
  if (st.isDone) {
    final d = st.doneP;
    for (int i = 0; i < 6; i++) {
      final a = i * _tau / 6 - math.pi / 2 + 0.25;
      final rr = 33 + _easeOutCubic(d) * 46;
      c.save();
      c.translate(math.cos(a) * rr, math.sin(a) * rr * 0.92);
      c.rotate((1 - d) * a * 1.3);
      c.ga = _cl(1 - d, 0, 1);
      final px = (i.isOdd ? 1.9 : 1.4) * (1 - d * 0.22);
      c.glow(i.isOdd ? '#ff7aa8' : '#ffd166', 8);
      _drawPixelHeart(c, px, i.isOdd ? '#ff7aa8' : '#ffd166');
      c.restore();
    }
  }
  c.restore();
  c.restore();
}

// ============================================================
// I. 银河星涡
// ============================================================
const List<String> _galaxyCols = <String>[
  '#ffffff',
  '#a5f3fc',
  '#93c5fd',
  '#c4b5fd',
  '#f0abfc',
  '#fbcfec',
];

void _drawGalaxy(_Cv c, _St st, double now) {
  final p = st.progress;
  final appear = _easeOutCubic(_cl(p / 0.35, 0, 1));
  final scale =
      _easeOutBack(_cl(p / 0.9, 0, 1)) * (st.isDone ? 1 - 0.15 * st.doneP : 1);
  final alpha = (st.isDone ? 1 - st.doneP : appear) * _cl(p * 4, 0, 1);
  if (alpha <= 0.002) return;
  final refreshing = st.isRefresh || (st.isDone && st.doneP < 1);
  final armed = st.isHold || refreshing;
  final R = 22 * scale;
  final spin = refreshing
      ? (st.refreshT / 1000) * 2.0
      : _pow(p, 1.6) * 1.8 + 0.15;

  c.save();
  c.ga = _cl(alpha, 0, 1);

  // 星云底光
  final bg = _Grad.radial(0, 0, 0, 0, 0, R * 2.6);
  bg.addColorStop(0, 'rgba(129,140,248,0.34)');
  bg.addColorStop(0.42, 'rgba(56,189,248,0.16)');
  bg.addColorStop(0.72, 'rgba(192,132,252,0.09)');
  bg.addColorStop(1, 'rgba(0,0,0,0)');
  c.fillStyle = bg;
  c.beginPath();
  c.arc(0, 0, R * 2.6, 0, _tau);
  c.fill();

  // 倾斜星系盘
  c.save();
  c.rotate(-0.42);

  // 旋臂星尘
  const arms = 3;
  const per = 16;
  const twist = 2.5;
  c.save();
  c.scale(1, 0.74);
  for (int arm = 0; arm < arms; arm++) {
    for (int i = 0; i < per; i++) {
      final u = i / (per - 1);
      final rad = R * (0.14 + u * 1.12);
      final ang = spin + arm * _tau / arms + u * twist;
      final x = math.cos(ang) * rad;
      final y = math.sin(ang) * rad;
      final ci = math.min(_galaxyCols.length - 1, (u * _galaxyCols.length).floor());
      final col = _galaxyCols[ci];
      final pr =
          R *
          (0.045 + 0.085 * u) *
          (1 + 0.15 * math.sin(now / 240 + i * 1.1 + arm));
      final al = _cl(
        (0.35 + 0.65 * math.sin(math.pi * math.min(1, u * 1.15 + 0.10))) *
            (0.55 + 0.45 * (math.sin(now / 520 + i * 0.8 + arm)).abs()),
        0,
        1,
      );
      c.save();
      c.ga = _cl(al * alpha * 0.95, 0, 1);
      c.fillStyle = _c(col);
      c.glow(col, 8);
      c.beginPath();
      c.arc(x, y, math.max(0.4, pr), 0, _tau);
      c.fill();
      c.restore();
    }
  }
  c.restore();

  // 轨道虚线 + 行星
  final orbR = R * 1.42;
  final orbRy = R * 0.56;
  c.save();
  c.strokeStyle = _c('rgba(165,243,252,0.38)');
  c.lineWidth = 1.1;
  c.setLineDash(const [3, 4.5]);
  c.beginPath();
  c.ellipse(0, 0, orbR, orbRy, 0, 0, _tau);
  c.stroke();
  c.setLineDash(const []);
  final pa = spin * 1.15 + 0.9;
  final pxx = math.cos(pa) * orbR;
  final pyy = math.sin(pa) * orbRy;
  c.glow('#67e8f9', 8);
  final pg = _Grad.radial(pxx - 1.2, pyy - 1.2, 0.2, pxx, pyy, R * 0.24);
  pg.addColorStop(0, '#ffffff');
  pg.addColorStop(0.45, '#a5f3fc');
  pg.addColorStop(1, '#4f46e5');
  c.fillStyle = pg;
  c.beginPath();
  c.arc(pxx, pyy, R * 0.22, 0, _tau);
  c.fill();
  c.save();
  c.strokeStyle = _c('rgba(255,255,255,0.75)');
  c.lineWidth = 1.0;
  c.translate(pxx, pyy);
  c.rotate(-0.35);
  c.beginPath();
  c.ellipse(0, 0, R * 0.40, R * 0.13, 0, 0, _tau);
  c.stroke();
  c.restore();

  // 刷新时流星沿轨道划过
  if (refreshing) {
    final ph = (st.refreshT / 1200) % 1;
    for (int k = 0; k < 12; k++) {
      final a = ph * _tau + k * 0.052;
      final x = math.cos(a + math.pi) * orbR;
      final y = math.sin(a + math.pi) * orbRy;
      c.save();
      c.ga = _cl((1 - k / 12) * 0.95, 0, 1);
      c.fillStyle = _c(k < 2 ? '#ffffff' : '#fde68a');
      c.glow(k < 2 ? '#ffffff' : '#fbbf24', 8);
      c.beginPath();
      c.arc(x, y, (k < 2 ? R * 0.10 : R * 0.072) * (1 - k * 0.045), 0, _tau);
      c.fill();
      c.restore();
    }
  }
  c.restore();

  // 星系核
  final pulse = armed ? 1 + 0.12 * math.sin(now / 120) : 1.0;
  final cg = _Grad.radial(0, 0, 0, 0, 0, R * 0.62 * pulse);
  cg.addColorStop(0, 'rgba(255,255,255,0.98)');
  cg.addColorStop(0.28, 'rgba(196,181,253,0.92)');
  cg.addColorStop(0.58, 'rgba(129,140,248,0.45)');
  cg.addColorStop(1, 'rgba(129,140,248,0)');
  c.glow('#a78bfa', 20);
  c.fillStyle = cg;
  c.beginPath();
  c.arc(0, 0, R * 0.62 * pulse, 0, _tau);
  c.fill();
  c.noGlow();
  _star4Path(c, 0, 0, R * 0.40 * pulse, 0.22, -now / 600);
  c.fillStyle = _c('rgba(255,255,255,0.98)');
  c.fill();
  _star4Path(c, 0, 0, R * 0.62 * pulse, 0.16, now / 900 + 0.4);
  c.fillStyle = _c('rgba(224,231,255,0.55)');
  c.fill();

  // 阈值/刷新涟漪
  if (armed) {
    final base = st.isHold ? now : st.refreshT;
    for (int k = 0; k < 2; k++) {
      final ph = (base / 1100 + k * 0.5) % 1;
      c.save();
      c.ga = _cl((1 - ph) * 0.45, 0, 1);
      c.strokeStyle = _c(k == 1 ? '#f0abfc' : '#67e8f9');
      c.lineWidth = 1.5 * (1 - ph) + 0.3;
      c.glow(k == 1 ? '#f0abfc' : '#67e8f9', 10);
      c.beginPath();
      c.arc(0, 0, R * (1.0 + ph * 0.95), 0, _tau);
      c.stroke();
      c.restore();
    }
  }

  // 完成：超新星
  if (st.isDone) {
    final d = st.doneP;
    final fl = _cl(1 - d * 1.6, 0, 1);
    if (fl > 0.01) {
      final fg = _Grad.radial(0, 0, 0, 0, 0, R * 3.2 * (0.5 + d));
      fg.addColorStop(0, 'rgba(255,255,255,${0.95 * fl})');
      fg.addColorStop(0.35, 'rgba(196,181,253,${0.55 * fl})');
      fg.addColorStop(1, 'rgba(129,140,248,0)');
      c.fillStyle = fg;
      c.beginPath();
      c.arc(0, 0, R * 3.2 * (0.5 + d), 0, _tau);
      c.fill();
    }
    for (int k = 0; k < 2; k++) {
      final dd = _cl(d - k * 0.12, 0, 1);
      if (dd <= 0) continue;
      c.save();
      c.ga = _cl((1 - dd) * 0.85, 0, 1);
      c.strokeStyle = _c(k == 1 ? '#f0abfc' : '#93c5fd');
      c.lineWidth = 2.8 * (1 - dd) + 0.4;
      c.glow(k == 1 ? '#f0abfc' : '#93c5fd', 16);
      c.beginPath();
      c.arc(0, 0, R * (1 + _easeOutCubic(dd) * 2.3), 0, _tau);
      c.stroke();
      c.restore();
    }
    for (int i = 0; i < 18; i++) {
      final a = i * _tau / 18 + 0.15;
      final rr = R * (0.7 + _easeOutCubic(d) * 2.4);
      final col = _galaxyCols[i % _galaxyCols.length];
      c.save();
      c.ga = _cl((1 - d) * 0.95, 0, 1);
      c.fillStyle = _c(col);
      c.glow(col, 9);
      _star4Path(
        c,
        math.cos(a) * rr,
        math.sin(a) * rr * 0.86,
        R * (0.055 + 0.05 * (i % 3)) * (1 - d * 0.5),
        0.3,
        d * 2 + a,
      );
      c.fill();
      c.restore();
    }
  }
  c.restore();
  c.restore();
}

// ============================================================
// K. 机甲能量核
// ============================================================
void _drawMechaCore(_Cv c, _St st, double now) {
  const String amber = '#fbbf24';
  const String cyan = '#22d3ee';
  final p = st.progress;
  final appear = _easeOutCubic(_cl(p / 0.35, 0, 1));
  final scale =
      _easeOutBack(_cl(p / 0.9, 0, 1)) * (st.isDone ? 1 - 0.15 * st.doneP : 1);
  final alpha = (st.isDone ? 1 - st.doneP : appear) * _cl(p * 4, 0, 1);
  if (alpha <= 0.002) return;
  final refreshing = st.isRefresh || (st.isDone && st.doneP < 1);
  final armed = st.isHold || refreshing;
  final R = 22 * scale;
  final tSec = refreshing ? st.refreshT / 1000 : 0.0;
  final spinA = refreshing ? tSec * 2.4 : _pow(p, 1.6) * 2.0 + 0.2;
  final spinB = -spinA * 1.35;

  c.save();
  c.ga = _cl(alpha, 0, 1);

  // 底光
  final bg = _Grad.radial(0, 0, 0, 0, 0, R * 2.5);
  bg.addColorStop(0, 'rgba(34,211,238,0.24)');
  bg.addColorStop(0.45, 'rgba(251,191,36,0.10)');
  bg.addColorStop(1, 'rgba(0,0,0,0)');
  c.fillStyle = bg;
  c.beginPath();
  c.arc(0, 0, R * 2.5, 0, _tau);
  c.fill();

  // 外圈 12 格刻度环（随进度点亮）
  const N = 12;
  for (int i = 0; i < N; i++) {
    final a = i * _tau / N - math.pi / 2 + spinA * 0.25;
    final lit = p > (i + 0.5) / N;
    final r1 = R * 1.52;
    final r2 = R * 1.74;
    c.save();
    c.strokeStyle = _c(lit ? amber : 'rgba(148,163,184,0.40)');
    c.lineWidth = lit ? 2.2 : 1.4;
    c.lineCap = StrokeCap.round;
    if (lit) c.glow(amber, 7);
    c.beginPath();
    c.moveTo(math.cos(a) * r1, math.sin(a) * r1);
    c.lineTo(math.cos(a) * r2, math.sin(a) * r2);
    c.stroke();
    c.restore();
  }

  // 旋转弧段：外琥珀 / 内青
  c.save();
  c.glow(amber, 10);
  c.strokeStyle = _c(amber);
  c.lineWidth = 2.4;
  c.lineCap = StrokeCap.round;
  for (int k = 0; k < 3; k++) {
    final a0 = spinA + k * _tau / 3;
    c.beginPath();
    c.arc(0, 0, R * 1.28, a0, a0 + 0.62);
    c.stroke();
  }
  c.restore();
  c.save();
  c.glow(cyan, 10);
  c.strokeStyle = _c(cyan);
  c.lineWidth = 1.8;
  c.lineCap = StrokeCap.round;
  for (int k = 0; k < 2; k++) {
    final a0 = spinB + k * math.pi;
    c.beginPath();
    c.arc(0, 0, R * 1.02, a0, a0 + 1.05);
    c.stroke();
  }
  c.restore();

  // 六边形装甲框
  final fg = _Grad.linear(0, -R, 0, R);
  fg.addColorStop(0, amber);
  fg.addColorStop(0.5, '#fde68a');
  fg.addColorStop(1, cyan);
  c.save();
  c.glow('rgba(34,211,238,0.8)', 10);
  c.strokeStyle = fg;
  c.lineWidth = 2.2;
  c.lineJoin = StrokeJoin.round;
  _hexPath(c, R * 0.86, math.pi / 6 + spinB * 0.12);
  c.stroke();
  c.restore();

  // 装甲连接线与节点
  c.save();
  c.strokeStyle = _c('rgba(226,232,240,0.50)');
  c.lineWidth = 1.1;
  for (int i = 0; i < 6; i++) {
    final a = math.pi / 6 + spinB * 0.12 + i * _tau / 6;
    c.beginPath();
    c.moveTo(math.cos(a) * R * 0.86, math.sin(a) * R * 0.86);
    c.lineTo(math.cos(a) * R * 1.06, math.sin(a) * R * 1.06);
    c.stroke();
    c.glow(i.isOdd ? cyan : amber, 6);
    c.fillStyle = _c(i.isOdd ? cyan : amber);
    c.beginPath();
    c.arc(math.cos(a) * R * 0.86, math.sin(a) * R * 0.86, R * 0.055, 0, _tau);
    c.fill();
    c.noGlow();
  }
  c.restore();

  // 内六边形能量场
  c.save();
  c.fillStyle = _c('rgba(34,211,238,0.14)');
  _hexPath(c, R * 0.58, spinA * 0.5);
  c.fill();
  c.glow(cyan, 8);
  c.strokeStyle = _c('rgba(103,232,249,0.85)');
  c.lineWidth = 1.3;
  c.stroke();
  c.restore();

  // 能量电弧
  if (armed) {
    final arcs = <(double, String)>[(now / 190, amber), (-now / 150 + 2.1, cyan)];
    for (final (a0, col) in arcs) {
      final rIn = R * 0.32;
      final rOut = R * 1.24;
      c.save();
      c.strokeStyle = _c(col);
      c.lineWidth = 1.25;
      c.lineJoin = StrokeJoin.round;
      c.lineCap = StrokeCap.round;
      c.glow(col, 9);
      c.beginPath();
      for (int i = 0; i <= 6; i++) {
        final u = i / 6;
        final rr = rIn + (rOut - rIn) * u;
        final jag = (i == 0 || i == 6)
            ? 0.0
            : (math.sin(now / 47 + i * 2.7 + a0 * 5) * 0.24 +
                      math.sin(now / 31 + i) * 0.10) *
                  R;
        final aa = a0 + jag / rr;
        final x = math.cos(aa) * rr;
        final y = math.sin(aa) * rr;
        if (i > 0) {
          c.lineTo(x, y);
        } else {
          c.moveTo(x, y);
        }
      }
      c.stroke();
      c.restore();
    }
  }

  // 核心
  final pulse = armed ? 1 + 0.12 * math.sin(now / 110) : 1.0;
  final coreG = _Grad.radial(0, 0, 0, 0, 0, R * 0.50 * pulse);
  coreG.addColorStop(0, 'rgba(255,255,255,1)');
  coreG.addColorStop(0.35, 'rgba(253,224,71,0.95)');
  coreG.addColorStop(0.7, 'rgba(251,146,60,0.55)');
  coreG.addColorStop(1, 'rgba(251,146,60,0)');
  c.glow(amber, 18);
  c.fillStyle = coreG;
  _hexPath(c, R * 0.42 * pulse, spinA);
  c.fill();
  c.noGlow();
  _hexPath(c, R * 0.20 * pulse, -spinA * 2);
  c.fillStyle = _c('rgba(255,255,255,0.96)');
  c.fill();

  // 完成：六边形冲击波 + 碎片
  if (st.isDone) {
    final d = st.doneP;
    for (int k = 0; k < 2; k++) {
      final q = _cl(d - k * 0.13, 0, 1);
      if (q <= 0) continue;
      c.save();
      c.ga = _cl((1 - q) * 0.85, 0, 1);
      c.strokeStyle = _c(k == 1 ? cyan : amber);
      c.lineWidth = 2.6 * (1 - q) + 0.4;
      c.glow(k == 1 ? cyan : amber, 14);
      _hexPath(
        c,
        R * (0.9 + _easeOutCubic(q) * 2.1),
        k == 1 ? spinA * 0.6 : math.pi / 6,
      );
      c.stroke();
      c.restore();
    }
    for (int i = 0; i < 12; i++) {
      final a = i * _tau / 12 + 0.1;
      final rr = R * (1.0 + _easeOutCubic(d) * 2.2);
      c.save();
      c.translate(math.cos(a) * rr, math.sin(a) * rr);
      c.rotate(a + d * 3.2);
      c.ga = _cl((1 - d) * 0.95, 0, 1);
      c.fillStyle = _c(i.isOdd ? amber : cyan);
      c.glow(i.isOdd ? amber : cyan, 8);
      c.beginPath();
      c.moveTo(0, -R * 0.12);
      c.lineTo(R * 0.09, 0);
      c.lineTo(0, R * 0.12);
      c.lineTo(-R * 0.09, 0);
      c.closePath();
      c.fill();
      c.restore();
    }
  }
  c.restore();
}
