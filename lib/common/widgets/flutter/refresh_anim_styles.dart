part of 'refresh_anim.dart';

// ============================================================
// 基础几何
// ============================================================
void _petalPath(_Cv c, double len, double wid) {
  c.beginPath();
  c.moveTo(0, 0);
  c.bezierCurveTo(
    -wid,
    -len * 0.32,
    -wid * 0.92,
    -len * 0.82,
    -wid * 0.26,
    -len * 0.97,
  );
  c.lineTo(0, -len * 0.85);
  c.lineTo(wid * 0.26, -len * 0.97);
  c.bezierCurveTo(wid * 0.92, -len * 0.82, wid, -len * 0.32, 0, 0);
  c.closePath();
}

void _hexagram(_Cv c, double r) {
  for (int k = 0; k < 2; k++) {
    c.beginPath();
    for (int i = 0; i < 3; i++) {
      final a = -math.pi / 2 + k * math.pi / 3 + i * _tau / 3;
      final x = math.cos(a) * r;
      final y = math.sin(a) * r;
      if (i > 0) {
        c.lineTo(x, y);
      } else {
        c.moveTo(x, y);
      }
    }
    c.closePath();
    c.stroke();
  }
}

void _heartPath(_Cv c, double s) {
  c.beginPath();
  c.moveTo(0, s * 0.35);
  c.bezierCurveTo(-s * 0.95, -s * 0.25, -s * 0.55, -s * 0.98, 0, -s * 0.35);
  c.bezierCurveTo(s * 0.55, -s * 0.98, s * 0.95, -s * 0.25, 0, s * 0.35);
  c.closePath();
}

void _sparkStar(_Cv c, double r) {
  c.beginPath();
  for (int i = 0; i < 8; i++) {
    final a = i * math.pi / 4;
    final rr = i.isOdd ? r * 0.36 : r;
    final x = math.cos(a) * rr;
    final y = math.sin(a) * rr;
    if (i > 0) {
      c.lineTo(x, y);
    } else {
      c.moveTo(x, y);
    }
  }
  c.closePath();
}

