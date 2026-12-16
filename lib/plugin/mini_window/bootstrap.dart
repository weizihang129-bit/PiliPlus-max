import 'dart:io' show Platform;

import 'package:PiliPlus/plugin/mini_window/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/utils/android/mini_window_channel.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:flutter/material.dart';

/// 全局挂载：协调 App 与系统悬浮窗（小窗播放）的切换。
///
/// 回前台统一在这里收口（2.2.1.56）：
/// - 不管从哪回来，先关悬浮窗并同步释放原生播放器，杜绝两路同时出声；
/// - 点悬浮窗回来：按原生留下的 bvid/cid/进度跳视频页续播；
/// - 从最近任务/桌面/返回手势回来：原页面播放器原地 seek 到小窗进度再继续播。
class MiniWindowBootstrap extends StatefulWidget {
  const MiniWindowBootstrap({super.key, required this.child});

  final Widget child;

  @override
  State<MiniWindowBootstrap> createState() => _MiniWindowBootstrapState();
}

class _MiniWindowBootstrapState extends State<MiniWindowBootstrap>
    with WidgetsBindingObserver {
  bool _handlingResume = false;

  /// 冷启动 _consumeColdStart 与 resumed 的 _onResume 可能同时走到跳页，
  /// 同一时刻只允许一次 _jumpVideo，避免叠两层相同的视频页。
  bool _jumping = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (Platform.isAndroid) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _consumeColdStart());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && Platform.isAndroid) {
      _onResume();
    }
  }

  /// 冷启动（Activity 被回收后点悬浮窗拉起）：只取原生待跳转信息
  Future<void> _consumeColdStart() async {
    final pending = await MiniWindowChannel.consumePending();
    if (pending == null) return;
    await _jumpPending(pending);
  }

  Future<void> _onResume() async {
    if (_handlingResume) return;
    _handlingResume = true;
    try {
      // 顺序很重要：先取待跳转信息，再关小窗（关小窗会取回当前进度并立即停声）
      final pending = await MiniWindowChannel.consumePending();
      final closed = await MiniWindowChannel.close();
      final handoff = MiniWindowController.instance.handoffActive;
      MiniWindowController.instance.handoffActive = false;

      if (pending != null && pending.$1.isNotEmpty) {
        await _jumpPending(pending);
        return;
      }

      if (closed == null) return;

      final ctr = PlPlayerController.instance;
      if (handoff && ctr != null) {
        if (closed.positionMs > 0) {
          await ctr.seekTo(Duration(milliseconds: closed.positionMs));
        }
        if (!mounted) return;
        await ctr.play();
        return;
      }

      // 原播放器已经不在了（页面被销毁 / 引擎重建）：按小窗保留的信息重新打开
      if (closed.bvid.isNotEmpty) {
        await _jumpVideo(closed.bvid, closed.cid, closed.positionMs);
      }
    } finally {
      _handlingResume = false;
    }
  }

  Future<void> _jumpPending((String, int, int) pending) async {
    final (bvid, cid, positionMs) = pending;
    if (bvid.isEmpty) return;
    await _jumpVideo(bvid, cid, positionMs);
  }

  Future<void> _jumpVideo(String bvid, int cid, int positionMs) async {
    if (_jumping) return;
    _jumping = true;
    try {
      // 等路由就绪（冷启动时 Navigator 还没建立）
      await Future<void>.delayed(const Duration(milliseconds: 450));
      if (!mounted) return;
      PageUtils.toVideoPage(
        bvid: bvid,
        cid: cid,
        progress: positionMs,
      );
    } finally {
      _jumping = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
