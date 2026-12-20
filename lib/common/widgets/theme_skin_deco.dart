import 'dart:io' show Platform;

import 'package:PiliPlus/models/theme_skin.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/utils/theme_skin_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Windows 宽屏主题装扮「无卡片留白装饰」（2.2.1.88）。
///
/// 仅在 **Windows + 侧边栏布局（`!useBottomNav` 且非竖屏）+ 命中主题皮肤 + 主路由**
/// 时渲染，且只叠加在页面原生留白（不新增区块、不参与布局、不改任何 padding/高度）：
/// - S1 [ThemeSkinRailArt]：侧栏最后一项导航以下原生空白 → 贴边满宽贴底的融合插画
///   （`skin.cover`，`BoxFit.cover` 顶部对齐；顶部仅做 0~5% 微渐隐，只盖头顶以上天空）；
/// - S2 [ThemeSkinFooterArt]：内容区底层右下/左下 → 高度 = 该页原生底部留白
///   （首页/动态 100dp、我的 150dp）的融合页脚插画（`skin.tailBg`，整幅等比显示；
///   景物端做 18~50% 横向渐隐 + 顶部 0~11% 微渐隐，渐隐区均避开角色头部）；
/// - S3 [ThemeSkinRowOrnament]：顶部控件行端空白 → 30dp 圆形角色徽章挂件。
///
/// 渐隐用 `colorScheme.surface` 渐变叠加实现（无模糊、无卡片边框/圆角/投影），
/// 所有装饰 `IgnorePointer` + `ExcludeSemantics`；素材缺失/加载失败静默降级为无装饰。
/// 逐套参数由各皮肤 `cover` / `tail_bg` 的头部 bbox 实测定值（见 2.2.1.88 交付说明）。
abstract final class ThemeSkinDeco {
  /// 行挂件直径（dp）。
  static const double ornamentSize = 30;

  /// 顶部微渐隐渐变（`surface` 顶不透明 → 底透明）。
  static LinearGradient _topFade(Color surface) => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      surface,
      surface.withValues(alpha: 0.60),
      surface.withValues(alpha: 0),
    ],
    stops: const [0.0, 0.42, 1.0],
  );

  /// 景物端横向渐隐渐变（不透明端 → 透明端，剖线为 1.0 / 0.96 / 0.60 / 0）。
  ///
  /// [fadeExtent] 是实际渐隐段长度，[bleed] 是不透明端在渐隐段之外额外延伸的
  /// 纯 `surface` 实色长度（同单位）。2.2.1.89：渐隐层改成在父坐标里绘制后，
  /// 不透明端可越过图像外缘，整列盖住图像边缘的抗锯齿半像素（消除 1px 竖线）。
  static LinearGradient _sideFade(
    Color surface, {
    required bool opaqueLeft,
    required double fadeExtent,
    double bleed = 0,
  }) {
    final total = fadeExtent + bleed;
    final b = total > 0 ? (bleed / total).clamp(0.0, 1.0) : 0.0;
    final span = total > 0 ? (fadeExtent / total) : 0.0;
    return LinearGradient(
      begin: opaqueLeft ? Alignment.centerLeft : Alignment.centerRight,
      end: opaqueLeft ? Alignment.centerRight : Alignment.centerLeft,
      colors: [
        surface,
        surface,
        surface.withValues(alpha: 0.96),
        surface.withValues(alpha: 0.60),
        surface.withValues(alpha: 0),
      ],
      stops: [0.0, b, b + 0.12 * span, b + 0.34 * span, 1.0],
    );
  }
}

/// 是否展示 Windows 宽屏留白装饰。
///
/// 读取 `MediaQuery.isPortraitOf` 建立依赖，窗口跨断点 / 切横竖屏时实时显隐。
bool showWideSkinDeco(BuildContext context) {
  if (!Platform.isWindows) return false;
  if (ThemeSkinUtils.current == null) return false;
  final route = ModalRoute.of(context);
  if (route == null || !route.isFirst) return false;
  if (!Get.isRegistered<MainController>()) return false;
  if (Get.find<MainController>().useBottomNav) return false;
  return !MediaQuery.isPortraitOf(context);
}

