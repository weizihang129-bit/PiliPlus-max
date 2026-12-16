import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'package:PiliPlus/models/theme_skin.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:collection/collection.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

/// 主题装扮（皮肤）的加载与生效解析。
///
/// 素材位于 `assets/theme_skins/`：`manifest.json` 为索引，每套皮肤一个
/// 子目录（`skin.json` + 顶栏/底栏/图标/预览图）。素材缺失或损坏时安静
/// 退回默认外观，不影响原有主题色逻辑。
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

  static ThemeSkin? _resolveSelected({required bool rotate}) {
    final stored = byId(Pref.themeSkin);
    if (stored == null) return null; // 默认外观
    if (stored.isDark) return stored;
    if (rotate && Pref.themeSkinDailyRotate) {
      return _rotate(lightSkins, stored);
    }
    return stored;
  }

  /// 指定明暗槽位应套用的皮肤（供 `MyApp.getAllTheme()` 使用）。
  ///
  /// - 未选皮肤 / 默认外观：返回 null（沿用原主题色逻辑）
  /// - 未开启「跟随系统」：明暗两个槽位都用所选皮肤
  /// - 开启「跟随系统」：浅色槽用浅色皮肤（选中的浅色皮肤，或上次的浅色
  ///   皮肤），深色槽用深色皮肤（选中的深色皮肤，否则第一套深色皮肤）
  static ThemeSkin? forBrightness(Brightness brightness) {
    if (!_loaded || skins.isEmpty) return null;
    if (!Pref.themeSkinFollowSystem) {
      return _resolveSelected(rotate: true);
    }
    final stored = byId(Pref.themeSkin);
    if (stored == null) return null;
    if (brightness == Brightness.dark) {
      if (stored.isDark) return stored;
      return darkSkins.firstOrNull ?? stored;
    }
    if (!stored.isDark) {
      return Pref.themeSkinDailyRotate
          ? _rotate(lightSkins, stored)
          : stored;
    }
    final lastLight = byId(Pref.themeSkinLight);
    if (lastLight != null && !lastLight.isDark) return lastLight;
    return lightSkins.firstOrNull ?? stored;
  }

  /// 当前实际生效的皮肤（顶栏/底栏绘制与设置页展示用）。
  static ThemeSkin? get current {
    if (!_loaded || skins.isEmpty) return null;
    final dark = switch (Pref.themeMode) {
      ThemeMode.dark => true,
      ThemeMode.light => false,
      ThemeMode.system =>
        PlatformDispatcher.instance.platformBrightness == Brightness.dark,
    };
    if (!Pref.themeSkinFollowSystem) {
      return _resolveSelected(rotate: true);
    }
    return forBrightness(dark ? Brightness.dark : Brightness.light);
  }
}
