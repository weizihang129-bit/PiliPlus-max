import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

/// Windows 全局拖入路由：把发布压缩包拖到软件窗口任意位置即可开始更新。
///
/// 原生主窗口创建时已调用 `DragAcceptFiles(TRUE)`，任意位置拖入文件都会经
/// MethodChannel('piliplus/drop') 的 `onDropFiles` 回调到这里。
/// - 更新页打开期间：由页面通过 [attachPage] 接管，沿用页面内的忙碌拦截与 UI；
/// - 其它页面/弹窗上拖入：自动跳到 `/zipUpdate` 并把 zip 路径作为参数传入，
///   由更新页自动开始「校验 → 解压准备 → 退出替换 → 重启」。
abstract final class ZipDropRouter {
  static const _channel = MethodChannel('piliplus/drop');

  static Future<void> Function(List<String> paths)? _pageHandler;
  static bool _initialized = false;
  static bool _opening = false;
  static String? _pendingZip;

  static void init() {
    if (!Platform.isWindows || _initialized) return;
    _initialized = true;
    _channel.setMethodCallHandler(_onMethodCall);
  }

  /// 更新页显示期间注册自己处理拖入（离开页面时调用 [detachPage]）。
  static void attachPage(Future<void> Function(List<String> paths) handler) {
    _pageHandler = handler;
  }

  static void detachPage(Future<void> Function(List<String> paths) handler) {
    if (_pageHandler == handler) {
      _pageHandler = null;
    }
  }

  static Future<void> _onMethodCall(MethodCall call) async {
    if (call.method != 'onDropFiles') return;
    final args = call.arguments;
    if (args is! List) return;
    final paths = args.whereType<String>().toList(growable: false);
    if (paths.isEmpty) return;

    final page = _pageHandler;
    if (page != null) {
      await page(paths);
      return;
    }

    // 更新页外拖入：只有 zip 才触发更新，其它文件仅提示、不做任何操作。
    final zip = _firstZip(paths);
    if (zip == null) {
      SmartDialog.showToast(
        '请拖入 .zip 格式的 Windows 发布压缩包（PiliPlus_max_<版本>_Windows_x64.zip）',
      );
      return;
    }
    _pendingZip = zip;
    _openUpdatePage();
  }

  static String? _firstZip(List<String> paths) {
    for (final path in paths) {
      if (path.toLowerCase().endsWith('.zip')) return path;
    }
    return null;
  }

  static void _openUpdatePage() {
    final zip = _pendingZip;
    if (zip == null || _opening) return;
    if (Get.key.currentState == null) {
      // 刚启动、Navigator 尚未就绪：等首帧后再试
      WidgetsBinding.instance.addPostFrameCallback((_) => _openUpdatePage());
      return;
    }
    _opening = true;
    _pendingZip = null;
    // 等当前拖拽事件处理完再切路由
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.microtask(() async {
        try {
          await Get.toNamed('/zipUpdate', arguments: zip);
        } finally {
          _opening = false;
        }
      });
    });
  }
}
