import 'package:material_ui/material_ui.dart';

/// 解析皮肤配置里的颜色字符串：`#rgb` / `#rrggbb` / `#aarrggbb` / `rgb(...)` / `rgba(...)`。
Color parseSkinColor(
  String? value, {
  Color fallback = const Color(0xFF000000),
}) {
  if (value == null) return fallback;
  final s = value.trim();
  if (s.isEmpty) return fallback;
  if (s.startsWith('#')) {
    var hex = s.substring(1);
    if (hex.length == 3) {
      hex = hex.split('').map((c) => '$c$c').join();
    }
    if (hex.length == 6) {
      final v = int.tryParse(hex, radix: 16);
      if (v != null) return Color(0xFF000000 | v);
    } else if (hex.length == 8) {
      final v = int.tryParse(hex, radix: 16);
      if (v != null) return Color(v);
    }
    return fallback;
  }
  final match = RegExp(r'rgba?\(([^)]+)\)').firstMatch(s);
  if (match != null) {
    final parts = match.group(1)!.split(',').map((e) => e.trim()).toList();
    if (parts.length >= 3) {
      int channel(String v) =>
          double.tryParse(v)?.round().clamp(0, 255).toInt() ?? 0;
      var a = 255;
      if (parts.length > 3) {
        final raw = double.tryParse(parts[3]);
        if (raw != null) {
          a = raw <= 1
              ? (raw * 255).round().clamp(0, 255).toInt()
              : raw.round().clamp(0, 255).toInt();
        }
      }
      return Color.fromARGB(
        a,
        channel(parts[0]),
        channel(parts[1]),
        channel(parts[2]),
      );
    }
  }
  return fallback;
}

/// 主题装扮（皮肤）模型，对应 `assets/theme_skins/<id>/skin.json`。
///
/// 字段命名沿用 B 站官方主题配置（`color_mode` / `color` / `color_second_page` /
/// `tail_color` / `tail_color_selected` / `tail_icon_mode`），另加本 app
/// 顶栏搜索条、卡片与副文字所需的配色。
class ThemeSkin {
  ThemeSkin({
    required this.id,
    required this.name,
    required this.en,
    required this.mode,
    required this.mood,
    required this.credit,
    required this.fg,
    required this.bg,
    required this.card,
    required this.sub,
    required this.tail,
    required this.tailSelected,
    required this.accent2,
    required this.deep,
    this.tailon,
    this.badgefg,
    required this.searchBg,
    required this.searchFg,
    required this.searchHole,
    required this.preview,
    required this.headBg,
    this.headTabBg,
    required this.dynHeadBg,
    required this.mineHeadBg,
    required this.tailBg,
    required this.iconMain,
    required this.iconDynamic,
    required this.iconMyself,
    this.refresh,
  });

  factory ThemeSkin.fromJson(
    Map<String, dynamic> json, {
    required String basePath,
  }) {
    String assetPath(String? rel, String fallback) {
      final name = (rel == null || rel.isEmpty) ? fallback : rel;
      if (name.startsWith('assets/')) return name;
      return '$basePath/$name';
    }

    Color? optColor(String? v) =>
        (v == null || v.isEmpty) ? null : parseSkinColor(v);
    final fg = parseSkinColor(
      json['color'] as String?,
      fallback: const Color(0xFF212121),
    );
    final tailSelected = parseSkinColor(
      json['tail_color_selected'] as String?,
      fallback: const Color(0xFF2196F3),
    );
    final headTabRaw = json['head_tab_bg'] as String?;

    return ThemeSkin(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      en: json['en'] as String? ?? '',
      mode: json['color_mode'] as String? ?? 'light',
      mood: json['mood'] as String? ?? '',
      credit: json['credit'] as String? ?? '',
      fg: fg,
      bg: parseSkinColor(
        json['color_second_page'] as String?,
        fallback: const Color(0xFFF5F5F5),
      ),
      card: parseSkinColor(
        json['card_color'] as String?,
        fallback: const Color(0xFFFFFFFF),
      ),
      sub: parseSkinColor(
        json['sub_color'] as String?,
        fallback: const Color(0x99000000),
      ),
      tail: parseSkinColor(
        json['tail_color'] as String?,
        fallback: const Color(0xFF666666),
      ),
      tailSelected: tailSelected,
      accent2: parseSkinColor(
        json['accent2'] as String?,
        fallback: tailSelected,
      ),
      deep: parseSkinColor(json['deep'] as String?, fallback: fg),
      tailon: optColor(json['tailon'] as String?),
      badgefg: optColor(json['badgefg'] as String?),
      searchBg: parseSkinColor(
        json['search_bg'] as String?,
        fallback: const Color(0xFFFFFFFF),
      ),
      searchFg: parseSkinColor(
        json['search_fg'] as String?,
        fallback: const Color(0xFF333333),
      ),
      searchHole: parseSkinColor(
        json['search_hole'] as String?,
        fallback: const Color(0x73000000),
      ),
      preview: assetPath(json['preview'] as String?, 'preview.jpg'),
      headBg: assetPath(json['head_bg'] as String?, 'head_bg.jpg'),
      headTabBg: (headTabRaw == null || headTabRaw.isEmpty)
          ? null
          : assetPath(headTabRaw, 'head_tab_bg.jpg'),
      dynHeadBg: assetPath(
        json['dyn_head_bg'] as String?,
        'dyn_head_bg.jpg',
      ),
      mineHeadBg: assetPath(
        json['mine_head_bg'] as String?,
        'mine_head_bg.jpg',
      ),
      tailBg: assetPath(json['tail_bg'] as String?, 'tail_bg.jpg'),
      refresh: json['refresh'] is Map
          ? Map<String, dynamic>.from(json['refresh'] as Map)
          : null,
      iconMain: assetPath(
        json['tail_icon_main'] as String?,
        'tail_icon_main.png',
      ),
      iconDynamic: assetPath(
        json['tail_icon_dynamic'] as String?,
        'tail_icon_dynamic.png',
      ),
      iconMyself: assetPath(
        json['tail_icon_myself'] as String?,
        'tail_icon_myself.png',
      ),
    );
  }

