import 'dart:math' as math;

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/model_video.dart';
import 'package:get/get.dart';

enum RcmdMore { idle, loading, filtered, failed }

/// 推荐页的分页、去重和过期响应处理。网络、账号与设置由控制器提供。
mixin RcmdBuffer<T extends BaseVideoItemModel> on GetxController {
  int get page;
  set page(int value);
  bool get isLoading;
  set isLoading(bool value);
  bool get enableSaveLastData;
  bool get savedRcmdTip;
  Object get policy;
  Rx<LoadingState<List<T>?>> get loadingState;
  Future<LoadingState<List<T>>> customGetData();

  int? lastRefreshAt;
  final more = RcmdMore.idle.obs;
  int _generation = 0;
  int _target = 0;
  int _visibleEnd = 0;
  int _trigger = -1;
  bool _resumeEmptyPage = false;
  Object? _policy;
  bool active = true;

  void checkPolicy() {
    if (isClosed || _policy == null || _policy == policy) return;
    // 不复用旧来源、旧账号或旧屏蔽规则下的任何卡片。
    _generation++;
    isLoading = false;
    lastRefreshAt = null;
    _policy = null;
    loadingState.value = LoadingState.loading();
    more.value = RcmdMore.idle;
    if (active) onRefresh();
  }

  void resumeFeed() {
    if (isClosed) return;
    _trigger = -1;
    checkPolicy();
    if (isLoading) return;
    if (_policy == null) {
      onRefresh();
    } else if (_resumeEmptyPage) {
      onLoadMore();
    }
  }

  // 仅对已通过筛选的卡片计数。剩两屏开始补到约四屏，宽屏限制上限。
  void viewport(int visibleEnd, int perScreen) {
    if (!active || isClosed || perScreen < 1) return;
    _visibleEnd = visibleEnd;
    final count = loadingState.value.dataOrNull?.length ?? 0;
    final low = (perScreen * 2).clamp(12, 28);
    if (count - visibleEnd > low) return;
    final goal = visibleEnd + (perScreen * 4).clamp(24, 48);
    if (isLoading) {
      _target = math.max(_target, goal);
      return;
    }
    if (more.value != RcmdMore.idle || count == 0 || _trigger == goal) return;
    _target = goal;
    _trigger = goal;
    onLoadMore();
  }

  String? _id(T item) {
    final id = item.bvid;
    if (id != null && id.isNotEmpty) return id;
    return item.aid == null ? null : 'av${item.aid}';
  }

  void removeCard(T item) {
    final items = loadingState.value.dataOrNull;
    if (items == null) return;
    final index = items.indexWhere((entry) => identical(entry, item));
    if (index < 0) return;
    items.removeAt(index);
    if (lastRefreshAt case final split?) {
      if (index < split) lastRefreshAt = split - 1;
      if (lastRefreshAt == 0 || lastRefreshAt == items.length) {
        lastRefreshAt = null;
      }
    }
    _trigger = -1;
    loadingState.refresh();
  }

  Future<void> onLoadMore() => queryData(false);

  Future<void> onRefresh() => queryData();

  Future<void> queryData([bool isRefresh = true]) async {
    if (isClosed || (!isRefresh && isLoading)) return;
    final stamp = policy;
    if (!isRefresh && stamp != _policy) {
      checkPolicy();
      return;
    }
    final generation = ++_generation;
    final previousPage = page;
    final keep = isRefresh && enableSaveLastData && stamp == _policy;
    final previous = loadingState.value.dataOrNull;
    if (isRefresh) {
      _target = 0;
      _trigger = -1;
      page = 0;
      if (stamp != _policy) {
        lastRefreshAt = null;
        loadingState.value = LoadingState.loading();
      }
    }
    _policy = stamp;
    _resumeEmptyPage = false;
    isLoading = true;
    more.value = RcmdMore.loading;
    var replacing = isRefresh;
    var skipped = 0;
    bool stale() {
      if (isClosed || generation != _generation) return true;
      if (policy == stamp) return false;
      checkPolicy();
      return true;
    }

    void pause(RcmdMore reason) {
      final items = loadingState.value.dataOrNull;
      if (items == null || items.isEmpty) {
        loadingState.value = Error(
          reason == RcmdMore.filtered ? '暂未找到符合屏蔽规则的推荐，点击继续筛选' : '推荐加载失败，请重试',
        );
      } else if (replacing) {
        page = math.max(previousPage, page);
      }
      more.value = reason;
    }

    try {
      // 同一批补充串行执行。成功的空页也必须前进，错误才重试当前页。
      for (int batch = 0; batch < 5; batch++) {
        final result = await customGetData();
        if (stale()) return;
        if (result is! Success<List<T>>) {
          pause(RcmdMore.failed);
          return;
        }
        page++;
        final existing = loadingState.value.dataOrNull;
        final seen = <String?>{
          if (!replacing && existing != null) ...existing.map(_id),
        }..remove(null);
        bool fresh(T item) {
          final key = _id(item);
          return key == null || seen.add(key);
        }

        final added = result.response.where(fresh).toList();
        if (added.isEmpty) {
          if (++skipped >= 3) {
            pause(RcmdMore.filtered);
            return;
          }
        } else {
          skipped = 0;
          if (replacing) {
            lastRefreshAt = null;
            if (keep && previous != null) {
              final old = (previous.length > 200 ? previous.take(50) : previous)
                  .where(fresh);
              final split = added.length;
              added.addAll(old);
              if (savedRcmdTip && added.length > split) lastRefreshAt = split;
            }
          }
          if (replacing || existing == null) {
            loadingState.value = Success(added);
          } else {
            existing.addAll(added);
            loadingState.refresh();
          }
          replacing = false;
          if (loadingState.value.data!.length >= _target) break;
        }
        if (!active) {
          // 隐藏时中断不代表没有更多数据，首屏仍空时返回后接着翻页。
          _resumeEmptyPage =
              skipped > 0 && loadingState.value.dataOrNull?.isNotEmpty != true;
          more.value = RcmdMore.idle;
          return;
        }
      }
      if (skipped > 0 ||
          (!isRefresh &&
              _target > 0 &&
              (loadingState.value.dataOrNull?.length ?? 0) <= _visibleEnd)) {
        pause(RcmdMore.filtered);
      } else {
        more.value = RcmdMore.idle;
      }
    } catch (_) {
      if (!stale()) pause(RcmdMore.failed);
    } finally {
      if (generation == _generation) isLoading = false;
    }
  }
}

