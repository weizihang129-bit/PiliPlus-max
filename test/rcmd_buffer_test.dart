import 'dart:async';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/rcmd_source.dart';
import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/utils/rcmd_buffer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Card extends BaseVideoItemModel {
  _Card(int id, {bool followed = false}) {
    aid = id;
    bvid = 'v$id';
    isFollowed = followed;
  }
}

typedef _Result = LoadingState<List<BaseVideoItemModel>>;

_Result _batch(int first, int count) => Success(
  List<BaseVideoItemModel>.generate(count, (i) => _Card(first + i)),
);

class _Feed extends GetxController with RcmdBuffer<BaseVideoItemModel> {
  _Feed(this.read);
  @override
  int page = 0;
  @override
  bool isLoading = false;
  @override
  bool enableSaveLastData = true;
  @override
  bool savedRcmdTip = true;
  @override
  final loadingState = LoadingState<List<BaseVideoItemModel>?>.loading().obs;
  RcmdSource rcmdSource = RcmdSource.app;
  int rules = 0;
  final requests = <int>[];
  final FutureOr<_Result> Function(int) read;

  @override
  Object get policy => (rcmdSource, rules);
  @override
  Future<_Result> customGetData() async {
    requests.add(page);
    return read(page);
  }

  List<int?> get visible =>
      loadingState.value.dataOrNull?.map((e) => e.aid).toList() ?? [];
}

