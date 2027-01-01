import 'dart:async';
import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/grpc/dyn.dart';
import 'package:PiliPlus/http/dynamics.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/msg.dart';
import 'package:PiliPlus/models/common/dynamic/dynamic_badge_mode.dart';
import 'package:PiliPlus/models/common/home_tab_type.dart';
import 'package:PiliPlus/models/common/msg/msg_unread_type.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/pages/dynamics/controller.dart';
import 'package:PiliPlus/pages/home/controller.dart';
import 'package:PiliPlus/pages/mine/view.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/up_unread.dart';
import 'package:PiliPlus/utils/update.dart';
import 'package:PiliPlus/utils/video_unread.dart';
import 'package:collection/collection.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MainController extends GetxController
    with GetSingleTickerProviderStateMixin, AccountMixin {
  @override
  final AccountService accountService = Get.find<AccountService>();

  List<NavigationBarType> navigationBars = <NavigationBarType>[];

  RxDouble? barOffset;
  RxBool? showBottomBar;
  late final bool hideBottomBar;
  late final barHideType = Pref.barHideType;
  bool isPortrait = true;
  bool get useBottomNav => !useSideBar && isPortrait;
  late dynamic controller;
  final RxInt selectedIndex = 0.obs;

  final RxInt dynCount = 0.obs;
  late DynamicBadgeMode dynamicBadgeMode;
  late bool checkDynamic = Pref.checkDynamic;

  /// 徽标只统计视频更新（图文 / 转发 / 专栏 / 直播都不计入）
  late bool dynamicVideoOnly = Pref.dynamicVideoOnly;
  late int dynamicPeriod = Pref.dynamicPeriod * 60 * 1000;
  late int _lastCheckDynamicAt = 0;
  late bool hasDyn = false;
  late final dynamicController = Get.putOrFind(DynamicsController.new);

  late bool hasHome = false;
  late final homeController = Get.putOrFind(HomeController.new);

  late final disableLikeMsg = Pref.disableLikeMsg;
  late DynamicBadgeMode msgBadgeMode = Pref.msgBadgeMode;
  late Set<MsgUnReadType> msgUnReadTypes = Pref.msgUnReadTypeV2;
  late final RxnString msgUnReadCount = RxnString(null);
  late int lastCheckUnreadAt = 0;

  final enableMYBar = Pref.enableMYBar;
  final floatingNavBar = Pref.floatingNavBar;
  final useSideBar = Pref.useSideBar;
  final hideSideBarLabel = Pref.hideSideBarLabel;
  final mainTabBarView = Pref.mainTabBarView;
  late final optTabletNav = Pref.optTabletNav;

  late bool directExitOnBack = Pref.directExitOnBack;

  static const _period = 5 * 60 * 1000;
  late int _lastSelectTime = 0;

  @override
  void onInit() {
    super.onInit();
    if (Pref.autoUpdate) {
      Update.checkUpdate();
    }

    setNavBarConfig();

    controller = mainTabBarView
        ? TabController(
            vsync: this,
            initialIndex: selectedIndex.value,
            length: navigationBars.length,
          )
        : PageController(initialPage: selectedIndex.value);

    hideBottomBar =
        !useSideBar && navigationBars.length > 1 && Pref.hideBottomBar;
    if (hideBottomBar) {
      switch (barHideType) {
        case .instant:
          showBottomBar = RxBool(true);
        case .sync:
          barOffset ??= RxDouble(0.0);
      }
    }

    dynamicBadgeMode = Pref.dynamicBadgeMode;

    hasDyn = navigationBars.contains(NavigationBarType.dynamics);
    if (dynamicBadgeMode != DynamicBadgeMode.hidden) {
      if (hasDyn && navigationBars[selectedIndex.value] != .dynamics) {
        if (checkDynamic) {
          _lastCheckDynamicAt = DateTime.now().millisecondsSinceEpoch;
        }
        getUnreadDynamic();
      }
    }

    hasHome = navigationBars.contains(NavigationBarType.home);
    if (msgBadgeMode != DynamicBadgeMode.hidden) {
      if (hasHome) {
        lastCheckUnreadAt = DateTime.now().millisecondsSinceEpoch;
        queryUnreadMsg();
      }
    }
  }

  Future<int> _msgUnread() async {
    if (msgUnReadTypes.contains(MsgUnReadType.pm)) {
      final res = await MsgHttp.msgUnread();
      if (res case Success(:final response)) {
        return response.followUnread +
            response.unfollowUnread +
            response.bizMsgFollowUnread +
            response.bizMsgUnfollowUnread +
            response.unfollowPushMsg +
            response.customUnread;
      }
    }
    return 0;
  }

  Future<int> _msgFeedUnread() async {
    int count = 0;
    final remainTypes = Set<MsgUnReadType>.from(msgUnReadTypes)
      ..remove(MsgUnReadType.pm);
    if (remainTypes.isNotEmpty) {
      final res = await MsgHttp.msgFeedUnread();
      if (res case Success(:final response)) {
        for (final item in remainTypes) {
          switch (item) {
            case MsgUnReadType.pm:
              break;
            case MsgUnReadType.reply:
              count += response.reply;
              break;
            case MsgUnReadType.at:
              count += response.at;
              break;
            case MsgUnReadType.like:
              if (!disableLikeMsg) count += response.like;
              break;
            case MsgUnReadType.sysMsg:
              count += response.sysMsg;
              break;
          }
        }
      }
    }
    return count;
  }

  void clearUnreadMsg() {
    msgUnReadCount.value = null;
  }

  Future<void> queryUnreadMsg([bool isChangeType = false]) async {
    if (!accountService.isLogin.value ||
        !hasHome ||
        msgUnReadTypes.isEmpty ||
        msgBadgeMode == DynamicBadgeMode.hidden) {
      clearUnreadMsg();
      return;
    }

    final res = await Future.wait([_msgUnread(), _msgFeedUnread()]);

    final count = res.sum;

    final countStr = count == 0
        ? null
        : count > 99
        ? '99+'
        : count.toString();
    if (msgUnReadCount.value == countStr) {
      if (isChangeType) {
        msgUnReadCount.refresh();
      }
    } else {
      msgUnReadCount.value = countStr;
    }
  }

  bool get _canCheckDynamics =>
      !isClosed &&
      hasDyn &&
      accountService.isLogin.value &&
      dynamicBadgeMode != DynamicBadgeMode.hidden;

  @protected
  Future<int?> fetchDynamicCount() => DynGrpc.dynRed();

  void getUnreadDynamic() {
    if (!_canCheckDynamics) {
      return;
    }
    // 「只统计视频」时完全不看服务端的 dynRed。
    // 那个值只是「有没有未读」的粗粒度标记（视频+图文+转发+专栏+直播），
    // 而且偶发失败会返回 0——一返回 0 就把徽标清空，表现就是「切一下设置，
    // 数字/红点全没了」。本地已读基准才是权威口径，直接按关注流算。
    if (dynamicVideoOnly || Pref.dynamicsDotScopePoolOnly) {
      _refreshVideoUnread();
      return;
    }
    // 综合口径：作废可能还在途的视频统计，避免它晚到覆盖本次结果
    final seq = ++_unreadReqSeq;
    fetchDynamicCount().then((res) {
      if (res == null || seq != _unreadReqSeq || !_canCheckDynamics) return;
      if (res <= 0) res = 0;
      setDynCount(res);
      // 综合口径没有分桶表，UP 栏回退到旧的 has_update 判定
      _setUnreadVideo(null, null, 0);
    });
  }

  /// 视频未读统计的请求序号：每发起一次 / 每次清空都自增。
  /// 晚到的旧响应（启动扫描、弱网慢响应、切页并发）序号对不上直接丢弃。
  int _unreadReqSeq = 0;

  /// 按关注流 + 本地已读基准算「还没刷新过的视频条数」。
  Future<void> _refreshVideoUnread() async {
    final seq = ++_unreadReqSeq;
    // 「只算关注栏这批 + 特别关注」模式下先算允许名单；null 表示不限制
    // （开关关闭 / 池子还没就绪 / 未登录），此时行为与 2.2.1.44 一致
    final allowed = await dynamicController.resolveAllowedMids();
    if (seq != _unreadReqSeq || !_canCheckDynamics) return;
    final res2 = await DynamicsHttp.unreadVideoCount(allowedMids: allowed);
    // 过期响应（期间又发起了新统计 / 清了徽标 / 切了统计口径）直接丢弃
    if (seq != _unreadReqSeq || !_canCheckDynamics) return;
    // 算不出来（还没进过动态页 / 第一页就请求失败）时保持原值，
    // 不回退服务端那个「视频 + 图文 + 转发 + 专栏 + 直播」的合计数——
    // 否则徽标会显示成「视频或动态的数量」，与「未读视频数」的口径不符
    if (res2 == null) return;
    // 请求期间本地已读状态可能已经前进（点掉某个 UP 头像、进了动态页推进
    // 全局基准）：用最新已读状态重新过滤原始分桶，旧快照不能把红点写回来
    final current = res2.reconcile(
      lastSeen: VideoUnread.lastSeen,
      isUnread: UpUnread.isUnread,
      allowedMids: allowed,
    );
    applyUnreadVideo(current, poolOnly: allowed != null);
  }

  @protected
  void applyUnreadVideo(UnreadVideoStat current, {required bool poolOnly}) {
    setDynCount(current.count);
    // 同一次统计顺带得出的「每个 UP 几条未读」：左侧 UP 栏用它画头像圆点，
    // 底栏数字就是这张表之和，所以「底栏几条」与「哪些 UP 亮」永远一致
    _setUnreadVideo(
      current.byMid,
      current.dynIds,
      // 限定名单时 count 已排除无作者视频，刷新头像时也不能加回。
      poolOnly ? 0 : current.orphan,
      newest: current.newestByMid,
      authors: current.authors,
    );
  }

  /// 关掉徽标（切到「隐藏」时立刻生效，不必等下一次周期检查）
  void clearDynBadge() {
    // 作废还在途的统计，防止它回来后又把徽标点亮
    _unreadReqSeq++;
    if (!hasDyn) return;
    setDynCount(0);
    _setUnreadVideo(const <int, int>{}, const <String>{}, 0);
  }

  void _setUnreadVideo(
    Map<int, int>? byMid,
    Set<String>? dynIds,
    int orphan, {
    Map<int, String>? newest,
    Map<int, ({String name, String face})>? authors,
  }) {
    dynamicController.unreadVideoByMid.value = byMid;
    dynamicController.unreadVideoDynIds.value = dynIds;
    dynamicController.unreadVideoOrphan.value = orphan;
    dynamicController.unreadVideoNewest.value = newest;
    dynamicController.unreadVideoAuthors.value = authors;
    dynamicController.unreadVideoVer.value++;
  }

  /// 底栏「动态」徽标要显示的数字。
  ///
  /// 有分桶表时用「各 UP 条数之和 + 无法归属的条数」——这样点掉某个 UP 的
  /// 头像、表里删掉那一行，数字会立刻减去该 UP 的条数，不必等周期重算。
  /// 表为 null（关了「只统计视频」/ 还没算出来）时退回 [dynCount]。
  int get dynBadgeCount {
    final byMid = dynamicController.unreadVideoByMid.value;
    if (byMid == null) return dynCount.value;
    var total = dynamicController.unreadVideoOrphan.value;
    for (final v in byMid.values) {
      total += v;
    }
    return total;
  }

  void setDynCount([int count = 0]) {
    if (!hasDyn) return;
    dynCount.value = count;
  }

  void checkUnreadDynamic() {
    if (!hasDyn ||
        !accountService.isLogin.value ||
        dynamicBadgeMode == DynamicBadgeMode.hidden ||
        !checkDynamic) {
      return;
    }
    // 正停在动态标签上时不要重算：进页面第一页已经推进了「已读到哪儿」，
    // 重算会立刻把刚算出来的 UP 圆点集合清空，头像红点就白算了
    if (navigationBars.isNotEmpty &&
        selectedIndex.value < navigationBars.length &&
        navigationBars[selectedIndex.value] == NavigationBarType.dynamics) {
      return;
    }
    int now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastCheckDynamicAt >= dynamicPeriod) {
      _lastCheckDynamicAt = now;
      getUnreadDynamic();
    }
  }

  void setNavBarConfig() {
    List<int>? navBarSort =
        (GStorage.setting.get(SettingBoxKey.navBarSort) as List?)?.fromCast();
    late final List<NavigationBarType> navigationBars;
    if (navBarSort == null || navBarSort.isEmpty) {
      navigationBars = NavigationBarType.values;
    } else {
      navigationBars = navBarSort
          .map(NavigationBarType.values.elementAt)
          .toList();
    }
    this.navigationBars = navigationBars;
    final defPage = Pref.defaultHomePage;
    selectedIndex.value = math.max(0, navigationBars.indexOf(defPage));
  }

  void checkDefaultSearch([bool shouldCheck = false]) {
    if (hasHome && homeController.enableSearchWord) {
      if (shouldCheck &&
          navigationBars[selectedIndex.value] != NavigationBarType.home) {
        return;
      }
      int now = DateTime.now().millisecondsSinceEpoch;
      if (now - homeController.lateCheckSearchAt >= _period) {
        homeController
          ..lateCheckSearchAt = now
          ..querySearchDefault();
      }
    }
  }

  void checkUnread([bool shouldCheck = false]) {
    if (accountService.isLogin.value &&
        hasHome &&
        msgBadgeMode != DynamicBadgeMode.hidden) {
      if (shouldCheck &&
          navigationBars[selectedIndex.value] != NavigationBarType.home) {
        return;
      }
      int now = DateTime.now().millisecondsSinceEpoch;
      if (now - lastCheckUnreadAt >= _period) {
        lastCheckUnreadAt = now;
        queryUnreadMsg();
      }
    }
  }

  int? _mineIndex;
  void toMinePage() {
    _mineIndex ??= navigationBars.indexOf(NavigationBarType.mine);
    if (_mineIndex != -1) {
      setIndex(_mineIndex!);
    } else {
      Get.to(
        const Material(
          child: ViewSafeArea(
            top: true,
            child: MinePage(showBackBtn: true),
          ),
        ),
      );
    }
  }

  void setIndex(int value) {
    feedBack();

    final currentNav = navigationBars[value];
    final prevNav = navigationBars[selectedIndex.value];
    if (value != selectedIndex.value) {
      selectedIndex.value = value;
      if (mainTabBarView) {
        controller.animateTo(value);
      } else {
        controller.jumpToPage(value);
      }
      // 离开动态页：立刻按「看到哪儿了」的基准重算，不必等周期检查
      // （进页面时徽标已被清零，不重算的话回到首页会一直显示 0）
      if (prevNav == NavigationBarType.dynamics &&
          currentNav != NavigationBarType.dynamics) {
        _lastCheckDynamicAt = DateTime.now().millisecondsSinceEpoch;
        getUnreadDynamic();
      }
      if (currentNav == NavigationBarType.home) {
        checkDefaultSearch();
        checkUnread();
      } else if (currentNav == NavigationBarType.dynamics) {
        setDynCount();
      }
    } else {
      int now = DateTime.now().millisecondsSinceEpoch;
      if (now - _lastSelectTime < 500) {
        EasyThrottle.throttle(
          'topOrRefresh',
          const Duration(milliseconds: 500),
          () => switch (currentNav) {
            .home => homeController.showRefresh(),
            .dynamics => dynamicController.showRefresh(),
            .mine => null,
          },
        );
      } else {
        if (currentNav == NavigationBarType.home) {
          homeController.toTopOrRefresh();
        } else if (currentNav == NavigationBarType.dynamics) {
          dynamicController.toTopOrRefresh();
        }
      }
      _lastSelectTime = now;
    }
  }

  void setSearchBar() {
    if (hasHome) {
      homeController.showTopBar?.value = true;
    }
  }

  bool refreshRecommendations() {
    if (navigationBars[selectedIndex.value] == NavigationBarType.home &&
        homeController.tabs[homeController.tabController.index] ==
            HomeTabType.rcmd) {
      homeController.showRefresh();
      return true;
    }
    return false;
  }

  @override
  void onClose() {
    barOffset?.close();
    controller.dispose();
    super.onClose();
  }

  @override
  void onChangeAccount(bool isLogin) {
    if (isLogin) {
      queryUnreadMsg();
      getUnreadDynamic();
    } else {
      clearDynBadge();
    }
  }
}
