import 'package:PiliPlus/models/common/dynamic/dynamic_badge_mode.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/models/theme_skin.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 主题装扮的底部导航栏：插画底栏 + 取自插画的圆形图标。
///
/// 底栏图标区高 84dp，另加系统底部安全区；选中项带主题高亮色微光。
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
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            skin.tailBg,
            fit: BoxFit.fill,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
          Obx(() {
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
    final iconHeight = selected ? 40.0 : 36.0;
    final icon = Image.asset(
      iconPath,
      height: iconHeight,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => SizedBox(height: iconHeight),
    );
    final label = Text(
      type.label,
      maxLines: 1,
      style: TextStyle(
        fontSize: 11,
        height: 1.1,
        letterSpacing: 0.5,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        color: selected ? skin.tailSelected : skin.tail,
        shadows: [
          Shadow(
            color: skin.isDark
                ? const Color(0xCC000000)
                : const Color(0x99FFFFFF),
            blurRadius: 3,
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
                children: [
                  if (selected)
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: skin.tailSelected.withValues(alpha: 0.55),
                            blurRadius: 10,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                    ),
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
