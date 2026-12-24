import 'dart:convert';

import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/common/widgets/pair.dart';
import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/error_msg.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/reply.dart';
import 'package:PiliPlus/models/common/dynamic/dynamics_type.dart';
import 'package:PiliPlus/models/common/reply/reply_option_type.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/models/dynamics/up.dart';
import 'package:PiliPlus/models/dynamics/vote_model.dart';
import 'package:PiliPlus/models_new/article/article_info/data.dart';
import 'package:PiliPlus/models_new/article/article_list/data.dart';
import 'package:PiliPlus/models_new/article/article_view/data.dart';
import 'package:PiliPlus/models_new/bubble/data.dart';
import 'package:PiliPlus/models_new/dynamic/dyn_mention/data.dart';
import 'package:PiliPlus/models_new/dynamic/dyn_mention/group.dart';
import 'package:PiliPlus/models_new/dynamic/dyn_reaction/data.dart';
import 'package:PiliPlus/models_new/dynamic/dyn_reserve/data.dart';
import 'package:PiliPlus/models_new/dynamic/dyn_reserve_info/data.dart';
import 'package:PiliPlus/models_new/dynamic/dyn_topic_feed/topic_card_list.dart';
import 'package:PiliPlus/models_new/dynamic/dyn_topic_top/top_details.dart';
import 'package:PiliPlus/models_new/dynamic/dyn_topic_top/topic_item.dart';
import 'package:PiliPlus/models_new/followee_votes/vote.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/up_unread.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:PiliPlus/utils/video_unread.dart';
import 'package:PiliPlus/utils/wbi_sign.dart';
import 'package:dio/dio.dart';

/// 一次「未读视频」统计的结果。
///
/// 除了总数，还带够画头像所需的全部信息：[byMid] 是每位 UP 还有几条未读，
/// [newestByMid] 是他最新那条未读视频的动态 id（点掉头像时用来记「读到哪儿」），
/// [authors] 是昵称与头像——有些博主刚发片但不在服务端返回的关注 UP 栏名单里，
/// 客户端要靠这三样把他补到左栏最前面，否则底栏有数字却没有任何头像能亮。
class UnreadVideoStat {
  const UnreadVideoStat({
    required this.count,
    required this.byMid,
    required this.newestByMid,
    required this.authors,
    required this.dynIds,
    required this.orphan,
    this.idsByMid = const {},
    this.orphanIds = const [],
    this.rawAuthors = const {},
  });

  final int count;
  final Map<int, int> byMid;
  final Map<int, String> newestByMid;
  final Map<int, ({String name, String face})> authors;
  final Set<String> dynIds;
  final int orphan;

  /// 原始分桶（本次请求拉到、且按请求开始时的基准过滤过的 id），
  /// 供 [reconcile] 在响应回来时按最新已读状态重新过滤。
  final Map<int, List<String>> idsByMid;
  final List<String> orphanIds;
  final Map<int, ({String name, String face})> rawAuthors;

  /// 按「当前」本地已读状态重新过滤原始分桶。
  ///
  /// 统计请求发出到返回之间，用户可能已经点掉某个 UP 的头像（[UpUnread]
  /// 前进）或进了动态页（[VideoUnread.lastSeen] 前进）；直接用请求开始时的
  /// 快照会把已清除的桶写回 UI。这里用最新的 [lastSeen] 与 [isUnread] 重算
  /// 一遍，口径与 [DynamicsHttp.unreadVideoCount] 收口完全一致。
  UnreadVideoStat reconcile({
    required String? lastSeen,
    required bool Function(int mid, String newest) isUnread,
    required Set<int>? allowedMids,
  }) {
    final keptIds = <int, List<String>>{};
    for (final e in idsByMid.entries) {
      final ids = <String>[];
      for (final id in e.value) {
        if (lastSeen != null && !VideoUnread.isNewer(id, lastSeen)) continue;
        ids.add(id);
      }
      if (ids.isNotEmpty) keptIds[e.key] = ids;
    }
    final keptOrphan = <String>[
      for (final id in orphanIds)
        if (lastSeen == null || VideoUnread.isNewer(id, lastSeen)) id,
    ];
    return _buildUnreadStat(
      idsByMid: keptIds,
      orphanIds: keptOrphan,
      authors: rawAuthors,
      isUnread: isUnread,
      allowedMids: allowedMids,
    );
  }
}