class _S1Tune {
  const _S1Tune(this.x, this.topFade, {this.useMineHead = false});

  /// `cover` 横向取景 0..1（0 = 左对齐 0%，0.5 = 居中 50%，1 = 右对齐 100%）。
  final double x;

  /// 顶部 `surface` 微渐隐占侧栏底饰高度比例（只允许落在头顶以上天空）。
  final double topFade;

  /// `cover` 源图本身把脸裁在画幅边缘时，改用 `skin.mineHeadBg` 取景。
  final bool useMineHead;
}

/// S1 逐套参数 `[浅色, 深色]`（按各 cover 头部 bbox 定值）。
const Map<String, List<_S1Tune>> _kS1Tune = {
  'miku': [_S1Tune(0.5, 0), _S1Tune(0.5, 0.02)],
  'reimu': [_S1Tune(0, 0.05), _S1Tune(0.5, 0.02)],
  'marisa': [_S1Tune(0.5, 0.01), _S1Tune(0.5, 0.05)],
  'saber': [_S1Tune(0.5, 0.03), _S1Tune(0.5, 0.05)],
  'rem': [_S1Tune(0.5, 0.05), _S1Tune(0.5, 0.05)],
  'sakura': [_S1Tune(0.5, 0.05), _S1Tune(0.5, 0.05)],
  'yorha': [_S1Tune(0.5, 0.05), _S1Tune(0.5, 0.05)],
  'erii': [_S1Tune(0.5, 0.05), _S1Tune(0.5, 0.05)],
  // 狂三深色：cover_dark 源图把脸部右缘裁在画幅边上 → 改用同套 mineHeadBg 取景
  'kurumi': [
    _S1Tune(0.5, 0.05),
    _S1Tune(0.57, 0.02, useMineHead: true),
  ],
  'violet': [_S1Tune(0.5, 0.05), _S1Tune(0.5, 0.05)],
  'frieren': [_S1Tune(0.5, 0.05), _S1Tune(0.5, 0.02)],
  'nezuko': [_S1Tune(0.5, 0.04), _S1Tune(0.5, 0.03)],
};

const List<_S1Tune> _kS1Default = [_S1Tune(0.5, 0.05), _S1Tune(0.5, 0.05)];

class _S2Tune {
  const _S2Tune(this.anchorLeft, this.fadeWidth, this.topFade);

  /// true = 贴内容区左缘（左下），右端景物渐隐；false = 贴右缘（右下），左端景物渐隐。
  final bool anchorLeft;

  /// 景物端渐隐宽度占图宽比例。
  final double fadeWidth;

  /// 顶部微渐隐高度占图高比例。
  final double topFade;
}

/// S2 逐套参数 `[浅色, 深色]`（按各 tail_bg 头部 bbox 定值）。
const Map<String, List<_S2Tune>> _kS2Tune = {
  'miku': [_S2Tune(true, 0.32, 0), _S2Tune(false, 0.22, 0.10)],
  'reimu': [_S2Tune(false, 0.22, 0.08), _S2Tune(false, 0.34, 0.11)],
  'marisa': [_S2Tune(true, 0.45, 0.11), _S2Tune(true, 0.40, 0.11)],
  'saber': [_S2Tune(true, 0.50, 0.11), _S2Tune(false, 0.18, 0.08)],
  'rem': [_S2Tune(false, 0.50, 0.11), _S2Tune(false, 0.50, 0.11)],
  'sakura': [_S2Tune(true, 0.40, 0.11), _S2Tune(false, 0.50, 0.11)],
  'yorha': [_S2Tune(false, 0.24, 0.08), _S2Tune(false, 0.50, 0.11)],
  'erii': [_S2Tune(false, 0.26, 0.08), _S2Tune(false, 0.50, 0.11)],
  'kurumi': [_S2Tune(true, 0.40, 0.06), _S2Tune(false, 0.46, 0.11)],
  'violet': [_S2Tune(false, 0.50, 0.11), _S2Tune(false, 0.28, 0.08)],
  'frieren': [_S2Tune(false, 0.50, 0.11), _S2Tune(false, 0.32, 0)],
  'nezuko': [_S2Tune(true, 0.40, 0.11), _S2Tune(true, 0.26, 0)],
};

