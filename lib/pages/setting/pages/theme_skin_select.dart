import 'dart:io' show Platform;

import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/theme_skin_showcase.dart';
import 'package:PiliPlus/models/theme_skin.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/theme_skin_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Windows 宽版断点（逻辑 dp）：与自绘标题栏搜索胶囊显示阈值一致
/// （windows_title_bar.dart：≥720 显示 200 宽胶囊）。
const double _kWideBreakpoint = 720;

/// 宽版内容列最大宽度（居中限宽，1440/1920 下左右留白 200 / 440）。
const double _kMaxContentWidth = 1040;

/// 宽版网格单卡最小宽度（决定 3 / 4 列：inner 840 以下 3 列、以上 4 列）。
const double _kMinGridCardWidth = 210;

/// 卡片封面画幅 720×781（与 `_SkinCard` 图像区比例一致）。
const double _kSkinCoverAspectRatio = 720 / 781;

/// 卡片 meta 区高度（6 + 14×1.3 + 2 + 10.5×1.3 + 8 ≈ 47.85，取 48）。
const double _kSkinCardMetaHeight = 48;

/// 宽版卡片间距（crossAxisSpacing / mainAxisSpacing）。
const double _kWideGridSpacing = 12;

const String _kIntroText =
    '整套更换首页顶栏、动态/我的页头插画、搜索条、标签栏、页面底色、'
    '卡片、底栏、底栏图标与下拉刷新动画。'
    '每套皮肤都同时包含浅色与深色两种形态：浅色模式套用浅色形态，深色模式套用深色形态，'
    '深浅切换由「外观 → 主题模式」决定；切回「默认外观」即恢复原主题色设置。';

/// 主题装扮选择页：整套皮肤（顶栏 / 搜索条 / 标签栏 / 页面底色 / 底栏 / 底栏图标）。
///
/// 每套皮肤同时包含浅色与深色两种形态：选择是单值（一套皮肤两态通用），
/// 当前处于哪种深浅模式就预览 / 套用哪种形态；皮肤不改动应用的深浅模式，
/// 深浅切换始终由「外观 → 主题模式」决定。
///
/// Windows 桌面宽版（逻辑宽 ≥ 720）：限宽 1040 居中 + 展示区横排（hero 320×342，
/// 右栏 640×342 纵排 标题 / 名称 / 说明 / 双形态条）+ 自适应 3/4 列卡片网格；
/// 窄窗（< 720）与其它平台保持现状单列布局不变。
class ThemeSkinSelectPage extends StatefulWidget {
  const ThemeSkinSelectPage({super.key});

  @override
  State<ThemeSkinSelectPage> createState() => _ThemeSkinSelectPageState();
}

class _ThemeSkinSelectPageState extends State<ThemeSkinSelectPage> {
  /// 当前选中的皮肤 id（空串 = 默认外观）
  late String _selectedId;
  late bool _dailyRotate;

  @override
  void initState() {
    super.initState();
    _selectedId = ThemeSkinUtils.selectedId ?? '';
    _dailyRotate = Pref.themeSkinDailyRotate;
  }

  void _refresh() {
    Get.updateMyAppTheme();
    setState(() {});
  }

