import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/http/dynamics.dart';
import 'package:PiliPlus/models/user/info.dart';
import 'package:PiliPlus/pages/dynamics/controller.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

class _Main extends MainController {
  final _dynamics = DynamicsController();

  @override
  DynamicsController get dynamicController => _dynamics;

  final responses = <Completer<int?>>[];

  @override
  Future<int?> fetchDynamicCount() {
    final next = Completer<int?>();
    responses.add(next);
    return next.future;
  }

  void apply(Set<int>? allowed) {
    const raw = UnreadVideoStat(
      count: 0,
      byMid: {},
      newestByMid: {},
      authors: {},
      dynIds: {},
      orphan: 0,
      idsByMid: {
        1: ['120'],
        2: ['130'],
      },
      orphanIds: ['140'],
    );
    applyUnreadVideo(
      raw.reconcile(
        lastSeen: '100',
        isUnread: (_, _) => true,
        allowedMids: allowed,
      ),
      poolOnly: allowed != null,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late _Main main;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('pili-badge-');
    Hive.init(dir.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.userInfo = await Hive.openBox<UserInfoData>('userInfo');
  });
  setUp(() {
    Get.put<AccountService>(AccountService()).isLogin.value = true;
    main = _Main()
      ..dynamicBadgeMode = .number
      ..hasDyn = true
      ..dynamicVideoOnly = false;
  });
  tearDown(() {
    main.dynamicController.scrollController.dispose();
    Get.reset();
  });
  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('关注池模式不会重新计入无作者条目，点掉最后一个头像归零', () {
    main.apply(null);
    expect(main.dynBadgeCount, 3);
    main.apply({1});
    expect(main.dynBadgeCount, 1);
    main.dynamicController.unreadVideoByMid.value = {};
    expect(main.dynBadgeCount, 0);
  });

  test('两次综合查询逆序到达只接受最新结果', () async {
    main
      ..getUnreadDynamic()
      ..getUnreadDynamic();
    main.responses.last.complete(2);
    main.responses.first.complete(8);
    await Future<void>.delayed(Duration.zero);
    expect(main.dynBadgeCount, 2);
  });

  test('切到隐藏后拒绝旧统计，也不再发起查询', () async {
    main
      ..getUnreadDynamic()
      ..dynamicBadgeMode = .hidden
      ..clearDynBadge()
      ..getUnreadDynamic();
    main.responses.single.complete(8);
    await Future<void>.delayed(Duration.zero);
    expect(main.dynBadgeCount, 0);
  });

  test('退出账号清空分桶，重新登录也不接受上个账号的延迟统计', () async {
    main
      ..apply(null)
      ..getUnreadDynamic();
    main.accountService.isLogin.value = false;
    main.onChangeAccount(false);
    expect(main.dynBadgeCount, 0);
    main.accountService.isLogin.value = true;
    main.responses.single.complete(8);
    await Future<void>.delayed(Duration.zero);
    expect(main.dynBadgeCount, 0);
  });
}
