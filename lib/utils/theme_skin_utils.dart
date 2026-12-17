import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'package:PiliPlus/models/theme_skin.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

/// 主题装扮（皮肤）的加载与生效解析。
///
/// 素材位于 `assets/theme_skins/`：`manifest.json` 为索引，每套皮肤一个
/// 子目录（`skin.json` + 顶栏/底栏/图标/预览图）。素材缺失或损坏时安静
/// 退回默认外观，不影响原有主题色逻辑。
///
/// 3.1 起每套皮肤都同时带浅色与深色两种形态（`skin.json` 的 `light` /
/// `dark` 子块）：当前处于浅色模式就套用该皮肤的浅色形态，处于深色模式
/// 就套用深色形态；深浅切换始终由「外观 → 主题模式」决定，皮肤不改动它。
/// 选择是单值（一套皮肤两态通用），并兼容 2.2.1.65 的浅 / 深双槽旧数据。
abstract final class ThemeSkinUtils {
  static const String assetRoot = 'assets/theme_skins';
  static const String defaultId = 'default';

  /// 皮肤列表（浅色形态为 canonical；旧单形态皮肤即其本身）
  static List<ThemeSkin> skins = const [];
  static final Map<String, ThemeSkin> _light = <String, ThemeSkin>{};
  static final Map<String, ThemeSkin> _dark = <String, ThemeSkin>{};
  static bool _loaded = false;

  static bool get isLoaded => _loaded;

  /// 读取皮肤索引与各皮肤配置（在 `runApp` 前调用一次）。
  static Future<void> init() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final manifestStr = await rootBundle.loadString(
        '$assetRoot/manifest.json',
      );
      final manifest = jsonDecode(manifestStr);
      final list = (manifest is Map ? manifest['skins'] : null) as List?;
      if (list == null || list.isEmpty) return;
      final loaded = <ThemeSkin>[];
      _light.clear();
      _dark.clear();
      for (final item in list) {
        final id = item is Map ? item['id'] as String? : null;
        if (id == null || id.isEmpty) continue;
        try {
          final skinStr = await rootBundle.loadString(
            '$assetRoot/$id/skin.json',
          );
          final map = jsonDecode(skinStr);
          if (map is Map<String, dynamic>) {
            final basePath = '$assetRoot/$id';
            final ThemeSkin light;
            final ThemeSkin dark;
            if (ThemeSkin.isDualJson(map)) {
              light = ThemeSkin.fromJson(
                map,
                basePath: basePath,
                dark: false,
              );
              dark = ThemeSkin.fromJson(map, basePath: basePath, dark: true);
            } else {
              // 旧单形态皮肤：只有一种明暗，两个槽位共用它
              light = ThemeSkin.fromJson(map, basePath: basePath);
              dark = light;
            }
            if (light.id.isNotEmpty) {
              loaded.add(light);
              _light[light.id] = light;
              _dark[dark.id] = dark;
            }
          }
        } catch (e) {
          debugPrint('ThemeSkinUtils: skip broken skin "$id": $e');
        }
      }
      skins = loaded;
    } catch (e) {
      debugPrint('ThemeSkinUtils.init error: $e');
    }
  }

  static ThemeSkin? byId(String? id) {
    if (id == null || id.isEmpty || id == defaultId) return null;
    for (final skin in skins) {
      if (skin.id == id) return skin;
    }
    return null;
  }

  /// 指定皮肤的浅色 / 深色形态（缺失时回退另一形态；id 无效返回 null）。
  static ThemeSkin? variant(String? id, Brightness brightness) {
    if (id == null || id.isEmpty || id == defaultId) return null;
    final map = brightness == Brightness.dark ? _dark : _light;
    return map[id] ?? _light[id] ?? _dark[id];
  }

  /// 当前选中的皮肤 id（单值：一套皮肤同时含浅 / 深两态）。
  /// 兼容 2.2.1.65 的双槽旧数据：依次回退读取 `themeSkinLight` / `themeSkinDark`。
  static String? get selectedId {
    final last = Pref.themeSkin;
    if (byId(last) != null) return last;
    final light = Pref.themeSkinLight;
    if (byId(light) != null) return light;
    final dark = Pref.themeSkinDark;
    if (byId(dark) != null) return dark;
    return null;
  }

  /// 每日轮换：按日期在全部皮肤里换一套（浅 / 深形态随当前模式自动取）。
  static String? _rotatedId() {
    if (skins.length < 2) return selectedId;
    final days = DateTime.now().difference(DateTime(2026, 1, 1)).inDays;
    return skins[days.abs() % skins.length].id;
  }

  /// 指定明暗槽位应套用的皮肤（供 `MyApp.getAllTheme()` 使用）。
  ///
  /// 每套皮肤都同时含浅色 / 深色形态：浅色槽取 `light` 形态，深色槽取
  /// `dark` 形态；开启「每日轮换」时按日期换一套（仅在已选皮肤时生效）；
  /// 没选过 / 素材缺失时返回 null（沿用原主题色逻辑）。
  /// 皮肤不改变应用的深浅模式，深浅切换始终由「外观 → 主题模式」决定。
  static ThemeSkin? forBrightness(Brightness brightness) {
    if (!_loaded || skins.isEmpty) return null;
    final base = selectedId;
    if (base == null) return null;
    final id = Pref.themeSkinDailyRotate ? _rotatedId() : base;
    return variant(id, brightness);
  }

  /// 当前实际生效的深浅（主题模式深色 / 浅色 / 跟随系统取系统亮度）。
  static bool get isDarkNow => switch (Pref.themeMode) {
    ThemeMode.dark => true,
    ThemeMode.light => false,
    ThemeMode.system =>
      PlatformDispatcher.instance.platformBrightness == Brightness.dark,
  };

  /// 当前实际生效的皮肤（顶栏/底栏绘制与设置页展示用）。
  static ThemeSkin? get current {
    if (!_loaded || skins.isEmpty) return null;
    return forBrightness(isDarkNow ? Brightness.dark : Brightness.light);
  }
}
