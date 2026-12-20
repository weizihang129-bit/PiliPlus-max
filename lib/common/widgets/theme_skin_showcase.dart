import 'package:PiliPlus/models/theme_skin.dart';
import 'package:material_ui/material_ui.dart';

/// 主题装扮设置页顶部的「当前装扮效果」展示区（2.2.1.73；2.2.1.87 双形态条可点击预览）。
///
/// 独立组件，位于选择页卡片网格上方：主预览为大尺寸当前形态效果图
/// （`preview_light.jpg` / `preview_dark.jpg`，480×513），下方「浅色形态 / 深色形态」
/// 双形态条同时展示两种形态并高亮当前查看的一态；点击另一形态胶囊可把主预览
/// 切换为该形态预览（再点真实生效项或换皮肤 / 切深浅即复位，仅影响展示、
/// 不改真实主题模式与皮肤设置）；未套用主题装扮（[light] 与 [dark] 均为 null）
/// 时显示默认外观占位态。全部颜色取自当前 `colorScheme` token。
///
/// [wide] 为 true 时切换为 Windows 桌面宽版横排：左 hero 固定 320×342，
/// 右栏 640×342 纵向居中（标题行 / 名称行 / [description] 说明 / 双形态条）；
/// 窄版走原竖排布局，代码路径不变。由页面按 `Platform.isWindows &&
/// 逻辑宽 ≥ 720` 传入。
class ThemeSkinShowcase extends StatefulWidget {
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
  State<ThemeSkinShowcase> createState() => _ThemeSkinShowcaseState();
}

class _ThemeSkinShowcaseState extends State<ThemeSkinShowcase> {
  /// 双形态条的预览选择：null = 跟随当前主题模式（默认）；
  /// 非 null = 正在预览另一形态（仅影响展示，不改真实主题模式 / 皮肤设置）。
  Brightness? _preview;

  Brightness get _currentBrightness =>
      widget.isDarkNow ? Brightness.dark : Brightness.light;

  Brightness get _viewBrightness => _preview ?? _currentBrightness;

  void _onTapForm(Brightness form) {
    setState(() {
      // 点真实生效形态 → 退出预览回到跟随模式；点另一形态 → 预览该形态
      _preview = form == _currentBrightness ? null : form;
    });
  }

