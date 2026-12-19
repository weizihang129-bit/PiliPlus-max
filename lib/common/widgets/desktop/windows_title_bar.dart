import 'package:PiliPlus/utils/desktop/window_controller.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

/// Windows 专属：自绘窗口标题栏（2.2.1.76）。
///
/// 参照哔哩哔哩电脑版顶部标题栏并结合本软件布局：原生标题栏由
/// `Window.titleBarStyle = TitleBarStyle.hidden` 隐藏，全应用顶部由本组件接管：
/// 左侧「返回 + PiliPlus max 品牌字标」，中部为窗口拖动区（[DragToMoveArea]：
/// 拖动、双击最大化/还原、右键系统菜单），右侧「搜索胶囊（跳转 /search）+
/// 分隔线 + 最小化/最大化(还原)/关闭」按钮。
/// 所有颜色取当前 `colorScheme`（浅色 / 深色 / 主题装扮双形态自动跟随），
/// 仅关闭按钮悬停使用 Windows 原生标题栏语义红 `#E81123`。
///
/// 挂载位置：`lib/main.dart` 的 `_builder`，仅 Windows 且
/// `Pref.showWindowTitleBar` 为 true 时包裹在应用根内容上方；
/// 窗口全屏 / 桌面画中画时通过 [WindowController.titleBarSuppressed] 隐藏。

/// 路由栈观察者：跟踪可返回状态，供标题栏返回按钮切换可用/置灰样式。
///
/// 标题栏位于 Navigator 之上，无法用 `ModalRoute.of(context)`，因此由
/// `GetMaterialApp.navigatorObservers` 注入本观察者。
class TitleBarRouteObserver extends NavigatorObserver {
  final ValueNotifier<bool> canPop = ValueNotifier(false);
  final List<Route<dynamic>> _routes = <Route<dynamic>>[];

  void _sync() => canPop.value = _routes.length > 1;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.add(route);
    _sync();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _sync();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _sync();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (index >= 0) {
      if (newRoute != null) {
        _routes[index] = newRoute;
      } else {
        _routes.removeAt(index);
      }
      _sync();
    }
  }
}

final titleBarRouteObserver = TitleBarRouteObserver();

/// Windows 自绘标题栏宿主：标题栏 + 应用内容（纵向排列）。
class WindowsTitleBarHost extends StatelessWidget {
  const WindowsTitleBarHost({
    super.key,
    required this.child,
    required this.onBack,
  });

  final Widget child;

  /// 返回按钮回调（与 `main.dart` 的 `_onBack` 一致：先关 SmartDialog 再 pop）。
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final controller = WindowController.instance;
    return ValueListenableBuilder<bool>(
      valueListenable: controller.titleBarSuppressed,
      builder: (context, suppressed, _) {
        if (suppressed) {
          return child;
        }
        return Column(
          children: [
            WindowsTitleBar(onBack: onBack),
            Expanded(child: child),
          ],
        );
      },
    );
  }
}

/// 自绘标题栏本体（高 48dp）。
class WindowsTitleBar extends StatelessWidget {
  const WindowsTitleBar({super.key, required this.onBack});

  final VoidCallback onBack;

