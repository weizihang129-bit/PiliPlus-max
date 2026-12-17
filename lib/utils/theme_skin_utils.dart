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
/// 皮肤不改变应用的深浅模式：浅色模式只套用浅色皮肤，深色模式只套用
/// 深色皮肤；深浅切换始终由「外观 → 主题模式」决定。
abstract final class ThemeSkinUtils {
  static const String assetRoot = 'assets/theme_skins';
  static const String defaultId = 'default';

  static List<ThemeSkin> skins = const [];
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
      for (final item in list) {
        final id = item is Map ? item['id'] as String? : null;
        if (id == null || id.isEmpty) continue;
        try {
          final skinStr = await rootBundle.loadString(
            '$assetRoot/$id/skin.json',
          );
          final map = jsonDecode(skinStr);
          if (map is Map<String, dynamic>) {
            final skin = ThemeSkin.fromJson(
              map,
              basePath: '$assetRoot/$id',
            );
            if (skin.id.isNotEmpty) loaded.add(skin);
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

  static List<ThemeSkin> get lightSkins =>
      skins.where((e) => !e.isDark).toList(growable: false);

  static List<ThemeSkin> get darkSkins =>
      skins.where((e) => e.isDark).toList(growable: false);

  /// 每日轮换：按日期在浅色套装里换一套（同一套用到当天 24 点）
  static ThemeSkin _rotate(List<ThemeSkin> light, ThemeSkin fallback) {
    if (light.length < 2) return fallback;
    final days = DateTime.now().difference(DateTime(2026, 1, 1)).inDays;
    return light[days.abs() % light.length];
  }

  /// 浅色模式槽位：只取浅色皮肤（最近选择的优先）
  static ThemeSkin? _resolveLight({required bool rotate}) {
    ThemeSkin? skin = byId(Pref.themeSkin);
    if (skin == null || skin.isDark) {
      skin = byId(Pref.themeSkinLight);
    }
    if (skin == null || skin.isDark) return null; // 没选过浅色皮肤：默认外观
    if (rotate && Pref.themeSkinDailyRotate) {
      return _rotate(lightSkins, skin);
    }
    return skin;
  }

  /// 深色模式槽位：只取深色皮肤（最近选择的优先）
  static ThemeSkin? _resolveDark() {
    final last = byId(Pref.themeSkin);
    if (last != null && last.isDark) return last;
    final dark = byId(Pref.themeSkinDark);
    if (dark != null && dark.isDark) return dark;
    return null; // 没选过深色皮肤：默认外观
  }

  /// 指定明暗槽位应套用的皮肤（供 `MyApp.getAllTheme()` 使用）。
  ///
  /// 只返回与槽位同明暗的皮肤：浅色槽只取浅色皮肤，深色槽只取深色皮肤；
  /// 没选过 / 素材缺失时返回 null（沿用原主题色逻辑）。
  /// 皮肤不改变应用的深浅模式，深浅切换始终由「外观 → 主题模式」决定。
  static ThemeSkin? forBrightness(Brightness brightness) {
    if (!_loaded || skins.isEmpty) return null;
    return brightness == Brightness.dark
        ? _resolveDark()
        : _resolveLight(rotate: true);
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
