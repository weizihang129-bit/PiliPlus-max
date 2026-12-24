import 'dart:async';

import 'package:PiliPlus/http/dynamics.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/member.dart';
import 'package:PiliPlus/models/common/dynamic/dynamics_type.dart';
import 'package:PiliPlus/models/dynamics/result.dart' show DynamicItemModel;
import 'package:PiliPlus/models/dynamics/up.dart';
import 'package:PiliPlus/models_new/follow/data.dart';
import 'package:PiliPlus/pages/common/common_data_controller.dart';
import 'package:PiliPlus/pages/dynamics_tab/controller.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/video_unread.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' show TabController;

class DynamicsController
    extends CommonDataController<FollowUpModel, FollowUpModel>
    with GetSingleTickerProviderStateMixin, AccountMixin {
  late final TabController tabController;

  final Set<int> tempBannedList = <int>{};

  /// 确实发过视频的 UP。
  ///
  /// 服务端下发的 `has_update` 只表示「有任何未读更新」——视频投稿、图文动态、
  /// 转发、直播开播都会置 true，客户端拿不到类型；这里用关注流里实际出现的
  /// 视频动态反推，左侧 UP 栏的圆点改成「两者同时成立」才显示。
  final RxSet<int> videoUpMids = <int>{}.obs;

  /// 每个 UP 在关注流里出现过的最新视频动态 id。
  ///
  /// 用来和本地「已读基准」比新旧：只有确实更新的视频才让圆点重新亮，
  /// 服务端的 `has_update` 从不清零，不能单独作为依据。
  final RxMap<int, String> latestVideoDynId = <int, String>{}.obs;

  /// 底栏徽标那次统计顺带算出的「每个 UP 还有几条未读视频」。
  ///
  /// 与底栏数字同源：底栏显示的就是这张表各值之和，所以「底栏说 7 条」时
  /// 左栏必然正好有若干个头像亮红点。点掉某个 UP 的头像就从表里删掉那一行，
  /// 底栏数字随之精确减去该 UP 的条数。
  /// null = 算不出来（开关关闭 / 没基准 / 请求失败），此时回退旧的
  /// `has_update + videoUpMids + UpUnread` 判定。
  final Rxn<Map<int, int>> unreadVideoByMid = Rxn<Map<int, int>>(null);

  /// 解析不出 UP mid 的未读视频条数（极罕见）。
  ///
  /// 这些条数照旧计入底栏总数（不能漏报），但没有任何头像能代表它们，
  /// 所以点头像不会让它们减少。
  final RxInt unreadVideoOrphan = 0.obs;

  /// 未读视频自己的动态 id（与 [unreadVideoByMid] 同一次统计得出）。
  /// 兜底用：mid 也可能解析不出来（服务端字段异常），那时改用「该 UP 在
  /// 关注流里的最新视频 id 是否落在未读集合里」来判断，保证底栏有数字时
  /// 头像至少能亮出来。
  final Rxn<Set<String>> unreadVideoDynIds = Rxn<Set<String>>(null);

  /// 每位未读 UP 最新那条视频的动态 id（与 [unreadVideoByMid] 同源）。
  ///
  /// 点掉头像时用它写「已读到哪儿」——被补进左栏的博主本来不在关注 UP 栏
  /// 名单里，[latestVideoDynId] 可能没有他的记录，用这张表才不会记成空基准。
  final Rxn<Map<int, String>> unreadVideoNewest = Rxn<Map<int, String>>(null);

  /// 每位未读 UP 的昵称与头像。
  ///
  /// 服务端的关注 UP 栏只返回 50 位（关注几百人时远远不全），刚发片的博主
  /// 很可能不在里面；有了这两样，UP 栏就能把他补到最前面，底栏显示几条、
  /// 左栏就必然有几个头像亮红点。
  final Rxn<Map<int, ({String name, String face})>> unreadVideoAuthors =
      Rxn<Map<int, ({String name, String face})>>(null);

  /// 集合被底栏重算写入时的版本号。
  ///
  /// UP 栏排序签名用它（而不是直接看集合）：点击头像会从集合里删掉自己，
  /// 但刻意不动版本号，所以点击只消圆点、头像不跳位；只有底栏重新算出
  /// 新集合时才归位。
  final RxInt unreadVideoVer = 0.obs;

  /// 从关注流里收集「发过视频」的 UP（普通投稿与合集视频都算）
  void collectVideoMids(List<DynamicItemModel>? items) {
    if (items == null || items.isEmpty) return;
    final mids = <int>{};
    final latest = <int, String>{};
    for (final item in items) {
      final type = item.type;
      if (type != 'DYNAMIC_TYPE_AV' && type != 'DYNAMIC_TYPE_UGC_SEASON') {
        continue;
      }
      final mid = item.modules.moduleAuthor?.mid;
      if (mid != null) {
        mids.add(mid);
        final id = item.idStr?.toString();
        if (id != null && id.isNotEmpty) {
          // 同一 UP 在同一批里可能有多条，先与本批已取到的最大值比较。
          final old = latest[mid] ?? latestVideoDynId[mid];
          if (old == null || VideoUnread.isNewer(id, old)) {
            latest[mid] = id;
          }
        }
      }
    }
    // 批量加入只触发一次刷新，避免逐条 add 让 UP 栏反复重建
    if (latest.isNotEmpty) latestVideoDynId.addAll(latest);
    if (mids.isNotEmpty) videoUpMids.addAll(mids);
  }

  /// 同步「关注栏这批头像」的 mid。
  ///
  /// 每次拿到 up_list 都调用（刷新换一批、翻页追加都算），池子变大变小都跟走。
  /// 内容没变就不写盘，避免周期刷新反复落盘。
  void syncUpPoolMids(List<UpItem>? list) {
    if (list == null || list.isEmpty) return;
    final mids = <int>{};
    for (final e in list) {
      if (e.mid > 0) mids.add(e.mid);
    }
    if (mids.isEmpty) return;
    if (upPoolMids.length == mids.length && upPoolMids.containsAll(mids)) {
      return;
    }
    upPoolMids
      ..clear()
      ..addAll(mids);
    Pref.saveDynamicsUpPoolMids(mids);
  }

  /// 「只算池内 + 特别关注」模式的允许名单。
  ///
  /// 返回 null 表示不限制（沿用补全所有关注 UP 的行为）。池子还没就绪
  /// （没进过动态页、也没落盘记录）时也返回 null——宁可多算，也不要让
  /// 底栏数字凭空消失。
  Future<Set<int>?> resolveAllowedMids() async {
    if (!Pref.dynamicsDotScopePoolOnly) return null;
    if (upPoolMids.isEmpty) return null;
    final special = await _loadSpecialMids();
    return <int>{...upPoolMids, ...special};
  }

  Future<LoadingState<FollowData>> fetchSpecialPage(int mid, int pn) =>
      MemberHttp.followUpGroup(mid: mid, tagid: -10, pn: pn, ps: 50);

  /// 特别关注（tagid = -10）成员名单。24 小时内复用，失败沿用上次结果。
  Future<Set<int>> _loadSpecialMids() async {
    final mid = Accounts.main.mid;
    if (mid != _specialAccount) {
      _specialAccount = mid;
      _specialMids = <int>{};
      _specialAt = null;
    }
    final now = DateTime.now();
    final at = _specialAt;
    if (at != null && now.difference(at) < const Duration(hours: 24)) {
      return _specialMids;
    }
    try {
      final ids = <int>{};
      // 特别关注一般不超过 50 位，最多取两页即止，避免接口异常时反复请求
      for (var pn = 1; pn <= 2; pn++) {
        final res = await fetchSpecialPage(mid, pn);
        if (isClosed || Accounts.main.mid != mid) return const <int>{};
        if (res case Success<FollowData>(:final response)) {
          final list = response.list;
          if (list == null) return _specialMids;
          for (final e in list) {
            if (e.mid > 0) ids.add(e.mid);
          }
          if (list.length < 50) break;
        } else {
          // 请求失败不代表名单为空。第二页失败也不能把半份名单缓存 24 小时。
          return _specialMids;
        }
      }
      _specialMids = ids;
      _specialAt = now;
    } catch (_) {
      // 拉不到就沿用上次名单；首次失败时为空集，等于只算池内，不影响主流程
    }
    return _specialMids;
  }

  String? _offset;
  late int _page = 1;
  late bool _isEnd = false;
  Set<UpItem>? _cacheUpList;
  late int hostMid = -1;

  /// 当前选中的 UP 主；改成 Rx 是为了让左侧 UP 栏在「下拉刷新重置」后能自动重建高亮
  final RxInt currentMid = RxInt(-1);
  late bool showLiveUp = Pref.expandDynLivePanel;
  late final _showAllUp = Pref.dynamicsShowAllFollowedUp;

  final upPanelPosition = Pref.upPanelPosition;

  /// 关注栏当前这批头像的 mid（服务端 up_list 给的那几十位）。
  ///
  /// 「只算池内」模式用它界定统计范围；启动时先用落盘的名单兜底，
  /// 免得还没进过动态页时退化成全量统计。
  final RxSet<int> upPoolMids = Pref.dynamicsUpPoolMids.obs;

  /// 特别关注（tagid = -10）成员缓存，24 小时内复用。
  int? _specialAccount;
  Set<int> _specialMids = <int>{};
  DateTime? _specialAt;

  @override
  final AccountService accountService = Get.find<AccountService>();

  DynamicsTabController? get controller {
    try {
      return Get.find<DynamicsTabController>(
        tag: DynamicsTabType.values[tabController.index].name,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  void onInit() {
    super.onInit();
    tabController = TabController(
      vsync: this,
      length: DynamicsTabType.values.length,
      initialIndex: Pref.defaultDynamicTypeIndex,
    );
    queryData();
  }

  void _jumpToTab(int mid) {
    tabController.index = mid == -1 ? 0 : 4;
  }

  void onSelectUp(int mid) {
    // 点「全部动态」时清掉已选 UP，让 UP 栏回到「全部 UP 的视频」
    if (mid == -1 && hostMid != -1) {
      hostMid = -1;
      try {
        Get.find<DynamicsTabController>(
          tag: DynamicsTabType.up.name,
        ).onReload();
      } catch (_) {}
    }

    if (currentMid.value == mid) {
      _jumpToTab(mid);
      if (mid == -1) {
        singleRefresh();
      }
      controller?.onReload();
      return;
    }

    if (mid != -1) {
      hostMid = mid;
      try {
        Get.find<DynamicsTabController>(
          tag: DynamicsTabType.up.name,
        ).onReload();
      } catch (_) {}
    }

    currentMid.value = mid;
    _jumpToTab(mid);
  }

  Future<void> singleRefresh() {
    if (_showAllUp) {
      _page = 1;
      _cacheUpList = null;
    }
    _offset = null;
    _isEnd = false;
    return super.onRefresh();
  }

  @override
  Future<void> onRefresh() {
    final controller = this.controller;
    if (controller != null) {
      singleRefresh();
      return controller.onRefresh();
    }
    return singleRefresh();
  }

  @override
  Future<void> showRefresh() {
    final controller = this.controller;
    if (controller != null) {
      singleRefresh();
      return controller.showRefresh();
    }
    return singleRefresh();
  }

  @override
  void animateToTop() {
    controller?.animateToTop();
    scrollController.animToTop();
  }

  @override
  void toTopOrRefresh() {
    final ctr = controller;
    if (ctr?.scrollController.hasClients == true) {
      if (ctr!.scrollController.position.pixels == 0) {
        if (scrollController.hasClients &&
            scrollController.position.pixels != 0) {
          scrollController.animToTop();
        }
        EasyThrottle.throttle(
          'topOrRefresh',
          const Duration(milliseconds: 500),
          showRefresh,
        );
      } else {
        animateToTop();
      }
    } else {
      super.toTopOrRefresh();
    }
  }

  @override
  void onClose() {
    tabController.dispose();
    super.onClose();
  }

  @override
  void onChangeAccount(bool isLogin) => onReload();

  @override
  Future<LoadingState<FollowUpModel>> customGetData() {
    if (_offset == null) {
      return DynamicsHttp.followUp();
    }
    if (_showAllUp) {
      return DynamicsHttp.followings(
        vmid: Accounts.main.mid,
        pn: _page,
        orderType: 'attention',
        ps: 50,
      );
    } else {
      return DynamicsHttp.dynUpList(_offset);
    }
  }

  @override
  Future<void> queryData([bool isRefresh = true]) {
    if (!isRefresh && _isEnd) return Future.value();
    return super.queryData(isRefresh);
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<FollowUpModel> response) {
    final res = response.response;

    if (_showAllUp) {
      if (res.upList?.isNotEmpty != true) {
        _isEnd = true;
      }
    } else {
      _offset = res.offset;
      if (res.hasMore != true || _offset.isNullOrEmpty) {
        _isEnd = true;
      }
    }

    if (isRefresh) {
      if (_showAllUp) {
        _offset = '';
        _cacheUpList = res.upList?.toSet();
      }
      loadingState.value = response;
    } else {
      if (_showAllUp) {
        _page++;
      }

      if (res.upList case final upList? when upList.isNotEmpty) {
        if (_showAllUp && _cacheUpList != null) {
          upList.removeWhere(_cacheUpList!.contains);
        }
        loadingState
          ..value.data.addAllUpList(upList)
          ..refresh();
      }
    }

    // 池子随之更新：「只算池内」模式靠它界定范围
    syncUpPoolMids(loadingState.value.data.upList);

    return true;
  }
}