/// 按 UP 整桶过滤后汇总成 [UnreadVideoStat]。
///
/// [unreadVideoCount] 收口与 [UnreadVideoStat.reconcile] 共用这一份口径：
/// - 每个 UP 只保留比 [lastSeen] 新的 id（由调用方先滤好）
/// - `isUnread(mid, newest)` 为 false 的 UP 整桶丢弃（本地已读基准不旧于它最新视频）
/// - [allowedMids] 非空时名单外 UP 整桶丢弃、orphan 也不计入
UnreadVideoStat _buildUnreadStat({
  required Map<int, List<String>> idsByMid,
  required List<String> orphanIds,
  required Map<int, ({String name, String face})> authors,
  required bool Function(int mid, String newest) isUnread,
  required Set<int>? allowedMids,
}) {
  final byMid = <int, int>{};
  final newestByMid = <int, String>{};
  final keptAuthors = <int, ({String name, String face})>{};
  final dynIds = <String>{};
  for (final e in idsByMid.entries) {
    final ids = e.value;
    String? newest;
    for (final id in ids) {
      if (newest == null || VideoUnread.isNewer(id, newest)) newest = id;
    }
    if (newest == null) continue;
    // 这个 UP 已经点开看过（本地已读基准不比它最新视频旧）⇒ 整桶都不算，
    // 否则「点掉一个头像」之后周期重算又会把它算回来
    if (!isUnread(e.key, newest)) continue;
    // 名单外的 UP 整桶丢弃。过滤放在这张同源表上，底栏数字、头像红点、
    // 左栏补漏三者才会同时一致地收窄
    if (allowedMids != null && !allowedMids.contains(e.key)) continue;
    byMid[e.key] = ids.length;
    newestByMid[e.key] = newest;
    final a = authors[e.key];
    if (a != null && (a.name.isNotEmpty || a.face.isNotEmpty)) {
      keptAuthors[e.key] = a;
    }
    dynIds.addAll(ids);
  }
  // 过滤模式下 orphan（解析不出 mid）无法归属任何头像，留在数字里会造成
  // 「底栏有数、左栏无点」，所以不计入；不限制时照旧计入
  var count = 0;
  if (allowedMids == null) {
    dynIds.addAll(orphanIds);
    count = orphanIds.length;
  }
  for (final v in byMid.values) {
    count += v;
  }
  return UnreadVideoStat(
    count: count,
    byMid: byMid,
    newestByMid: newestByMid,
    authors: keptAuthors,
    dynIds: dynIds,
    orphan: orphanIds.length,
    idsByMid: idsByMid,
    orphanIds: orphanIds,
    rawAuthors: authors,
  );
}

/// 空页自动续拉和界面触底共用同一个游标规则。
extension DynamicsPageCursor on DynamicsDataModel {
  bool canLoadAfter(String? current) {
    final next = offset;
    return hasMore != false &&
        next != null &&
        next.isNotEmpty &&
        next != current;
  }
}

abstract final class DynamicsHttp {
  @pragma('vm:notify-debugger-on-exception')
  static Future<LoadingState<DynamicsDataModel>> followDynamic({
    int? hostMid,
    String? offset,
    Set<int>? tempBannedList,
    DynamicsTabType type = .all,
    int depth = 0,
  }) async {
    Map<String, dynamic> data = {
      if (type == .up) 'host_mid': hostMid else 'type': type.name,
      'offset': ?offset,
      'features': Constants.dynFeatures,
    };
    final res = await Request().get(Api.followDynamic, queryParameters: data);
    final code = res.data['code'];
    if (code == 0) {
      try {
        DynamicsDataModel data = DynamicsDataModel.fromJson(
          res.data['data'],
          type: type,
          tempBannedList: tempBannedList,
        );
        // 空页自动续拉，最多 5 层：防止服务端 has_more 恒真、回空数组时无限递归
        if (data.loadNext == true && depth < 5 && data.canLoadAfter(offset)) {
          return await followDynamic(
            type: type,
            offset: data.offset,
            hostMid: hostMid,
            tempBannedList: tempBannedList,
            depth: depth + 1,
          );
        }
        return Success(data);
      } catch (e, s) {
        return Error('$e\n\n$s');
      }
    } else {
      return Error(code == 4101132 ? '没有数据' : res.data['message']);
    }
  }

