import 'dart:async';
import 'dart:io' show Platform;

import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/plugin/mini_player/controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/android/android_helper.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// 挂在全局 [MaterialApp.builder] 上的浮窗宿主，浮窗关闭时占位为空
class MiniPlayerHost extends StatelessWidget {
  const MiniPlayerHost({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<MiniPlayerData?>(
      valueListenable: MiniPlayerController.instance.current,
      builder: (context, data, _) {
        if (data == null) return const SizedBox.shrink();
        return _MiniPlayerWindow(key: ObjectKey(data), data: data);
      },
    );
  }
}

class _MiniPlayerWindow extends StatefulWidget {
  const _MiniPlayerWindow({required this.data, super.key});

  final MiniPlayerData data;

  @override
  State<_MiniPlayerWindow> createState() => _MiniPlayerWindowState();
}

class _MiniPlayerWindowState extends State<_MiniPlayerWindow>
    with WidgetsBindingObserver {
  static const double _width = 168;
  static const Color _accent = Color(0xFFFF7BA8);

  Player? _player;
  VideoController? _videoController;

  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;
  StreamSubscription<bool>? _playingSub;
  Timer? _routeTimer;

  final ValueNotifier<int> _posMs = ValueNotifier<int>(0);
  final ValueNotifier<int> _durMs = ValueNotifier<int>(0);
  final ValueNotifier<bool> _playing = ValueNotifier<bool>(false);

  Offset? _offset;
  double _aspect = 16 / 9;
  bool _loading = true;
  bool _failed = false;
  bool _pipExpanded = false;
  bool _enteringPip = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
    // 主播放器与浮窗是两套播放器：进视频页时暂停浮窗，避免两个声音叠在一起
    _routeTimer = Timer.periodic(const Duration(milliseconds: 1500), (_) {
      if (!mounted || _pipExpanded) return;
      final route = Get.currentRoute;
      if ((route == '/videoV' || route == '/liveRoom') &&
          (_playing.value || _player?.state.playing == true)) {
        _player?.pause();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_offset == null) {
      final screen = MediaQuery.sizeOf(context);
      final height = _width / _aspect;
      _offset =
          MiniPlayerController.instance.loadOffset() ??
          Offset(
            (screen.width - _width - 12).clamp(8.0, double.infinity),
            (screen.height - height - 96).clamp(8.0, double.infinity),
          );
    }
  }

  Future<void> _init() async {
    try {
      final result = await VideoHttp.videoUrl(
        bvid: widget.data.bvid,
        cid: widget.data.cid,
        qn: VideoQuality.clear480.code,
        tryLook: !Accounts.get(AccountType.video).isLogin && Pref.p1080,
        videoType: VideoType.ugc,
      );
      if (!mounted) return;
      if (result case Success(:final response)) {
        final source = _pickSource(response);
        if (source == null) {
          _setFailed();
          return;
        }
        await _createPlayer(source.$1, source.$2);
        return;
      }
      _setFailed();
    } catch (e) {
      if (kDebugMode) debugPrint('mini player init error: $e');
      _setFailed();
    }
  }

  void _setFailed() {
    if (!mounted) return;
    setState(() {
      _loading = false;
      _failed = true;
    });
  }

  /// 返回 (视频地址, 音频地址)
  (String, String)? _pickSource(PlayUrlModel play) {
    final dash = play.dash;
    if (dash != null) {
      final videos = dash.video;
      if (videos == null || videos.isEmpty) return null;
      // 浮窗只有 168dp 宽，480P 足够；优先 avc1，兼容性最好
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
          : audios.firstWhere(
              (e) => e.id == 30280,
              orElse: () => audios.first,
            );
      return (
        VideoUtils.getCdnUrl(video.playUrls),
        audio == null
            ? ''
            : VideoUtils.getCdnUrl(audio.playUrls, isAudio: true),
      );
    }
    final durl = play.durl;
    if (durl != null && durl.isNotEmpty) {
      return (VideoUtils.getCdnUrl(durl.single.playUrls), '');
    }
    return null;
  }

  Future<void> _createPlayer(String videoUrl, String audioUrl) async {
    final options = <String, String>{
      'video-sync': Pref.videoSync,
      if (Platform.isAndroid) 'ao': Pref.audioOutput,
    };
    final player = await Player.create(
      configuration: PlayerConfiguration(
        logLevel: kDebugMode ? .warn : .error,
        options: options,
      ),
    );
    if (!mounted) {
      player.dispose();
      return;
    }
    player.setMediaHeader(userAgent: BrowserUa.pc, referer: HttpString.baseUrl);
    _videoController = await VideoController.create(player);
    if (!mounted) {
      player.dispose();
      return;
    }
    _player = player;

    var media = videoUrl;
    if (audioUrl.isNotEmpty) {
      // dash 音视频分离，用 edl 拼成一路送进 mpv
      media =
          'edl://!no_chapters;'
          '%${videoUrl.length}%$videoUrl;'
          '!new_stream;!no_chapters;'
          '%${audioUrl.length}%$audioUrl';
    }

    _posSub = player.stream.position.listen((position) {
      _posMs.value = position.inMilliseconds;
    });
    _durSub = player.stream.duration.listen((duration) {
      _durMs.value = duration.inMilliseconds;
    });
    _playingSub = player.stream.playing.listen((playing) {
      _playing.value = playing;
    });

    await player.open(
      Media(
        media,
        start: Duration(milliseconds: widget.data.positionMs),
        extras: Pref.initBuffer(),
      ),
      play: true,
    );
    if (!mounted) return;
    final state = player.state;
    setState(() {
      _loading = false;
      if (state.width > 0 && state.height > 0) {
        _aspect = state.width / state.height;
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.inactive:
        // Android 的 inactive 对应 onPause，此时 activity 仍可见，是进 PiP 的唯一安全时机
        _enterPipIfPossible();
      case AppLifecycleState.resumed:
        _enteringPip = false;
        if (_pipExpanded) {
          setState(() => _pipExpanded = false);
        }
      default:
        break;
    }
  }

  Future<void> _enterPipIfPossible() async {
    if (_enteringPip || _pipExpanded) return;
    if (!Platform.isAndroid) return;
    if (!PiliAndroidHelper.isPipAvailable) return;
    final player = _player;
    if (player == null || !player.state.playing) return;
    _enteringPip = true;
    // 先把自己铺满全屏，让 PiP 的快照里只有画面
    if (mounted) setState(() => _pipExpanded = true);
    await SchedulerBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 40));
    if (!mounted) return;
    final state = player.state;
    PageUtils.enterPip(
      width: state.width > 0 ? state.width : 16,
      height: state.height > 0 ? state.height : 9,
      isLive: false,
      isPlaying: state.playing,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _routeTimer?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _playingSub?.cancel();
    _posMs.dispose();
    _durMs.dispose();
    _playing.dispose();
    final player = _player;
    _player = null;
    _videoController = null;
    player?.dispose();
    super.dispose();
  }

  void _close() {
    final offset = _offset;
    if (offset != null) {
      MiniPlayerController.instance.saveOffset(offset);
    }
    MiniPlayerController.instance.close();
  }

  void _openFullScreen() {
    final data = widget.data;
    final positionMs = _posMs.value;
    MiniPlayerController.instance.close();
    Future<void>.delayed(const Duration(milliseconds: 10), () {
      PageUtils.toVideoPage(
        bvid: data.bvid,
        cid: data.cid,
        title: data.title,
        cover: data.cover,
        progress: positionMs,
      );
    });
  }

  Widget _circleBtn({required IconData icon, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: Color(0x66000000),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 15, color: Colors.white),
      ),
    );
  }

  Widget _buildVideo() {
    final controller = _videoController;
    if (controller == null) return const SizedBox.shrink();
    return SimpleVideo(
      controller: controller,
      fill: Colors.black,
      aspectRatio: _aspect,
    );
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final height = _width / _aspect;

    if (_pipExpanded) {
      return Positioned.fill(
        child: ColoredBox(
          color: Colors.black,
          child: Center(
            child: AspectRatio(aspectRatio: _aspect, child: _buildVideo()),
          ),
        ),
      );
    }

    final maxLeft = (screen.width - _width - 8).clamp(8.0, double.infinity);
    final maxTop = (screen.height - height - 8).clamp(8.0, double.infinity);
    final offset = _offset ?? Offset(maxLeft, maxTop);

    return Positioned(
      left: offset.dx.clamp(8.0, maxLeft),
      top: offset.dy.clamp(8.0, maxTop),
      child: GestureDetector(
        onPanUpdate: (details) {
          final base = _offset ?? offset;
          setState(() {
            _offset = Offset(
              (base.dx + details.delta.dx).clamp(8.0, maxLeft),
              (base.dy + details.delta.dy).clamp(8.0, maxTop),
            );
          });
        },
        onPanEnd: (_) {
          final current = _offset;
          if (current != null) {
            MiniPlayerController.instance.saveOffset(current);
          }
        },
        onTap: _loading || _failed ? null : _openFullScreen,
        child: Container(
          width: _width,
          height: height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(10),
            boxShadow: const [
              BoxShadow(
                color: Color(0x55000000),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildVideo(),
              if (_loading)
                const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                ),
              if (_failed)
                const Center(
                  child: Text(
                    '加载失败',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
              Positioned(
                right: 4,
                top: 4,
                child: _circleBtn(icon: Icons.close, onTap: _close),
              ),
              Positioned(
                left: 4,
                bottom: 8,
                child: ValueListenableBuilder<bool>(
                  valueListenable: _playing,
                  builder: (context, playing, _) => _circleBtn(
                    icon: playing ? Icons.pause : Icons.play_arrow,
                    onTap: () {
                      final player = _player;
                      if (player == null) return;
                      if (player.state.playing) {
                        player.pause();
                      } else {
                        player.play();
                      }
                    },
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ValueListenableBuilder<int>(
                  valueListenable: _posMs,
                  builder: (context, pos, _) {
                    final duration = _durMs.value;
                    final value = duration <= 0
                        ? 0.0
                        : (pos / duration).clamp(0.0, 1.0);
                    return LinearProgressIndicator(
                      value: value,
                      minHeight: 2,
                      backgroundColor: Colors.white24,
                      color: _accent,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