  @override
  void didUpdateWidget(covariant ThemeSkinShowcase oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.light != widget.light ||
        oldWidget.dark != widget.dark ||
        oldWidget.isDarkNow != widget.isDarkNow) {
      // 更换皮肤或当前深浅变化后回到「跟随当前模式」
      _preview = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDarkNow = widget.isDarkNow;
    final skin = isDarkNow ? widget.dark : widget.light;
    final hasSkin = widget.light != null || widget.dark != null;
    final lightPreview = widget.light?.preview ?? widget.dark?.preview;
    final darkPreview = widget.dark?.preview ?? widget.light?.preview;
    final viewDark = _viewBrightness == Brightness.dark;
    final previewing = _preview != null;
    final heroPreview = hasSkin
        ? (viewDark ? darkPreview : lightPreview)
        : null;
    final badgeText = previewing
        ? (viewDark ? '深色预览' : '浅色预览')
        : (isDarkNow ? '深色生效' : '浅色生效');
    final modePill =
        '${isDarkNow ? '深色模式' : '浅色模式'}'
        '${widget.rotating ? ' · 每日轮换' : ''}';
    if (widget.wide) {
      return _buildWide(
        context,
        colorScheme,
        skin,
        hasSkin,
        lightPreview,
        darkPreview,
        modePill,
        heroPreview,
        badgeText,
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
                ? _buildHero(context, colorScheme, heroPreview, badgeText)
                : _buildDefaultHero(colorScheme),
          ),
          const SizedBox(height: 10),
          // 双形态条（高 52）
          SizedBox(
            height: 52,
            child: hasSkin
                ? _buildFormChips(lightPreview, darkPreview)
                : _buildDefaultHint(colorScheme),
          ),
        ],
      ),
    );
  }

  /// 双形态条：点击胶囊切换主预览形态（点真实生效项退出预览）。
  Widget _buildFormChips(String? lightPreview, String? darkPreview) {
    final current = _currentBrightness;
    final view = _viewBrightness;
    Widget chip(Brightness form, String label, String? thumb) {
      final isCurrent = form == current;
      final isViewing = form == view;
      final String sub;
      if (isViewing) {
        sub = isCurrent ? '当前生效' : '预览中';
      } else if (isCurrent) {
        sub = '当前生效';
      } else {
        sub = form == Brightness.dark ? '深色模式下生效' : '浅色模式下生效';
      }
      return Expanded(
        child: _FormChip(
          active: isViewing,
          label: label,
          sub: sub,
          thumb: thumb,
          onTap: () => _onTapForm(form),
        ),
      );
    }

    return Row(
      children: [
        chip(Brightness.light, '浅色形态', lightPreview),
        const SizedBox(width: 10),
        chip(Brightness.dark, '深色形态', darkPreview),
      ],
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
    String? heroPreview,
    String badgeText,
  ) {
    final liveSkin = hasSkin ? skin : null;
    final desc = widget.description;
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
                ? _buildHero(context, colorScheme, heroPreview, badgeText)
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
                        ? _buildFormChips(lightPreview, darkPreview)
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
    String badgeText,
  ) {
    final borderColor = colorScheme.outlineVariant.withValues(alpha: 0.45);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 形态切换时淡入淡出，避免硬切
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            layoutBuilder: (currentChild, previousChildren) => Stack(
              fit: StackFit.expand,
              children: [...previousChildren, ?currentChild],
            ),
            child: preview != null
                ? Image.asset(
                    preview,
                    key: ValueKey(preview),
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.medium,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => ColoredBox(
                      key: const ValueKey('showcase-preview-error'),
                      color: colorScheme.surfaceContainerHigh,
                      child: Icon(
                        Icons.image_not_supported_outlined,
                        size: 32,
                        color: colorScheme.outline,
                      ),
                    ),
                  )
                : ColoredBox(
                    key: const ValueKey('showcase-preview-empty'),
                    color: colorScheme.surfaceContainerHigh,
                  ),
          ),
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
                badgeText,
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
                style: TextStyle(
                  fontSize: 10,
                  height: 1.2,
                  color: Colors.white,
                ),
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

/// 双形态条胶囊：可点击切换主预览形态；悬停 / 按下沿用 2.2.1.86 卡片的交互色值。
class _FormChip extends StatefulWidget {
  const _FormChip({
    required this.active,
    required this.label,
    required this.sub,
    required this.thumb,
    required this.onTap,
  });

  final bool active;
  final String label;
  final String sub;
  final String? thumb;
  final VoidCallback onTap;

  @override
  State<_FormChip> createState() => _FormChipState();
}

class _FormChipState extends State<_FormChip> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final active = widget.active;
    final fg = active ? colorScheme.onPrimaryContainer : colorScheme.onSurface;
    final Color borderColor;
    final double borderWidth;
    if (active) {
      borderColor = colorScheme.primary;
      borderWidth = 2;
    } else if (_hovered || _pressed) {
      borderColor = colorScheme.primary.withValues(alpha: 0.55);
      borderWidth = 1;
    } else {
      borderColor = colorScheme.outlineVariant.withValues(alpha: 0.45);
      borderWidth = 1;
    }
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
          if (!_pressed) setState(() => _pressed = true);
        },
        onTapCancel: () {
          if (_pressed) setState(() => _pressed = false);
        },
        onTapUp: (_) {
          if (_pressed) setState(() => _pressed = false);
        },
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          foregroundDecoration: _pressed
              ? BoxDecoration(
                  color: colorScheme.onSurface.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                )
              : null,
          decoration: BoxDecoration(
            color: active
                ? colorScheme.primaryContainer
                : colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor, width: borderWidth),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 36,
                  height: 39,
                  child: widget.thumb != null
                      ? Image.asset(
                          widget.thumb!,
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
                      widget.label,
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
                      widget.sub,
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
        ),
      ),
    );
  }
}