/// 推荐页单独使用严格模式：未确认的标签不能被当作已通过。
/// 同一视频只查一次，结果按原始顺序交给调用方。
Future<void> filterRecommendationTags(
  List<BaseVideoItemModel> items, {
  required RegExp global,
  required RegExp? zone,
  required bool exemptFollowed,
  required Future<List<String>?> Function(String) lookup,
}) async {
  final all = global.pattern.isNotEmpty;
  if (items.isEmpty || (!all && zone == null)) return;
  bool needsZone(BaseVideoItemModel item) =>
      zone != null && !(exemptFollowed && item.isFollowed);
  final ids = <String>{
    for (final item in items)
      if (all || needsZone(item)) item.bvid ?? '',
  }..remove('');
  final pending = ids.iterator;
  final passed = <String, List<String>>{};
  Future<void> worker() async {
    while (pending.moveNext()) {
      final id = pending.current;
      final tags = await lookup(id);
      if (tags != null) passed[id] = tags;
    }
  }

  await Future.wait(List.generate(ids.length.clamp(0, 6), (_) => worker()));
  items.removeWhere((item) {
    final matchZone = needsZone(item);
    if (!all && !matchZone) return false;
    final tags = passed[item.bvid];
    return tags == null ||
        (all && tags.any(global.hasMatch)) ||
        (matchZone && tags.any(zone!.hasMatch));
  });
}