void main() {
  test('首次无缓存失败，重试仍从第一页开始', () async {
    var fail = true;
    final feed = _Feed((_) => fail ? Error('offline') : _batch(5, 1));
    await feed.onRefresh();
    expect(feed.loadingState.value, isA<Error>());
    expect(feed.more.value, RcmdMore.failed);
    fail = false;
    await feed.onRefresh();
    expect(feed.requests, [0, 0]);
    expect(feed.visible, [5]);
  });
  test('隐藏时首批全被屏蔽，回来后从下一页继续', () async {
    final feed = _Feed((page) => _batch(8, page == 0 ? 0 : 2))..active = false;
    await feed.onRefresh();
    expect(feed.requests, [0]);
    expect(feed.more.value, RcmdMore.idle);
    feed
      ..active = true
      ..resumeFeed();
    await Future<void>.delayed(Duration.zero);
    expect(feed.requests, [0, 1]);
    expect(feed.visible, [8, 9]);
  });

  test('加载中多次滑动只保留最新需求，隐藏后不继续预取', () async {
    final gate = Completer<_Result>();
    final feed = _Feed((p) => p == 0 ? _batch(1, 10) : gate.future);
    await feed.onRefresh();
    feed
      ..viewport(6, 6)
      ..viewport(10, 6)
      ..active = false;
    gate.complete(_batch(11, 4));
    await Future<void>.delayed(Duration.zero);
    expect(feed.requests, [0, 1]);
    expect(feed.visible.length, 14);
    expect(feed.isLoading, isFalse);
    feed
      ..active = true
      ..resumeFeed()
      ..viewport(6, 6);
    await Future<void>.delayed(Duration.zero);
    expect(feed.requests[2], 2);
  });

  test('旧卡片的移除回调不能删掉刷新后相同位置的新卡片', () async {
    int id = 1;
    final feed = _Feed((_) => _batch(id++, 2))..enableSaveLastData = false;
    await feed.onRefresh();
    final old = feed.loadingState.value.data!.first;
    await feed.onRefresh();
    feed.removeCard(old);
    expect(feed.visible, [2, 3]);
    feed.removeCard(feed.loadingState.value.data!.first);
    expect(feed.visible, [3]);
  });

  test('每次只得到一条时限定补充次数，并保留继续筛选入口', () async {
    final feed = _Feed((p) => _batch(p, 1));
    await feed.onRefresh();
    feed.viewport(12, 12);
    await Future<void>.delayed(Duration.zero);
    expect(feed.requests, [0, 1, 2, 3, 4, 5]);
    expect(feed.more.value, RcmdMore.filtered);
    feed.viewport(13, 12);
    expect(feed.requests.length, 6);
  });

  for (final screen in [6, 18]) {
    test('窗口 $screen 张：展示首批后提前补充，快速滚动不会并发重复拉页', () async {
      final gate = Completer<_Result>();
      final feed = _Feed(
        (page) => page == 1 ? gate.future : _batch(page * 10, 10),
      );
      await feed.onRefresh();
      expect(feed.visible.length, 10);
      for (int i = 0; i < 20; i++) {
        feed.viewport(screen, screen);
      }
      expect(feed.requests, [0, 1]);
      gate.complete(_batch(10, 10));
      await Future<void>.delayed(Duration.zero);
      expect(feed.visible.length, screen == 6 ? 30 : 60);
      expect(
        feed.requests,
        orderedEquals(List.generate(feed.requests.length, (i) => i)),
      );
      expect(feed.more.value, RcmdMore.idle);
      expect(feed.isLoading, isFalse);
    });
  }

  test('空页和跨页重复都前进，结果按原始顺序去重', () async {
    final feed = _Feed(
      (page) => switch (page) {
        0 => _batch(0, 0),
        1 || 2 => _batch(1, 2),
        _ => _batch(2, 3),
      },
    );
    await feed.onRefresh();
    await feed.onLoadMore();
    expect(feed.requests, [0, 1, 2, 3]);
    expect(feed.visible, [1, 2, 3, 4]);
  });

  test('连续空三批停止，手动继续从下一批开始', () async {
    final feed = _Feed((page) => _batch(7, page < 3 ? 0 : 1));
    await feed.onRefresh();
    expect(feed.requests, [0, 1, 2]);
    expect(feed.more.value, RcmdMore.filtered);
    expect(feed.loadingState.value, isA<Error>());
    await feed.onLoadMore();
    expect(feed.requests.last, 3);
    expect(feed.visible, [7]);
  });

  test('初次失败显示错误，后续失败保留卡片，异常解锁且按原页重试', () async {
    var calls = 0;
    final feed = _Feed(
      (page) => switch (++calls) {
        1 => const Error('offline'),
        3 => throw StateError('offline'),
        _ => _batch(page, 1),
      },
    );
    await feed.onRefresh();
    expect(feed.loadingState.value, isA<Error>());
    await feed.onLoadMore();
    await feed.onLoadMore();
    expect(feed.visible, [0]);
    expect(feed.isLoading, isFalse);
    expect(feed.more.value, RcmdMore.failed);
    await feed.onLoadMore();
    expect(feed.requests, [0, 0, 1, 1]);
    expect(feed.visible, [0, 1]);
  });

  test('快速手动刷新比旧翻页优先，保留旧数据时不重复插入同一视频', () async {
    final gate = Completer<_Result>();
    int call = 0;
    final feed = _Feed(
      (_) => switch (++call) {
        1 => _batch(1, 2),
        2 => gate.future,
        _ => _batch(2, 2),
      },
    );
    await feed.onRefresh();
    final old = feed.onLoadMore();
    await feed.onRefresh();
    gate.complete(_batch(9, 1));
    await old;
    expect(feed.requests, [0, 1, 0]);
    expect(feed.visible, [2, 3, 1]);
    expect(feed.lastRefreshAt, 2);
    expect(feed.page, 1);
  });

  test('规则改变拒绝旧响应，隐藏时暂停，返回只显示新规则数据', () async {
    final gate = Completer<_Result>();
    var call = 0;
    final feed = _Feed(
      (_) => switch (++call) {
        1 => _batch(1, 2),
        2 => gate.future,
        _ => _batch(7, 1),
      },
    );
    await feed.onRefresh();
    final old = feed.onLoadMore();
    feed
      ..active = false
      ..rules = 1;
    gate.complete(_batch(3, 1));
    await old;
    expect(feed.visible, isEmpty);
    feed.viewport(6, 6);
    expect(feed.requests.length, 2);
    feed
      ..active = true
      ..resumeFeed();
    await Future<void>.delayed(Duration.zero);
    expect(feed.visible, [7]);
    expect(feed.lastRefreshAt, isNull);
  });

  test('切换桌面推荐源，丢弃晚到的手机推荐', () async {
    final gate = Completer<_Result>();
    int call = 0;
    final feed = _Feed((_) => ++call == 1 ? gate.future : _batch(20, 2));
    final old = feed.onRefresh();
    feed.rcmdSource = RcmdSource.desktop;
    await feed.onRefresh();
    gate.complete(_batch(1, 10));
    await old;
    expect(feed.visible, [20, 21]);
    expect(feed.requests, [0, 0]);
  });

  test('完整标签严格匹配，关注豁免不绕开全站规则，未知结果不放行', () async {
    final cards = [
      _Card(1),
      _Card(2, followed: true),
      _Card(3, followed: true),
      _Card(4),
      _Card(5),
      _Card(6)..bvid = null,
    ];
    await filterRecommendationTags(
      cards,
      global: RegExp('global'),
      zone: RegExp('zone'),
      exemptFollowed: true,
      lookup: (id) async => switch (id) {
        'v1' || 'v2' => ['first', 'zone'],
        'v3' => ['global'],
        'v4' => null,
        _ => [],
      },
    );
    expect(cards.map((c) => c.aid), [2, 5]);
  });
  test('无标签规则零查询，并发上限六条，重复视频只查一次', () async {
    final cards = List.generate(23, (i) => _Card(i % 20));
    int active = 0, peak = 0, calls = 0;
    Future<List<String>?> tags(String _) async {
      calls++;
      active++;
      if (active > peak) peak = active;
      await Future<void>.delayed(Duration.zero);
      active--;
      return ['ok'];
    }

    await filterRecommendationTags(
      cards,
      global: RegExp(''),
      zone: null,
      exemptFollowed: false,
      lookup: tags,
    );
    expect(calls, 0);
    await filterRecommendationTags(
      cards,
      global: RegExp('blocked'),
      zone: null,
      exemptFollowed: false,
      lookup: tags,
    );
    expect(calls, 20);
    expect(peak, 6);
    expect(cards.length, 23);
  });
}
