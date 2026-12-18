import 'dart:async';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/member.dart';
import 'package:PiliPlus/models/common/member/contribute_type.dart';
import 'package:PiliPlus/models_new/member_card_info/card.dart';
import 'package:PiliPlus/models_new/member_card_info/data.dart';
import 'package:PiliPlus/models_new/space/space/card.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:hive_ce/hive.dart';

/// UP 主名片（粉丝数 / 视频数）的缓存、重试与降级兜底。
///
/// 视频详情页此前只依赖 `/x/web-interface/card`：该接口偶发被风控
/// （HTTP 412 / -352）或超时，失败后粉丝数 / 视频数整行消失。
/// 这里做四层保护：
/// 1. 按 mid 缓存最近一次数据（`GStorage.localCache`），进页先显示缓存；
/// 2. 名片失败自动重试一次；
/// 3. 仍失败则降级：`x/relation/stat` 取粉丝数、空间投稿取视频数；
///    名片与缓存都缺认证/大会员字段时，再用空间页同源 `x/v2/space` 补徽标元数据；
/// 4. 同一 mid 并发请求合并。
abstract final class MemberCardService {
  static const String _cachePrefix = 'upCard:';
  static const int _cacheMaxAgeMs = 30 * 24 * 60 * 60 * 1000;
  static const int _cacheMaxEntries = 200;
  static const int _cacheTrimTo = 150;
  static const Duration _retryDelay = Duration(milliseconds: 600);
  static const Duration _badgeFallbackTimeout = Duration(seconds: 4);

  static final Map<int, Future<MemberCardInfoData?>> _inflight = {};

  /// 读取本地缓存；超过 30 天视为失效。
  static MemberCardInfoData? readCache(int mid, {int? now}) {
    try {
      final raw = GStorage.localCache.get('$_cachePrefix$mid');
      if (raw is! Map) {
        return null;
      }
      final map = _stringKeyed(raw);
      final ts = map['ts'];
      if (ts is int &&
          (now ?? DateTime.now().millisecondsSinceEpoch) - ts >
              _cacheMaxAgeMs) {
        return null;
      }
      return MemberCardInfoData.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  /// 写入本地缓存，并清理最旧的记录。
  static void writeCache(int mid, MemberCardInfoData data) {
    try {
      GStorage.localCache
        ..put('$_cachePrefix$mid', encode(data))
        .._prune();
    } catch (_) {}
  }

  static Map<String, dynamic> encode(MemberCardInfoData data) {
    final card = data.card;
    return <String, dynamic>{
      'follower': data.follower,
      'archive_count': data.archiveCount,
      'card': card == null
          ? null
          : <String, dynamic>{
              'mid': card.mid,
              'name': card.name,
              'face': card.face,
              'Official': card.official == null
                  ? null
                  : <String, dynamic>{
                      'type': card.official!.type,
                      'desc': card.official!.desc,
                    },
              'vip': card.vip == null
                  ? null
                  : <String, dynamic>{
                      'type': card.vip!.type,
                      'status': card.vip!.status,
                      if (card.vip!.label != null)
                        'label': <String, dynamic>{
                          'text': card.vip!.label!.text,
                        },
                    },
            },
      'ts': DateTime.now().millisecondsSinceEpoch,
    };
  }

  /// 把空间页名片转成视频详情页名片模型（仅取头像与徽标所需字段）。
  static Card cardFromSpace(SpaceCard spaceCard, int mid) => Card(
    mid: spaceCard.mid ?? '$mid',
    name: spaceCard.name,
    face: spaceCard.face,
    official: spaceCard.officialVerify,
    vip: spaceCard.vip,
  );

  /// 合并主名片、缓存名片与空间页兜底名片，优先保留已有的认证/大会员字段。
  static Card mergeCard({
    required int mid,
    String? name,
    String? face,
    Card? primary,
    Card? cached,
    Card? fallback,
  }) {
    final base = primary ?? cached ?? fallback;
    return Card(
      mid: base?.mid ?? fallback?.mid ?? '$mid',
      name: base?.name ?? name ?? fallback?.name ?? cached?.name,
      face: base?.face ?? face ?? fallback?.face ?? cached?.face,
      official: primary?.official ?? fallback?.official ?? cached?.official,
      vip: primary?.vip ?? fallback?.vip ?? cached?.vip,
    );
  }

  static bool _hasBadgeMeta(Card? card) =>
      card != null && (card.official != null || card.vip != null);

  /// 拉取名片；失败后走降级。返回 null 表示连兜底也没拿到任何信息。
  static Future<MemberCardInfoData?> fetch(
    int mid, {
    String? name,
    String? face,
  }) {
    final pending = _inflight[mid];
    if (pending != null) {
      return pending;
    }
    late final Future<MemberCardInfoData?> future;
    future = _fetch(mid, name: name, face: face).whenComplete(() {
      if (identical(_inflight[mid], future)) {
        _inflight.remove(mid);
      }
    });
    _inflight[mid] = future;
    return future;
  }

  static Future<MemberCardInfoData?> _fetch(
    int mid, {
    String? name,
    String? face,
  }) async {
    MemberCardInfoData? card;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final res = await MemberHttp.memberCardInfo(mid: mid);
        if (res case Success(:final response)) {
          card = response;
          break;
        }
      } catch (_) {}
      if (attempt == 0) {
        await Future<void>.delayed(_retryDelay);
      }
    }
    if (card != null && (card.follower != null || card.archiveCount != null)) {
      writeCache(mid, card);
      return card;
    }

    final cached = readCache(mid);
    final primaryCard = card?.card;
    final cachedCard = cached?.card;
    final needBadgeFallback =
        !_hasBadgeMeta(primaryCard) && !_hasBadgeMeta(cachedCard);

    // 兜底：粉丝数走 relation/stat；视频数走空间投稿（web → app）；
    // 名片与缓存都缺认证/大会员时，再取空间页同源名片补徽标字段。
    final followerFuture = _fetchFollower(mid);
    final archiveFuture = _fetchArchiveCount(mid);
    final badgeFuture = needBadgeFallback
        ? _fetchSpaceCard(mid)
        : Future<Card?>.value(null);
    final follower = await followerFuture;
    final archiveCount = await archiveFuture;
    final fallbackCard = await badgeFuture;
    if (follower == null &&
        archiveCount == null &&
        card == null &&
        fallbackCard == null) {
      return cached;
    }

    final merged = MemberCardInfoData(
      card: mergeCard(
        mid: mid,
        name: name,
        face: face,
        primary: primaryCard,
        cached: cachedCard,
        fallback: fallbackCard,
      ),
      follower: follower ?? card?.follower ?? cached?.follower,
      archiveCount: archiveCount ?? card?.archiveCount ?? cached?.archiveCount,
    );
    if (follower != null || archiveCount != null || fallbackCard != null) {
      writeCache(mid, merged);
    }
    return merged;
  }

