import 'dart:convert';

import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/video_unread.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:get/get.dart';

/// UP 栏红点的「已读基准」。
///
/// 服务端下发的 `has_update` 只是布尔值，客户端从不上报已读，所以下拉刷新
/// 重建名单后它仍然是 true，红点会复亮。这里按账号记下每个 UP「已读到的
/// 视频动态 id」，判定时比 id 而不比布尔：只有出现更新的视频才重新亮。
///
/// 约定：值为空串表示「看过，但还没拿到可用于比较的 id」——此时不亮，
/// 等该 UP 的动态流第一页回来后再用真实 id 覆盖。
abstract final class UpUnread {
  static const _maxEntries = 400;

  static Map<String, String>? _cache;
  static int? _cacheMid;

  /// 已读状态变化时自增，供 UI（Obx）刷新
  static final RxInt tick = 0.obs;

  static int get _accountMid => Accounts.main.mid;

  static String get _boxKey => SettingBoxKey.upSeenDynIds(_accountMid);

  static Map<String, String> get _seen {
    final mid = _accountMid;
    if (_cache != null && _cacheMid == mid) return _cache!;
    _cacheMid = mid;
    final raw = GStorage.setting.get(_boxKey);
    if (raw is String && raw.isNotEmpty) {
      try {
        final map = jsonDecode(raw);
        if (map is Map) {
          _cache = map.map((k, v) => MapEntry(k.toString(), v.toString()));
          return _cache!;
        }
      } catch (_) {
        // 脏数据直接重建
      }
    }
    return _cache = <String, String>{};
  }

  static void _save() {
    GStorage.setting.put(_boxKey, jsonEncode(_seen));
  }

  /// 判断已读基准是否应前进到 [value]（纯判定，便于单测）。
  ///
  /// 基准只进不退：
  /// - 没有记录（[old] == null）→ 接受（空串表示「看过但未知」）
  /// - 已有非空基准 → 只接受比它更新的 id；空串、相同或更旧的 id 一律忽略
  /// - 已有空基准 → 接受非空 id（补上可比基准），空串保持不变
  static bool shouldAdvance(String? old, String value) {
    if (old == value) return false;
    if (old == null || old.isEmpty) return true;
    if (value.isEmpty) return false;
    return VideoUnread.isNewer(value, old);
  }

  /// UP 标签首屏响应能否把已读基准推进到该页最新视频 [newest]。
  ///
  /// - 请求发出时的 [hostAtRequest] 与当前 [hostNow] 不一致（切换 UP 后
  ///   才回来的旧响应）→ 不写，否则会把已读基准记到别的 UP 上
  /// - 空页 / 弱网空响应（[newest] 为空）→ 不写，避免把基准写成空串
  static bool shouldMarkPageRead({
    required int hostAtRequest,
    required int hostNow,
    required String? newest,
  }) {
    if (hostAtRequest != hostNow || hostNow <= 0) return false;
    return newest != null && newest.isNotEmpty;
  }

  /// 记下某个 UP 已读到的最新视频动态 id；[dynId] 为空表示「看过但未知」。
  ///
  /// 基准只进不退：已有非空基准时，空 id 或更旧的 id 直接忽略，
  /// 避免 UP 标签首屏/弱网空响应把刚写入的已读进度覆盖回去。
  static void markRead(int mid, String? dynId) {
    final seen = _seen;
    final value = dynId == null || dynId.isEmpty ? '' : dynId;
    final old = seen['$mid'];
    if (!shouldAdvance(old, value)) return;
    seen['$mid'] = value;
    if (seen.length > _maxEntries) {
      for (final k in seen.keys.take(50).toList()) {
        seen.remove(k);
      }
    }
    _save();
    tick.value++;
  }

  /// 仅供测试：清掉内存缓存，模拟重启后重新从 Hive 读取。
  @visibleForTesting
  static void debugResetCache() {
    _cache = null;
    _cacheMid = null;
  }

  /// 该 UP 是否还需要亮红点；[latestDynId] 是关注流里看到的最新视频动态 id
  ///
  /// - 从没看过 → 交给调用方（服务端 has_update）
  /// - 看过但基准未知 → 不亮，避免「点完刷新又亮」
  /// - 有更新的视频样本 → 亮
  static bool isUnread(int mid, String? latestDynId) {
    final seen = _seen['$mid'];
    if (seen == null) return true;
    if (seen.isEmpty) return false;
    if (latestDynId == null || latestDynId.isEmpty) return false;
    return VideoUnread.isNewer(latestDynId, seen);
  }
}
