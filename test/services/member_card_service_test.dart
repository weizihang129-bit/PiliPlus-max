import 'dart:io';

import 'package:PiliPlus/models/model_avatar.dart';
import 'package:PiliPlus/models_new/member_card_info/card.dart';
import 'package:PiliPlus/models_new/member_card_info/data.dart';
import 'package:PiliPlus/models_new/space/space/card.dart';
import 'package:PiliPlus/services/member_card_service.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-card-test-');
    Hive.init(tempDir.path);
    GStorage.localCache = await Hive.openBox<dynamic>('localCache');
  });

  setUp(() => GStorage.localCache.clear());

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  test('完整名片写入后能原样读回（含认证与大会员信息）', () {
    final data = MemberCardInfoData(
      follower: 208336,
      archiveCount: 342,
      card: Card(
        mid: '61303418',
        name: '小明鸽i',
        face: 'https://i0.hdslb.com/bfs/face/test.jpg',
        official: BaseOfficialVerify.fromJson({
          'type': 0,
          'desc': 'bilibili 知名UP主',
        }),
        vip: Vip.fromJson({
          'type': 2,
          'status': 1,
          'label': {'text': '年度大会员'},
        }),
      ),
    );

    MemberCardService.writeCache(61303418, data);
    final cached = MemberCardService.readCache(61303418);

    expect(cached, isNotNull);
    expect(cached!.follower, 208336);
    expect(cached.archiveCount, 342);
    expect(cached.card?.mid, '61303418');
    expect(cached.card?.name, '小明鸽i');
    expect(cached.card?.face, 'https://i0.hdslb.com/bfs/face/test.jpg');
    expect(cached.card?.official?.type, 0);
    expect(cached.card?.official?.desc, 'bilibili 知名UP主');
    expect(cached.card?.vip?.type, 2);
    expect(cached.card?.vip?.status, 1);
    expect(cached.card?.vip?.label?.text, '年度大会员');
  });

  test('合并名片时保留已缓存的认证与大会员字段', () {
    final merged = MemberCardService.mergeCard(
      mid: 99157282,
      name: '盗月社食遇记',
      face: 'https://i0.hdslb.com/bfs/face/test.jpg',
      primary: Card(mid: '99157282', name: '盗月社食遇记'),
      cached: Card(
        mid: '99157282',
        name: '盗月社食遇记',
        official: BaseOfficialVerify.fromJson({
          'type': 0,
          'desc': 'bilibili 知名UP主',
        }),
        vip: Vip.fromJson({'type': 2, 'status': 1}),
      ),
    );
    expect(merged.name, '盗月社食遇记');
    expect(merged.official?.type, 0);
    expect(merged.vip?.status, 1);
  });

  test('空间页名片可补齐认证/大会员字段并写入缓存', () {
    final spaceCard = SpaceCard.fromJson(<String, dynamic>{
      'mid': '99157282',
      'name': '盗月社食遇记',
      'face': 'https://i0.hdslb.com/bfs/face/test.jpg',
      'official_verify': <String, dynamic>{
        'type': 0,
        'desc': 'bilibili 知名UP主',
      },
      'vip': <String, dynamic>{'type': 2, 'status': 1},
    });
    final card = MemberCardService.cardFromSpace(spaceCard, 99157282);
    expect(card.name, '盗月社食遇记');
    expect(card.official?.type, 0);
    expect(card.vip?.status, 1);

    MemberCardService.writeCache(
      99157282,
      MemberCardInfoData(follower: 123, archiveCount: 45, card: card),
    );
    final cached = MemberCardService.readCache(99157282);
    expect(cached?.card?.official?.type, 0);
    expect(cached?.card?.vip?.status, 1);
  });

  test('兜底只拿到部分数据时也能缓存并读回', () {
    MemberCardService.writeCache(
      30222764,
      MemberCardInfoData(follower: 2147260),
    );
    final cached = MemberCardService.readCache(30222764);
    expect(cached, isNotNull);
    expect(cached!.follower, 2147260);
    expect(cached.archiveCount, isNull);
    expect(cached.card, isNull);
  });

  test('超过 30 天的缓存视为失效', () async {
    const mid = 123;
    final oldTs =
        DateTime.now().millisecondsSinceEpoch -
        const Duration(days: 31).inMilliseconds;
    await GStorage.localCache.put('upCard:$mid', <String, dynamic>{
      'follower': 1,
      'archive_count': 2,
      'card': null,
      'ts': oldTs,
    });
    expect(MemberCardService.readCache(mid), isNull);
  });

  test('缓存内容异常时返回 null 不抛异常', () async {
    await GStorage.localCache.put('upCard:456', 'not-a-map');
    await GStorage.localCache.put('upCard:457', <String, dynamic>{
      'follower': 'oops',
      'card': 'oops',
    });
    expect(MemberCardService.readCache(456), isNull);
    expect(MemberCardService.readCache(457), isNull);
  });

  test('缓存条目超过上限时淘汰最旧记录', () {
    for (var i = 0; i < 210; i++) {
      MemberCardService.writeCache(
        i,
        MemberCardInfoData(follower: i, archiveCount: i),
      );
    }
    final count = GStorage.localCache.keys
        .where((key) => key is String && key.startsWith('upCard:'))
        .length;
    expect(count, lessThanOrEqualTo(200));
    expect(count, greaterThanOrEqualTo(150));
    // 最后写入的仍然可读
    expect(MemberCardService.readCache(209)?.follower, 209);
  });
}
