import 'package:PiliPlus/utils/desktop/window_controller.dart';
import 'package:PiliPlus/utils/theme_skin_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

/// Windows 专属：自绘窗口标题栏（2.2.1.76；2.2.1.81 按效果图逐项对齐）。
///
/// 参照哔哩哔哩电脑版顶部标题栏并结合本软件布局：原生标题栏由
/// `Window.titleBarStyle = TitleBarStyle.hidden` 隐藏，全应用顶部由本组件接管：
/// 左侧「返回 + PiliPlus max 品牌字标」，中部为窗口拖动区（[DragToMoveArea]：
/// 拖动、双击最大化/还原、右键系统菜单），右侧「搜索胶囊（跳转 /search）+
/// 分隔线 + 最小化/最大化(还原)/关闭」按钮。
/// 颜色取 [_TitleBarPalette]：默认外观沿用原效果图固定色板（浅 / 深各一套），
/// 命中主题装扮时跟随皮肤 `colorScheme`；仅关闭按钮悬停使用 Windows 原生
/// 标题栏语义红 `#E81123`。
///
/// 挂载位置：`lib/main.dart` 的 `_builder`，仅 Windows 且
/// `Pref.showWindowTitleBar` 为 true 时包裹在应用根内容上方；
/// 窗口全屏 / 桌面画中画时通过 [WindowController.titleBarSuppressed] 隐藏。
/// 注意：`_builder` 位于 Navigator / Material 之上，环境 `DefaultTextStyle`
/// 是 MaterialApp 内置的 `_errorTextStyle`（monospace · w900 · 黄色双下划线），
/// 因此本组件根部必须自行提供干净的 [DefaultTextStyle] 并显式指定字体与
/// `TextDecoration.none`，否则文本会继承出黄色下划线与错误字体。

/// 标题栏色板。
///
/// 默认外观（未选主题装扮）使用原效果图（2.2.1.76 mock）的固定色板，
/// 保证标题栏与效果图逐项一致；命中主题装扮时沿用皮肤 `colorScheme`
/// （皮肤色值与效果图皮肤状态一致），深浅模式各取对应一套。
class _TitleBarPalette {
  const _TitleBarPalette({
    required this.bg,
    required this.fg,
    required this.sub,
    required this.primary,
    required this.outlineVariant,
    required this.pill,
  });

  /// 标题栏底色。
  final Color bg;

  /// 主文字色（搜索占位 α0.52、图标 α0.78、悬停叠色）。
  final Color fg;

  /// 次级色（返回箭头、窗口按钮图标）。
  final Color sub;

  /// 品牌字标色。
  final Color primary;

  /// 分隔线 / 底边线。
  final Color outlineVariant;

  /// 搜索胶囊底色。
  final Color pill;

  /// 效果图字体栈：`"Microsoft YaHei UI","Microsoft YaHei",sans-serif`。
  static const String fontFamily = 'Microsoft YaHei UI';
  static const List<String> fontFamilyFallback = ['Microsoft YaHei'];

  /// 品牌字标圆体（2.2.1.88）：Nunito ExtraBold（SIL OFL，assets/fonts/nunito_extra_bold.ttf），
  /// 仅用于左上角「PiliPlus max」；其余标题栏文字仍用 [fontFamily]。
  static const String brandFontFamily = 'brand_rounded';

  /// 效果图默认浅色（mock_titlebar.py TOKENS.default_light）。
  static const _TitleBarPalette _defaultLight = _TitleBarPalette(
    bg: Color(0xFFF5FBF6),
    fg: Color(0xFF171D1A),
    sub: Color(0xFF404943),
    primary: Color(0xFF0F6B4E),
    outlineVariant: Color(0xFFC0C9C2),
    pill: Color(0xFFEAEEEB),
  );

  /// 效果图默认深色（mock_titlebar.py TOKENS.default_dark）。
  static const _TitleBarPalette _defaultDark = _TitleBarPalette(
    bg: Color(0xFF0F1512),
    fg: Color(0xFFDEE4DE),
    sub: Color(0xFFBFC9C1),
    primary: Color(0xFF88D6B2),
    outlineVariant: Color(0xFF3F4943),
    pill: Color(0xFF1D2420),
  );

