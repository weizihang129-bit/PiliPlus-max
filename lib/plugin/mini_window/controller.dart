import 'dart:io' show Platform;

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/android/mini_window_channel.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

/// 系统悬浮窗（桌面小窗）播放的 Dart 入口。
/// 只有 Android 走这里；桌面端仍用 Flutter 浮窗。
///
/// 2.2.1.43 关键修正（实测结论）：
/// - B 站 playurl 给的候选里，前排常是 `os=mcdn` 的 PCDN 地址，实测 404；
///   而 `VideoUtils.getCdnUrl` 会把它们的 host 换成本地优选镜像，签名随之失配，
///   实测 403。42 版正是把这种必然失败的地址交给原生，所以黑屏。
/// - 因此这里**原样透传全部候选**（baseUrl + backupUrl），由原生逐个探测挑选。
/// - 同时改用 `fnval=1` 拿 durl **单文件 MP4（音视频合一）**，原生端不需要
///   MergingMediaSource 合并双轨，音画天然同步，稳定性高一个量级。
class MiniWindowController {
  MiniWindowController._();

  static final MiniWindowController instance = MiniWindowController._();

  bool _busy = false;

  /// 本 App 刚刚主动把播放交给系统悬浮窗（退后台触发），回前台时
  /// MiniWindowBootstrap 据此决定原地续播；其它情况（点小窗跳页等）为 false。
  bool handoffActive = false;

  bool get isAvailable => Platform.isAndroid;

  Future<bool> get isShowing async =>
      isAvailable && await MiniWindowChannel.isShowing();

  /// 播放页点「小窗播放」/ 退出 App 转悬浮窗：现取一路流再交给原生窗口
  Future<bool> openFromPage({
    required String bvid,
    required int cid,
    int? epId,
    int? seasonId,
    required String title,
    required int positionMs,
    int? width,
    int? height,
  }) async {
    if (!isAvailable || _busy) return false;
    if (await MiniWindowChannel.isShowing()) {
      await MiniWindowChannel.close();
      return false;
    }
    if (!await MiniWindowChannel.isGranted()) {
      await MiniWindowChannel.requestPermission();
      SmartDialog.showToast('请允许「显示在其他应用上层」后重试');
      return false;
    }
    _busy = true;
    try {
      final result = await VideoHttp.videoUrl(
        bvid: epId == null ? bvid : null,
        cid: cid,
        // durl 模式下 qn=64 才是 720P，qn=32 实际会降成 360P（实测）
        qn: VideoQuality.high720.code,
        epid: epId,
        seasonId: seasonId,
        tryLook: !Accounts.get(AccountType.video).isLogin && Pref.p1080,
        videoType: epId == null ? VideoType.ugc : VideoType.pgc,
        // 番剧直接打 web v2 接口：ogv(playview) 需要 app 签名，html5 直链在 web 接口上实测可用
        fallback: epId != null,
        // 1 = 只取 durl 单文件，音视频合一
        fnval: 1,
        // 关键：不带 html5 时 durl 全是 PCDN 节点（edge.mountaintoys.cn / mcdn），
        // 实测 404 且没有 backupUrl，43 版黑屏正是这个原因。
        platform: 'html5',
      );
      if (result case Success(:final response)) {
        final picked = pickCandidates(response);
        if (picked == null || picked.$1.isEmpty) {
          SmartDialog.showToast('没有可用的播放地址');
          return false;
        }
        // 等原生确认后再允许退页或暂停主播放器，期间保持 _busy。
        final opened = await MiniWindowChannel.open(
          videoUrls: picked.$1,
          audioUrls: picked.$2,
          title: title,
          bvid: bvid,
          cid: cid,
          positionMs: positionMs,
          videoW: width ?? 16,
          videoH: height ?? 9,
        );
        if (!opened) SmartDialog.showToast('小窗启动失败');
        return opened;
      }
      SmartDialog.showToast('获取播放地址失败');
      return false;
    } finally {
      _busy = false;
    }
  }

  /// 返回 (视频候选列表, 音频候选列表)。
  /// durl 单文件时音频列表为空（已合并在同一文件里）。
  (List<String>, List<String>)? pickCandidates(PlayUrlModel play) {
    final durl = play.durl;
    if (durl != null && durl.isNotEmpty) {
      // durl 是多段时每段是一段独立 MP4，候选只能取第一段（混在一起会跳到下一段开头）
      final urls = <String>[];
      final first = durl.first;
      _push(urls, first.url);
      for (final backup in first.backupUrl ?? const <String>[]) {
        _push(urls, backup);
      }
      if (urls.isNotEmpty) {
        return (urls, const <String>[]);
      }
    }

    final dash = play.dash;
    if (dash == null) return null;
    final videos = dash.video;
    if (videos == null || videos.isEmpty) return null;

    var candidates = videos
        .where((e) => (e.codecs ?? '').startsWith('avc1'))
        .toList();
    if (candidates.isEmpty) candidates = List<VideoItem>.of(videos);
    candidates.sort(
      (a, b) =>
          ((a.height ?? 0) - 480).abs().compareTo(((b.height ?? 0) - 480).abs()),
    );
    final video = candidates.first;

    final audios = dash.audio;
    final audio = (audios == null || audios.isEmpty)
        ? null
        : audios.firstWhere((e) => e.id == 30280, orElse: () => audios.first);

    return (_urlsOf(video), audio == null ? const <String>[] : _urlsOf(audio));
  }

  static void _push(List<String> out, String? url) {
    if (url == null || url.isEmpty || out.contains(url)) return;
    // 最多保留 5 个候选，够覆盖 mcdn + 各镜像
    if (out.length >= 5) return;
    out.add(url);
  }

  static List<String> _urlsOf(BaseItem item) {
    final out = <String>[];
    _push(out, item.baseUrl);
    for (final backup in item.backupUrl ?? const <String>[]) {
      _push(out, backup);
    }
    return out;
  }
}
