import 'dart:io';

import 'package:PiliPlus/http/dynamics.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/up_unread.dart';
import 'package:PiliPlus/utils/video_unread.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

/// 构造一份「原始分桶」统计（派生字段由 reconcile 重算，这里给占位值）。
UnreadVideoStat _rawStat({
  required Map<int, List<String>> idsByMid,
  List<String> orphanIds = const [],
  Map<int, ({String name, String face})> authors = const {},
}) => UnreadVideoStat(
  count: 0,
  byMid: const {},
  newestByMid: const {},
  authors: const {},
  dynIds: const {},
  orphan: 0,
  idsByMid: idsByMid,
  orphanIds: orphanIds,
  rawAuthors: authors,
);

DynamicItemModel _video(String id, {String type = 'DYNAMIC_TYPE_AV'}) =>
    DynamicItemModel.fromJson({'id_str': id, 'type': type});

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-dyn-unread-');
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox('setting');
  });

  setUp(() async {
    await GStorage.setting.clear();
    UpUnread.debugResetCache();
  });

  tearDownAll(() async {
    await GStorage.setting.close();
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  test('UpUnread.shouldAdvance 只接受前进的基准', () {
    expect(UpUnread.shouldAdvance(null, ''), isTrue);
    expect(UpUnread.shouldAdvance(null, '200'), isTrue);
    expect(UpUnread.shouldAdvance('', '200'), isTrue);
    expect(UpUnread.shouldAdvance('', ''), isFalse);
    expect(UpUnread.shouldAdvance('200', ''), isFalse);
    expect(UpUnread.shouldAdvance('200', '200'), isFalse);
    expect(UpUnread.shouldAdvance('200', '150'), isFalse);
    expect(UpUnread.shouldAdvance('200', '300'), isTrue);
  });

  test('UpUnread.markRead 单调前进、旧响应不回退、重启后保持', () async {
    UpUnread.markRead(1001, '200');
    expect(UpUnread.isUnread(1001, '200'), isFalse);
    expect(UpUnread.isUnread(1001, '201'), isTrue);

    // UP 标签首屏旧页 / 空页 / 弱网空响应：空 id 与更旧 id 都不能回退基准
    UpUnread.markRead(1001, '150');
    UpUnread.markRead(1001, null);
    UpUnread.markRead(1001, '');
    expect(UpUnread.isUnread(1001, '150'), isFalse);
    expect(UpUnread.isUnread(1001, '201'), isTrue);

    // 模拟重启：清掉内存缓存后从 Hive 重新读取
    await GStorage.setting.flush();
    UpUnread.debugResetCache();
    expect(UpUnread.isUnread(1001, '200'), isFalse);
    expect(UpUnread.isUnread(1001, '150'), isFalse);
    expect(UpUnread.isUnread(1001, '300'), isTrue);

    // 真正出现更新的视频 → 再次点亮；看过之后基准继续前进
    UpUnread.markRead(1001, '300');
    expect(UpUnread.isUnread(1001, '300'), isFalse);
    expect(UpUnread.isUnread(1001, '301'), isTrue);
  });

  test('空基准可被真实 id 补上，期间不会误亮', () {
    UpUnread.markRead(1002, null);
    expect(UpUnread.isUnread(1002, '999'), isFalse);
    UpUnread.markRead(1002, '999');
    expect(UpUnread.isUnread(1002, '999'), isFalse);
    expect(UpUnread.isUnread(1002, '1000'), isTrue);
  });

  test('UP 标签首屏空页与切换 UP 后的旧响应都不写已读', () {
    expect(
      UpUnread.shouldMarkPageRead(
        hostAtRequest: 100,
        hostNow: 100,
        newest: null,
      ),
      isFalse,
    );
    expect(
      UpUnread.shouldMarkPageRead(
        hostAtRequest: 100,
        hostNow: 100,
        newest: '',
      ),
      isFalse,
    );
    expect(
      UpUnread.shouldMarkPageRead(
        hostAtRequest: 100,
        hostNow: 200,
        newest: '300',
      ),
      isFalse,
    );
    expect(
      UpUnread.shouldMarkPageRead(
        hostAtRequest: -1,
        hostNow: -1,
        newest: '300',
      ),
      isFalse,
    );
    expect(
      UpUnread.shouldMarkPageRead(
        hostAtRequest: 100,
        hostNow: 100,
        newest: '300',
      ),
      isTrue,
    );
  });

  test('旧统计快照不会覆盖已读状态（复现：点掉 A 后切页/刷新/重启）', () async {
    // 关注流基准 100；A 最新 200、B 最新 150
    final snapshot = _rawStat(
      idsByMid: {
        1001: ['200'],
        1002: ['150'],
      },
      authors: {
        1001: (name: 'A', face: 'a.jpg'),
        1002: (name: 'B', face: 'b.jpg'),
      },
    );

    // 首次统计：两个 UP 都有红点，底栏 2
    final first = snapshot.reconcile(
      lastSeen: '100',
      isUnread: UpUnread.isUnread,
      allowedMids: null,
    );
    expect(first.count, 2);
    expect(first.byMid, {1001: 1, 1002: 1});
    expect(first.newestByMid, {1001: '200', 1002: '150'});
    expect(first.dynIds, {'200', '150'});
    expect(first.authors.length, 2);

    // 用户点 A 头像：已读基准前进到 A 最新；随后 UP 标签首屏旧页/空页回来
    UpUnread.markRead(1001, '200');
    UpUnread.markRead(1001, '180');
    UpUnread.markRead(1001, null);

    // 离开动态页触发的旧请求（开始于点击前）晚到：reconcile 按最新状态过滤
    final late = snapshot.reconcile(
      lastSeen: '100',
      isUnread: UpUnread.isUnread,
      allowedMids: null,
    );
    expect(late.count, 1);
    expect(late.byMid, {1002: 1});
    expect(late.newestByMid, {1002: '150'});
    expect(late.dynIds, {'150'});
    expect(late.authors.keys, [1002]);

    // 再单独点 B → 全部清空
    UpUnread.markRead(1002, '150');
    final cleared = snapshot.reconcile(
      lastSeen: '100',
      isUnread: UpUnread.isUnread,
      allowedMids: null,
    );
    expect(cleared.count, 0);
    expect(cleared.byMid, isEmpty);
    expect(cleared.dynIds, isEmpty);

    // 模拟重启（内存缓存清空）后再用旧快照重算：A/B 都不复活
    UpUnread.debugResetCache();
    final afterRestart = snapshot.reconcile(
      lastSeen: '100',
      isUnread: UpUnread.isUnread,
      allowedMids: null,
    );
    expect(afterRestart.count, 0);

    // A 出现更新的视频 300 → 只有 A 重新亮红点（2 条），B 仍不亮
    final fresh = _rawStat(
      idsByMid: {
        1001: ['200', '300'],
        1002: ['150'],
      },
    ).reconcile(
      lastSeen: '100',
      isUnread: UpUnread.isUnread,
      allowedMids: null,
    );
    expect(fresh.count, 2);
    expect(fresh.byMid, {1001: 2});
    expect(fresh.newestByMid, {1001: '300'});
    expect(fresh.dynIds, {'200', '300'});
  });

  test('进入动态页推进全局基准后，旧统计里的视频不再计入', () {
    final snapshot = _rawStat(
      idsByMid: {
        1001: ['200'],
        1002: ['150'],
      },
    );
    final read = snapshot.reconcile(
      lastSeen: '250',
      isUnread: (_, _) => true,
      allowedMids: null,
    );
    expect(read.count, 0);
    expect(read.byMid, isEmpty);
    expect(read.dynIds, isEmpty);
  });

  test('reconcile 保留允许名单过滤与 orphan 口径', () {
    final stat = _rawStat(
      idsByMid: {
        1001: ['200'],
        1002: ['150'],
      },
      orphanIds: ['160'],
      authors: {
        1001: (name: '', face: ''),
        1002: (name: 'B', face: 'b.jpg'),
      },
    );

    final all = stat.reconcile(
      lastSeen: '100',
      isUnread: (_, _) => true,
      allowedMids: null,
    );
    expect(all.count, 3);
    expect(all.orphan, 1);
    expect(all.dynIds, {'200', '150', '160'});
    // 昵称与头像都空的作者不保留
    expect(all.authors.keys, [1002]);

    final pooled = stat.reconcile(
      lastSeen: '100',
      isUnread: (_, _) => true,
      allowedMids: {1001},
    );
    expect(pooled.count, 1);
    expect(pooled.byMid, {1001: 1});
    expect(pooled.dynIds, {'200'});
    expect(pooled.orphan, 1);
  });

  test('VideoUnread.markSeen 只前进不后退且落盘', () async {
    VideoUnread.markSeen([_video('200')]);
    expect(VideoUnread.lastSeen, '200');

    // 旧页 / 非视频 / 空列表都不推进
    VideoUnread.markSeen([_video('150')]);
    VideoUnread.markSeen([_video('300', type: 'DYNAMIC_TYPE_DRAW')]);
    VideoUnread.markSeen([]);
    VideoUnread.markSeen(null);
    expect(VideoUnread.lastSeen, '200');

    // 落盘后重启仍在
    await GStorage.setting.flush();
    expect(GStorage.setting.get(SettingBoxKey.lastSeenVideoDynId), '200');

    // 更新的视频才继续推进
    VideoUnread.markSeen([_video('250')]);
    expect(VideoUnread.lastSeen, '250');

    // 合集视频也算
    VideoUnread.markSeen([_video('260', type: 'DYNAMIC_TYPE_UGC_SEASON')]);
    expect(VideoUnread.lastSeen, '260');

    VideoUnread.reset();
    expect(VideoUnread.lastSeen, isNull);
  });
}
