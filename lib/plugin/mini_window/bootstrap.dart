import 'dart:io' show Platform;

import 'package:PiliPlus/utils/android/mini_window_channel.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:flutter/material.dart';

/// 全局挂载：点桌面悬浮窗回到 App 时，把原生留下的 bvid/cid/进度取出来跳页
class MiniWindowBootstrap extends StatefulWidget {
  const MiniWindowBootstrap({super.key, required this.child});

  final Widget child;

  @override
  State<MiniWindowBootstrap> createState() => _MiniWindowBootstrapState();
}

class _MiniWindowBootstrapState extends State<MiniWindowBootstrap>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (Platform.isAndroid) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _consume());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && Platform.isAndroid) {
      _consume();
    }
  }

  Future<void> _consume() async {
    final pending = await MiniWindowChannel.consumePending();
    if (pending == null) return;
    final (bvid, cid, positionMs) = pending;
    if (bvid.isEmpty) return;
    // 等路由就绪（冷启动时 Navigator 还没建立）
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (!mounted) return;
    PageUtils.toVideoPage(
      bvid: bvid,
      cid: cid,
      progress: positionMs,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