// ============================================================
// A. 魔法阵 · 星环
// ============================================================
void _drawMagic(_Cv c, _St st, double now) {
  const String c1 = '#22d3ee';
  const String c2 = '#a78bfa';
  const String c3 = '#f472b6';
  final double p = st.progress;
  final appear = _easeOutCubic(_cl(p / 0.35, 0, 1));
  final scale =
      _easeOutBack(_cl(p / 0.9, 0, 1)) * (st.isDone ? 1 - 0.18 * st.doneP : 1);
  final alpha = (st.isDone ? 1 - st.doneP : appear) * _cl(p * 4, 0, 1);
  if (alpha <= 0.002) return;

  final R = 26 * scale;
  final double rotOuter;
  final double rotInner;
  if (st.isRefresh || (st.isDone && st.doneP < 1)) {
    final tSec = st.refreshT / 1000;
    rotOuter = 1.1 + tSec * 3.6;
    rotInner = -0.4 - tSec * 5.4;
  } else if (st.isHold) {
    rotOuter = 1.1 + _pow(p, 2) * 1.6;
    rotInner = -0.4 - _pow(p, 2) * 2.4;
  } else {
    rotOuter = _pow(p, 2) * 1.5;
    rotInner = -_pow(p, 2) * 2.2;
  }

  c.save();
  c.ga = _cl(alpha, 0, 1);

  // 背景光晕
  final bg = _Grad.radial(0, 0, R * 0.2, 0, 0, R * 2.1);
  bg.addColorStop(0, 'rgba(167,139,250,0.20)');
  bg.addColorStop(0.55, 'rgba(34,211,238,0.08)');
  bg.addColorStop(1, 'rgba(34,211,238,0)');
  c.fillStyle = bg;
  c.beginPath();
  c.arc(0, 0, R * 2.1, 0, _tau);
  c.fill();

  // 脉冲环
  if (st.isRefresh || st.isDone || st.isHold) {
    final baseT = st.isHold ? now : st.refreshT;
    for (int k = 0; k < 2; k++) {
      final ph = (baseT / 1100 + k * 0.5) % 1;
      final rr = R * (1.0 + 1.05 * ph);
      c.save();
      c.ga = _cl((1 - ph) * 0.5 * alpha, 0, 1);
      c.strokeStyle = _c(k == 1 ? c3 : c1);
      c.lineWidth = 1.6 * (1 - ph) + 0.4;
      c.glow(k == 1 ? c3 : c1, 12);
      c.beginPath();
      c.arc(0, 0, rr, 0, _tau);
      c.stroke();
      c.restore();
    }
  }

  // 外环 conic 流光
  final conic = _Grad.conic(rotOuter);
  conic.addColorStop(0, c1);
  conic.addColorStop(0.33, c2);
  conic.addColorStop(0.66, c3);
  conic.addColorStop(1, c1);
  c.save();
  c.glow('rgba(167,139,250,0.85)', 14);
  c.strokeStyle = conic;
  c.lineWidth = 2.3;
  c.lineCap = StrokeCap.round;
  c.beginPath();
  c.arc(0, 0, R, 0, _tau);
  c.stroke();
  c.restore();

  // 刻度符文环（反向）
  c.save();
  c.rotate(rotInner);
  for (int i = 0; i < 24; i++) {
    final a = i * _tau / 24;
    final bool long = i % 3 == 0;
    c.save();
    c.rotate(a);
    c.strokeStyle = _c(long ? 'rgba(255,255,255,0.92)' : 'rgba(196,181,253,0.62)');
    c.lineWidth = long ? 1.5 : 1.0;
    c.lineCap = StrokeCap.round;
    c.beginPath();
    c.moveTo(0, -(R - 8.2));
    c.lineTo(0, -(R - (long ? 4.4 : 5.8)));
    c.stroke();
    c.restore();
  }
  c.restore();

  // 内圈细环
  c.strokeStyle = _c('rgba(255,255,255,0.30)');
  c.lineWidth = 0.9;
  c.beginPath();
  c.arc(0, 0, R - 9.6, 0, _tau);
  c.stroke();

  // 六芒星
  c.save();
  c.rotate(-rotOuter * 0.55);
  c.strokeStyle = _c('rgba(245,243,255,0.88)');
  c.lineWidth = 1.25;
  c.glow('rgba(244,114,182,0.8)', 8);
  _hexagram(c, R - 11.5);
  c.restore();

  // 中心光核
  c.save();
  final orb = _Grad.radial(0, 0, 0, 0, 0, R * 0.34);
  orb.addColorStop(0, '#ffffff');
  orb.addColorStop(0.42, 'rgba(244,114,182,0.95)');
  orb.addColorStop(1, 'rgba(167,139,250,0)');
  c.glow('rgba(244,114,182,0.9)', 12);
  c.fillStyle = orb;
  c.beginPath();
  c.arc(0, 0, R * 0.34, 0, _tau);
  c.fill();
  c.restore();

  // 轨道星屑
  c.save();
  for (int i = 0; i < 3; i++) {
    final a = rotOuter * 1.55 + i * _tau / 3;
    final x = math.cos(a) * R;
    final y = math.sin(a) * R;
    c.glow('#ffffff', 8);
    c.fillStyle = _c('#ffffff');
    c.beginPath();
    c.arc(x, y, 1.7, 0, _tau);
    c.fill();
  }
  c.restore();

  // 环绕樱瓣 6 片
  final petalC = st.isRefresh ? st.refreshT / 1000 : 0.0;
  for (int i = 0; i < 6; i++) {
    final a = rotInner * 0.8 + i * _tau / 6 + (st.isRefresh ? 0.7 : 0);
    final rad = R + 12 + math.sin(now / 520 + i * 1.7) * 2.2;
    final x = math.cos(a) * rad;
    final y = math.sin(a) * rad;
    c.save();
    c.translate(x, y);
    c.rotate(a + math.pi / 2 + math.sin(now / 700 + i) * 0.5 + petalC * 0.8);
    c.ga = _cl(alpha * 0.9, 0, 1);
    c.fillStyle = _c(
      i.isOdd ? 'rgba(244,114,182,0.92)' : 'rgba(255,228,240,0.95)',
    );
    c.glow('rgba(244,114,182,0.75)', 7);
    _petalPath(c, 6.4, 3.6);
    c.fill();
    c.restore();
  }
  c.noGlow();

  // 完成爆闪环
  if (st.isDone) {
    final d = st.doneP;
    c.save();
    c.ga = _cl((1 - d) * 0.85, 0, 1);
    c.strokeStyle = _c(c2);
    c.lineWidth = 3.2 * (1 - d) + 0.5;
    c.glow(c2, 18);
    c.beginPath();
    c.arc(0, 0, R * (1 + d * 1.7), 0, _tau);
    c.stroke();
    c.restore();
    for (int i = 0; i < 8; i++) {
      final a = i * _tau / 8 + 0.35;
      final rr = R * (1.1 + d * 1.4);
      c.save();
      c.ga = _cl((1 - d) * 0.9, 0, 1);
      c.fillStyle = _c(i.isOdd ? '#ffffff' : c3);
      c.glow(c1, 8);
      c.beginPath();
      c.arc(
        math.cos(a) * rr,
        math.sin(a) * rr,
        1.6 * (1 - d) + 0.4,
        0,
        _tau,
      );
      c.fill();
      c.restore();
    }
  }
  c.restore();
}

