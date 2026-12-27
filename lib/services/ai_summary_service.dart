import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models_new/video/video_ai_conclusion/model_result.dart';
import 'package:PiliPlus/models_new/video/video_ai_conclusion/outline.dart';
import 'package:PiliPlus/models_new/video/video_ai_conclusion/part_outline.dart';
import 'package:PiliPlus/services/transcription_network.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart'
    show debugPrint, kDebugMode, visibleForTesting;

/// 进度上报：[stage] 是当前阶段文案，[ratio] 是 0~1 的真实下界进度。
///
/// 只报「已经确实完成到哪一步」，不做假推进；无法量化的阶段（语音转写、
/// 模型生成都是单次 POST，服务商不返回中间进度）就停在那个下界上，
/// 由界面用「进行中」的转圈表示仍在跑。
typedef AiProgressFn = void Function(String stage, double ratio);

/// 本地 AI 总结失败时抛出的、可直接展示给用户的错误。
class AiSummaryException implements Exception {
  final String message;

  /// 仅表示「没有任何字幕轨」，调用方据此决定要不要转音频。
  final bool noSubtitle;

  const AiSummaryException(this.message, {this.noSubtitle = false});

  @override
  String toString() => message;
}

/// 本地 AI 总结（官方接口拿不到时的兜底）。
///
/// 流水线：
///   1. 官方 `model_result.subtitle` 自带分段 → 直接当输入（省一次请求）
///   2. 没有就走 `/x/player/wbi/v2` 的字幕轨（优先中文）
///   3. 连字幕都没有 → 拉 64kbps 音轨上传语音转写，再交给模型
///
/// 全程只用用户自己配置的 OpenAI 兼容接口，且用独立的 Dio，
/// 不会把 B 站 cookie 带到第三方服务。
abstract final class AiSummaryService {
  static const String defaultBaseUrl = 'https://api.siliconflow.cn/v1';
  static const String defaultModel = 'deepseek-ai/DeepSeek-V3';
  static const String defaultAsrModel = 'FunAudioLLM/SenseVoiceSmall';

  /// 转写上限：服务商普遍限制单文件 1 小时。
  static const int maxAudioDuration = 3600;

  /// 送进模型的字幕字符上限（约 2 万 token，主流模型都吃得下）。
  static const int maxTextChars = 24000;

  static const String _ua =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  /// 正在后台转写的任务（bvid_cid），用于界面判断「别弹不支持提示」。
  static final Set<String> _running = <String>{};

  static bool isGeneratingFor(String bvid, int cid) =>
      _running.contains('${bvid}_$cid');

  // ---------------------------------------------------------------- 配置

  static String get _baseUrl {
    final v = Pref.aiSummaryBaseUrl.trim();
    if (v.isEmpty) return defaultBaseUrl;
    return v.endsWith('/') ? v.substring(0, v.length - 1) : v;
  }

  static String get _model {
    final v = Pref.aiSummaryModel.trim();
    return v.isEmpty ? defaultModel : v;
  }

  static String get _asrModel {
    final v = Pref.aiSummaryAsrModel.trim();
    return v.isEmpty ? defaultAsrModel : v;
  }

  static String get _apiKey => Pref.aiSummaryApiKey.trim();

  static bool get apiKeyIsEmpty => _apiKey.isEmpty;

  static Dio? _llmDio;
  static String? _llmDioBase;

