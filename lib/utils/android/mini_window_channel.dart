import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kDebugMode, visibleForTesting;
import 'package:flutter/services.dart';

/// 关闭悬浮窗时原生返回的状态：当前播放进度 + 所属视频
class MiniWindowCloseInfo {
  const MiniWindowCloseInfo({
    required this.positionMs,
    required this.bvid,
    required this.cid,
  });

  final int positionMs;
  final String bvid;
  final int cid;
}

/// 与原生系统悬浮窗（小窗播放）通信。
/// Activity 不在时调用会抛 MissingPluginException，统一吞掉当作不可用。
abstract final class MiniWindowChannel {
  static const MethodChannel _channel = MethodChannel(
    'com.example.piliplus/mini_window',
  );

  @visibleForTesting
  static bool? debugSupportedOverride;

  static bool get isSupported =>
      (kDebugMode ? debugSupportedOverride : null) ?? Platform.isAndroid;

  static Future<bool> isGranted() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('isGranted') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> requestPermission() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod('requestPermission');
    } catch (_) {}
  }

  /// 已授权就返回，未授权直接跳系统授权页
  static Future<void> ensurePermission() async {
    if (!isSupported) return;
    if (await isGranted()) return;
    await requestPermission();
  }

  static Future<bool> isShowing() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('isShowing') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 返回原生是否接受启动请求。成功回包为 null，此时尚未确认首帧。
  static Future<bool> open({
    required List<String> videoUrls,
    required List<String> audioUrls,
    required String title,
    required String bvid,
    required int cid,
    required int positionMs,
    required int videoW,
    required int videoH,
  }) async {
    if (!isSupported || videoUrls.isEmpty) return false;
    try {
      await _channel.invokeMethod<void>('open', {
        'videoUrls': videoUrls,
        'audioUrls': audioUrls,
        'title': title,
        'bvid': bvid,
        'cid': cid,
        'position': positionMs,
        'vw': videoW,
        'vh': videoH,
      });
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// 关闭悬浮窗并同步释放原生播放器；返回关闭前的小窗状态（没在显示返回 null）。
  ///
  /// 原生侧在返回结果前就已经 hide() 停声，避免回前台后原生小窗与
  /// 应用内播放器等下一次回调才停、两路同时出声。
  static Future<MiniWindowCloseInfo?> close() async {
    if (!isSupported) return null;
    try {
      final list = await _channel.invokeMethod<List<dynamic>>('close');
      if (list == null || list.length < 3) return null;
      return MiniWindowCloseInfo(
        positionMs: int.tryParse(list[0]?.toString() ?? '') ?? 0,
        bvid: list[1]?.toString() ?? '',
        cid: int.tryParse(list[2]?.toString() ?? '') ?? 0,
      );
    } catch (_) {
      return null;
    }
  }

  /// 点悬浮窗回到 App 时，取出待跳转的 (bvid, cid, positionMs)
  static Future<(String, int, int)?> consumePending() async {
    if (!isSupported) return null;
    try {
      final list = await _channel.invokeMethod<List<dynamic>>('consumePending');
      if (list == null || list.length < 3) return null;
      final bvid = list[0]?.toString() ?? '';
      if (bvid.isEmpty) return null;
      return (
        bvid,
        int.tryParse(list[1]?.toString() ?? '') ?? 0,
        int.tryParse(list[2]?.toString() ?? '') ?? 0,
      );
    } catch (_) {
      return null;
    }
  }
}