// ============================================================
// B. 樱花缭绕
// ============================================================
void _drawSakura(_Cv c, _St st, double now) {
  final p = st.progress;
  final appear = _easeOutCubic(_cl(p / 0.35, 0, 1));
  final scale =
      _easeOutBack(_cl(p / 0.9, 0, 1)) * (st.isDone ? 1 - 0.2 * st.doneP : 1);
  final alpha = (st.isDone ? 1 - st.doneP : appear) * _cl(p * 4, 0, 1);
  if (alpha <= 0.002) return;
  final R = 24 * scale;
  final spinning = st.isRefresh || st.isDone;
  final rot = spinning ? (st.refreshT / 1000) * 2.2 : p * p * 0.9;

  c.save();
  c.ga = _cl(alpha, 0, 1);

  // 柔光
  final bg = _Grad.radial(0, 0, 0, 0, 0, R * 2.2);
  bg.addColorStop(0, 'rgba(255,183,213,0.26)');
  bg.addColorStop(0.6, 'rgba(255,143,187,0.10)');
  bg.addColorStop(1, 'rgba(255,183,213,0)');
  c.fillStyle = bg;
  c.beginPath();
  c.arc(0, 0, R * 2.2, 0, _tau);
  c.fill();

  // 外圈小花瓣环绕
  final petalSpeed = st.isRefresh ? (st.refreshT / 1000) * 2.6 : 0.0;
  for (int i = 0; i < 8; i++) {
    final baseA = i * _tau / 8 + rot * 1.35 + petalSpeed;
    final rad = R + 12 + math.sin(now / 560 + i * 1.3) * 3;
    final x = math.cos(baseA) * rad;
    final y = math.sin(baseA) * rad;
    c.save();
    c.translate(x, y);
    c.rotate(baseA + math.pi / 2 + math.sin(now / 650 + i) * 0.55);
    c.ga = _cl(alpha * (0.35 + 0.5 * (math.sin(now / 900 + i)).abs()), 0, 1);
    c.fillStyle = _c(
      i % 3 == 0 ? '#ffffff' : (i % 3 == 1 ? '#ffb7d5' : '#ff8fbb'),
    );
    c.glow('rgba(255,143,187,0.8)', 7);
    _petalPath(c, 7.2, 4.2);
    c.fill();
    c.restore();
  }

  // 主花：5 瓣
  c.save();
  c.rotate(rot);
  for (int i = 0; i < 5; i++) {
    c.save();
    c.rotate(i * _tau / 5);
    final g = _Grad.linear(0, 0, 0, -R * 1.15);
    g.addColorStop(0, '#ff8fbb');
    g.addColorStop(0.55, '#ffc2dc');
    g.addColorStop(1, '#fff2f8');
    c.fillStyle = g;
    c.glow('rgba(255,143,187,0.85)', 12);
    _petalPath(c, R * 1.12, R * 0.66);
    c.fill();
    c.strokeStyle = _c('rgba(255,255,255,0.55)');
    c.lineWidth = 0.8;
    c.beginPath();
    c.moveTo(0, -R * 0.18);
    c.lineTo(0, -R * 0.78);
    c.stroke();
    c.restore();
  }
  // 花心
  final core = _Grad.radial(0, 0, 0, 0, 0, R * 0.34);
  core.addColorStop(0, '#fffbe6');
  core.addColorStop(0.5, '#ffe08a');
  core.addColorStop(1, 'rgba(255,201,90,0)');
  c.glow('rgba(255,214,110,0.9)', 10);
  c.fillStyle = core;
  c.beginPath();
  c.arc(0, 0, R * 0.34, 0, _tau);
  c.fill();
  c.noGlow();
  for (int i = 0; i < 5; i++) {
    final a = i * _tau / 5 + 0.3;
    c.fillStyle = _c('#f7b955');
    c.beginPath();
    c.arc(math.cos(a) * R * 0.2, math.sin(a) * R * 0.2, 1.3, 0, _tau);
    c.fill();
  }
  c.restore();

  // armed / 刷新 光晕环
  if (st.isHold || st.isRefresh) {
    final k = 0.5 + 0.5 * math.sin(now / 180);
    c.save();
    c.ga = 0.35 + 0.3 * k;
    c.strokeStyle = _c('#ffb7d5');
    c.lineWidth = 1.4;
    c.glow('#ff8fbb', 14);
    c.beginPath();
    c.arc(0, 0, R * 1.42 + k * 2, 0, _tau);
    c.stroke();
    c.restore();
  }

  // 完成：花瓣散开
  if (st.isDone) {
    final d = st.doneP;
    for (int i = 0; i < 12; i++) {
      final a = i * _tau / 12 + d * 0.6;
      final rr = R * (1.1 + d * 1.9);
      c.save();
      c.translate(math.cos(a) * rr, math.sin(a) * rr);
      c.rotate(a + d * 2);
      c.ga = _cl((1 - d) * 0.95, 0, 1);
      c.fillStyle = _c(i.isOdd ? '#ffb7d5' : '#ffffff');
      c.glow('rgba(255,143,187,0.8)', 8);
      _petalPath(c, 7 * (1 - d * 0.4), 4 * (1 - d * 0.4));
      c.fill();
      c.restore();
    }
  }
  c.restore();
}