  final String id;
  final String name;
  final String en;

  /// `light` / `dark`
  final String mode;
  final String mood;
  final String credit;

  /// 前景色（正文/图标/标签栏选中下划线）
  final Color fg;

  /// 页面底色
  final Color bg;

  /// 卡片底色（可为半透明）
  final Color card;

  /// 副文字色（可为半透明）
  final Color sub;

  /// 底栏未选中项颜色
  final Color tail;

  /// 底栏选中项（及主题强调）颜色
  final Color tailSelected;

  /// 次级强调色（3.0：如动态 UP 栏「全部」头像渐变起点，缺省=tailSelected）
  final Color accent2;

  /// 深强调色（3.0：浅色主题的徽标文字/描边用色，缺省=fg）
  final Color deep;

  /// 底栏选中标签色（3.0 可选覆盖，缺省按 v3 规则派生）
  final Color? tailon;

  /// 徽标前景色（3.0 可选覆盖，缺省按 v3 规则派生）
  final Color? badgefg;

  /// 搜索胶囊底色
  final Color searchBg;

  /// 搜索图标/前景色
  final Color searchFg;

  /// 搜索框占位文字色
  final Color searchHole;

  final String preview;
  final String headBg;

  /// 首页标签行切图（2.0 旧皮肤用；3.0 首页页头为单图 1179×396，此字段为 null）
  final String? headTabBg;

  /// 动态页页头插画（1179×252）
  final String dynHeadBg;

  /// 我的页页头插画（1179×531）
  final String mineHeadBg;
  final String tailBg;
  final String iconMain;
  final String iconDynamic;
  final String iconMyself;

  /// 下拉刷新专属母题：`{motif, accent, accent2, soft}`（可缺省，按色板兜底）
  final Map<String, dynamic>? refresh;

  bool get isDark => mode == 'dark';

  /// 底栏选中标签色：显式 tailon 优先；深色=强调色，浅色=强调色调暗到 84%
  Color get tailOn =>
      tailon ?? (isDark ? tailSelected : _shade(tailSelected, 0.84));

  /// 徽标前景色：显式 badgefg 优先；深色=强调色，浅色=深强调色
  Color get badgeFg => badgefg ?? (isDark ? tailSelected : deep);

  static Color _shade(Color c, double f) => Color.fromARGB(
    255,
    (c.r * 255 * f).round().clamp(0, 255).toInt(),
    (c.g * 255 * f).round().clamp(0, 255).toInt(),
    (c.b * 255 * f).round().clamp(0, 255).toInt(),
  );

  /// 卡片底色（半透明色先与页面底色混合，避免卡片透出下层内容）
  Color get cardColor => Color.alphaBlend(card, bg);

  /// 副文字色（不透明版本，用于 ColorScheme.onSurfaceVariant）
  Color get subColor => Color.alphaBlend(sub, bg);

  late final ColorScheme colorScheme = _buildColorScheme();

  ColorScheme _buildColorScheme() {
    final brightness = isDark ? Brightness.dark : Brightness.light;
    final seed = ColorScheme.fromSeed(
      seedColor: tailSelected,
      brightness: brightness,
    );
    final cardOpaque = cardColor;
    final subOpaque = subColor;
    return seed.copyWith(
      primary: tailSelected,
      onPrimary: _onColor(tailSelected),
      primaryContainer: Color.alphaBlend(
        tailSelected.withValues(alpha: 0.18),
        bg,
      ),
      onPrimaryContainer: fg,
      secondary: tail,
      onSecondary: _onColor(tail),
      secondaryContainer: cardOpaque,
      onSecondaryContainer: fg,
      tertiary: tailSelected,
      onTertiary: _onColor(tailSelected),
      surface: bg,
      onSurface: fg,
      onSurfaceVariant: subOpaque,
      surfaceContainerLowest: cardOpaque,
      surfaceContainerLow: cardOpaque,
      surfaceContainer: cardOpaque,
      surfaceContainerHigh: cardOpaque,
      surfaceContainerHighest: cardOpaque,
      outline: subOpaque,
      outlineVariant: subOpaque.withValues(alpha: 0.5),
      inverseSurface: fg,
      onInverseSurface: bg,
    );
  }

  static Color _onColor(Color color) =>
      color.computeLuminance() > 0.5 ? Colors.black : Colors.white;
}
