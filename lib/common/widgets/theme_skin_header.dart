import 'package:PiliPlus/models/theme_skin.dart';
import 'package:material_ui/material_ui.dart';

/// 主题装扮页头的三个变体（首页 / 动态 / 我的）。
enum ThemeSkinHeaderVariant { home, dynamics, mine }

/// 主题装扮页头插画层：统一首页 / 动态 / 我的三页的页头语言。
///
/// 构图在素材侧已按「控件净空区」设计：状态栏两角安全区 → 搜索/标签带柔和纱罩 →
/// 底缘 smoothstep 渐隐到页面底色。这里按各切图原始宽高比给出显示高度，
/// 宽度撑满屏宽、零拉伸（不再用固定高度强行 BoxFit.fill 压扁）。
class ThemeSkinHeader extends StatelessWidget {
  const ThemeSkinHeader({super.key, required this.skin, required this.variant});

  final ThemeSkin skin;
  final ThemeSkinHeaderVariant variant;

  /// 切图原始比例（px）
  static const double _homeHeadAspect = 1242 / 272;
  static const double _homeTabAspect = 1242 / 144;
  static const double _dynAspect = 1242 / 272;
  static const double _mineAspect = 1242 / 560;

  /// 我的页页头显示高度（与素材等比）
  static double mineHeightOf(BuildContext context) =>
      MediaQuery.sizeOf(context).width / _mineAspect;

  Widget _img(String asset, double width, double height) {
    return Image.asset(
      asset,
      width: width,
      height: height,
      fit: BoxFit.fill,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => SizedBox(width: width, height: height),
    );
  }

  @override
  Widget build(BuildContext context) {
    final double width = MediaQuery.sizeOf(context).width;
    switch (variant) {
      case ThemeSkinHeaderVariant.home:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _img(skin.headBg, width, width / _homeHeadAspect),
            _img(skin.headTabBg, width, width / _homeTabAspect),
          ],
        );
      case ThemeSkinHeaderVariant.dynamics:
        return _img(skin.dynHeadBg, width, width / _dynAspect);
      case ThemeSkinHeaderVariant.mine:
        return _img(skin.mineHeadBg, width, width / _mineAspect);
    }
  }
}