// ============================================================
// C. 霓虹脉冲
// ============================================================
void _drawNeon(_Cv c, _St st, double now) {
  const String p1 = '#22d3ee';
  const String p2 = '#e879f9';
  final p = st.progress;
  final appear = _easeOutCubic(_cl(p / 0.35, 0, 1));
  final scale =
      _easeOutBack(_cl(p / 0.9, 0, 1)) * (st.isDone ? 1 - 0.18 * st.doneP : 1);
  final alpha = (st.isDone ? 1 - st.doneP : appear) * _cl(p * 4, 0, 1);
  if (alpha <= 0.002) return;
  final R = 26 * scale;
  final spinning = st.isRefresh || st.isDone;
  final rot = spinning ? (st.refreshT / 1000) * 4.6 : p * p * 1.5;

  c.save();
  c.ga = _cl(alpha, 0, 1);

  // 背景霓虹雾
  final bg = _Grad.radial(0, 0, R * 0.2, 0, 0, R * 2.2);
  bg.addColorStop(0, 'rgba(232,121,249,0.22)');
  bg.addColorStop(0.5, 'rgba(34,211,238,0.10)');
  bg.addColorStop(1, 'rgba(34,211,238,0)');
  c.fillStyle = bg;
  c.beginPath();
  c.arc(0, 0, R * 2.2, 0, _tau);
  c.fill();

  // 扩散涟漪
  if (st.isHold || st.isRefresh) {
    final base = st.isHold ? now : st.refreshT;
    for (int k = 0; k < 3; k++) {
      final ph = (base / 900 + k * 0.33) % 1;
      c.save();
      c.ga = _cl((1 - ph) * 0.45 * alpha, 0, 1);
      c.strokeStyle = _c(k.isOdd ? p2 : p1);
      c.lineWidth = 1.5 * (1 - ph) + 0.3;
      c.glow(k.isOdd ? p2 : p1, 10);
      c.beginPath();
      c.arc(0, 0, R * (0.95 + 1.25 * ph), 0, _tau);
      c.stroke();
      c.restore();
    }
  }

  // 底环
  c.strokeStyle = _c('rgba(148,163,184,0.28)');
  c.lineWidth = 1.6;
  c.beginPath();
  c.arc(0, 0, R, 0, _tau);
  c.stroke();

  // 主彗星光弧
  final sweep1 = math.pi * (0.35 + 0.95 * p);
  final conic1 = _Grad.conic(rot);
  conic1.addColorStop(0, '#22d3ee');
  conic1.addColorStop(0.5, '#a78bfa');
  conic1.addColorStop(1, '#f472b6');
  c.save();
  c.glow('rgba(34,211,238,0.9)', 16);
  c.lineCap = StrokeCap.round;
  c.lineWidth = 3.0;
  c.strokeStyle = conic1;
  c.beginPath();
  c.arc(0, 0, R, rot, rot + sweep1);
  c.stroke();
  c.ga = 0.85;
  c.lineWidth = 1.0;
  c.strokeStyle = _c('rgba(255,255,255,0.85)');
  c.beginPath();
  c.arc(0, 0, R, rot + 0.15, rot + sweep1 - 0.25);
  c.stroke();
  c.restore();

  // 副弧（反向，内侧）
  final rot2 = -rot * 1.45;
  final sweep2 = math.pi * (0.25 + 0.7 * p);
  final conic2 = _Grad.conic(rot2);
  conic2.addColorStop(0, '#f472b6');
  conic2.addColorStop(0.5, '#e879f9');
  conic2.addColorStop(1, '#22d3ee');
  c.save();
  c.glow('rgba(232,121,249,0.85)', 12);
  c.lineCap = StrokeCap.round;
  c.lineWidth = 2.2;
  c.strokeStyle = conic2;
  c.beginPath();
  c.arc(0, 0, R * 0.76, rot2, rot2 + sweep2);
  c.stroke();
  c.restore();

  // 彗尾粒子
  for (int i = 0; i < 4; i++) {
    final a = rot + sweep1 - i * 0.16;
    final x = math.cos(a) * R;
    final y = math.sin(a) * R;
    c.save();
    c.ga = _cl((1 - i * 0.22) * alpha, 0, 1);
    c.fillStyle = _c('#ffffff');
    c.glow('#22d3ee', 10);
    c.beginPath();
    c.arc(x, y, 2.2 - i * 0.4, 0, _tau);
    c.fill();
    c.restore();
  }
  // 中心亮点
  c.save();
  final orb = _Grad.radial(0, 0, 0, 0, 0, R * 0.26);
  orb.addColorStop(0, 'rgba(255,255,255,0.95)');
  orb.addColorStop(0.5, 'rgba(232,121,249,0.55)');
  orb.addColorStop(1, 'rgba(232,121,249,0)');
  c.glow('#e879f9', 12);
  c.fillStyle = orb;
  c.beginPath();
  c.arc(0, 0, R * 0.26, 0, _tau);
  c.fill();
  c.restore();

  // 完成闪光
  if (st.isDone) {
    final d = st.doneP;
    c.save();
    c.ga = _cl((1 - d) * 0.85, 0, 1);
    c.strokeStyle = _c(p1);
    c.lineWidth = 3 * (1 - d) + 0.4;
    c.glow(p1, 20);
    c.beginPath();
    c.arc(0, 0, R * (1 + d * 1.8), 0, _tau);
    c.stroke();
    c.restore();
  }
  c.restore();
}

