import 'package:PiliPlus/models/common/dynamic/dynamic_badge_mode.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/models/theme_skin.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 主题装扮的底部导航栏：插画底栏 + 取自插画的圆形图标。
///
/// 底栏总高 84dp（按钮区）+ 系统底部安全区；底栏插画（1242×329，含 84dp 按钮区 +
/// 底部安全区）整高铺满、不留渐变留白，图标与文字仍排在顶部 84dp 按钮区内。
/// 选中项带主题高亮色微光。
class ThemeSkinBottomBar extends StatelessWidget {
  const ThemeSkinBottomBar({
    super.key,
    required this.skin,
    required this.controller,
  });

  final ThemeSkin skin;
  final MainController controller;

  static const double barHeight = 84;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Container(
      height: barHeight + bottomInset,
      color: skin.bg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 底栏插画满铺：cover + topCenter —— 有安全区时近乎 1:1 整高显示，
          // 无安全区时按宽缩放裁掉底部，安全区更大时按高居中裁切左右，均无留白
          Image.asset(
            skin.tailBg,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
          // 底栏顶部高光线（样张 .tail::before：1.6px，acc50→acc85→acc50）
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 1.6,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      skin.tailSelected.withValues(alpha: 0),
                      skin.tailSelected.withValues(alpha: 0.5),
                      skin.tailSelected.withValues(alpha: 0.85),
                      skin.tailSelected.withValues(alpha: 0.5),
                      skin.tailSelected.withValues(alpha: 0),
                    ],
                    stops: const [0.0, 0.18, 0.5, 0.82, 1.0],
                  ),
                ),
              ),
            ),
          ),
          // 按钮区限定在顶部 84dp：底部以安全区高度垫起，避免压到底部安全区
          Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: Obx(() {
              final selectedIndex = controller.selectedIndex.value;
              final bars = controller.navigationBars;
              return Row(
                children: [
                  for (var i = 0; i < bars.length; i++)
                    Expanded(
                      child: _buildItem(bars[i], i == selectedIndex, i),
                    ),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildItem(NavigationBarType type, bool selected, int index) {
    final iconPath = switch (type) {
      NavigationBarType.home => skin.iconMain,
      NavigationBarType.dynamics => skin.iconDynamic,
      NavigationBarType.mine => skin.iconMyself,
    };
    final iconHeight = selected ? 46.0 : 40.0;
    // 选中：2px 强调色环 + 3.5px 白环(0.9) + 10px 强调色微光；未选：1px 强调色环(0.45) + 下投影
    // 注意：Flutter 按 boxShadow 列表正序绘制（后者在上），与 CSS 声明顺序相反，故整体反排
    final icon = DecoratedBox(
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
                BoxShadow(color: skin.tailSelected, spreadRadius: 2),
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
      child: SizedBox(
        width: iconHeight,
        height: iconHeight,
        child: Image.asset(
          iconPath,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => SizedBox(height: iconHeight),
        ),
      ),
    );
    final label = Text(
      type.label,
      maxLines: 1,
      style: TextStyle(
        fontSize: 10.5,
        height: 1.1,
        letterSpacing: 1.2,
        fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
        color: selected ? skin.tailOn : skin.tail,
        shadows: selected
            ? [
                Shadow(
                  color: skin.isDark
                      ? const Color(0x80000000)
                      : const Color(0xE6FFFFFF),
                  blurRadius: 6,
                ),
              ]
            : [
                Shadow(
                  color: skin.isDark
                      ? const Color(0x99000000)
                      : const Color(0x8CFFFFFF),
                  blurRadius: skin.isDark ? 2 : 0,
                  offset: const Offset(0, 1),
                ),
              ],
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: type.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => controller.setIndex(index),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              height: 48,
              width: 64,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  if (type == NavigationBarType.dynamics)
                    _dynBadge(icon)
                  else
                    icon,
                ],
              ),
            ),
            label,
          ],
        ),
      ),
    );
  }

  /// 动态页未读徽标：数字模式显示条数，其余模式显示红点（与原有底栏一致）。
  Widget _dynBadge(Widget icon) {
    return Obx(() {
      final dynCount = controller.dynBadgeCount;
      if (dynCount <= 0 ||
          controller.dynamicBadgeMode == DynamicBadgeMode.hidden) {
        return icon;
      }
      final isNumber = controller.dynamicBadgeMode == DynamicBadgeMode.number;
      return Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          icon,
          Positioned(
            top: 2,
            right: 4,
            child: Container(
              constraints: const BoxConstraints(minWidth: 10),
              height: isNumber ? 15 : 10,
              padding: isNumber
                  ? const EdgeInsets.symmetric(horizontal: 4)
                  : null,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFFA5A57),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white, width: 1),
              ),
              child: isNumber
                  ? Text(
                      dynCount > 99 ? '99+' : '$dynCount',
                      style: const TextStyle(
                        fontSize: 9,
                        height: 1.0,
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  : null,
            ),
          ),
        ],
      );
    });
  }
}
