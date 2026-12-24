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

  // 刷新可抢占上次刷新或翻页。即使 A → B → A，也只接受最后发出的请求。
  int _requestSeq = 0;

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
    // 重拉关注流时重建「发过视频」集合，避免上一轮的 mid 一直挂着
    if (dynamicsController.hostMid == -1) {
      dynamicsController.videoUpMids.clear();
    }
    return super.onRefresh();
  }

  // 通用列表在加载中会忽略所有请求。动态页允许切换 UP 时立即刷新，
  // 但同一轮分页仍然串行，以免重复追加或被旧请求提前解除加载状态。
  @override
  Future<void> queryData([bool isRefresh = true]) async {
    if (isClosed || (!isRefresh && (isLoading || isEnd))) return;
    final seq = ++_requestSeq;
    final host = dynamicsController.hostMid;
    if (isRefresh) offset = null;
    isLoading = true;
    try {
      LoadingState<DynamicsDataModel> res;
      try {
        res = await customGetData();
      } catch (_) {
        res = const Error('动态加载失败，请稍后重试');
      }
      if (isClosed || seq != _requestSeq) return;
      if (dynamicsType == .up && host != dynamicsController.hostMid) return;
      if (res case Success(:final response)) {
        final items = response.items;
        isEnd =
            items == null || items.isEmpty || !response.canLoadAfter(offset);
        offset = response.offset;
        _recordPage(items, host, isRefresh);
        if (isRefresh) {
          loadingState.value = Success(items);
        } else if (items != null && items.isNotEmpty) {
          loadingState.value.dataOrNull?.addAll(items);
          loadingState.refresh();
        }
        if (items != null && items.isNotEmpty) page++;
      } else if (isRefresh && res is Error) {
        loadingState.value = res;
      }
    } finally {
      if (seq == _requestSeq) isLoading = false;
    }
  }

  void _recordPage(
    List<DynamicItemModel>? items,
    int hostAtRequest,
    bool isFirstPage,
  ) {
    final hostNow = dynamicsController.hostMid;
    if (hostAtRequest != hostNow || items == null || items.isEmpty) return;
    if (hostNow == -1) {
      dynamicsController.collectVideoMids(items);
      // 只在关注流首页推进全局基准，单个 UP 不能清掉其他人的未读。
      if (isFirstPage) VideoUnread.markSeen(items);
      return;
    }
    if (!isFirstPage || dynamicsType != .up) return;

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
    // feed/space 仅首页需将置顶视频归位，翻页保留原顺序。
    normalizeDynamicsTopPin(items);
  }

  /// UP 栏固定只显示视频：
  /// - 未选中任何 UP（hostMid == -1）→ 关注的全部 UP 的视频动态
  /// - 选中了某个 UP → 走空间动态接口并带 type=video，服务端只回视频
  @override
  Future<LoadingState<DynamicsDataModel>> customGetData() {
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
