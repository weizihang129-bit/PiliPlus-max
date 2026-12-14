import 'dart:ui' show Offset;

import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;

/// 浮窗播放要携带的上下文
class MiniPlayerData {
  const MiniPlayerData({
    required this.bvid,
    required this.cid,
    required this.positionMs,
    this.title,
    this.cover,
  });

  final String bvid;
  final int cid;

  /// 起播位置（毫秒）
  final int positionMs;
  final String? title;
  final String? cover;
}

/// 全局浮窗播放状态：只在内存里，进程结束即消失
class MiniPlayerController {
  MiniPlayerController._();

  static final MiniPlayerController instance = MiniPlayerController._();

  /// 位置记忆的存储键（setting 盒，随导出包一起走）
  static const String offsetKey = 'miniPlayerOffset';

  /// 当前浮窗视频；null 表示浮窗关闭
  final ValueNotifier<MiniPlayerData?> current = ValueNotifier<MiniPlayerData?>(
    null,
  );

  bool get isOpen => current.value != null;

  void open(MiniPlayerData data) => current.value = data;

  void close() => current.value = null;

  Offset? loadOffset() {
    final value = GStorage.setting.get(offsetKey);
    if (value is List && value.length >= 2) {
      final dx = value[0];
      final dy = value[1];
      if (dx is num && dy is num) {
        return Offset(dx.toDouble(), dy.toDouble());
      }
    }
    return null;
  }

  void saveOffset(Offset offset) {
    GStorage.setting.put(offsetKey, [offset.dx, offset.dy]);
  }
}