  /// 调用第三方模型的 Dio：不带任何 B 站凭证。
  static Dio get _llm {
    final base = _baseUrl;
    if (_llmDio != null && _llmDioBase == base) return _llmDio!;
    _llmDioBase = base;
    return _llmDio = Dio(
      BaseOptions(
        baseUrl: base,
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 180),
      ),
    );
  }

  static final Dio _cdn = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 120),
    ),
  );

  // ---------------------------------------------------------------- 缓存

  static String cacheKey(String bvid, int cid) => 'aiSum:${bvid}_$cid';

  static AiConclusionResult? readCache(String bvid, int cid) {
    try {
      final raw = GStorage.localCache.get(cacheKey(bvid, cid));
      if (raw is Map) {
        return AiConclusionResult.fromJson(Map<String, dynamic>.from(raw));
      }
    } catch (_) {}
    return null;
  }

  static int _cacheGeneration = 0;

  static Future<void> _writeCache(
    String bvid,
    int cid,
    AiConclusionResult res,
    String source,
    int generation,
  ) async {
    if (generation != _cacheGeneration) return;
    try {
      await GStorage.localCache.put(cacheKey(bvid, cid), <String, dynamic>{
        'summary': res.summary,
        'outline': res.outline
            ?.map(
              (e) => <String, dynamic>{
                'title': e.title,
                'part_outline': e.partOutline
                    ?.map(
                      (p) => <String, dynamic>{
                        'timestamp': p.timestamp,
                        'content': p.content,
                      },
                    )
                    .toList(),
              },
            )
            .toList(),
        '_src': source,
        '_ts': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (_) {}
  }

  static Future<bool> clearCache() async {
    _cacheGeneration++;
    try {
      final keys = GStorage.localCache.keys
          .where((e) => e.toString().startsWith('aiSum:'))
          .toList();
      await GStorage.localCache.deleteAll(keys);
      return cacheCount == 0;
    } catch (_) {
      return false;
    }
  }

  static int get cacheCount => GStorage.localCache.keys
      .where((e) => e.toString().startsWith('aiSum:'))
      .length;

  // ------------------------------------------------------------ 字幕来源

  /// 官方 `model_result.subtitle` 里的分段（很多 `data.code=-1` 的视频也有）。
  static List<Map<String, dynamic>>? subtitleFromOfficial(
    Map<String, dynamic>? modelResult,
  ) {
    final sub = modelResult?['subtitle'];
    if (sub is! List || sub.isEmpty) return null;
    final segs = <Map<String, dynamic>>[];
    for (final e in sub) {
      if (e is! Map) continue;
      final content = (e['content'] ?? e['text'] ?? '').toString().trim();
      if (content.isEmpty) continue;
      segs.add({
        'from': (e['from'] ?? e['start'] ?? 0),
        'content': content,
      });
    }
    return segs.isEmpty ? null : segs;
  }

  static String textFromSegments(List<Map<String, dynamic>> segs) {
    final sb = StringBuffer();
    for (final s in segs) {
      final content = (s['content'] ?? '').toString().trim();
      if (content.isEmpty) continue;
      final ts = (s['from'] as num?)?.toInt() ?? 0;
      sb.writeln('[$ts] $content');
    }
    return sb.toString();
  }

  /// 走播放器接口取字幕轨并拼成带时间戳的文本；没有字幕返回 null。
  static Future<String?> fetchPlayerSubtitle({
    required String bvid,
    required int cid,
  }) async {
    try {
      final info = await VideoHttp.playInfo(bvid: bvid, cid: cid);
      if (info case Success(:final response)) {
        final subs = response.subtitle?.subtitles;
        if (subs == null || subs.isEmpty) return null;
        final picked = subs.firstWhere(
          (e) => e.lan.contains('zh'),
          orElse: () => subs.first,
        );
        final url = picked.subtitleUrl;
        if (url == null || url.isEmpty) return null;
        final res = await Request().get(url.http2https);
        final body = res.data?['body'];
        if (body is! List || body.isEmpty) return null;
        final segs = <Map<String, dynamic>>[];
        for (final e in body) {
          if (e is! Map) continue;
          final content = (e['content'] ?? '').toString().trim();
          if (content.isEmpty) continue;
          segs.add({'from': e['from'] ?? 0, 'content': content});
        }
        if (segs.isEmpty) return null;
        return textFromSegments(segs);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('fetchPlayerSubtitle: $e');
    }
    return null;
  }

  // ---------------------------------------------------------------- 文本

  /// 字幕 → 总结（快路径）。无任何字幕时抛 [AiSummaryException.noSubtitle]。
  static Future<AiConclusionResult> generateWithSubtitle({
    required String bvid,
    required int cid,
    String? title,
    String? desc,
    List<Map<String, dynamic>>? officialSubtitle,
    AiProgressFn? onProgress,
  }) async {
    if (_apiKey.isEmpty) {
      throw const AiSummaryException('未配置 API Key，请到「AI 总结」设置里填写');
    }
    final generation = _cacheGeneration;
    var text = officialSubtitle == null
        ? ''
        : textFromSegments(officialSubtitle);
    if (text.trim().isEmpty) {
      onProgress?.call('正在获取视频字幕', 0.12);
      text = await fetchPlayerSubtitle(bvid: bvid, cid: cid) ?? '';
    } else {
      onProgress?.call('已读取官方字幕', 0.2);
    }
    if (text.trim().isEmpty) {
      throw const AiSummaryException('该视频没有任何字幕', noSubtitle: true);
    }
    onProgress?.call('正在把字幕交给模型', 0.3);
    final res = await _summarize(
      title: title,
      desc: desc,
      text: text,
      hasTimestamp: true,
      source: '本地模型',
    );
    await _writeCache(bvid, cid, res, '本地模型', generation);
    onProgress?.call('总结已生成', 1);
    return res;
  }

  // ---------------------------------------------------------------- 转写

  /// 音频转写 + 总结（慢路径）。成功返回结果，失败抛 [AiSummaryException]。
  ///
  /// 只有「下载音轨」这一段服务端会返回真实字节数，其余（探测、转写、总结）
  /// 都是单次请求，只能阶段性地把进度下界往上推。
  static Future<AiConclusionResult> transcribeAndSummarize({
    required String bvid,
    required int cid,
    String? title,
    String? desc,
    int? duration,
    AiProgressFn? onProgress,
  }) async {
    final tag = '${bvid}_$cid';
    if (_running.contains(tag)) {
      throw const AiSummaryException('该视频正在转写中，请稍候');
    }
    _running.add(tag);
    final generation = _cacheGeneration;
    TranscriptionNetwork? network;
    File? tmp;
    try {
      if (_apiKey.isEmpty) {
        throw const AiSummaryException('未配置 API Key，请到「AI 总结」设置里填写');
      }
      if ((duration ?? 0) > maxAudioDuration) {
        throw const AiSummaryException('视频超过 1 小时，服务商不接受这么长的音频');
      }
      if (PlatformUtils.isMobile && Pref.aiSummaryWifiOnly) {
        network = TranscriptionNetwork.mobile();
        await network.check();
      }

      onProgress?.call('正在解析音轨地址', 0.18);
      final audioUrls = await _pickAudioUrls(bvid: bvid, cid: cid);
      network?.ensureActive();
      if (audioUrls.isEmpty) {
        throw const AiSummaryException('拿不到该视频的音轨');
      }
      // PCDN（mcdn）候选实测 404，必须逐个探测后再下载（实测 upos 镜像才通）
      onProgress?.call('正在探测可用音轨', 0.24);
      final audioUrl = await probeAudioUrl(
        _cdn,
        audioUrls,
        bvid,
        network: network,
      );
      if (audioUrl == null) {
        throw const AiSummaryException('所有音轨地址都不可用');
      }

      final dir = Directory(tmpDirPath);
      if (!dir.existsSync()) dir.createSync(recursive: true);
      tmp = File('${dir.path}/ai_sum_$tag.m4a');
      onProgress?.call('正在下载音频 0%', 0.26);
      await network?.check();
      await downloadAudio(
        _cdn,
        audioUrl,
        bvid,
        tmp,
        onProgress: onProgress,
        network: network,
      );

      onProgress?.call('正在语音转写，服务商不返回进度', 0.52);
      final form = FormData.fromMap({
        'model': _asrModel,
        'file': await MultipartFile.fromFile(tmp.path, filename: 'audio.m4a'),
      });
      await network?.check();
      final asr = await _llm.post(
        '/audio/transcriptions',
        data: form,
        cancelToken: network?.token,
        options: Options(
          headers: {'Authorization': 'Bearer $_apiKey'},
          receiveTimeout: const Duration(minutes: 6),
        ),
      );
      final text = (asr.data?['text'] as String?)?.trim() ?? '';
      if (text.isEmpty) {
        throw const AiSummaryException('转写结果为空，可能是纯音乐或无人声');
      }

      onProgress?.call('正在把转写文本交给模型', 0.82);
      await network?.check();
      final res = await _summarize(
        title: title,
        desc: desc,
        text: text,
        hasTimestamp: false,
        source: '本地转写',
        cancelToken: network?.token,
      );
      network?.ensureActive();
      await _writeCache(bvid, cid, res, '本地转写', generation);
      onProgress?.call('总结已生成', 1);
      return res;
    } catch (_) {
      if (network?.blocked == true) {
        throw const AiSummaryException('仅 Wi-Fi 转写已停止，请确认 Wi-Fi 连接后重试');
      }
      rethrow;
    } finally {
      _running.remove(tag);
      try {
        if (tmp != null && tmp.existsSync()) tmp.deleteSync();
      } catch (_) {}
      await network?.close();
    }
  }

  /// 取最小带宽音轨（64kbps）的全部候选地址（base + backup），控制上传体积。
  static Future<List<String>> _pickAudioUrls({
    required String bvid,
    required int cid,
  }) async {
    try {
      final res = await VideoHttp.videoUrl(
        bvid: bvid,
        cid: cid,
        qn: 16,
        tryLook: false,
        videoType: VideoType.ugc,
      );
      if (res case Success(:final response)) {
        final audios = response.dash?.audio;
        if (audios == null || audios.isEmpty) return const [];
        final best = audios.reduce(
          (a, b) => (a.bandWidth ?? 0) <= (b.bandWidth ?? 0) ? a : b,
        );
        return best.playUrls.where((e) => e.isNotEmpty).toList();
      }
    } catch (e) {
      if (kDebugMode) debugPrint('_pickAudioUrls: $e');
    }
    return const [];
  }

  static Map<String, String> _audioHeaders(String bvid) => {
    'User-Agent': _ua,
    'Referer': 'https://www.bilibili.com/video/$bvid/',
  };

  /// 部分节点忽略 Range，拿到第一块非空数据就中止，避免下载两遍。
  @visibleForTesting
  static Future<String?> probeAudioUrl(
    Dio cdn,
    List<String> urls,
    String bvid, {
    TranscriptionNetwork? network,
  }) async {
    for (final url in urls) {
      network?.ensureActive();
      final token = CancelToken();
      if (network != null) {
        unawaited(network.token.whenCancel.then((_) => token.cancel()));
      }
      try {
        final res = await cdn.get<ResponseBody>(
          url,
          cancelToken: token,
          options: Options(
            responseType: ResponseType.stream,
            receiveDataWhenStatusError: false,
            headers: {..._audioHeaders(bvid), 'Range': 'bytes=0-1023'},
            validateStatus: (s) => s == 200 || s == 206,
            receiveTimeout: const Duration(seconds: 15),
          ),
        );
        if (await res.data!.stream.any((chunk) => chunk.isNotEmpty)) return url;
      } catch (_) {
        // 节点报错，继续下一候选。
      } finally {
        // Dio 的响应流还有上游订阅和超时计时器，不能只取消下游监听。
        token.cancel();
        // 等待 Dio 分派取消通知，再返回候选，避免探测流与正式下载重叠。
        await token.whenCancel;
      }
    }
    return null;
  }

  /// 按实际写入量报告进度。无长度头或长度头偏小时仍在越界写入前停止。
  @visibleForTesting
  static Future<void> downloadAudio(
    Dio cdn,
    String url,
    String bvid,
    File tmp, {
    AiProgressFn? onProgress,
    TranscriptionNetwork? network,
  }) async {
    const limit = 50 * 1024 * 1024;
    const tooLarge = AiSummaryException('音轨超过 50MB，服务商不接受');
    network?.ensureActive();
    final token = network?.token ?? CancelToken();
    try {
      final res = await cdn.get<ResponseBody>(
        url,
        cancelToken: token,
        options: Options(
          responseType: ResponseType.stream,
          receiveDataWhenStatusError: false,
          headers: _audioHeaders(bvid),
        ),
      );
      final rawLength = res.headers.value(Headers.contentLengthHeader);
      final length = int.tryParse(rawLength ?? '') ?? -1;
      if (length > limit) throw tooLarge;
      final encoding = res.headers.value(Headers.contentEncodingHeader);
      final knownSize =
          length > 0 && (encoding == null || encoding == 'identity');
      final file = await tmp.open(mode: FileMode.write);
      try {
        var received = 0;
        await for (final chunk in res.data!.stream) {
          network?.ensureActive();
          if (chunk.isEmpty) continue;
          received += chunk.length;
          if (received > limit) throw tooLarge;
          await file.writeFrom(chunk);
          if (knownSize) {
            final p = (received / length).clamp(0.0, 1.0);
            onProgress?.call(
              '正在下载音频 ${(p * 100).toStringAsFixed(0)}%',
              0.26 + 0.24 * p,
            );
          }
        }
        if (received < 1024) throw const AiSummaryException('音轨下载失败');
      } finally {
        await file.close();
      }
    } catch (_) {
      token.cancel();
      try {
        await tmp.delete();
      } on FileSystemException {
        // 超限时可能尚未创建文件，保留原始下载错误。
      }
      rethrow;
    }
  }

  // ---------------------------------------------------------------- 模型

  static Future<AiConclusionResult> _summarize({
    String? title,
    String? desc,
    required String text,
    required bool hasTimestamp,
    required String source,
    CancelToken? cancelToken,
  }) async {
    final clipped = text.length > maxTextChars
        ? text.substring(0, maxTextChars)
        : text;
    const system =
        '你是中文视频内容摘要助手。只能依据用户给出的标题、简介和文本作答，'
        '不得补充文本以外的信息。只输出 JSON，不要任何解释、不要代码块标记。';
    final user = StringBuffer()
      ..writeln('视频标题：${title ?? ''}')
      ..writeln('简介：${(desc ?? '').replaceAll('\n', ' ').trim()}')
      ..writeln(hasTimestamp ? '字幕内容（行首 [秒] 为时间点）：' : '转写文本（无时间轴）：')
      ..writeln(clipped)
      ..writeln()
      ..writeln('请输出如下 JSON：')
      ..writeln(
        '{"summary":"200 字以内的整体摘要",'
        '"outline":[{"title":"小节标题","part_outline":'
        '[{"timestamp":秒数,"content":"一句话要点"}]}]}',
      )
      ..writeln(
        hasTimestamp
            ? '要求：outline 分 3–8 组，每组 2–5 条要点，timestamp 必须取自上面出现过的秒数。'
            : '要求：outline 分 3–8 组，每组 2–5 条要点，timestamp 统一填 0。',
      );

    final Response<dynamic> res;
    try {
      res = await _llm.post(
        '/chat/completions',
        cancelToken: cancelToken,
        data: {
          'model': _model,
          'messages': [
            {'role': 'system', 'content': system},
            {'role': 'user', 'content': user.toString()},
          ],
          'temperature': 0.3,
          'max_tokens': 3000,
          'stream': false,
        },
        options: Options(headers: {'Authorization': 'Bearer $_apiKey'}),
      );
    } on DioException catch (e) {
      throw AiSummaryException(_dioMessage(e));
    }

    final content = res.data?['choices']?[0]?['message']?['content'];
    if (content is! String || content.trim().isEmpty) {
      throw const AiSummaryException('模型没有返回内容');
    }
    return _parse(content, source);
  }

  static String _dioMessage(DioException e, {bool uploading = false}) {
    final code = e.response?.statusCode;
    if (code == 401 || code == 403) return 'Key 无效或没有权限（$code）';
    if (code == 402) return '账户额度不足（402）';
    if (code == 404) return '接口地址不对或模型名不存在（404）';
    if (code == 413) return '音频文件过大（413）';
    if (code == 429) return '请求过于频繁，稍后再试（429）';
    if (code != null && code >= 500) return '服务端异常（$code），稍后再试';
    if (code == 400) {
      final body = e.response?.data?.toString() ?? '';
      if (body.contains('model')) return '模型名不被支持（400）';
      return uploading ? '音频格式被拒（400），该视频暂不能转写' : '请求被拒（400）';
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout) {
      return '请求超时，请检查网络';
    }
    return '网络请求失败，请检查网络或接口地址';
  }

  static AiConclusionResult _parse(String content, String source) {
    var s = content.trim();
    final start = s.indexOf('{');
    final end = s.lastIndexOf('}');
    if (start >= 0 && end > start) s = s.substring(start, end + 1);
    Map<String, dynamic> map;
    try {
      map = Map<String, dynamic>.from(jsonDecode(s) as Map);
    } catch (_) {
      throw const AiSummaryException('模型返回格式异常，请重试或换个模型');
    }

    final outline = <Outline>[];
    final rawOutline = map['outline'];
    if (rawOutline is List) {
      for (final o in rawOutline) {
        if (o is! Map) continue;
        final parts = <PartOutline>[];
        final rawParts = o['part_outline'];
        if (rawParts is List) {
          for (final p in rawParts) {
            if (p is! Map) continue;
            final c = (p['content'] ?? '').toString().trim();
            if (c.isEmpty) continue;
            parts.add(
              PartOutline(
                timestamp: (p['timestamp'] as num?)?.toInt() ?? 0,
                content: c,
              ),
            );
          }
        }
        final t = (o['title'] ?? '').toString().trim();
        if (t.isEmpty && parts.isEmpty) continue;
        outline.add(
          Outline(title: t.isEmpty ? '要点' : t, partOutline: parts),
        );
      }
    }

    final summary = (map['summary'] ?? '').toString().trim();
    if (summary.isEmpty && outline.isEmpty) {
      throw const AiSummaryException('模型没有给出可用的总结');
    }
    return AiConclusionResult(
      summary: summary.isEmpty ? null : summary,
      outline: outline.isEmpty ? null : outline,
      sourceLabel: source,
    );
  }

  /// 设置页的「测试连接」：只发一条极短的对话，验证地址/Key/模型。
  static Future<String> testConnection() async {
    if (_apiKey.isEmpty) return '还没填 API Key';
    try {
      final res = await _llm.post(
        '/chat/completions',
        data: {
          'model': _model,
          'messages': [
            {'role': 'user', 'content': '只回复两个字：正常'},
          ],
          'max_tokens': 8,
          'stream': false,
        },
        options: Options(headers: {'Authorization': 'Bearer $_apiKey'}),
      );
      final content = res.data?['choices']?[0]?['message']?['content'];
      return content is String && content.trim().isNotEmpty
          ? '连接正常（$_model）'
          : '地址可访问，但模型没有返回内容';
    } on DioException catch (e) {
      return _dioMessage(e);
    } catch (e) {
      return '测试失败：$e';
    }
  }
}
