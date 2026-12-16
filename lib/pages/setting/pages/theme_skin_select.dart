import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/models/theme_skin.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/theme_skin_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 主题装扮选择页：整套皮肤（顶栏 / 搜索条 / 标签栏 / 页面底色 / 底栏 / 底栏图标）。
class ThemeSkinSelectPage extends StatefulWidget {
  const ThemeSkinSelectPage({super.key});

  @override
  State<ThemeSkinSelectPage> createState() => _ThemeSkinSelectPageState();
}

class _ThemeSkinSelectPageState extends State<ThemeSkinSelectPage> {
  late String _selectedId;
  late bool _followSystem;
  late bool _dailyRotate;

  @override
  void initState() {
    super.initState();
    _selectedId =
        ThemeSkinUtils.byId(Pref.themeSkin)?.id ?? ThemeSkinUtils.defaultId;
    _followSystem = Pref.themeSkinFollowSystem;
    _dailyRotate = Pref.themeSkinDailyRotate;
  }

  void _refresh() {
    Get.updateMyAppTheme();
    setState(() {});
  }

  Future<void> _onSelect(ThemeSkin? skin) async {
    final id = skin?.id ?? ThemeSkinUtils.defaultId;
    if (id == _selectedId) return;
    setState(() => _selectedId = id);
    await GStorage.setting.put(SettingBoxKey.themeSkin, skin?.id ?? '');
    if (skin != null && !skin.isDark) {
      await GStorage.setting.put(SettingBoxKey.themeSkinLight, skin.id);
    }
    _refresh();
  }

  Future<void> _onFollowSystemChanged(bool value) async {
    setState(() => _followSystem = value);
    await GStorage.setting.put(SettingBoxKey.themeSkinFollowSystem, value);
    _refresh();
  }

  Future<void> _onDailyRotateChanged(bool value) async {
    setState(() => _dailyRotate = value);
    await GStorage.setting.put(SettingBoxKey.themeSkinDailyRotate, value);
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final skins = ThemeSkinUtils.skins;
    final selectedSkin = ThemeSkinUtils.byId(_selectedId);
    final hintStyle = theme.textTheme.labelMedium?.copyWith(
      color: colorScheme.outline,
      height: 1.5,
    );
    return SimpleScaffold(
      appBar: AppBar(title: const Text('主题装扮')),
      body: ListView(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Text(
              '整套更换首页顶栏、动态/我的页头插画、搜索条、标签栏、页面底色、'
              '卡片、底栏、底栏图标与下拉刷新动画。'
              '选了皮肤后以皮肤配色为准，切回「默认外观」即恢复原主题色设置。',
              style: hintStyle,
            ),
          ),
          if (skins.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text('未找到主题装扮素材（assets/theme_skins）。', style: hintStyle),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                itemCount: skins.length + 1,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 0.8,
                ),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return _DefaultSkinCard(
                      selected: _selectedId == ThemeSkinUtils.defaultId,
                      onTap: () => _onSelect(null),
                    );
                  }
                  final skin = skins[index - 1];
                  return _SkinCard(
                    skin: skin,
                    selected: _selectedId == skin.id,
                    onTap: () => _onSelect(skin),
                  );
                },
              ),
            ),
          const SizedBox(height: 8),
          SwitchListTile(
            value: _followSystem,
            onChanged: _onFollowSystemChanged,
            title: const Text('跟随系统深浅色'),
            subtitle: const Text('系统深色时切到深色皮肤，浅色时用当前浅色皮肤'),
          ),
          SwitchListTile(
            value: _dailyRotate,
            onChanged: _onDailyRotateChanged,
            title: const Text('每日轮换'),
            subtitle: const Text('每天自动换一套浅色皮肤（深色分支仍用深色皮肤）'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: Text(
              selectedSkin == null
                  ? '当前：默认外观（沿用应用主题设置）'
                  : '当前皮肤：${selectedSkin.name} · ${selectedSkin.credit}\n'
                        '素材仅做裁剪与取色适配，版权归原画师所有，仅限个人自用。',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.outline,
                height: 1.6,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SkinCard extends StatelessWidget {
  const _SkinCard({
    required this.skin,
    required this.selected,
    required this.onTap,
  });

  final ThemeSkin skin;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: colorScheme.surfaceContainerLow,
          border: Border.all(
            color: selected
                ? colorScheme.primary
                : colorScheme.outlineVariant.withValues(alpha: 0.45),
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(
                    skin.preview,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.medium,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => ColoredBox(
                      color: colorScheme.surfaceContainerHigh,
                      child: Icon(
                        Icons.image_not_supported_outlined,
                        size: 28,
                        color: colorScheme.outline,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 6,
                    top: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.42),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        skin.isDark ? '深色' : '浅色',
                        style: const TextStyle(
                          fontSize: 10,
                          height: 1.2,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  if (selected)
                    Positioned(
                      right: 6,
                      top: 6,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: colorScheme.primary,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.check_rounded,
                          size: 15,
                          color: colorScheme.onPrimary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    skin.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    skin.mood.isEmpty ? skin.en : skin.mood,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.3,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DefaultSkinCard extends StatelessWidget {
  const _DefaultSkinCard({required this.selected, required this.onTap});

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: colorScheme.surfaceContainerLow,
          border: Border.all(
            color: selected
                ? colorScheme.primary
                : colorScheme.outlineVariant.withValues(alpha: 0.45),
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          colorScheme.primaryContainer,
                          colorScheme.surfaceContainerHigh,
                        ],
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.palette_outlined,
                          size: 34,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '不套用主题装扮',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (selected)
                    Positioned(
                      right: 6,
                      top: 6,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: colorScheme.primary,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.check_rounded,
                          size: 15,
                          color: colorScheme.onPrimary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '默认外观',
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '沿用应用主题色',
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.3,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
