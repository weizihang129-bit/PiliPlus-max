import 'dart:async';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/models_new/video/video_tag/data.dart';

/// 「分区关键词」在 App 推荐里的第二重匹配：按视频的**全部标签**命中。
///
/// 背景：App 推荐接口每条只下发一个 `args.tname`，实测它就是推荐系统挑出来的
/// 某一个「主标签」（不是二级分区名，也常常不是用户关心的那个）。所以只按
/// `args.tname` 匹配，像「凡人修仙传」这种挂在视频第 2 位的标签永远拦不住。
/// 要真正拦住，只能对候选视频另查一次标签列表。
///
/// 开销控制（实测单条 55–66 ms，走 dio 的 HTTP/2 多路复用后整页≈一次往返）：
/// - 只对「已通过前面所有同步规则」的候选查，一页通常 5–10 条；
/// - 全部并发，不串行等待；
/// - 按 bvid 缓存，翻页/刷新遇到重复视频零开销；
/// - 单条 2.5 s 超时，失败一律「放行」（宁可漏一条，也不让列表卡住）；
/// - 失败结果 60 s 内不重试，避免同一条反复拖慢刷新。
abstract final class VideoTagFilter {
  static const int _maxCache = 800;
  static const int _evictBatch = 100;
  static const int _failTtlMs = 60 * 1000;
  static const Duration _timeout = Duration(milliseconds: 2500);

  static final Map<String, List<String>> _ok = {};
  static final Map<String, int> _failAt = {};

  /// 取一条视频的全部标签；失败返回 null（调用方按「不拦」处理）。
  static Future<List<String>?> tagsOf(String bvid) async {
    final hit = _ok[bvid];
    if (hit != null) return hit;
    final failedAt = _failAt[bvid];
    if (failedAt != null &&
        DateTime.now().millisecondsSinceEpoch - failedAt < _failTtlMs) {
      return null;
    }
    try {
      final res = await UserHttp.videoTags(bvid: bvid).timeout(_timeout);
      if (res case Success(:final response)) {
        final tags = <String>[];
        for (final VideoTagItem t in response ?? const <VideoTagItem>[]) {
          final name = t.tagName;
          if (name != null && name.isNotEmpty) {
            tags.add(name);
          }
        }
        if (_ok.length >= _maxCache) {
          for (final k in _ok.keys.take(_evictBatch).toList()) {
            _ok.remove(k);
          }
        }
        _ok[bvid] = tags;
        _failAt.remove(bvid);
        return tags;
      }
    } catch (_) {
      // 超时 / 网络异常 / 解析失败：走下面的失败缓存后放行
    }
    _failAt[bvid] = DateTime.now().millisecondsSinceEpoch;
    return null;
  }

  /// 并发查询 [bvids] 的标签，返回「任一标签命中 [re]」的 bvid 集合。
  ///
  /// [re] 为空规则时直接返回空集合，不做任何请求。
  ///
  /// [maxConcurrency]：0 表示全部并发（推荐流一页只有 5–10 条，够用）；
  /// 热门 / 分区榜一次有 20–95 条，传 8 分批，避免同秒请求过密被限流。
  static Future<Set<String>> matchAny(
    Iterable<String> bvids,
    RegExp re, {
    int maxConcurrency = 0,
  }) async {
    if (re.pattern.isEmpty) return const <String>{};
    final targets = bvids.where((e) => e.isNotEmpty).toSet();
    if (targets.isEmpty) return const <String>{};
    final hits = <String>{};

    Future<void> probe(String bvid) async {
      final tags = await tagsOf(bvid);
      if (tags == null) return;
      for (final t in tags) {
        if (re.hasMatch(t)) {
          hits.add(bvid);
          return;
        }
      }
    }

    if (maxConcurrency <= 0 || targets.length <= maxConcurrency) {
      await Future.wait(targets.map(probe));
    } else {
      final list = targets.toList();
      for (var i = 0; i < list.length; i += maxConcurrency) {
        await Future.wait(
          list.skip(i).take(maxConcurrency).map(probe),
        );
      }
    }
    return hits;
  }

  /// 规则改动后清空，避免旧结果影响新关键词。
  static void clear() {
    _ok.clear();
    _failAt.clear();
  }
}