// ============================================================
// D. 喵喵转圈
// ============================================================
void _drawMeow(_Cv c, _St st, double now) {
  final p = st.progress;
  final appear = _easeOutCubic(_cl(p / 0.35, 0, 1));
  final scale =
      _easeOutBack(_cl(p / 0.9, 0, 1)) * (st.isDone ? 1 - 0.22 * st.doneP : 1);
  final alpha = (st.isDone ? 1 - st.doneP : appear) * _cl(p * 4, 0, 1);
  if (alpha <= 0.002) return;
  final R = 24 * scale;
  final refreshing = st.isRefresh || (st.isDone && st.doneP < 1);
  final armed = st.isHold || refreshing;
  final tSec = now / 1000;
  final spin = st.isRefresh ? (st.refreshT / 1000) * 2.6 : _pow(p, 2) * 1.4;
  final bob = refreshing ? math.sin(tSec * 4.2) * 1.8 * scale : 0.0;
  final tilt = refreshing ? math.sin(tSec * 2.6) * 0.10 : 0.0;
  const starCols = ['#FFD166', '#FF9DB5', '#8CE3D0', '#C4B5FD', '#FDE68A'];

  c.save();
  c.ga = _cl(alpha, 0, 1);

  // 光晕
  final bg = _Grad.radial(0, 0, R * 0.3, 0, 0, R * 2.1);
  bg.addColorStop(0, 'rgba(255,183,213,0.22)');
  bg.addColorStop(1, 'rgba(255,183,213,0)');
  c.fillStyle = bg;
  c.beginPath();
  c.arc(0, 0, R * 2.1, 0, _tau);
  c.fill();

  // 粉色虚线环 + 彩色小圆点
  c.save();
  c.rotate(-spin * 0.8);
  c.strokeStyle = _c('rgba(255,143,177,0.58)');
  c.lineWidth = 1.3;
  c.setLineDash(const [2.2, 4.6]);
  c.beginPath();
  c.arc(0, 0, R * 1.5, 0, _tau);
  c.stroke();
  c.setLineDash(const []);
  for (int i = 0; i < 8; i++) {
    final a = i * _tau / 8;
    c.fillStyle = _c(
      i.isOdd ? 'rgba(255,209,102,0.9)' : 'rgba(140,227,208,0.9)',
    );
    c.beginPath();
    c.arc(math.cos(a) * R * 1.5, math.sin(a) * R * 1.5, 1.2, 0, _tau);
    c.fill();
  }
  c.restore();

  // armed 脉冲环
  if (armed) {
    final base = st.isHold ? now : st.refreshT;
    final ph = (base / 800) % 1;
    c.save();
    c.ga = _cl((1 - ph) * 0.55 * alpha, 0, 1);
    c.strokeStyle = _c('#FF9DB5');
    c.lineWidth = 2 * (1 - ph) + 0.4;
    c.glow('#FF8FB1', 10);
    c.beginPath();
    c.arc(0, 0, R * (1.45 + ph * 0.55), 0, _tau);
    c.stroke();
    c.restore();
  }

  // 环绕小星星
  for (int i = 0; i < 5; i++) {
    final a = spin * 1.5 + i * _tau / 5;
    final rad = R + 13 + math.sin(now / 520 + i * 1.6) * 1.8;
    c.save();
    c.translate(math.cos(a) * rad, math.sin(a) * rad + bob * 0.4);
    c.rotate(a * 1.3 + math.sin(now / 600 + i) * 0.4);
    c.fillStyle = _c(starCols[i]);
    c.glow(starCols[i], 7);
    _sparkStar(c, refreshing ? 3.0 : 2.4);
    c.fill();
    c.restore();
  }

  // 猫头
  c.save();
  c.translate(0, bob);
  c.rotate(tilt);
  final earLift = armed ? -R * 0.06 : 0.0;
  void ear(double sign) {
    c.save();
    c.scale(sign, 1);
    c.beginPath();
    c.moveTo(R * 0.78, -R * 0.22);
    c.quadraticCurveTo(R * 0.86, -R * 0.92 + earLift, R * 0.62, -R * 1.18 + earLift);
    c.quadraticCurveTo(R * 0.42, -R * 1.02 + earLift, R * 0.10, -R * 0.84);
    c.closePath();
    final eg = _Grad.linear(R * 0.1, -R * 1.1, R * 0.8, -R * 0.3);
    eg.addColorStop(0, '#fff6ec');
    eg.addColorStop(1, '#ffe0c4');
    c.fillStyle = eg;
    c.fill();
    c.strokeStyle = _c('rgba(138,90,68,0.85)');
    c.lineWidth = 1.4 * scale;
    c.stroke();
    c.beginPath();
    c.moveTo(R * 0.62, -R * 0.42);
    c.quadraticCurveTo(R * 0.68, -R * 0.84 + earLift, R * 0.56, -R * 0.98 + earLift);
    c.quadraticCurveTo(R * 0.44, -R * 0.84 + earLift, R * 0.28, -R * 0.72);
    c.closePath();
    c.fillStyle = _c('rgba(255,157,181,0.9)');
    c.fill();
    c.restore();
  }

  ear(-1);
  ear(1);

  // 头部
  final hg = _Grad.radial(-R * 0.2, -R * 0.25, R * 0.1, 0, 0, R * 1.05);
  hg.addColorStop(0, '#fffaf4');
  hg.addColorStop(1, '#ffe2c8');
  c.fillStyle = hg;
  c.beginPath();
  c.ellipse(0, 0, R * 0.92, R * 0.84, 0, 0, _tau);
  c.fill();
  c.strokeStyle = _c('rgba(138,90,68,0.85)');
  c.lineWidth = 1.4 * scale;
  c.stroke();

  // 腮红
  c.fillStyle = _c('rgba(255,138,170,0.55)');
  c.beginPath();
  c.ellipse(-R * 0.56, R * 0.20, R * 0.17, R * 0.10, 0, 0, _tau);
  c.fill();
  c.beginPath();
  c.ellipse(R * 0.56, R * 0.20, R * 0.17, R * 0.10, 0, 0, _tau);
  c.fill();

  // 眼睛
  c.save();
  c.strokeStyle = _c('#6b4433');
  c.fillStyle = _c('#6b4433');
  c.lineCap = StrokeCap.round;
  c.lineJoin = StrokeJoin.round;
  if (refreshing || st.isDone) {
    c.lineWidth = 1.9 * scale;
    for (final sx in const [-1, 1]) {
      c.beginPath();
      c.moveTo(sx * R * 0.44, R * 0.00);
      c.quadraticCurveTo(sx * R * 0.34, -R * 0.20, sx * R * 0.22, R * 0.00);
      c.stroke();
    }
  } else {
    final big = st.isHold ? 1.18 : 1.0;
    for (final sx in const [-1, 1]) {
      c.beginPath();
      c.arc(sx * R * 0.34, -R * 0.06, R * 0.11 * big, 0, _tau);
      c.fill();
      c.fillStyle = _c('#ffffff');
      c.beginPath();
      c.arc(sx * R * 0.34 - R * 0.03, -R * 0.10, R * 0.045 * big, 0, _tau);
      c.fill();
      c.fillStyle = _c('#6b4433');
    }
  }
  // 鼻子
  c.fillStyle = _c('#ff8fab');
  c.beginPath();
  c.moveTo(0, R * 0.16);
  c.lineTo(-R * 0.07, R * 0.07);
  c.lineTo(R * 0.07, R * 0.07);
  c.closePath();
  c.fill();
  // 嘴
  c.strokeStyle = _c('#6b4433');
  c.lineWidth = 1.3 * scale;
  c.beginPath();
  c.moveTo(0, R * 0.20);
  c.quadraticCurveTo(-R * 0.02, R * 0.32, -R * 0.17, R * 0.29);
  c.moveTo(0, R * 0.20);
  c.quadraticCurveTo(R * 0.02, R * 0.32, R * 0.17, R * 0.29);
  c.stroke();
  // 胡须
  c.strokeStyle = _c('rgba(138,90,68,0.55)');
  c.lineWidth = 1.0;
  for (final sx in const [-1, 1]) {
    c.beginPath();
    c.moveTo(sx * R * 0.60, R * 0.04);
    c.lineTo(sx * R * 0.98, -R * 0.02);
    c.stroke();
    c.beginPath();
    c.moveTo(sx * R * 0.60, R * 0.15);
    c.lineTo(sx * R * 0.96, R * 0.19);
    c.stroke();
  }
  c.restore();
  c.restore();

  // 完成：爱心迸发
  if (st.isDone) {
    final d = st.doneP;
    for (int i = 0; i < 6; i++) {
      final a = i * _tau / 6 + 0.3;
      final rr = R * (1.1 + d * 1.9);
      c.save();
      c.translate(math.cos(a) * rr, math.sin(a) * rr);
      c.rotate(math.sin(a) * 0.4 + d * 0.8);
      c.ga = _cl((1 - d) * 0.95, 0, 1);
      c.fillStyle = _c(i.isOdd ? '#FF6F91' : '#FFC2D1');
      c.glow('#FF6F91', 8);
      _heartPath(c, 5.5 - d * 1.5);
      c.fill();
      c.restore();
    }
  }
  c.restore();
}

