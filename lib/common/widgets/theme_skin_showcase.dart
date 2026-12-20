import 'package:PiliPlus/models/theme_skin.dart';
import 'package:material_ui/material_ui.dart';

/// 主题装扮设置页顶部的「当前装扮效果」展示区（2.2.1.73）。
///
/// 独立组件，位于选择页卡片网格上方：主预览为大尺寸当前形态效果图
/// （`preview_light.jpg` / `preview_dark.jpg`，480×513），下方「浅色形态 / 深色形态」
/// 双形态条同时展示两种形态并高亮当前生效的一态；未套用主题装扮（[light] 与
/// [dark] 均为 null）时显示默认外观占位态。全部颜色取自当前 `colorScheme` token。
///
/// [wide] 为 true 时切换为 Windows 桌面宽版横排：左 hero 固定 320×342，
/// 右栏 640×342 纵向居中（标题行 / 名称行 / [description] 说明 / 双形态条）；
/// 窄版走原竖排布局，代码路径不变。由页面按 `Platform.isWindows &&
/// 逻辑宽 ≥ 720` 传入。
class ThemeSkinShowcase extends StatelessWidget {
  const ThemeSkinShowcase({
    super.key,
    required this.light,
    required this.dark,
    required this.isDarkNow,
    this.rotating = false,
    this.wide = false,
    this.description,
  });

  /// 当前生效皮肤的浅色形态（无装扮 / 默认外观时为 null）。
  final ThemeSkin? light;

  /// 当前生效皮肤的深色形态（无装扮 / 默认外观时为 null）。
  final ThemeSkin? dark;

  /// 当前是否深色模式：决定主预览显示哪一形态、双形态条高亮哪一项。
  final bool isDarkNow;

  /// 是否开启「每日轮换」（开启时展示的是今日轮换皮肤，模式胶囊追加提示）。
  final bool rotating;

  /// 是否使用 Windows 桌面宽版横排布局（默认 false = 现状竖排）。
  final bool wide;