  /// 只算「未读视频动态」的条数，给底栏「动态」徽标用。
  ///
  /// 从关注流第一页按 offset 往上翻，一直数到「整页都旧于本地基准
  /// [VideoUnread.lastSeen]」或没有更多为止，所以新视频超过一页时
  /// 数字也不会停在单页条数（原来只拉一页，最多算到 20 上下）。
  ///
  /// 统计按 UP 分桶：[byMid] 是「每个 UP 还有几条没看过」，底栏数字 = 各桶
  /// 之和再加 [orphan]（mid 解析不出来、无法归属的条数）。点掉某个 UP 的头像
  /// 后调用方直接删掉那一桶，底栏数字就会精确减去该 UP 的条数；同时用
  /// [UpUnread] 过滤整桶——已经点开看过的 UP 不再计入，避免重算时又复活。
  ///
  /// 不解析整页（省掉卡片反序列化），只比较类型与 ID。
  /// 返回 null 表示「算不出来」（没有基准 / 第一页就失败），调用方应保持原值。
  /// [allowedMids] 非空时启用「只算这些 UP」模式（关注栏这批 + 特别关注）：
  /// 名单外的 UP 整桶丢弃，解析不出 mid 的条数也一并剔除——否则会出现
  /// 「底栏有数字、左栏没有任何头像能亮」。传 null 表示不限制（沿用全量）。
  @pragma('vm:notify-debugger-on-exception')
  static Future<UnreadVideoStat?> unreadVideoCount({
    Set<int>? allowedMids,
  }) async {
    final last = VideoUnread.lastSeen;
    // last 为 null 表示从没记录过「看到哪儿」（首次使用 / 清过数据）。
    // 此时不能当成「全都看过了」直接返回空——那会让底栏没有数字、
    // 头像也永远不亮。改为「看到的这一页都算未读」，只翻一页免得离谱。

    // 正常 1 页就够；真有大量未读时才多翻，上限防止异常接口拖住
    final maxPages = last == null ? 1 : 10;
    // mid ⇒ 这个 UP 名下所有未读视频的动态 id
    final idsByMid = <int, List<String>>{};
    // mid ⇒ 昵称与头像，供 UP 栏补漏（名单里没有他时也要能画出来）
    final authors = <int, ({String name, String face})>{};
    // 解析不出 mid 的未读视频（极罕见），只能计数、无法归属到头像
    final orphanIds = <String>[];
    String? offset;

    // 收口：按 UP 整桶过滤后汇总。每次退出路径都走这里，保证口径一致
    UnreadVideoStat done() {
      final rawIds = <int, List<String>>{
        for (final e in idsByMid.entries) e.key: List<String>.of(e.value),
      };
      final rawOrphan = List<String>.of(orphanIds);
      return _buildUnreadStat(
        idsByMid: rawIds,
        orphanIds: rawOrphan,
        authors: Map<int, ({String name, String face})>.of(authors),
        isUnread: UpUnread.isUnread,
        allowedMids: allowedMids,
      );
    }

    for (var page = 0; page < maxPages; page++) {
      final Map data;
      try {
        final res = await Request()
            .get(
              Api.followDynamic,
              queryParameters: {
                'type': DynamicsTabType.video.name,
                'features': Constants.dynFeatures,
                'offset': ?offset,
              },
            )
            .timeout(const Duration(seconds: 8));
        if (res.data['code'] != 0) {
          return page == 0 ? null : done();
        }
        final body = res.data['data'];
        if (body is! Map) {
          return page == 0 ? null : done();
        }
        data = body;
      } catch (_) {
        // 已经数到的部分仍然有效；只有第一页就失败才算「算不出来」
        return page == 0 ? null : done();
      }

      final items = data['items'];
      if (items is! List || items.isEmpty) {
        return done();
      }

      // items 按时间由新到旧；记下本页最旧一条的 id，用它判断还要不要翻页
      String? oldest;
      for (final e in items) {
        if (e is! Map) continue;
        final id = e['id_str']?.toString();
        if (id == null || id.isEmpty) continue;
        oldest = id; // 循环结束即最后一条（最旧）
        if (!VideoUnread.isAvType(e['type'])) continue;
        if (last != null && !VideoUnread.isNewer(id, last)) continue;
        // 同一条视频的 UP：modules.module_author.mid
        // 服务端可能把 mid 下发成字符串，必须用 safeToInt 兼容，
        // 直接 as num 会得到 null，导致「有数字但没一个红点」
        int? mid;
        var name = '';
        var face = '';
        final modules = e['modules'];
        if (modules is Map) {
          final author = modules['module_author'];
          if (author is Map) {
            mid = safeToInt(author['mid']);
            name = author['name']?.toString() ?? '';
            face = author['face']?.toString() ?? '';
          }
        }
        if (mid == null) {
          orphanIds.add(id);
        } else {
          (idsByMid[mid] ??= <String>[]).add(id);
          authors[mid] ??= (name: name, face: face);
        }
      }

      // 本页最旧一条都不比基准新 ⇒ 后面的页只会更旧，可以停了
      if (last != null &&
          (oldest == null || !VideoUnread.isNewer(oldest, last))) {
        return done();
      }
      if (data['has_more'] == false) {
        return done();
      }

      final next = data['offset']?.toString();
      if (next == null || next.isEmpty || next == offset) {
        return done();
      }
      offset = next;
    }
    return done();
  }