const List<_S2Tune> _kS2Default = [
  _S2Tune(false, 0.50, 0.11),
  _S2Tune(false, 0.50, 0.11),
];

/// S1 侧栏底部融合底饰（贴边满宽、贴窗口底、无卡片）。
///
/// 由 [MainApp] 放进侧栏 `Stack` 底部（位于导航内容之下）；
/// 高度由调用方按「导航块以下可用空白」算出（[height]：110~196dp）。
class ThemeSkinRailArt extends StatelessWidget {
  const ThemeSkinRailArt({super.key, required this.skin, required this.height});

  final ThemeSkin skin;
  final double height;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    final tune =
        (_kS1Tune[skin.id] ?? _kS1Default)[skin.isDark ? 1 : 0];
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRect(
            child: Image.asset(
              tune.useMineHead
                  ? skin.mineHeadBg
                  : (skin.cover ?? skin.preview),
              fit: BoxFit.cover,
              // 顶部对齐：整幅高度完整（只左右裁），头部 100% 保留
              alignment: Alignment(tune.x * 2 - 1, -1),
              filterQuality: FilterQuality.medium,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
          if (tune.topFade > 0)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: height * tune.topFade,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: ThemeSkinDeco._topFade(surface),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// S2 内容区融合页脚插画（底层、无卡片；高 = 该页原生底部留白 100/150dp）。
///
/// 由 [MainApp] 铺在 `body` 底层（页面内容之下）；[height] 传当前页底部留白高度。
///
/// 2.2.1.89：图像与渐隐层改为在**同一个父坐标 Stack** 里绘制，且渐隐层的不透明端
/// 越过图像外缘（`_fadeBleed` / 延伸到父左缘）：图像高×1242/329 的盒宽落在小数
/// 物理像素上时，图像外缘的抗锯齿半像素会从旧版「盒内叠加层」下透出一列 1px
/// 竖线（景物端深色处明显），外延后整列被不透明 `surface` 盖住。
class ThemeSkinFooterArt extends StatelessWidget {
  const ThemeSkinFooterArt({
    super.key,
    required this.skin,
    required this.height,
  });

  final ThemeSkin skin;

  /// 首页 / 动态 100dp，我的 150dp（= 各页 `SliverPadding/ListView` 现有底部留白）。
  final double height;

  /// 皮肤 `tail_bg` 原始宽高比（1242×329）。
  static const double _aspect = 1242 / 329;

  /// 渐隐层不透明端越过图像外缘的最小外延（dp），盖住抗锯齿半像素。
  static const double _fadeBleed = 2;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    final tune =
        (_kS2Tune[skin.id] ?? _kS2Default)[skin.isDark ? 1 : 0];
    final width = height * _aspect;
    return SizedBox(
      width: double.infinity,
      height: height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final avail = constraints.hasBoundedWidth
              ? constraints.maxWidth
              : width;
          // 窄窗（内容区宽 < 图宽）等比缩小，保持整幅构图与渐隐比例
          final dispW = avail < width ? avail : width;
          final dispH = dispW / _aspect;
          final imgLeft = tune.anchorLeft ? 0.0 : avail - dispW;
          final fadeExtent = dispW * tune.fadeWidth;
          // 横向渐隐层（父坐标）：不透明端在图像外缘之外留出实色外延
          double? fadeLeft;
          double fadeW = 0;
          double bleed = 0;
          if (fadeExtent > 0) {
            if (tune.anchorLeft) {
              // 图像贴左、景物端在右：渐隐层占图像右端，向右越过图像右缘
              bleed = (avail - dispW).clamp(0.0, _fadeBleed);
              fadeLeft = dispW - fadeExtent;
              fadeW = fadeExtent + bleed;
            } else {
              // 图像贴右、景物端在左：渐隐层自父左缘起（外延 = 图像左侧空白）
              bleed = imgLeft > 0 ? imgLeft : 0.0;
              fadeLeft = 0;
              fadeW = fadeExtent + bleed;
            }
          }
          return Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned(
                left: tune.anchorLeft ? 0 : null,
                right: tune.anchorLeft ? null : 0,
                bottom: 0,
                width: dispW,
                height: dispH,
                child: Image.asset(
                  skin.tailBg,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
              if (tune.topFade > 0)
                Positioned(
                  left: imgLeft,
                  top: 0,
                  width: dispW,
                  height: dispH * tune.topFade,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: ThemeSkinDeco._topFade(surface),
                    ),
                  ),
                ),
              if (fadeW > 0)
                Positioned(
                  left: fadeLeft,
                  top: 0,
                  bottom: 0,
                  width: fadeW,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: ThemeSkinDeco._sideFade(
                        surface,
                        opaqueLeft: !tune.anchorLeft,
                        fadeExtent: fadeExtent,
                        bleed: bleed,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// S3 顶部控件行端角色徽章挂件（30dp 圆，非卡片）。
///
/// 仅叠在控件行外侧空白（首页 TabBar 行右端 / 动态 `+` 钮左侧 / 我的工具栏左端），
/// 不遮挡任何文字与点击热区；加载中不绘制、失败静默消失。
class ThemeSkinRowOrnament extends StatelessWidget {
  const ThemeSkinRowOrnament({
    super.key,
    required this.skin,
    required this.iconPath,
    this.size = ThemeSkinDeco.ornamentSize,
  });

  final ThemeSkin skin;
  final String iconPath;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: 0.95,
      child: Image.asset(
        iconPath,
        width: size,
        height: size,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (frame == null && !wasSynchronouslyLoaded) {
            // 加载中：不占位、不绘制任何占位（绝对定位叠加层，无布局影响）
            return SizedBox(width: size, height: size);
          }
          return DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: skin.tailSelected.withValues(alpha: 0.45),
                  spreadRadius: 1,
                ),
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: skin.isDark ? 0.45 : 0.25,
                  ),
                  offset: const Offset(0, 2),
                  blurRadius: 5,
                ),
              ],
            ),
            child: ClipOval(child: child),
          );
        },
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      ),
    );
  }
}