  /// 宽版右栏的说明段落（选择页把原顶部说明文案移入此处；窄版不传）。
  final String? description;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final skin = isDarkNow ? dark : light;
    final hasSkin = light != null || dark != null;
    final lightPreview = light?.preview ?? dark?.preview;
    final darkPreview = dark?.preview ?? light?.preview;
    final modePill = '${isDarkNow ? '深色模式' : '浅色模式'}'
        '${rotating ? ' · 每日轮换' : ''}';
    if (wide) {
      return _buildWide(
        context,
        colorScheme,
        skin,
        hasSkin,
        lightPreview,
        darkPreview,
        modePill,
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colorScheme.primaryContainer,
            colorScheme.surfaceContainerLow,
            colorScheme.surfaceContainerLow,
          ],
          stops: const [0.0, 0.46, 1.0],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 行1：标题 + 当前模式胶囊（高 22）
          SizedBox(
            height: 22,
            child: Row(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerLow,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.auto_awesome,
                    size: 13,
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 7),
                Text(
                  '当前装扮效果',
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                    color: colorScheme.onSurface,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    modePill,
                    style: TextStyle(
                      fontSize: 11,
                      height: 15 / 11,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 5),
          // 行2：皮肤名 + 风格词（高 24）
          SizedBox(
            height: 24,
            child: Row(
              children: [
                Text(
                  hasSkin && skin != null ? skin.name : '默认外观',
                  style: TextStyle(
                    fontSize: 17,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    hasSkin && skin != null ? skin.mood : '沿用应用主题色',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.3,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // 主预览（345×369 @393dp，480:513）
          AspectRatio(
            aspectRatio: 480 / 513,
            child: hasSkin
                ? _buildHero(
                    context,
                    colorScheme,
                    isDarkNow ? darkPreview : lightPreview,
                  )
                : _buildDefaultHero(colorScheme),
          ),
          const SizedBox(height: 10),
          // 双形态条（高 52）
          SizedBox(
            height: 52,
            child: hasSkin
                ? Row(
                    children: [
                      Expanded(
                        child: _FormChip(
                          active: !isDarkNow,
                          label: '浅色形态',
                          sub: isDarkNow ? '浅色模式下生效' : '当前生效',
                          thumb: lightPreview,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _FormChip(
                          active: isDarkNow,
                          label: '深色形态',
                          sub: isDarkNow ? '当前生效' : '深色模式下生效',
                          thumb: darkPreview,
                        ),
                      ),
                    ],
                  )
                : _buildDefaultHint(colorScheme),
          ),
        ],
      ),
    );
  }

  /// Windows 桌面宽版横排展示区（内容宽 1008 → 内边距 16 → hero 320 + 16 + 右栏 640）。
  ///
  /// 尺寸与 2.2.1.86 效果图逐项一致：hero 固定 320×342（480:513 同比例，不裁切），
  /// 右栏高 342 纵向居中：标题行 22 → 6 → 名称行 24 → 12 → 说明段落（12 / 1.6）→
  /// 12 → 双形态条 52，内容块约 185.6，上下各留白 ≈ 78。
  Widget _buildWide(
    BuildContext context,
    ColorScheme colorScheme,
    ThemeSkin? skin,
    bool hasSkin,
    String? lightPreview,
    String? darkPreview,
    String modePill,
  ) {
    final liveSkin = hasSkin ? skin : null;
    final desc = description;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colorScheme.primaryContainer,
            colorScheme.surfaceContainerLow,
            colorScheme.surfaceContainerLow,
          ],
          stops: const [0.0, 0.46, 1.0],
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 320,
            height: 342,
            child: hasSkin
                ? _buildHero(
                    context,
                    colorScheme,
                    isDarkNow ? darkPreview : lightPreview,
                  )
                : _buildDefaultHero(colorScheme),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: SizedBox(
              height: 342,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 行1：标题 + 当前模式胶囊（高 22，与窄版一致）
                  SizedBox(
                    height: 22,
                    child: Row(
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerLow,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.auto_awesome,
                            size: 13,
                            color: colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          '当前装扮效果',
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.2,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            modePill,
                            style: TextStyle(
                              fontSize: 11,
                              height: 15 / 11,
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  // 行2：皮肤名 + 风格词（高 24）；宽版皮肤名补 Flexible + ellipsis，
                  // 防止长名挤掉风格词。
                  SizedBox(
                    height: 24,
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            liveSkin?.name ?? '默认外观',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 17,
                              height: 1.25,
                              fontWeight: FontWeight.w700,
                              color: colorScheme.onSurface,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            liveSkin?.mood ?? '沿用应用主题色',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.3,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (desc != null && desc.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      desc,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.6,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.5,
                        color: colorScheme.outline,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  // 双形态条（高 52，与窄版同款胶囊）
                  SizedBox(
                    height: 52,
                    child: hasSkin
                        ? Row(
                            children: [
                              Expanded(
                                child: _FormChip(
                                  active: !isDarkNow,
                                  label: '浅色形态',
                                  sub: isDarkNow ? '浅色模式下生效' : '当前生效',
                                  thumb: lightPreview,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _FormChip(
                                  active: isDarkNow,
                                  label: '深色形态',
                                  sub: isDarkNow ? '当前生效' : '深色模式下生效',
                                  thumb: darkPreview,
                                ),
                              ),
                            ],
                          )
                        : _buildDefaultHint(colorScheme),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHero(
    BuildContext context,
    ColorScheme colorScheme,
    String? preview,
  ) {
    final borderColor = colorScheme.outlineVariant.withValues(alpha: 0.45);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (preview != null)
            Image.asset(
              preview,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => ColoredBox(
                color: colorScheme.surfaceContainerHigh,
                child: Icon(
                  Icons.image_not_supported_outlined,
                  size: 32,
                  color: colorScheme.outline,
                ),
              ),
            )
          else
            ColoredBox(color: colorScheme.surfaceContainerHigh),
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor),
              ),
            ),
          ),
          Positioned(
            left: 10,
            top: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: colorScheme.primary,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                isDarkNow ? '深色生效' : '浅色生效',
                style: TextStyle(
                  fontSize: 11,
                  height: 14 / 11,
                  fontWeight: FontWeight.w700,
                  color: colorScheme.onPrimary,
                ),
              ),
            ),
          ),
          Positioned(
            right: 10,
            top: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.42),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                '浅 · 深 双形态',
                style: TextStyle(fontSize: 10, height: 1.2, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDefaultHero(ColorScheme colorScheme) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colorScheme.primaryContainer,
            colorScheme.surfaceContainerLow,
          ],
          stops: const [0.0, 0.68],
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.palette_outlined,
              size: 30,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            '默认外观 · 沿用应用主题色',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              height: 1.3,
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '未套用主题装扮，点选下方任意装扮即可在此预览效果',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              height: 1.4,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDefaultHint(ColorScheme colorScheme) {
    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Text(
        '选择任意装扮后，这里展示浅色 / 深色双形态',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11,
          height: 1.3,
          color: colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _FormChip extends StatelessWidget {
  const _FormChip({
    required this.active,
    required this.label,
    required this.sub,
    required this.thumb,
  });

  final bool active;
  final String label;
  final String sub;
  final String? thumb;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final fg = active ? colorScheme.onPrimaryContainer : colorScheme.onSurface;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: active
            ? colorScheme.primaryContainer
            : colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: active
              ? colorScheme.primary
              : colorScheme.outlineVariant.withValues(alpha: 0.45),
          width: active ? 2 : 1,
        ),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 36,
              height: 39,
              child: thumb != null
                  ? Image.asset(
                      thumb!,
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.medium,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => ColoredBox(
                        color: colorScheme.surfaceContainerHigh,
                      ),
                    )
                  : ColoredBox(color: colorScheme.surfaceContainerHigh),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.25,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    height: 1.25,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                    color: active ? fg : colorScheme.onSurfaceVariant,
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
