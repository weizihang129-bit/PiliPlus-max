import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/http/loading_state.dart' as net;
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/models/user/info.dart';
import 'package:PiliPlus/models_new/follow/data.dart';
import 'package:PiliPlus/models_new/follow/list.dart';
import 'package:PiliPlus/pages/dynamics/controller.dart';
import 'package:PiliPlus/pages/dynamics_tab/controller.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/up_unread.dart';
import 'package:PiliPlus/utils/video_unread.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

// 保留真实的选择、已读、分页和响应处理，只替换联网入口。
class _Feed extends DynamicsController {
  final pages = <net.LoadingState<FollowData>>[];
  final calls = <int>[];

  @override
  Future<net.LoadingState<FollowData>> fetchSpecialPage(int mid, int pn) async {
    calls.add(pn);
    return pages.removeAt(0);
  }

  @override
  Future<void> queryData([bool isRefresh = true]) async {}
}

typedef _Reply = Completer<net.LoadingState<DynamicsDataModel>>;

class _Tab extends DynamicsTabController {
  _Tab() : super(dynamicsType: .up);

  final requests = <({int mid, String? offset, _Reply reply})>[];

  @override
  Future<net.LoadingState<DynamicsDataModel>> customGetData() {
    final reply = _Reply();
    requests.add((
      mid: dynamicsController.hostMid,
      offset: offset,
      reply: reply,
    ));
    return reply.future;
  }

  List<String> get ids => [
    for (final item in loadingState.value.data!) item.idStr.toString(),
  ];
}

DynamicItemModel _video(int mid, String id) => DynamicItemModel.fromJson({
  'id_str': id,
  'type': 'DYNAMIC_TYPE_AV',
  'modules': {
    'module_author': {'mid': mid},
  },
});