  /// 指定 UP 主的空间动态；[type] 传 [DynamicsTabType.video] 时服务端直接只返回视频，
  /// 不会混入图文、转发、专栏（对比 [followDynamic] 的 host_mid，那个是客户端从动态流里筛，稀疏且会空页）。
  @pragma('vm:notify-debugger-on-exception')
  static Future<LoadingState<DynamicsDataModel>> spaceDynamic({
    required int hostMid,
    String? offset,
    Set<int>? tempBannedList,
    DynamicsTabType type = .video,
    int depth = 0,
  }) async {
    final res = await Request().get(
      Api.spaceDynamic,
      queryParameters: {
        'host_mid': hostMid,
        'type': type.name,
        'offset': ?offset,
        'features': Constants.dynFeatures,
      },
    );
    final code = res.data['code'];
    if (code == 0) {
      try {
        DynamicsDataModel data = DynamicsDataModel.fromJson(
          res.data['data'],
          type: type,
          tempBannedList: tempBannedList,
        );
        if (data.loadNext == true && depth < 5 && data.canLoadAfter(offset)) {
          return await spaceDynamic(
            hostMid: hostMid,
            offset: data.offset,
            tempBannedList: tempBannedList,
            type: type,
            depth: depth + 1,
          );
        }
        return Success(data);
      } catch (e, s) {
        return Error('$e\n\n$s');
      }
    } else {
      return Error(code == 4101132 ? '没有数据' : res.data['message']);
    }
  }

