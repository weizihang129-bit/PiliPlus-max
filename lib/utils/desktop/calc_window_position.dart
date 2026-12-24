import 'dart:math' show max;

import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:collection/collection.dart';
import 'package:flutter/rendering.dart' show Offset, Rect, Size;
import 'package:nativeapi/nativeapi.dart' as nativeapi;
import 'package:screen_retriever/screen_retriever.dart';

const _displayManager = nativeapi.DisplayManager.instance;

nativeapi.Rectangle calcWindowBounds() {
  final windowSize = Pref.windowSize;
  final offset = calcWindowPosition(windowSize);
  return nativeapi.Rectangle(
    x: offset.dx,
    y: offset.dy,
    width: windowSize.width,
    height: windowSize.height,
  );
}

Offset calcWindowPosition(Size windowSize) {
  final displays = _displayManager.getAll();
  final cursorPosition = _displayManager.getCursorPosition().toOffset();

  final currentDisplay =
      displays.firstWhereOrNull(
        (display) => (display.position.toOffset() & display.size.toSize())
            .contains(cursorPosition),
      ) ??
      _displayManager.getPrimary();

  if (currentDisplay == null) return .zero;

  return resolveWindowPosition(
    currentDisplay.workArea.toRect(),
    windowSize,
    Pref.windowPosition,
  );
}

/// 工作区和保存的窗口左上角均为桌面绝对坐标，副屏原点可能为负。
Offset resolveWindowPosition(
  Rect workArea,
  Size windowSize,
  List<double>? savedPosition,
) {
  if (savedPosition != null && savedPosition.length >= 2) {
    final dx = savedPosition[0];
    final dy = savedPosition[1];
    if (dx >= workArea.left &&
        dy >= workArea.top &&
        dx < workArea.right - 30 &&
        dy < workArea.bottom - 30) {
      return Offset(dx, dy);
    }
  }

  // 从大屏切到小屏时避免居中导致标题栏移出工作区。
  return Offset(
    max(workArea.left, workArea.center.dx - windowSize.width / 2),
    max(workArea.top, workArea.center.dy - windowSize.height / 2),
  );
}