// ============================================================
// E. 水波涟漪
// ============================================================
void _drawWater(_Cv c, _St st, double now) {
  final p = st.progress;
  final appear = _easeOutCubic(_cl(p / 0.35, 0, 1));
  final scale =
      _easeOutBack(_cl(p / 0.9, 0, 1)) * (st.isDone ? 1 - 0.2 * st.doneP : 1);
  final alpha = (st.isDone ? 1 - st.doneP : appear) * _cl(p * 4, 0, 1);
  if (alpha <= 0.002) return;
  final R = 25 * scale;
  final refreshing = st.isRefresh || (st.isDone && st.doneP < 1);
  final armed = st.isHold || refreshing;
  final tSec = refreshing ? st.refreshT / 1000 : _pow(p, 2) * 0.9;
  final speed = refreshing ? 1.6 : 1.0;

  c.save();
  c.ga = _cl(alpha, 0, 1);

  // 水雾光晕
  final bg = _Grad.radial(0, 0, R * 0.2, 0, 0, R * 2.2);
  bg.addColorStop(0, 'rgba(103,232,249,0.24)');
  bg.addColorStop(0.55, 'rgba(56,189,248,0.10)');
  bg.addColorStop(1, 'rgba(129,140,248,0)');
  c.fillStyle = bg;
  c.beginPath();
  c.arc(0, 0, R * 2.2, 0, _tau);
  c.fill();

  // 涟漪环
  if (armed) {
    final base = st.isHold ? now : st.refreshT;
    for (int k = 0; k < 2; k++) {
      final ph = (base / 1100 + k * 0.5) % 1;
      c.save();
      c.ga = _cl((1 - ph) * 0.5 * alpha, 0, 1);
      c.strokeStyle = _c(k == 1 ? '#818CF8' : '#67E8F9');
      c.lineWidth = 1.8 * (1 - ph) + 0.3;
      c.glow(k == 1 ? '#818CF8' : '#67E8F9', 10);
      c.beginPath();
      c.arc(0, 0, R * (1.25 + ph * 1.05), 0, _tau);
      c.stroke();
      c.restore();
    }
  }

  // 三层水波
  const blobs = <(double, double, String, String)>[
    (
      0.95,
      0.16,
      'rgba(56,189,248,0.50)',
      'rgba(224,247,255,0.58)',
    ),
    (
      0.76,
      0.14,
      'rgba(103,232,249,0.55)',
      'rgba(224,247,255,0.58)',
    ),
    (
      0.56,
      0.12,
      'rgba(196,181,253,0.58)',
      'rgba(255,255,255,0.68)',
    ),
  ];
  for (int b = 0; b < blobs.length; b++) {
    final (br, ba, bfill, bstroke) = blobs[b];
    final dir = b.isOdd ? -1 : 1;
    final rot = tSec * dir * 1.3 + b * 1.1;
    final rad = R * br;
    final amp = R * ba * (0.5 + 0.5 * _cl(p, 0, 1));
    c.save();
    c.rotate(rot);
    c.beginPath();
    const N = 64;
    for (int i = 0; i <= N; i++) {
      final th = i / N * _tau;
      final rr =
          rad +
          math.sin(3 * th + now / 420 * speed + b * 1.7) * amp +
          math.sin(5 * th - now / 560 * speed) * amp * 0.42;
      final x = math.cos(th) * rr;
      final y = math.sin(th) * rr;
      if (i > 0) {
        c.lineTo(x, y);
      } else {
        c.moveTo(x, y);
      }
    }
    c.closePath();
    c.fillStyle = _c(bfill);
    c.fill();
    c.strokeStyle = _c(bstroke);
    c.lineWidth = 1.2 * scale;
    c.stroke();
    c.restore();
  }

  // 中央高光
  final orb = _Grad.radial(-R * 0.18, -R * 0.22, R * 0.05, 0, 0, R * 0.52);
  orb.addColorStop(0, 'rgba(255,255,255,0.95)');
  orb.addColorStop(0.45, 'rgba(255,255,255,0.25)');
  orb.addColorStop(1, 'rgba(255,255,255,0)');
  c.fillStyle = orb;
  c.beginPath();
  c.arc(0, 0, R * 0.52, 0, _tau);
  c.fill();

  // 外圈小水珠
  for (int i = 0; i < 4; i++) {
    final a = tSec * 1.5 + i * _tau / 4;
    final rad = R + 12 + math.sin(now / 480 + i * 1.5) * 2.4;
    final rr = 2.1 - i * 0.25;
    c.save();
    c.translate(math.cos(a) * rad, math.sin(a) * rad);
    final dg = _Grad.radial(-rr * 0.35, -rr * 0.35, rr * 0.1, 0, 0, rr);
    dg.addColorStop(0, '#ffffff');
    dg.addColorStop(1, 'rgba(103,232,249,0.75)');
    c.fillStyle = dg;
    c.glow('rgba(103,232,249,0.8)', 7);
    c.beginPath();
    c.arc(0, 0, rr, 0, _tau);
    c.fill();
    c.restore();
  }

  // 完成：水花扩散
  if (st.isDone) {
    final d = st.doneP;
    c.save();
    c.ga = _cl((1 - d) * 0.85, 0, 1);
    c.strokeStyle = _c('#67E8F9');
    c.lineWidth = 3 * (1 - d) + 0.4;
    c.glow('#67E8F9', 16);
    c.beginPath();
    c.arc(0, 0, R * (1 + d * 1.8), 0, _tau);
    c.stroke();
    c.restore();
    for (int i = 0; i < 10; i++) {
      final a = i * _tau / 10;
      final rr = R * (1.15 + d * 1.5);
      c.save();
      c.ga = _cl((1 - d) * 0.9, 0, 1);
      c.fillStyle = _c(i.isOdd ? '#E0F7FF' : '#A5F3FC');
      c.glow('#38BDF8', 8);
      c.beginPath();
      c.arc(
        math.cos(a) * rr,
        math.sin(a) * rr,
        1.7 * (1 - d * 0.5),
        0,
        _tau,
      );
      c.fill();
      c.restore();
    }
  }
  c.restore();
}