net.Success<DynamicsDataModel> _page(
  int mid,
  String id,
  String? next, {
  bool more = true,
}) => net.Success(
  DynamicsDataModel.fromJson({'offset': next, 'has_more': more})
    ..items = [_video(mid, id)],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late _Feed feed;
  late _Tab tab;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('piliplus-dyn-paging-');
    Hive.init(dir.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.userInfo = await Hive.openBox<UserInfoData>('userInfo');
  });

  setUp(() async {
    await GStorage.setting.clear();
    UpUnread.debugResetCache();
    Get.put<AccountService>(AccountService());
    feed = _Feed();
    Get.put<DynamicsController>(feed);
    tab = _Tab();
  });

  tearDown(() {
    tab.onDelete();
    feed.onDelete();
    Get.reset();
  });

  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('先点 A 后点 B，A 晚到不能改写 B 的列表、游标或已读位置', () async {
    feed.hostMid = 11;
    final first = tab.onReload();
    feed.hostMid = 22;
    final second = tab.onReload();
    expect(tab.requests.map((r) => r.mid), [11, 22]);
    tab.requests[1].reply.complete(_page(22, '200', 'b'));
    await second;
    tab.requests[0].reply.complete(_page(11, '300', 'a'));
    await first;
    expect(tab.ids, ['200']);
    expect(tab.offset, 'b');
    expect(UpUnread.isUnread(22, '201'), isTrue);
    expect(UpUnread.isUnread(22, '200'), isFalse);
    expect(UpUnread.isUnread(11, '300'), isTrue);
    expect(VideoUnread.lastSeen, isNull);
  });

  test('A→B→A 时，过期成功和失败都不能结束当前等待或推进已读', () async {
    feed.hostMid = 11;
    final first = tab.onReload();
    feed.hostMid = 22;
    final second = tab.onReload();
    feed.hostMid = 11;
    final last = tab.onReload();
    expect(tab.requests, hasLength(3));
    tab.requests[0].reply.complete(_page(11, '400', 'a1'));
    tab.requests[1].reply.complete(const net.Error('旧请求失败'));
    await Future.wait([first, second]);
    expect(tab.isLoading, isTrue);
    expect(tab.loadingState.value, isA<net.Loading>());
    expect(tab.offset, isNull);
    expect(UpUnread.isUnread(11, '400'), isTrue);
    tab.requests[2].reply.complete(_page(11, '300', 'a2'));
    await last;
    expect(tab.ids, ['300']);
    expect(tab.offset, 'a2');
    expect(tab.isLoading, isFalse);
  });

  test('翻页中拉回全部 UP，旧页不追加、不更新全局进度，连续触底只请求一次', () async {
    feed.hostMid = 11;
    final first = tab.onReload();
    tab.requests.single.reply.complete(_page(11, '200', 'p1'));
    await first;
    final more = tab.onLoadMore();
    await tab.onLoadMore();
    expect(tab.requests, hasLength(2));
    expect(tab.requests.last.offset, 'p1');
    feed.hostMid = -1;
    final refresh = tab.onRefresh();
    expect(tab.requests, hasLength(3));
    expect(tab.requests.last.offset, isNull);
    tab.requests.last.reply.complete(_page(22, '250', 'new'));
    await refresh;
    tab.requests[1].reply.complete(_page(11, '500', 'p2'));
    await more;
    expect(tab.ids, ['250']);
    expect(tab.offset, 'new');
    expect(VideoUnread.lastSeen, '250');
    expect(UpUnread.isUnread(11, '500'), isTrue);
  });

  for (final next in <String?>[null, '', 'unchanged', 'last']) {
    test('分页结束或无法推进时停止请求，刷新后允许重新分页（$next）', () async {
      final first = tab.onRefresh();
      tab.requests.single.reply.complete(_page(11, '300', 'unchanged'));
      await first;
      final second = tab.onLoadMore();
      tab.requests.last.reply.complete(
        _page(11, '200', next, more: next != 'last'),
      );
      await second;
      expect(tab.ids, ['300', '200']);
      expect(tab.isEnd, isTrue);
      await tab.onLoadMore();
      expect(tab.requests, hasLength(2));
      final fresh = tab.onRefresh();
      tab.requests.last.reply.complete(_page(22, '350', 'fresh'));
      await fresh;
      expect(tab.isEnd, isFalse);
      expect(tab.ids, ['350']);
    });
  }

  test('分页抛错时释放加载状态，保留已有列表与游标供重试', () async {
    final first = tab.onRefresh();
    tab.requests.single.reply.complete(_page(11, '300', 'p1'));
    await first;
    final failed = tab.onLoadMore();
    tab.requests.last.reply.completeError(const SocketException('offline'));
    await failed;
    expect(tab.isLoading, isFalse);
    expect(tab.ids, ['300']);
    expect(tab.offset, 'p1');
    final retry = tab.onLoadMore();
    expect(tab.requests.last.offset, 'p1');
    tab.requests.last.reply.complete(_page(11, '200', 'p2'));
    await retry;
    expect(tab.ids, ['300', '200']);
  });

  test('特别关注请求失败或只取得第一页时不缓存半份名单，成功后才复用', () async {
    await GStorage.setting.put(SettingBoxKey.dynamicsDotScopePoolOnly, true);
    feed.upPoolMids.add(11);
    feed.pages.addAll([
      const net.Error('首次失败'),
      net.Success(
        FollowData(
          list: List.generate(50, (i) => FollowItemModel(mid: 100 + i)),
        ),
      ),
      const net.Error('第二页失败'),
      net.Success(FollowData(list: [FollowItemModel(mid: 22)])),
    ]);
    expect(await feed.resolveAllowedMids(), {11});
    expect(await feed.resolveAllowedMids(), {11});
    expect(await feed.resolveAllowedMids(), {11, 22});
    expect(await feed.resolveAllowedMids(), {11, 22});
    expect(feed.calls, [1, 1, 2, 1]);
  });

  test('同一 UP 一页多个视频时，以跨页最大动态 ID 为准', () {
    feed
      ..collectVideoMids([_video(11, '100')])
      ..collectVideoMids([_video(11, '300'), _video(11, '200')]);
    expect(feed.latestVideoDynId[11], '300');
    feed.collectVideoMids([_video(11, '200'), _video(11, '199')]);
    expect(feed.latestVideoDynId[11], '300');
    feed.collectVideoMids([_video(11, '900'), _video(11, '1000')]);
    expect(feed.latestVideoDynId[11], '1000');
  });
}