  static Future<LoadingState<FollowUpModel>> followUp() async {
    final res = await Request().get(
      Api.followUp,
      queryParameters: {
        'up_list_more': 1,
        'web_location': 333.1365,
      },
    );
    if (res.data['code'] == 0) {
      return Success(FollowUpModel.fromJson(res.data['data']));
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<FollowUpModel>> dynUpList(String? offset) async {
    final res = await Request().get(
      Api.dynUplist,
      queryParameters: {
        'offset': ?offset,
        'platform': 'web',
        'web_location': 333.1365,
      },
    );
    if (res.data['code'] == 0) {
      return Success(FollowUpModel.fromUpList(res.data['data']));
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<FollowUpModel>> followings({
    int? vmid,
    int? pn,
    int ps = 20,
    String orderType = '', // ''=>最近关注，'attention'=>最常访问
  }) async {
    final res = await Request().get(
      Api.followings,
      queryParameters: {
        'vmid': vmid,
        'pn': pn,
        'ps': ps,
        'order': 'desc',
        'order_type': orderType,
      },
    );
    if (res.data['code'] == 0) {
      return Success(FollowUpModel.fromFollowList(res.data['data']));
    } else {
      return Error(errorMsg[res.data['code']] ?? res.data['message']);
    }
  }

  // 动态点赞
  // static Future likeDynamic({
  //   required String? dynamicId,
  //   required int? up,
  // }) async {
  //   final res = await Request().post(
  //     Api.likeDynamic,
  //     queryParameters: {
  //       'dynamic_id': dynamicId,
  //       'up': up,
  //       'csrf': Accounts.main.csrf,
  //     },
  //   );
  //   if (res.data['code'] == 0) {
  //     return {
  //       'status': true,
  //       'data': res.data['data'],
  //     };
  //   } else {
  //     return {'status': false, 'msg': res.data['message']};
  //   }
  // }

  // 动态点赞
  static Future<LoadingState<void>> thumbDynamic({
    required String? dynamicId,
    required int? up,
  }) async {
    final res = await Request().post(
      Api.thumbDynamic,
      queryParameters: {
        'csrf': Accounts.main.csrf,
      },
      data: {
        'dyn_id_str': dynamicId,
        'up': up,
        'spmid': '333.1365.0.0',
      },
      options: Options(
        headers: {
          'referer': HttpString.dynamicShareBaseUrl,
        },
      ),
    );
    if (res.data['code'] == 0) {
      return const Success(null);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<Map?>> createDynamic({
    dynamic mid,
    dynamic dynIdStr, // repost dyn
    dynamic rid, // repost video
    dynamic dynType,
    dynamic rawText,
    List? pics,
    int? publishTime,
    ReplyOptionType? replyOption,
    int? privatePub,
    List<Map<String, dynamic>>? extraContent,
    Pair<int, String>? topic,
    String? title,
    Map? attachCard,
  }) async {
    final res = await Request().post(
      Api.createDynamic,
      queryParameters: {
        'platform': 'web',
        'csrf': Accounts.main.csrf,
        'x-bili-device-req-json': '{"platform": "web", "device": "pc"}',
        'x-bili-web-req-json': '{"spm_id": "333.999"}',
      },
      data: {
        "dyn_req": {
          "content": {
            "contents": [
              if (rawText != null)
                {
                  "raw_text": rawText,
                  "type": 1,
                  "biz_id": "",
                },
              ...?extraContent,
            ],
            if (title != null && title.isNotEmpty) 'title': title,
          },
          if (privatePub != null || replyOption != null || publishTime != null)
            "option": {
              'private_pub': ?privatePub,
              "timer_pub_time": ?publishTime,
              if (replyOption == ReplyOptionType.close)
                "close_comment": 1
              else if (replyOption == ReplyOptionType.choose)
                "up_choose_comment": 1,
            },
          "scene": rid != null
              ? 5
              : dynIdStr != null
              ? 4
              : pics != null
              ? 2
              : 1,
          'pics': ?pics,
          "attach_card": attachCard,
          "upload_id":
              "${rid != null ? 0 : mid}_${DateTime.now().millisecondsSinceEpoch ~/ 1000}_${Utils.random.nextInt(9000) + 1000}",
          "meta": {
            "app_meta": {"from": "create.dynamic.web", "mobi_app": "web"},
          },
          if (topic != null)
            "topic": {
              "id": topic.first,
              "name": topic.second,
              "from_source": "dyn.web.list",
              "from_topic_id": 0,
            },
        },
        if (dynIdStr != null || rid != null)
          "web_repost_src": {
            "dyn_id_str": ?dynIdStr,
            if (rid != null)
              "revs_id": {
                "dyn_type": dynType,
                "rid": rid,
              },
          },
      },
    );
    if (res.data['code'] == 0) {
      return Success(res.data['data']);
    } else {
      return Error(res.data['message']);
    }
  }

  //
  @pragma('vm:notify-debugger-on-exception')
  static Future<LoadingState<DynamicItemModel>> dynamicDetail({
    dynamic id,
    dynamic rid,
    dynamic type,
    bool clearCookie = false,
  }) async {
    final res = await Request().get(
      Api.dynamicDetail,
      queryParameters: {
        'timezone_offset': -480,
        'id': ?id,
        'rid': ?rid,
        'type': ?type,
        'features': Constants.dynDetailFeatures,
        'gaia_source': 'Athena',
        'web_location': '333.1330',
        'x-bili-device-req-json':
            '{"platform":"web","device":"pc","spmid":"333.1330"}',
        if (!clearCookie && Accounts.main.isLogin) 'csrf': Accounts.main.csrf,
      },
      options: clearCookie ? ReplyHttp.options : null,
    );
    if (res.data['code'] == 0) {
      try {
        return Success(DynamicItemModel.fromJson(res.data['data']['item']));
      } catch (e, s) {
        return Error('$e\n\n$s');
      }
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<void>> setTop({
    required Object dynamicId,
  }) async {
    final res = await Request().post(
      Api.setTopDyn,
      queryParameters: {
        'csrf': Accounts.main.csrf,
      },
      data: {
        'dyn_str': dynamicId,
      },
    );
    if (res.data['code'] == 0) {
      return const Success(null);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<void>> rmTop({
    required Object dynamicId,
  }) async {
    final res = await Request().post(
      Api.rmTopDyn,
      queryParameters: {
        'csrf': Accounts.main.csrf,
      },
      data: {
        'dyn_str': dynamicId,
      },
    );
    if (res.data['code'] == 0) {
      return const Success(null);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<ArticleInfoData>> articleInfo({
    required Object cvId,
  }) async {
    final res = await Request().get(
      Api.articleInfo,
      queryParameters: await WbiSign.makSign({
        'id': cvId,
        'mobi_app': 'pc',
        'from': 'web',
        'gaia_source': 'main_web',
      }),
    );
    if (res.data['code'] == 0) {
      return Success(ArticleInfoData.fromJson(res.data['data']));
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<ArticleViewData>> articleView({
    required dynamic cvId,
  }) async {
    final res = await Request().get(
      Api.articleView,
      queryParameters: await WbiSign.makSign({
        'id': cvId,
        'gaia_source': 'main_web',
        'web_location': '333.976',
      }),
    );
    if (res.data['code'] == 0) {
      return Success(ArticleViewData.fromJson(res.data['data']));
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<DynamicItemModel>> opusDetail({
    required dynamic opusId,
  }) async {
    final res = await Request().get(
      Api.opusDetail,
      queryParameters: await WbiSign.makSign({
        'timezone_offset': '-480',
        'features': Constants.opusDetailFeatures,
        'id': opusId,
      }),
    );
    if (res.data['code'] == 0) {
      return Success(DynamicItemModel.fromOpusJson(res.data['data']));
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<VoteInfo>> voteInfo(dynamic voteId) async {
    final res = await Request().get(
      Api.voteInfo,
      queryParameters: {'vote_id': voteId},
    );
    if (res.data['code'] == 0) {
      final voteInfo = VoteInfo.fromSeparatedJson(res.data['data']);
      return voteInfo.voteId == null
          ? const Error('无效的投票id')
          : Success(voteInfo);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<VoteInfo>> doVote({
    required int voteId,
    required List<int> votes,
    bool anonymous = false,
    int? dynamicId,
  }) async {
    final csrf = Accounts.main.csrf;
    final data = {
      'vote_id': voteId,
      'votes': votes,
      'voter_uid': Accounts.main.mid,
      'status': anonymous ? 1 : 0,
      'op_bit': 0,
      'dynamic_id': dynamicId ?? 0,
      'csrf_token': csrf,
      'csrf': csrf,
    };
    final res = await Request().post(
      Api.doVote,
      queryParameters: {'csrf': csrf},
      data: data,
      options: Options(contentType: Headers.jsonContentType),
    );
    if (res.data['code'] == 0) {
      return Success(VoteInfo.fromJson(res.data['data']['vote_info']));
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<TopDetails?>> topicTop({
    required Object topicId,
  }) async {
    final res = await Request().get(
      Api.topicTop,
      queryParameters: {
        'topic_id': topicId,
        'source': 'Web',
      },
    );
    if (res.data['code'] == 0) {
      TopDetails? data = res.data['data']?['top_details'] == null
          ? null
          : TopDetails.fromJson(res.data['data']['top_details']);
      return Success(data);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<TopicCardList?>> topicFeed({
    required Object topicId,
    String? offset,
    required int sortBy,
  }) async {
    final res = await Request().get(
      Api.topicFeed,
      queryParameters: {
        'topic_id': topicId,
        'sort_by': sortBy,
        'offset': ?offset,
        'page_size': 20,
        'source': 'Web',
        'features': Constants.dynFeatures,
      },
    );
    if (res.data['code'] == 0) {
      final list = res.data['data']?['topic_card_list'];
      if (list == null) {
        return const Success(null);
      } else {
        return Success(TopicCardList.fromJson(list));
      }
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<TopicCardList?>> topicFold({
    required Object topicId,
    required int sortBy,
  }) async {
    final res = await Request().get(
      Api.topicFold,
      queryParameters: {
        'topic_id': topicId,
        'sort_by': sortBy,
      },
    );
    if (res.data['code'] == 0) {
      final list = res.data['data']?['topic_card_list'];
      if (list == null) {
        return const Success(null);
      } else {
        return Success(TopicCardList.fromJson(list));
      }
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<ArticleListData>> articleList({
    required Object id,
  }) async {
    final res = await Request().get(
      Api.articleList,
      queryParameters: {
        'id': id,
        'web_location': 333.1400,
      },
    );
    if (res.data['code'] == 0) {
      return Success(ArticleListData.fromJson(res.data['data']));
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<DynReserveData>> dynReserve({
    required Object? reserveId,
    required Object? curBtnStatus,
    required Object dynamicIdStr,
    required Object? reserveTotal,
  }) async {
    final res = await Request().post(
      Api.dynReserve,
      queryParameters: {
        'csrf': Accounts.main.csrf,
      },
      data: {
        'reserve_id': ?reserveId,
        'cur_btn_status': ?curBtnStatus,
        'dynamic_id_str': dynamicIdStr,
        'reserve_total': ?reserveTotal,
      },
    );
    if (res.data['code'] == 0) {
      return Success(DynReserveData.fromJson(res.data['data']));
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<List<TopicItem>?>> dynTopicRcmd({
    int ps = 25,
  }) async {
    final res = await Request().get(
      Api.dynTopicRcmd,
      queryParameters: {
        'source': 'Web',
        'page_size': ps,
        'web_location': 333.1365,
      },
    );
    if (res.data['code'] == 0) {
      return Success(
        (res.data['data']?['topic_items'] as List?)
            ?.map((e) => TopicItem.fromJson(e))
            .toList(),
      );
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<List<OpusPicModel>?>> dynPic(dynamic id) async {
    final res = await Request().get(
      Api.dynPic,
      queryParameters: {
        'id': id,
        'web_location': 333.1368,
      },
    );
    if (res.data['code'] == 0) {
      return Success(
        (res.data['data'] as List?)
            ?.map((e) => OpusPicModel.fromJson(e))
            .toList(),
      );
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<List<MentionGroup>?>> dynMention({
    String? keyword,
  }) async {
    final res = await Request().get(
      Api.dynMention,
      queryParameters: {
        if (keyword != null && keyword.isNotEmpty) 'keyword': keyword,
        'web_location': 333.1365,
      },
    );
    if (res.data['code'] == 0) {
      return Success(
        DynMentionData.fromJson(res.data['data']).groups,
      );
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<int?>> createVote(VoteInfo voteInfo) async {
    final res = await Request().post(
      Api.createVote,
      queryParameters: {'csrf': Accounts.main.csrf},
      data: {'vote_info': voteInfo.toJson()},
    );
    if (res.data['code'] == 0) {
      return Success(res.data['data']?['vote_id']);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<int?>> updateVote(VoteInfo voteInfo) async {
    final res = await Request().post(
      Api.updateVote,
      queryParameters: {'csrf': Accounts.main.csrf},
      data: {'vote_info': voteInfo.toJson()},
    );
    if (res.data['code'] == 0) {
      return Success(res.data['data']?['vote_id']);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<int?>> createReserve({
    int subType = 0,
    required String title,
    required int livePlanStartTime,
  }) async {
    final res = await Request().post(
      Api.createReserve,
      data: {
        'type': 2,
        'sub_type': subType,
        'from': 1,
        'title': title,
        'live_plan_start_time': livePlanStartTime,
        'csrf': Accounts.main.csrf,
      },
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    if (res.data['code'] == 0) {
      return Success(res.data['data']?['sid']);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<int?>> updateReserve({
    int subType = 0,
    required String title,
    required int livePlanStartTime,
    required int sid,
  }) async {
    final res = await Request().post(
      Api.updateReserve,
      data: {
        'type': 2,
        'sub_type': subType,
        'from': 1,
        'title': title,
        'live_plan_start_time': livePlanStartTime,
        'id': sid,
        'csrf': Accounts.main.csrf,
      },
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    if (res.data['code'] == 0) {
      return Success(res.data['data']?['sid']);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<ReserveInfoData>> reserveInfo({
    required dynamic sid,
  }) async {
    final res = await Request().get(
      Api.reserveInfo,
      queryParameters: {
        'from': 1,
        'id': sid,
        'web_location': 333.1365,
      },
    );
    if (res.data['code'] == 0) {
      return Success(ReserveInfoData.fromJson(res.data['data']));
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<List<FolloweeVote>?>> followeeVotes({
    required dynamic voteId,
  }) async {
    final res = await Request().get(
      Api.followeeVotes,
      queryParameters: {
        'vote_id': voteId,
      },
    );
    if (res.data['code'] == 0) {
      return Success(
        (res.data['data']?['votes'] as List?)
            ?.map((e) => FolloweeVote.fromJson(e))
            .toList(),
      );
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<void>> dynPrivatePubSetting({
    required Object dynId,
    int? dynType,
    required String action,
  }) async {
    final res = await Request().post(
      Api.dynPrivatePubSetting,
      queryParameters: {
        'platform': 'web',
        'csrf': Accounts.main.csrf,
      },
      data: {
        "object_id": jsonEncode({
          "dyn_id": dynId.toString(),
          "dyn_type": ?dynType,
        }),
        "action": action,
      },
      options: Options(contentType: Headers.jsonContentType),
    );
    if (res.data['code'] == 0) {
      return const Success(null);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<void>> editDyn({
    required Object dynId,
    Object? repostDynId,
    dynamic rawText,
    List? pics,
    ReplyOptionType? replyOption,
    int? privatePub,
    List<Map<String, dynamic>>? extraContent,
    Pair<int, String>? topic,
    String? title,
    Map? attachCard,
  }) async {
    final uploadId =
        "${Accounts.main.mid}_${DateTime.now().millisecondsSinceEpoch ~/ 1000}_${Utils.random.nextInt(9000) + 1000}";
    final res = await Request().post(
      Api.editDyn,
      queryParameters: await WbiSign.makSign({
        'platform': 'web',
        'csrf': Accounts.main.csrf,
        'x-bili-device-req-json':
            '{"platform":"web","device":"pc","spmid":"333.1368"}',
        'w_dyn_req.upload_id': uploadId,
        'w_dyn_req.meta':
            '{"app_meta":{"from":"create.dynamic.web","mobi_app":"web"}}',
      }),
      data: {
        "dyn_req": {
          "content": {
            "contents": [
              if (rawText != null)
                {
                  "raw_text": rawText,
                  "type": 1,
                  "biz_id": "",
                },
              ...?extraContent,
            ],
            if (title != null && title.isNotEmpty) 'title': title,
          },
          if (privatePub != null || replyOption != null)
            "option": {
              'private_pub': ?privatePub,
              if (replyOption == ReplyOptionType.close)
                "close_comment": 1
              else if (replyOption == ReplyOptionType.choose)
                "up_choose_comment": 1,
            },
          "scene": repostDynId != null
              ? 4
              : pics != null
              ? 2
              : 1,
          'pics': ?pics,
          "attach_card": attachCard,
          "upload_id": uploadId,
          "meta": {
            "app_meta": {"from": "create.dynamic.web", "mobi_app": "web"},
          },
          if (topic != null)
            "topic": {
              "id": topic.first,
              "name": topic.second,
              "from_source": "dyn.web.list",
              "from_topic_id": 0,
            },
        },
        "dyn_id_str": dynId.toString(),
        if (repostDynId != null)
          "web_repost_src": {"dyn_id_str": repostDynId.toString()},
      },
      options: Options(contentType: Headers.jsonContentType),
    );
    if (res.data['code'] == 0) {
      return const Success(null);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<BubbleData>> bubble({
    required Object tribeId,
    Object? categoryId,
    int? sortType,
    required int page,
  }) async {
    final res = await Request().get(
      Api.bubble,
      queryParameters: {
        'tribee_id': tribeId,
        'category_id': ?categoryId,
        'sort_type': ?sortType,
        'page_size': 20,
        'page_num': page,
        'web_location': 333.40165,
        'x-bili-device-req-json':
            '{"platform":"web","device":"pc","spmid":"333.40165"}',
      },
    );
    if (res.data['code'] == 0) {
      return Success(BubbleData.fromJson(res.data['data']));
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<DynReactionData>> dynReaction({
    required Object id,
    String? offset,
  }) async {
    final res = await Request().get(
      Api.dynReaction,
      queryParameters: {
        'id': id,
        'offset': ?offset,
        'web_location': 333.1369,
      },
    );
    if (res.data['code'] == 0) {
      return Success(DynReactionData.fromJson(res.data['data']));
    } else {
      return Error(res.data['message']);
    }
  }
}