  Future<void> _onSelect(ThemeSkin? skin) async {
    final id = skin?.id ?? '';
    if (_selectedId == id) return;
    setState(() => _selectedId = id);
    // 单值选择：清掉 2.2.1.65 的浅 / 深双槽旧值，避免旧槽位残留干扰
    await GStorage.setting.put(SettingBoxKey.themeSkin, id);
    await GStorage.setting.put(SettingBoxKey.themeSkinLight, '');
    await GStorage.setting.put(SettingBoxKey.themeSkinDark, '');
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
    final current = ThemeSkinUtils.current;
    final isDarkNow = ThemeSkinUtils.isDarkNow;
    final modeLabel = isDarkNow ? '深色模式' : '浅色模式';
    final brightness = isDarkNow ? Brightness.dark : Brightness.light;
    final hintStyle = theme.textTheme.labelMedium?.copyWith(
      color: colorScheme.outline,
      height: 1.5,
    );
    // 展示区显示「当前实际生效」的皮肤（含每日轮换结果），两形态预览用于双形态条。
    final currentId = current?.id;
    final showcaseLight = currentId == null
        ? null
        : ThemeSkinUtils.variant(currentId, Brightness.light);
    final showcaseDark = currentId == null
        ? null
        : ThemeSkinUtils.variant(currentId, Brightness.dark);
    return SimpleScaffold(
      appBar: AppBar(title: const Text('主题装扮')),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // Windows 桌面宽版：限宽居中 + 展示区横排 + 自适应网格；
          // 窄窗（< 720）与其它平台保持现状布局。
          final isWide =
              Platform.isWindows && constraints.maxWidth >= _kWideBreakpoint;
          if (isWide) {
            return _buildWide(
              context: context,
              theme: theme,
              colorScheme: colorScheme,
              skins: skins,
              current: current,
              isDarkNow: isDarkNow,
              modeLabel: modeLabel,
              brightness: brightness,
              showcaseLight: showcaseLight,
              showcaseDark: showcaseDark,
            );
          }
          return ListView(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
            ),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Text(_kIntroText, style: hintStyle),
              ),
              if (skins.isNotEmpty)
                ThemeSkinShowcase(
                  light: showcaseLight,
                  dark: showcaseDark,
                  isDarkNow: isDarkNow,
                  rotating: _dailyRotate && current != null,
                ),
              if (skins.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    '未找到主题装扮素材（assets/theme_skins）。',
                    style: hintStyle,
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    itemCount: skins.length + 1,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                          childAspectRatio: 0.74,
                        ),
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return _DefaultSkinCard(
                          selected: _selectedId.isEmpty,
                          onTap: () => _onSelect(null),
                        );
                      }
                      final skin = skins[index - 1];
                      final variant = ThemeSkinUtils.variant(skin.id, brightness);
                      return _SkinCard(
                        skin: skin,
                        cover: variant?.cover ?? variant?.preview ?? skin.preview,
                        selected: _selectedId == skin.id,
                        onTap: () => _onSelect(skin),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 8),
              SwitchListTile(
                value: _dailyRotate,
                onChanged: _onDailyRotateChanged,
                title: const Text('每日轮换'),
                subtitle: const Text('每天自动换一套皮肤（浅色 / 深色模式都生效）'),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                child: Text(
                  current == null
                      ? '当前（$modeLabel）：默认外观（沿用应用主题设置）\n'
                            '每套皮肤都同时包含浅色与深色两种形态，跟随「外观 → 主题模式」自动套用对应形态。'
                      : '当前（$modeLabel）：${current.name} · ${current.credit}\n'
                            '每套皮肤都同时包含浅色与深色两种形态，跟随「外观 → 主题模式」自动套用对应形态。'
                            '素材仅做裁剪与取色适配，版权归原画师所有，仅限个人自用。',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.outline,
                    height: 1.6,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Windows 桌面宽版布局：内容列最大 1040 居中（左右 padding 16，内容宽 1008）。
  Widget _buildWide({
    required BuildContext context,
    required ThemeData theme,
    required ColorScheme colorScheme,
    required List<ThemeSkin> skins,
    required ThemeSkin? current,
    required bool isDarkNow,
    required String modeLabel,
    required Brightness brightness,
    required ThemeSkin? showcaseLight,
    required ThemeSkin? showcaseDark,
  }) {
    return ListView(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewPaddingOf(context).bottom + 32,
      ),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _kMaxContentWidth),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (skins.isNotEmpty)
                    ThemeSkinShowcase(
                      wide: true,
                      description: _kIntroText,
                      light: showcaseLight,
                      dark: showcaseDark,
                      isDarkNow: isDarkNow,
                      rotating: _dailyRotate && current != null,
                    ),
                  if (skins.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        '未找到主题装扮素材（assets/theme_skins）。',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colorScheme.outline,
                          height: 1.5,
                        ),
                      ),
                    )
                  else ...[
                    const SizedBox(height: 16),
                    _buildWideGrid(skins, brightness),
                  ],
                  const SizedBox(height: 16),
                  SwitchListTile(
                    value: _dailyRotate,
                    onChanged: _onDailyRotateChanged,
                    title: const Text('每日轮换'),
                    subtitle: const Text('每天自动换一套皮肤（浅色 / 深色模式都生效）'),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    child: Text(
                      current == null
                          ? '当前（$modeLabel）：默认外观（沿用应用主题设置）\n'
                                '每套皮肤都同时包含浅色与深色两种形态，跟随「外观 → 主题模式」自动套用对应形态。'
                          : '当前（$modeLabel）：${current.name} · ${current.credit}\n'
                                '每套皮肤都同时包含浅色与深色两种形态，跟随「外观 → 主题模式」自动套用对应形态。'
                                '素材仅做裁剪与取色适配，版权归原画师所有，仅限个人自用。',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.outline,
                        height: 1.6,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 宽版自适应网格：列数 = clamp(⌊内宽 / 210⌋, 2, 4)，间距 12；
  /// 卡高 = 卡宽 / 0.9218 + 48（保持封面 720×781 画幅与手机端一致）。
  Widget _buildWideGrid(List<ThemeSkin> skins, Brightness brightness) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final inner = constraints.maxWidth;
        final cols = (inner / _kMinGridCardWidth).floor();
        final crossAxisCount = cols < 2 ? 2 : (cols > 4 ? 4 : cols);
        final cardWidth =
            (inner - _kWideGridSpacing * (crossAxisCount - 1)) / crossAxisCount;
        final cardHeight =
            cardWidth / _kSkinCoverAspectRatio + _kSkinCardMetaHeight;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          itemCount: skins.length + 1,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: _kWideGridSpacing,
            mainAxisSpacing: _kWideGridSpacing,
            mainAxisExtent: cardHeight,
          ),
          itemBuilder: (context, index) {
            if (index == 0) {
              return _DefaultSkinCard(
                selected: _selectedId.isEmpty,
                onTap: () => _onSelect(null),
              );
            }
            final skin = skins[index - 1];
            final variant = ThemeSkinUtils.variant(skin.id, brightness);
            return _SkinCard(
              skin: skin,
              cover: variant?.cover ?? variant?.preview ?? skin.preview,
              selected: _selectedId == skin.id,
              onTap: () => _onSelect(skin),
            );
          },
        );
      },
    );
  }
}

