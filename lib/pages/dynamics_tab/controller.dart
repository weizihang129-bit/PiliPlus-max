import 'package:PiliPlus/http/dynamics.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/msg.dart';
import 'package:PiliPlus/models/common/dynamic/dynamics_type.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/pages/common/common_controller.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/pages/dynamics/controller.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/dynamics_top_pin.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:PiliPlus/utils/up_unread.dart';
import 'package:PiliPlus/utils/video_unread.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class DynamicsTabController
    extends CommonListController<DynamicsDataModel, DynamicItemModel>
    with AccountMixin, RefreshImplMixin {
  DynamicsTabController({required this.dynamicsType});
  final DynamicsTabType dynamicsType;

  String? offset;

  /// 本次请求发出时选中的 UP（用于识别「切换 UP 后才回来的旧响应」）。
  int? _requestHostMid;

  late final mainController = Get.find<MainController>();
  final dynamicsController = Get.find<DynamicsController>();

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  Future<void> onRefresh() {
    if (dynamicsType == .all) {
      mainController.setDynCount();
    }
    offset = null;
    // 重拉关注流时重建「发过视频」集合，避免上一轮的 mid 一直挂着
    if (dynamicsController.hostMid == -1) {
      dynamicsController.videoUpMids.clear();
    }
    return super.onRefresh();
  }

  @override
  List<DynamicItemModel>? getDataList(DynamicsDataModel response) {
    // 先判断是不是第一页：offset 在 onRefresh 里被置空
    final isFirstPage = offset == null;
    offset = response.offset;
    // 请求发出时的 hostMid 与当前不一致 = 切换 UP 前发出的旧响应（晚到）。
    // 这种响应不能写已读基准、推进全局基准或做置顶归位，否则会把已读
    // 记到别的 UP 上 / 把基准回退 / 把当前 UP 的列表顺序弄乱
    final hostNow = dynamicsController.hostMid;
    final hostAtRequest = _requestHostMid ?? hostNow;
    final sameHost = hostAtRequest == hostNow;
    // 关注流与 UP 流里出现的视频动态都算：用户可能只停在 UP tab，
    // 只收集 all/video 会让圆点永远没有信号源
    if (hostNow == -1 && sameHost) {
      dynamicsController.collectVideoMids(response.items);
    }
    // 记下「看到哪儿了」：底栏「动态」徽标靠这个基准只统计更新的视频。
    // 只在关注流的第一页推进——打开单个 UP 的「UP」标签时不该动全局基准，
    // 否则别的 UP 那些比它旧、但你还没看过的视频会被当成已读（少算）
    if (isFirstPage && hostNow == -1 && sameHost) {
      VideoUnread.markSeen(response.items);
    }
    // 选中某个 UP 时，这一页（第一页）里最新的视频动态即「该 UP 已读到这里」，
    // 落盘后下拉刷新重建名单也不会再把圆点亮起来（服务端 has_update 不清零）。
    // 空页 / 弱网空响应不写；切换 UP 后才回来的旧响应也不写
    if (isFirstPage &&
        dynamicsType == DynamicsTabType.up &&
        hostNow != -1 &&
        sameHost) {
      final items = response.items;
      if (items != null) {
        String? newest;
        for (final e in items) {
          if (!VideoUnread.isAvType(e.type)) continue;
          final id = e.idStr?.toString();
          if (id == null || id.isEmpty) continue;
          if (newest == null || VideoUnread.isNewer(id, newest)) newest = id;
        }
        if (UpUnread.shouldMarkPageRead(
          hostAtRequest: hostAtRequest,
          hostNow: hostNow,
          newest: newest,
        )) {
          UpUnread.markRead(hostNow, newest);
        }
      }
    }
    // UP 栏选中某个 UP 后走 feed/space，服务端会把该 UP 置顶的那条放在
    // 首位并下发 module_tag「置顶」。本页要求按发布时间由新到旧，
    // 所以仅在第一页把它归位（翻页数据原样追加，不重排）。
    if (isFirstPage &&
        dynamicsType == DynamicsTabType.up &&
        hostNow != -1 &&
        sameHost) {
      normalizeDynamicsTopPin(response.items);
    }
    return response.items;
  }

  /// UP 栏固定只显示视频：
  /// - 未选中任何 UP（hostMid == -1）→ 关注的全部 UP 的视频动态
  /// - 选中了某个 UP → 走空间动态接口并带 type=video，服务端只回视频
  @override
  Future<LoadingState<DynamicsDataModel>> customGetData() {
    // 记下请求发出时的 UP，响应回来时据此识别过期响应
    _requestHostMid = dynamicsController.hostMid;
    if (dynamicsType != .up) {
      return DynamicsHttp.followDynamic(
        offset: offset,
        type: dynamicsType,
        tempBannedList: dynamicsController.tempBannedList,
      );
    }
    final hostMid = dynamicsController.hostMid;
    if (hostMid == -1) {
      return DynamicsHttp.followDynamic(
        offset: offset,
        type: .video,
        tempBannedList: dynamicsController.tempBannedList,
      );
    }
    return DynamicsHttp.spaceDynamic(
      hostMid: hostMid,
      offset: offset,
      tempBannedList: dynamicsController.tempBannedList,
    );
  }

  Future<void> onRemove(int index, dynamic dynamicId) async {
    final res = await MsgHttp.removeDynamic(dynIdStr: dynamicId);
    if (res.isSuccess) {
      loadingState
        ..value.data!.removeAt(index)
        ..refresh();
      SmartDialog.showToast('删除成功');
    } else {
      res.toast();
    }
  }

  @override
  Future<void> onReload() {
    scrollController.jumpToTop();
    return super.onReload();
  }

  void onBlock(int index) {
    if (dynamicsType != .up) {
      loadingState
        ..value.data!.removeAt(index)
        ..refresh();
    }
  }

  void onUnfold(DynamicItemModel item, int index) {
    try {
      final list = loadingState.value.data!;
      final ids = item.modules.moduleFold!.ids!;
      final flag = index + ids.length + 1;
      for (int i = index + 1; i < flag; i++) {
        list[i].visible = true;
      }
      item.modules.moduleFold = null;
      loadingState.refresh();
    } catch (_) {}
  }

  @override
  void onChangeAccount(bool isLogin) => onReload();
}