  static Future<int?> _fetchFollower(int mid) async {
    try {
      final res = await MemberHttp.memberStat(mid: mid, silent: true);
      if (res case Success(:final response)) {
        return safeToInt(response['follower']);
      }
    } catch (_) {}
    return null;
  }

  static Future<int?> _fetchArchiveCount(int mid) async {
    // 网页空间投稿：page.count 与名片 archive_count 同源
    try {
      final res = await MemberHttp.searchArchive(
        mid: mid,
        ps: 1,
        pn: 1,
        silent: true,
      );
      if (res case Success(:final response)) {
        final count = response.page?.count;
        if (count != null) {
          return count;
        }
      }
    } catch (_) {}
    // App 端空间投稿（公开可见稿件数），作为最后的兜底
    try {
      final res = await MemberHttp.spaceArchive(
        type: ContributeType.video,
        mid: mid,
        pn: 1,
        includeCursor: false,
        silent: true,
      );
      if (res case Success(:final response)) {
        return response.count;
      }
    } catch (_) {}
    return null;
  }

  static Future<Card?> _fetchSpaceCard(int mid) async {
    try {
      final res = await MemberHttp.space(
        mid: mid,
        silent: true,
      ).timeout(_badgeFallbackTimeout);
      if (res case Success(:final response)) {
        final spaceCard = response.card;
        if (spaceCard != null) {
          return cardFromSpace(spaceCard, mid);
        }
      }
    } catch (_) {}
    return null;
  }

  /// Hive 取出的 Map 是 `Map<dynamic, dynamic>`，递归转成 `Map<String, dynamic>`，
  /// 否则复用的 `fromJson` 会因类型转换失败。
  static Map<String, dynamic> _stringKeyed(Map raw) => <String, dynamic>{
    for (final entry in raw.entries)
      entry.key.toString(): _normalizeValue(entry.value),
  };

  static Object? _normalizeValue(Object? value) {
    if (value is Map) {
      return _stringKeyed(value);
    }
    if (value is List) {
      return value.map(_normalizeValue).toList();
    }
    return value;
  }
}

extension _UpCardCachePrune on Box<dynamic> {
  void _prune() {
    final keys = this.keys
        .where(
          (key) =>
              key is String && key.startsWith(MemberCardService._cachePrefix),
        )
        .toList();
    if (keys.length <= MemberCardService._cacheMaxEntries) {
      return;
    }
    final entries = <(String, int)>[];
    for (final key in keys) {
      final value = get(key);
      final ts = value is Map ? value['ts'] : null;
      entries.add((key as String, ts is int ? ts : 0));
    }
    entries.sort((a, b) => a.$2.compareTo(b.$2));
    final removeCount = entries.length - MemberCardService._cacheTrimTo;
    for (var i = 0; i < removeCount; i++) {
      delete(entries[i].$1);
    }
  }
}