/// 卡片外壳：圆角 14 / 1dp `outlineVariant α.45` 描边（选中 / 键盘焦点为 2dp `primary`）。
///
/// Windows 桌面端额外提供交互态：悬停 `onSurface α0.08` 状态层 + `primary α0.55`
/// 描边、按下 `onSurface α0.12`、键盘焦点 `onSurface α0.10` + 2dp `primary` 描边；
/// 状态层由 `InkWell` 以透明 `Material` 叠在卡片内容之上，仅 Windows 挂载；
/// 其它平台保持现状（`GestureDetector` 点击，无悬停 / 焦点样式）。
class _SkinCardShell extends StatefulWidget {
  const _SkinCardShell({
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_SkinCardShell> createState() => _SkinCardShellState();
}

class _SkinCardShellState extends State<_SkinCardShell> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final desktop = Platform.isWindows;
    final hovered = desktop && _hovered;
    final focused = desktop && _focused;
    final selected = widget.selected;
    final Color borderColor;
    final double borderWidth;
    if (selected || focused) {
      borderColor = colorScheme.primary;
      borderWidth = 2;
    } else if (hovered) {
      borderColor = colorScheme.primary.withValues(alpha: 0.55);
      borderWidth = 1;
    } else {
      borderColor = colorScheme.outlineVariant.withValues(alpha: 0.45);
      borderWidth = 1;
    }
    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: colorScheme.surfaceContainerLow,
        border: Border.all(color: borderColor, width: borderWidth),
      ),
      child: desktop
          ? Stack(
              fit: StackFit.expand,
              children: [
                widget.child,
                Positioned.fill(
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: widget.onTap,
                      onHover: (value) => setState(() => _hovered = value),
                      onFocusChange: (value) =>
                          setState(() => _focused = value),
                      hoverColor: colorScheme.onSurface.withValues(alpha: 0.08),
                      focusColor: colorScheme.onSurface.withValues(alpha: 0.10),
                      highlightColor: colorScheme.onSurface.withValues(
                        alpha: 0.12,
                      ),
                      splashColor: colorScheme.onSurface.withValues(alpha: 0.12),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ],
            )
          : widget.child,
    );
    if (desktop) {
      return card;
    }
    return GestureDetector(onTap: widget.onTap, child: card);
  }
}

class _SkinCard extends StatelessWidget {
  const _SkinCard({
    required this.skin,
    required this.cover,
    required this.selected,
    required this.onTap,
  });

  final ThemeSkin skin;

  /// 卡片封面：优先 `cover_light/dark.jpg`（按卡片画幅裁切的角色插画），
  /// 旧皮肤无 cover 字段时已由调用方回退为 preview。
  final String cover;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return _SkinCardShell(
      selected: selected,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  cover,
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
                    child: const Text(
                      '浅 · 深 双模式',
                      style: TextStyle(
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
    );
  }
}

class _DefaultSkinCard extends StatelessWidget {
  const _DefaultSkinCard({required this.selected, required this.onTap});

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return _SkinCardShell(
      selected: selected,
      onTap: onTap,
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
    );
  }
}