  static const double barHeight = 48;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: barHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.surface,
          border: Border(
            bottom: BorderSide(
              color: colorScheme.outline.withValues(alpha: 0.08),
            ),
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            // 搜索胶囊宽度随窗口宽度收缩；< 720dp 时隐藏，避免挤压窗口按钮。
            final double searchWidth = width >= 1100
                ? 280
                : (width >= 720 ? 200 : 0);
            return Row(
              children: [
                _BackButton(onTap: onBack),
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Text(
                    'PiliPlus max',
                    style: TextStyle(
                      fontSize: 17,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.3,
                      color: colorScheme.primary,
                    ),
                  ),
                ),
                // 拖动区：拖动移动窗口、双击最大化/还原、右键系统菜单。
                const Expanded(
                  child: DragToMoveArea(
                    child: SizedBox.expand(),
                  ),
                ),
                if (searchWidth > 0) ...[
                  _SearchPill(width: searchWidth),
                  const SizedBox(width: 12),
                ] else
                  const SizedBox(width: 8),
                Container(
                  width: 1,
                  height: 20,
                  color: colorScheme.outlineVariant,
                ),
                _WindowButton(
                  icon: _CaptionIcon.minimize,
                  onPressed: () => WindowController.instance.window?.minimize(),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable:
                      WindowController.instance.isMaximizedListenable,
                  builder: (context, maximized, _) {
                    return MaximizeButtonArea(
                      child: _WindowButton(
                        icon: maximized
                            ? _CaptionIcon.restore
                            : _CaptionIcon.maximize,
                        onPressed: () {
                          final window = WindowController.instance.window;
                          if (window == null) return;
                          if (maximized) {
                            window.unmaximize();
                          } else {
                            window.maximize();
                          }
                        },
                      ),
                    );
                  },
                ),
                _WindowButton(
                  icon: _CaptionIcon.close,
                  isClose: true,
                  // 走 window.close() → WindowController 的 WindowCloseRequestedEvent，
                  // 复用既有「关闭时最小化到托盘 / 退出」逻辑。
                  onPressed: () => WindowController.instance.window?.close(),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder<bool>(
      valueListenable: titleBarRouteObserver.canPop,
      builder: (context, canPop, _) {
        final iconColor = colorScheme.onSurfaceVariant.withValues(
          alpha: canPop ? 1 : 0.38,
        );
        return _Pressable(
          width: 44,
          height: WindowsTitleBar.barHeight,
          onTap: onTap,
          builder: (context, hovered, pressed) {
            final bg = pressed
                ? colorScheme.onSurface.withValues(alpha: 0.14)
                : (hovered
                    ? colorScheme.onSurface.withValues(alpha: 0.08)
                    : Colors.transparent);
            return DecoratedBox(
              decoration: BoxDecoration(color: bg),
              child: Center(
                child: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 16,
                  color: iconColor,
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _SearchPill extends StatelessWidget {
  const _SearchPill({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return _Pressable(
      width: width,
      height: 32,
      onTap: () => Get.toNamed('/search'),
      builder: (context, hovered, pressed) {
        final alpha = pressed ? 0.12 : (hovered ? 0.09 : 0.06);
        return DecoratedBox(
          decoration: BoxDecoration(
            color: colorScheme.onSurface.withValues(alpha: alpha),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.only(left: 14, right: 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '搜索你感兴趣的内容',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.2,
                      color: colorScheme.onSurface.withValues(alpha: 0.52),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: colorScheme.onSurface.withValues(alpha: 0.78),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

enum _CaptionIcon { minimize, maximize, restore, close }

class _WindowButton extends StatelessWidget {
  const _WindowButton({
    required this.icon,
    required this.onPressed,
    this.isClose = false,
  });

  final _CaptionIcon icon;
  final VoidCallback? onPressed;
  final bool isClose;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return _Pressable(
      width: 46,
      height: WindowsTitleBar.barHeight,
      onTap: onPressed,
      builder: (context, hovered, pressed) {
        var bg = Colors.transparent;
        var fg = colorScheme.onSurfaceVariant;
        if (hovered || pressed) {
          if (isClose) {
            // Windows 原生标题栏关闭按钮语义红。
            bg = const Color(0xFFE81123);
            fg = Colors.white;
          } else {
            bg = colorScheme.onSurface.withValues(alpha: pressed ? 0.14 : 0.08);
          }
        }
        return DecoratedBox(
          decoration: BoxDecoration(color: bg),
          child: Center(
            child: CustomPaint(
              size: const Size(12, 12),
              painter: _CaptionPainter(icon, fg),
            ),
          ),
        );
      },
    );
  }
}

/// 鼠标悬停 / 按下状态容器（用于返回、搜索胶囊、窗口按钮）。
class _Pressable extends StatefulWidget {
  const _Pressable({
    required this.width,
    required this.height,
    required this.builder,
    this.onTap,
  });

  final double width;
  final double height;
  final VoidCallback? onTap;
  final Widget Function(BuildContext context, bool hovered, bool pressed)
      builder;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered || _pressed) {
          setState(() {
            _hovered = false;
            _pressed = false;
          });
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) {
          if (widget.onTap != null && !_pressed) setState(() => _pressed = true);
        },
        onTapCancel: () {
          if (_pressed) setState(() => _pressed = false);
        },
        onTapUp: (_) {
          if (_pressed) setState(() => _pressed = false);
        },
        onTap: widget.onTap,
        child: SizedBox(
          width: widget.width,
          height: widget.height,
          child: widget.builder(context, _hovered, _pressed),
        ),
      ),
    );
  }
}

class _CaptionPainter extends CustomPainter {
  _CaptionPainter(this.icon, this.color);

  final _CaptionIcon icon;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    final w = size.width;
    final h = size.height;
    switch (icon) {
      case _CaptionIcon.minimize:
        canvas.drawLine(Offset(0.5, h / 2), Offset(w - 0.5, h / 2), paint);
        break;
      case _CaptionIcon.maximize:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(1.2, 1.2, w - 2.4, h - 2.4),
            const Radius.circular(1.6),
          ),
          paint,
        );
        break;
      case _CaptionIcon.restore:
        // 前框
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(0.9, 3.1, 7.9, 7.9),
            const Radius.circular(1.4),
          ),
          paint,
        );
        // 后框（只描上、右、右下折角）
        final back = Path()
          ..moveTo(3.6, 3.1)
          ..lineTo(3.6, 2.5)
          ..quadraticBezierTo(3.6, 1.2, 4.9, 1.2)
          ..lineTo(9.9, 1.2)
          ..quadraticBezierTo(11.1, 1.2, 11.1, 2.4)
          ..lineTo(11.1, 7.4)
          ..quadraticBezierTo(11.1, 8.6, 9.9, 8.6)
          ..lineTo(9.3, 8.6);
        canvas.drawPath(back, paint);
        break;
      case _CaptionIcon.close:
        canvas
          ..drawLine(const Offset(1.2, 1.2), Offset(w - 1.2, h - 1.2), paint)
          ..drawLine(Offset(w - 1.2, 1.2), const Offset(1.2, 10.8), paint);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _CaptionPainter oldDelegate) =>
      oldDelegate.icon != icon || oldDelegate.color != color;
}