  static _TitleBarPalette resolve(BuildContext context) {
    final theme = Theme.of(context);
    if (ThemeSkinUtils.forBrightness(theme.brightness) == null) {
      return theme.brightness == Brightness.dark ? _defaultDark : _defaultLight;
    }
    final colorScheme = theme.colorScheme;
    return _TitleBarPalette(
      bg: colorScheme.surface,
      fg: colorScheme.onSurface,
      sub: colorScheme.onSurfaceVariant,
      primary: colorScheme.primary,
      outlineVariant: colorScheme.outlineVariant,
      pill: Color.alphaBlend(
        colorScheme.onSurface.withValues(alpha: 0.06),
        colorScheme.surface,
      ),
    );
  }
}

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
    final palette = _TitleBarPalette.resolve(context);
    // 根部重建干净的 DefaultTextStyle，隔断 MaterialApp 的 _errorTextStyle
    // （monospace · w900 · underline · #FFFF00 · double），避免任何状态再出现黄线。
    return DefaultTextStyle(
      style: TextStyle(
        fontFamily: _TitleBarPalette.fontFamily,
        fontFamilyFallback: _TitleBarPalette.fontFamilyFallback,
        fontSize: 13,
        height: 1.2,
        fontWeight: FontWeight.w400,
        color: palette.fg,
        decoration: TextDecoration.none,
      ),
      child: SizedBox(
        height: barHeight,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: palette.bg,
            border: Border(
              // 效果图 --tbbd：ov 40%（#66）。
              bottom: BorderSide(
                color: palette.outlineVariant.withValues(alpha: 0.4),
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
                        // 2.2.1.88：品牌字标换圆体 Nunito ExtraBold（17.5px / w800 / ls 0.1），
                        // 字号、位置（left 6 垂直居中）与字色 palette.primary 不变。
                        fontFamily: _TitleBarPalette.brandFontFamily,
                        fontFamilyFallback: _TitleBarPalette.fontFamilyFallback,
                        fontSize: 17.5,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.1,
                        color: palette.primary,
                        decoration: TextDecoration.none,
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
                    color: palette.outlineVariant,
                  ),
                  _WindowButton(
                    icon: _CaptionIcon.minimize,
                    onPressed: () =>
                        WindowController.instance.window?.minimize(),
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
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = _TitleBarPalette.resolve(context);
    return ValueListenableBuilder<bool>(
      valueListenable: titleBarRouteObserver.canPop,
      builder: (context, canPop, _) {
        final iconColor = palette.sub.withValues(
          alpha: canPop ? 1 : 0.38,
        );
        return _Pressable(
          width: 44,
          height: WindowsTitleBar.barHeight,
          onTap: onTap,
          builder: (context, hovered, pressed) {
            final bg = pressed
                ? palette.fg.withValues(alpha: 0.14)
                : (hovered
                      ? palette.fg.withValues(alpha: 0.08)
                      : Colors.transparent);
            return DecoratedBox(
              decoration: BoxDecoration(color: bg),
              child: Center(
                child: CustomPaint(
                  size: const Size(16, 16),
                  painter: _ChevronPainter(iconColor),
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
    final palette = _TitleBarPalette.resolve(context);
    return _Pressable(
      width: width,
      height: 32,
      onTap: () => Get.toNamed('/search'),
      builder: (context, hovered, pressed) {
        final bg = pressed
            ? Color.alphaBlend(palette.fg.withValues(alpha: 0.1), palette.pill)
            : (hovered
                  ? Color.alphaBlend(
                      palette.fg.withValues(alpha: 0.05),
                      palette.pill,
                    )
                  : palette.pill);
        return DecoratedBox(
          decoration: BoxDecoration(
            color: bg,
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
                      fontFamily: _TitleBarPalette.fontFamily,
                      fontFamilyFallback: _TitleBarPalette.fontFamilyFallback,
                      fontSize: 13,
                      height: 1.2,
                      fontWeight: FontWeight.w400,
                      color: palette.fg.withValues(alpha: 0.52),
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: palette.fg.withValues(alpha: 0.78),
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
    final palette = _TitleBarPalette.resolve(context);
    return _Pressable(
      width: 46,
      height: WindowsTitleBar.barHeight,
      onTap: onPressed,
      builder: (context, hovered, pressed) {
        var bg = Colors.transparent;
        var fg = palette.sub;
        if (hovered || pressed) {
          if (isClose) {
            // Windows 原生标题栏关闭按钮语义红。
            bg = const Color(0xFFE81123);
            fg = Colors.white;
          } else {
            bg = palette.fg.withValues(alpha: pressed ? 0.14 : 0.08);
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

/// 返回箭头：按原效果图 SVG 规格（16dp 框、24 单位视图 `M15 5 L8 12 L15 19`、
/// 线宽 2.2、圆头圆角）绘制，替代偏大偏粗的 Material 图标字形。
class _ChevronPainter extends CustomPainter {
  _ChevronPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2 * scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    final path = Path()
      ..moveTo(15 * scale, 5 * scale)
      ..lineTo(8 * scale, 12 * scale)
      ..lineTo(15 * scale, 19 * scale);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _ChevronPainter oldDelegate) =>
      oldDelegate.color != color;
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
          if (widget.onTap != null && !_pressed) {
            setState(() => _pressed = true);
          }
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
