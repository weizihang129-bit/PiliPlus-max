import 'dart:io' show Platform;

import 'package:flutter/services.dart';

/// 与原生系统悬浮窗（小窗播放）通信。
/// Activity 不在时调用会抛 MissingPluginException，统一吞掉当作不可用。
abstract final class MiniWindowChannel {
  static const MethodChannel _channel = MethodChannel(
    'com.example.piliplus/mini_window',
  );

  static bool get isSupported => Platform.isAndroid;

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

  static Future<void> open({
    required List<String> videoUrls,
    required List<String> audioUrls,
    required String title,
    required String bvid,
    required int cid,
    required int positionMs,
    required int videoW,
    required int videoH,
  }) async {
    if (!isSupported) return;
    if (videoUrls.isEmpty) return;
    try {
      await _channel.invokeMethod('open', {
        'videoUrls': videoUrls,
        'audioUrls': audioUrls,
        'title': title,
        'bvid': bvid,
        'cid': cid,
        'position': positionMs,
        'vw': videoW,
        'vh': videoH,
      });
    } catch (_) {}
  }

  static Future<void> close() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod('close');
    } catch (_) {}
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
