import 'dart:async';
import 'dart:math' as math;

import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show Member, ReplyInfo;
import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:fixnum/fixnum.dart';

/// 评论区「认证」角标补全。
///
/// 背景（2026-12-11 实测）：视频评论区走二进制 gRPC `MainList`，服务端**只下发
/// `vip_status`，不下发 `official_verify_type`** —— 把响应按 protobuf 拆开看，
/// 一个"bilibili 知名游戏 UP 主 + 年度大会员"的 member 里字段只有
/// 1/2/3/4/5/7/8/10/21/22/23/24，**没有 tag 6**；而同一条评论走该接口的 JSON
/// 映射 `/x/v2/reply/main` 却带着 `official_verify.type = 0`。
///
/// 于是「认证 UP + 大会员」在评论区只能画大会员角标（`PendantAvatar` 本身是
/// 认证优先，但拿不到认证数据）。这里对缺认证的评论者补查一次用户名片
/// `/x/web-interface/card`，把 `official.type` 写回 member —— 写回后
/// `PendantAvatar` 会自动改画黄色闪电，不需要动渲染代码。
///
/// 代价：每页最多补查 [maxPerCall] 人，并发 [concurrency]，整体超时
/// [completionTimeout]；结果按 mid 缓存（含"确认无认证"），滚动回来不再请求。
/// 任何失败都静默保持原值，绝不影响列表本身。
abstract final class ReplyOfficialFixup {
  /// 单次最多补查的人数（一页 20 条，按大会员优先挑）
  static const int maxPerCall = 20;

  /// 并发上限
  static const int concurrency = 4;

  /// 整体超时：超时就先用原数据渲染
  static const Duration completionTimeout = Duration(milliseconds: 1400);

  /// mid → official.type；-1 表示"确认无认证"，同样缓存
  static final Map<int, int> _cache = {};

  /// 缓存上限，超了清掉最早的一批
  static const int _maxCache = 4000;

  static void _remember(int mid, int type) {
    if (_cache.length >= _maxCache) {
      for (final key in _cache.keys.take(800).toList()) {
        _cache.remove(key);
      }
    }
    _cache[mid] = type;
  }

  /// 给一批评论（含楼中楼）补认证信息；失败的保持原样
  static Future<void> apply(List<ReplyInfo> replies) async {
    if (replies.isEmpty) return;

    /// mid → 需要写回的 member 列表（同一个人可能有多条评论）
    final targets = <int, List<Member>>{};

    void consider(ReplyInfo reply) {
      final member = reply.member;
      if (member.mid <= Int64.ZERO) return;
      // 服务端已经给了认证（例如置顶评论）就不用管
      if (member.hasOfficialVerifyType() && member.officialVerifyType >= 0) {
        return;
      }
      final key = member.mid.toInt();
      final cached = _cache[key];
      if (cached != null) {
        member.officialVerifyType = Int64(cached);
        return;
      }
      // 先全部收进来，最后按大会员优先截断 —— 不能边收边截，
      // 否则"第 13 条之后的大会员"永远排在名单外（实测热评第 17 位就踩到过）
      final list = targets[key];
      if (list != null) {
        list.add(member);
      } else {
        targets[key] = [member];
      }
    }

    for (final item in replies) {
      consider(item);
      for (final sub in item.replies) {
        consider(sub);
      }
    }

    if (targets.isEmpty) return;

    // 大会员排前面，保证名额内优先覆盖"大会员盖住认证"的场景
    final mids = targets.keys.toList()
      ..sort((a, b) {
        final av = targets[a]!.first.vipStatus;
        final bv = targets[b]!.first.vipStatus;
        return bv.compareTo(av);
      });
    if (mids.length > maxPerCall) mids.length = maxPerCall;

    try {
      await _fetchAll(mids, targets).timeout(completionTimeout);
    } catch (_) {
      // 超时或异常：保持服务端原值（大会员角标）
    }
  }

  static Future<void> _fetchAll(
    List<int> mids,
    Map<int, List<Member>> targets,
  ) async {
    for (var i = 0; i < mids.length; i += concurrency) {
      final end = math.min(i + concurrency, mids.length);
      await Future.wait([
        for (var j = i; j < end; j++) _fetchOne(mids[j], targets[mids[j]]!),
      ]);
    }
  }

  static Future<void> _fetchOne(int mid, List<Member> members) async {
    try {
      final res = await Request().get(
        Api.memberCardInfo,
        queryParameters: {'mid': mid, 'photo': false},
      );
      final data = res.data['data'];
      if (data is! Map) return;
      final card = data['card'];
      if (card is! Map) return;
      final official = card['official_verify'];
      if (official is! Map) return;
      final type = official['type'];
      if (type is! int) return;
      _remember(mid, type);
      for (final member in members) {
        member.officialVerifyType = Int64(type);
      }
    } catch (_) {
      // 单个失败无所谓
    }
  }
}
