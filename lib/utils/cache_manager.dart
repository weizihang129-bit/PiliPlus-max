import 'dart:io' show Directory, File;

import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

Future<Directory> _cacheDirectoryProvider() async {
  final tmpDirPath = await PathProviderPlatform.instance.getTemporaryPath();
  if (tmpDirPath == null) {
    throw MissingPlatformDirectoryException(
      'Unable to get temporary directory',
    );
  }
  if (PlatformUtils.isDesktop) {
    return Directory(path.join(tmpDirPath, Constants.appId));
  }
  return Directory(tmpDirPath);
}

abstract final class CacheManager {
  static late DefaultCacheManager manager;

  static Future<DefaultCacheManager> _initManager(
    Future<Directory> Function() cacheDirectoryProvider,
  ) => DefaultCacheManager.init(
    maxNrOfCacheLength: Pref.maxCacheSize.toInt(),
    cacheDirectoryProvider: cacheDirectoryProvider,
  );

  // 另一实例仍占用默认缓存目录的锁文件时，换用本进程独立的临时子目录，
  // 避免缓存初始化异常中断启动（历史：未捕获异常产生无窗口僵尸进程）。
  static Future<Directory> _fallbackCacheDirectoryProvider() async {
    final base = await _cacheDirectoryProvider();
    final dir = Directory(
      '${base.path}_alt_${DateTime.now().microsecondsSinceEpoch}',
    );
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  static Future<void> ensureInitialized() async {
    try {
      manager = await _initManager(_cacheDirectoryProvider);
    } catch (e) {
      if (!PlatformUtils.isDesktop) rethrow;
      if (kDebugMode) debugPrint('cache init fallback: $e');
      manager = await _initManager(_fallbackCacheDirectoryProvider);
    }
  }

  // 获取缓存目录
  @pragma('vm:notify-debugger-on-exception')
  static Future<int> loadApplicationCache() async {
    try {
      if (PlatformUtils.isDesktop) {
        return manager.getTotalLength();
      }

      final Directory tempDirectory = await getTemporaryDirectory();
      if (tempDirectory.existsSync()) {
        return await getTotalSizeOfFilesInDir(tempDirectory);
      }
    } catch (_) {}
    return 0;
  }

  // 循环计算文件的大小
  @pragma('vm:notify-debugger-on-exception')
  static Future<int> getTotalSizeOfFilesInDir(Directory file) async {
    int total = 0;
    await for (final child in file.list(recursive: false)) {
      if (child is File) {
        total += await child.length();
      } else if (child is Directory) {
        if (path.equals(child.path, manager.cacheDir)) {
          total += manager.getTotalLength();
        } else {
          await for (final i in child.list(recursive: true)) {
            if (i is File) {
              total += await i.length();
            }
          }
        }
      }
    }
    return total;
  }

  // 清除 Library/Caches 目录及文件缓存
  @pragma('vm:notify-debugger-on-exception')
  static Future<void> clearLibraryCache() async {
    try {
      await manager.emptyCache();
      if (PlatformUtils.isDesktop) return;

      final tempDirectory = await getTemporaryDirectory();
      if (tempDirectory.existsSync()) {
        await for (final file in tempDirectory.list(recursive: false)) {
          if (file is Directory && path.equals(file.path, manager.cacheDir)) {
            continue;
          }
          await file.delete(recursive: true);
        }
      }
    } catch (_) {}
  }
}