/// 侧栏导航角色徽章（Windows 宽屏皮肤模式，与手机底栏 `ThemeSkinBottomBar`
/// 同规格的圆形角色图标：未选 34dp / 选中 38dp + 2dp 强调环 + 白环 + 微光）。
class ThemeSkinNavMedallion extends StatelessWidget {
  const ThemeSkinNavMedallion({
    super.key,
    required this.skin,
    required this.iconPath,
    this.selected = false,
  });

  final ThemeSkin skin;
  final String iconPath;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final size = selected ? 38.0 : 34.0;
    return SizedBox(
      width: 38,
      height: 38,
      child: Center(
        child: Image.asset(
          iconPath,
          width: size,
          height: size,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          frameBuilder: (context, child, frame, wasSync) {
            if (frame == null && !wasSync) {
              return SizedBox(width: size, height: size);
            }
            return DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: skin.tailSelected.withValues(alpha: 0.85),
                          blurRadius: 10,
                        ),
                        BoxShadow(
                          color: Colors.white.withValues(alpha: 0.9),
                          spreadRadius: 3.5,
                        ),
                        BoxShadow(
                          color: skin.tailSelected,
                          spreadRadius: 2,
                        ),
                      ]
                    : [
                        BoxShadow(
                          color: skin.isDark
                              ? Colors.black.withValues(alpha: 0.45)
                              : skin.fg.withValues(alpha: 0.28),
                          offset: const Offset(0, 2),
                          blurRadius: 5,
                        ),
                        BoxShadow(
                          color: skin.tailSelected.withValues(alpha: 0.45),
                          spreadRadius: 1,
                        ),
                      ],
              ),
              child: ClipOval(child: child),
            );
          },
          errorBuilder: (_, _, _) => SizedBox(width: size, height: size),
        ),
      ),
    );
  }
}