// ============================================================
// F. 烟花绽放
// ============================================================
void _drawFireworks(_Cv c, _St st, double now) {
  final p = st.progress;
  final appear = _easeOutCubic(_cl(p / 0.35, 0, 1));
  final scale = _easeOutBack(_cl(p / 0.9, 0, 1));
  final alpha = (st.isDone ? 1 - st.doneP : appear) * _cl(p * 4, 0, 1);
  if (alpha <= 0.002) return;
  final R = 18 * scale;
  final refreshing = st.isRefresh || (st.isDone && st.doneP < 1);
  final armed = st.isHold || refreshing;
  const cols = ['#FFD166', '#FF6FB5', '#67E8F9', '#A78BFA', '#86EFAC'];

  c.save();
  c.ga = _cl(alpha, 0, 1);

  // 星雾
  final bg = _Grad.radial(0, 0, 0, 0, 0, R * 3.0);
  bg.addColorStop(0, 'rgba(255,209,102,0.14)');
  bg.addColorStop(0.5, 'rgba(167,139,250,0.08)');
  bg.addColorStop(1, 'rgba(0,0,0,0)');
  c.fillStyle = bg;
  c.beginPath();
  c.arc(0, 0, R * 3.0, 0, _tau);
  c.fill();

  // 引线进度环
  c.save();
  c.glow('rgba(255,209,102,0.9)', 10);
  c.strokeStyle = _c('rgba(255,209,102,0.85)');
  c.lineWidth = 2.0;
  c.lineCap = StrokeCap.round;
  c.beginPath();
  c.arc(0, 0, R, -math.pi / 2, -math.pi / 2 + _tau * _cl(p, 0, 1) * 0.999);
  c.stroke();
  c.restore();
  // 虚线内环
  c.save();
  c.rotate(refreshing ? st.refreshT / 1000 * 1.2 : p * 1.2);
  c.strokeStyle = _c('rgba(255,255,255,0.30)');
  c.lineWidth = 1.0;
  c.setLineDash(const [1.6, 4]);
  c.beginPath();
  c.arc(0, 0, R * 0.72, 0, _tau);
  c.stroke();
  c.setLineDash(const []);
  c.restore();

  // 中心火种
  final cg = _Grad.radial(0, 0, 0, 0, 0, R * 0.5);
  cg.addColorStop(0, 'rgba(255,255,255,0.95)');
  cg.addColorStop(0.4, 'rgba(255,209,102,0.75)');
  cg.addColorStop(1, 'rgba(255,209,102,0)');
  c.glow('#FFD166', 14);
  c.fillStyle = cg;
  final pulseR = armed ? 0.55 + 0.06 * math.sin(now / 120) : 0.42;
  c.beginPath();
  c.arc(0, 0, R * pulseR, 0, _tau);
  c.fill();
  c.noGlow();

  if (refreshing) {
    // 三处爆点轮转
    final baseT = st.refreshT;
    const period = 1500.0;
    for (int b = 0; b < 3; b++) {
      final local = ((baseT + b * period / 3) % period) / period;
      final bx = math.cos(b * _tau / 3 - math.pi / 2) * R * 0.9;
      final by = math.sin(b * _tau / 3 - math.pi / 2) * R * 0.55;
      final col = cols[b % cols.length];
      const N = 14;
      for (int i = 0; i < N; i++) {
        final a = i * _tau / N + b * 0.4;
        final dist = R * 0.5 + local * R * 2.6;
        final x = bx + math.cos(a) * dist;
        final y = by + math.sin(a) * dist + local * local * 8;
        final tail = R * 0.30 * (1 - local);
        c.save();
        c.ga = _cl((1 - local) * alpha, 0, 1);
        c.glow(col, 8);
        c.strokeStyle = _c(col);
        c.lineWidth = 1.3 * (1 - local * 0.6);
        c.lineCap = StrokeCap.round;
        c.beginPath();
        c.moveTo(bx + math.cos(a) * (dist - tail), by + math.sin(a) * (dist - tail));
        c.lineTo(x, y);
        c.stroke();
        c.fillStyle = _c('#ffffff');
        c.beginPath();
        c.arc(x, y, 1.3 * (1 - local * 0.6), 0, _tau);
        c.fill();
        c.restore();
      }
    }
    // 上升小火箭
    for (int k = 0; k < 3; k++) {
      final ph = ((st.refreshT / 1500 + k / 3) % 1).toDouble();
      final sx = math.sin((st.refreshT / 1500 + k) * 2.1) * R * 0.6;
      final sy = R * 1.25 - ph * R * 2.1;
      c.save();
      c.ga = _cl((1 - ph) * 0.85 * alpha, 0, 1);
      c.glow('#FFD166', 8);
      c.fillStyle = _c('#FFE9A8');
      c.beginPath();
      c.arc(sx, sy, 1.5, 0, _tau);
      c.fill();
      c.restore();
    }
  }

  // 完成：终场大烟花
  if (st.isDone) {
    final d = st.doneP;
    const N = 18;
    for (int i = 0; i < N; i++) {
      final a = i * _tau / N;
      final dist = R * 0.4 + _easeOutCubic(d) * R * 2.5;
      final x = math.cos(a) * dist;
      final y = math.sin(a) * dist + d * d * 18;
      final tail = R * 0.42 * (1 - d);
      c.save();
      c.ga = _cl((1 - d) * alpha, 0, 1);
      final col = cols[i % cols.length];
      c.glow(col, 10);
      c.strokeStyle = _c(col);
      c.lineWidth = 1.7 * (1 - d * 0.5);
      c.lineCap = StrokeCap.round;
      c.beginPath();
      c.moveTo(math.cos(a) * (dist - tail), math.sin(a) * (dist - tail));
      c.lineTo(x, y);
      c.stroke();
      c.fillStyle = _c('#ffffff');
      c.beginPath();
      c.arc(x, y, 1.6 * (1 - d * 0.5), 0, _tau);
      c.fill();
      c.restore();
    }
    c.save();
    c.ga = _cl((1 - d) * 0.7 * alpha, 0, 1);
    c.strokeStyle = _c('#FFD166');
    c.lineWidth = 2.6 * (1 - d) + 0.4;
    c.glow('#FFD166', 16);
    c.beginPath();
    c.arc(0, 0, R * (1 + d * 2.6), 0, _tau);
    c.stroke();
    c.restore();
  }
  c.restore();
}
