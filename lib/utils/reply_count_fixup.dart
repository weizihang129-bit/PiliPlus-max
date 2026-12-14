import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show Mode, ReplyInfo;
import 'package:PiliPlus/grpc/reply.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/reply/reply_sort_type.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:get/get.dart';

/// 主列表的 [ReplyInfo.count] 是粗略计数（含已删除、审核中等），
/// 与点进去后详情页的可见条数对不上。
///
/// 详情接口的 `root.count` 才是可见口径（被本地规则过滤的回复在详情里
/// 会以「已屏蔽」占位保留，故不需要再扣减）。这里对「计数大于已给预览
/// 条数」的评论按需预取一次详情首页，把 `root.count` 作为显示值缓存下来。
class ReplyCountFixup {
  ReplyCountFixup._();

  /// 修正值缓存：root rpid → 显示条数
  static final _cache = <int, int>{};

  /// 请求中的 rpid
  static final _inflight = <int>{};

  /// 失败时间戳（毫秒），60 秒内不重试
  static final _failedAt = <int, int>{};

  /// 变更版本号，供计数行建立 Obx 依赖
  static final tick = 0.obs;

  /// 同时最多预取的数量，超出的等下次构建
  static const _maxInflight = 3;

  /// 缓存上限
  static const _maxCache = 800;

  /// 超过该条数不预取，省流量
  static const _limit = 50;

  /// 详情接口每页条数
  static const _pageSize = 20;

  /// 取修正后的显示条数；未命中返回 null（调用方回退到原值）。
  ///
  /// 需在 Obx 内调用。
  static int? countOf(ReplyInfo item) {
    final current = tick.value;
    assert(current >= 0);
    return _cache[item.id.toInt()];
  }

  /// 确保该评论的显示条数已被校正（幂等，可重复调用）。
  static void ensure(ReplyInfo item) {
    if (!Pref.replyCountExact) return;
    final count = item.count.toInt();
    if (count <= 0 || count <= item.replies.length) return;
    if (count > _limit) return;

    final key = item.id.toInt();
    if (_cache.containsKey(key) || _inflight.contains(key)) return;

    final failedAt = _failedAt[key];
    if (failedAt != null &&
        DateTime.now().millisecondsSinceEpoch - failedAt < 60000) {
      return;
    }
    if (_inflight.length >= _maxInflight) return;

    _inflight.add(key);
    _fetch(item, key);
  }

  static Future<void> _fetch(ReplyInfo item, int key) async {
    final removed = <Int64, ReplyInfo>{};
    try {
      final res = await ReplyGrpc.detailList(
        type: item.type.toInt(),
        oid: item.oid.toInt(),
        root: item.id.toInt(),
        rpid: 0,
        mode: Pref.reply2SortType == ReplySortType.time
            ? Mode.MAIN_LIST_TIME
            : Mode.MAIN_LIST_HOT,
        offset: null,
        removed: removed,
      );
      if (res case Success(:final response)) {
        final total = response.root.count.toInt();
        final fetched = response.root.replies.length + removed.length;
        // 首页已经是最后一页时，被本地过滤的条数才是完整的
        final complete = response.cursor.isEnd ||
            fetched < _pageSize ||
            total <= _pageSize;
        var fix = complete ? total - removed.length : total;
        _cache[key] = fix < 0 ? 0 : fix;
        if (_cache.length > _maxCache) {
          for (var i = 0; i < 100 && _cache.isNotEmpty; i++) {
            _cache.remove(_cache.keys.first);
          }
        }
        tick.value++;
        return;
      }
      _failedAt[key] = DateTime.now().millisecondsSinceEpoch;
    } catch (_) {
      _failedAt[key] = DateTime.now().millisecondsSinceEpoch;
    } finally {
      _inflight.remove(key);
    }
  }
}
