import 'package:PiliPlus/models/dynamics/result.dart' show DynamicItemModel;
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';

/// 「动态」徽标只统计视频更新的支撑逻辑。
///
/// 服务端 `DynRed` 只给一个综合未读数（视频 + 图文 + 转发 + 专栏 + 直播），
/// 实测 `tab: 2`（视频页）与 `tab: 1` 返回完全一致，拿不到分类型的数字；
/// REST 动态流的 `update_num` 也恒为 0。所以改成本地算：
///
/// 记下「上次在动态页看到的最后一个视频动态 ID」，
/// 之后只统计比它新、且类型为视频的动态条数。
abstract final class VideoUnread {
  /// 普通投稿与合集视频都算
  static const _avTypes = {'DYNAMIC_TYPE_AV', 'DYNAMIC_TYPE_UGC_SEASON'};

  static bool isAvType(Object? type) => _avTypes.contains(type);

  /// 动态 ID 是单调递增的十进制串，先比长度再比字典序
  static bool isNewer(String a, String b) => a.length == b.length
      ? a.compareTo(b) > 0
      : a.length > b.length;

  static String? get lastSeen =>
      GStorage.setting.get(SettingBoxKey.lastSeenVideoDynId) as String?;

  /// 动态页每拉到一批数据就刷新基准：这批里最新的视频动态即「已读到这里」。
  ///
  /// 只往前推，不往回退——以便只翻了旧页、或只看某个 UP 时不会把基准改小。
  static void markSeen(List<DynamicItemModel>? items) {
    if (items == null || items.isEmpty) return;
    String? newest;
    for (final e in items) {
      if (!isAvType(e.type)) continue;
      final id = e.idStr?.toString();
      if (id == null || id.isEmpty) continue;
      if (newest == null || isNewer(id, newest)) newest = id;
    }
    if (newest == null) return;
    final old = lastSeen;
    if (old != null && !isNewer(newest, old)) return;
    GStorage.setting.put(SettingBoxKey.lastSeenVideoDynId, newest);
  }

  /// 清空基准（退出登录时用，避免换账号后沿用上一个人的进度）
  static void reset() =>
      GStorage.setting.delete(SettingBoxKey.lastSeenVideoDynId);
}
