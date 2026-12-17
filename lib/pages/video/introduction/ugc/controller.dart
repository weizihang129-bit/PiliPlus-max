import 'dart:async';
import 'dart:math' as math;
import 'dart:math';

import 'package:PiliPlus/common/widgets/button/icon_button.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart' show ReloadMixin;
import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/services/ai_summary_service.dart';
import 'package:PiliPlus/services/member_card_service.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/video/source_type.dart';
import 'package:PiliPlus/models_new/member_card_info/data.dart';
import 'package:PiliPlus/models_new/relation/data.dart';
import 'package:PiliPlus/models_new/video/video_ai_conclusion/model_result.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart';
import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/models_new/video/video_detail/staff.dart';
import 'package:PiliPlus/models_new/video/video_detail/stat_detail.dart';
import 'package:PiliPlus/pages/common/common_intro_controller.dart';
import 'package:PiliPlus/pages/dynamics_repost/view.dart';
import 'package:PiliPlus/pages/video/related/controller.dart';
import 'package:PiliPlus/pages/video/reply/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/android/android_helper.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/extension/size_ext.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/request_utils.dart';
import 'package:PiliPlus/utils/share_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class UgcIntroController extends CommonIntroController with ReloadMixin {
  late final RxBool expand;
  final RxBool status = true.obs;

  // up主粉丝数
  final Rx<MemberCardInfoData> userStat = MemberCardInfoData().obs;
  // 名片请求去重 / 防串台
  int? _userStatMid;
  int _userStatAttemptAt = 0;
  int _userStatReqId = 0;
  static const int _userStatCooldownMs = 30 * 1000;
  // 关注状态 默认未关注
  late final Rx<RelationData> followStatus = Rx(RelationData());
  late final RxMap staffRelations = {}.obs;

  // 是否点踩
  final RxBool hasDislike = false.obs;

  late final showArgueMsg = Pref.showArgueMsg;
  late final enableAi = Pref.enableAi;

  /// 「AI总结」标签按需显示：进页面不占位，点 AI 图标才出现。
  late final aiTabOnDemand = Pref.aiTabOnDemand;
  late final horizontalMemberPage = Pref.horizontalMemberPage;

  /// AI 总结 tab 的结果。null 表示还没生成（见 [aiError] / [aiRunning]）。
  final aiResult = Rx<AiConclusionResult?>(null);

  /// 是否正在生成（进度条显示中）。
  final aiRunning = false.obs;

  /// 真实进度下界 0~1，由 [AiSummaryService] 回调上报。
  final aiProgress = 0.0.obs;

  /// 当前阶段文案。
  final aiStage = ''.obs;

  /// 失败原因；非 null 时页面显示「重试」。
  final aiError = RxnString();

  /// 结果是否来自本地缓存（界面上标一下，避免以为是刚生成的）。
  final aiFromCache = false.obs;

  late final Map<int?, bool> seasonFavState = {};

  int? _seasonCid;
  int? get seasonCid => _seasonCid;
  late int _sectionIndex = 0;
  int get sectionIndex => _sectionIndex;
  late int _seasonIndex = 0;
  int get seasonIndex => _seasonIndex;
  late int _partIndex = 0;
  int get partIndex => _partIndex;
  final indexNotifier = ValueNotifier(null);

  @override
  void onInit() {
    super.onInit();
    final alwaysExpandIntroPanel = Pref.alwaysExpandIntroPanel;
    expand = RxBool(alwaysExpandIntroPanel);
    if (!alwaysExpandIntroPanel && Pref.expandIntroPanelH) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!expand.value && !DeviceUtils.size.isPortrait) {
          expand.toggle();
        }
      });
    }
    videoDetail.value.title = Get.arguments['title'] ?? '';
  }

  // 获取视频简介&分p
  @override
  Future<void> queryVideoIntro() async {
    queryVideoTags();
    final res = await VideoHttp.videoIntro(bvid: bvid);
    if (res case Success(:final response)) {
      if (response.redirectUrl != null &&
          videoDetailCtr.epId == null &&
          videoDetailCtr.seasonId == null) {
        if (!isClosed) {
          PageUtils.viewPgcFromUri(response.redirectUrl!, off: true);
        }
        return;
      }
      videoPlayerServiceHandler?.onVideoDetailChange(
        response,
        cid.value,
        heroTag,
      );
      final currentDetail = videoDetail.value;
      if (currentDetail.ugcSeason?.id == response.ugcSeason?.id) {
        // keep reversed season
        response.ugcSeason = currentDetail.ugcSeason;
      }
      if (currentDetail.cid == response.cid) {
        // keep reversed pages
        response
          ..pages = currentDetail.pages
          ..isPageReversed = currentDetail.isPageReversed;
      }
      videoDetail.value = response;
      updateIndex(data: response);
      try {
        if (videoDetailCtr.cover.value.isEmpty ||
            (videoDetailCtr.videoUrl.isNullOrEmpty &&
                !videoDetailCtr.isQuerying)) {
          videoDetailCtr.cover.value = response.pic ?? '';
        }
        if (videoDetailCtr.showReply) {
          try {
            Get.find<VideoReplyController>(tag: heroTag)
              ..count.value = response.stat?.reply ?? 0
              ..intro = response.desc?.trim();
          } catch (_) {}
        }
      } catch (_) {}
      queryUserStat(response.staff);
    } else {
      res.toast();
      status.value = false;
    }

    if (isLogin) {
      queryAllStatus();
      queryFollowStatus();
    }
  }

  void updateIndex({
    VideoDetailData? data,
    bool force = false,
  }) {
    data ??= videoDetail.rawValue;

    final pages = data.pages;
    if (pages != null && pages.length > 1) {
      final cid = this.cid.rawValue;
      _partIndex = math.max(0, pages.indexWhere((e) => e.cid == cid));
    } else {
      _partIndex = 0;
    }

    final seasonCid = data.isPageReversed ? data.pages!.last.cid : data.cid;
    if (force || _seasonCid != seasonCid) {
      _seasonCid = seasonCid;
      final season = data.ugcSeason;
      if (season == null) {
        _seasonIndex = 0;
      } else {
        for (final (sectionIndex, section) in season.sections!.indexed) {
          final episodes = section.episodes!;
          for (final (seasonIndex, episode) in episodes.indexed) {
            if (episode.cid == seasonCid) {
              _sectionIndex = sectionIndex;
              _seasonIndex = seasonIndex;
              break;
            }
          }
        }
      }
    }

    // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
    indexNotifier.notifyListeners();
  }

  // 获取up主粉丝数
  Future<void> queryUserStat(List<Staff>? staff) async {
    if (staff != null && staff.isNotEmpty) {
      final res = await Request().get(
        Api.relations,
        queryParameters: {'fids': staff.map((item) => item.mid).join(',')},
      );
      if (res.data['code'] == 0) {
        staffRelations.addAll({'status': true, ...?res.data['data']});
      }
      return;
    }
    final owner = videoDetail.value.owner;
    final mid = owner?.mid;
    if (mid == null) {
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    if (_userStatMid == mid) {
      // 同一 UP 重复进入（切分P / 播单连播 / 重新加载）：
      // 冷却期内已有数据就直接复用，避免反复请求名片触发风控
      final hasData =
          userStat.value.follower != null ||
          userStat.value.archiveCount != null;
      if (hasData && now - _userStatAttemptAt < _userStatCooldownMs) {
        return;
      }
    } else {
      // 换 UP：清掉上一位的数据，避免短暂串台
      _userStatMid = mid;
      _userStatAttemptAt = 0;
      userStat.value = MemberCardInfoData();
    }
    _userStatAttemptAt = now;
    final reqId = ++_userStatReqId;
    bool isCurrent() => !isClosed && reqId == _userStatReqId;

    // 1. 本地缓存：命中立刻显示，随后仍会静默刷新
    final cached = MemberCardService.readCache(mid);
    if (cached != null &&
        isCurrent() &&
        userStat.value.follower == null &&
        userStat.value.archiveCount == null) {
      userStat.value = cached;
    }

    // 2. 名片（失败自动重试一次）→ 仍失败则降级 relation/stat + 空间投稿
    MemberCardInfoData? data;
    try {
      data = await MemberCardService.fetch(
        mid,
        name: owner?.name,
        face: owner?.face,
      );
    } catch (_) {}
    if (data == null || !isCurrent()) {
      return;
    }
    userStat.value = data;
  }

  Future<void> queryAllStatus() async {
    final result = await VideoHttp.videoRelation(bvid: bvid);
    if (result case Success(:final response)) {
      late final stat = videoDetail.value.stat;
      if (response.like!) {
        stat?.like = max(1, stat.like);
      }
      if (response.favorite!) {
        stat?.favorite = max(1, stat.favorite);
      }
      hasLike.value = response.like!;
      hasDislike.value = response.dislike!;
      coinNum.value = response.coin!;
      hasFav.value = response.favorite!;
    }
  }

  // 一键三连
  @override
  Future<void> actionTriple() async {
    feedBack();
    if (!isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    if (hasLike.value && hasCoin && hasFav.value) {
      // 已点赞、投币、收藏
      SmartDialog.showToast('已三连');
      return;
    }
    final result = await VideoHttp.ugcTriple(bvid: bvid);
    if (result case Success(:final response)) {
      late final stat = videoDetail.value.stat;
      if (response.like == true && !hasLike.value) {
        stat?.like++;
        hasLike.value = true;
      }
      if (response.coin == true && !hasCoin) {
        stat?.coin += 2;
        coinNum.value = 2;
        GlobalData().afterCoin(2);
      }
      if (response.fav == true && !hasFav.value) {
        stat?.favorite++;
        hasFav.value = true;
      }
      hasDislike.value = false;
      if (!hasCoin) {
        SmartDialog.showToast('投币失败');
      } else {
        SmartDialog.showToast('三连成功');
      }
    } else {
      result.toast();
    }
  }

  // （取消）点赞
  @override
  Future<void> actionLikeVideo() async {
    if (!isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    if (videoDetail.value.stat == null) {
      return;
    }
    final newVal = !hasLike.value;
    final result = await VideoHttp.likeVideo(bvid: bvid, type: newVal);
    if (result case Success(:final response)) {
      SmartDialog.showToast(newVal ? response : '取消赞');
      videoDetail.value.stat?.like += newVal ? 1 : -1;
      hasLike.value = newVal;
      if (newVal) {
        hasDislike.value = false;
      }
    } else {
      result.toast();
    }
  }

  Future<void> actionDislikeVideo() async {
    if (!isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    final res = await VideoHttp.dislikeVideo(
      bvid: bvid,
      type: !hasDislike.value,
    );
    if (res.isSuccess) {
      if (!hasDislike.value) {
        SmartDialog.showToast('点踩成功');
        hasDislike.value = true;
        if (hasLike.value) {
          videoDetail.value.stat?.like--;
          hasLike.value = false;
        }
      } else {
        SmartDialog.showToast('取消踩');
        hasDislike.value = false;
      }
    } else {
      res.toast();
    }
  }

  @override
  int get copyright => videoDetail.value.copyright ?? 1;

  @override
  (Object, int) get getFavRidType => (aid, 2);

  @override
  StatDetail? getStat() => videoDetail.value.stat;

  // 分享视频
  @override
  void actionShareVideo(BuildContext context) {
    final videoDetail = this.videoDetail.value;
    final cid = this.cid.value;
    final partIndex = videoDetail.pages?.indexWhere((e) => e.cid == cid);
    final addIndex = partIndex != null && partIndex > 0;
    final playedTimePos = videoDetailCtr.playedTimePos(addIndex);
    final videoUrl =
        '${HttpString.baseUrl}/video/$bvid/${addIndex ? '?p=${partIndex + 1}' : ''}';
    showDialog(
      context: context,
      builder: (_) => SimpleDialog(
        clipBehavior: Clip.hardEdge,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          ListTile(
            dense: true,
            title: const Text(
              '复制链接',
              style: TextStyle(fontSize: 14),
            ),
            onTap: () {
              Get.back();
              Utils.copyText(videoUrl);
            },
            trailing: playedTimePos.isNotEmpty
                ? iconButton(
                    tooltip: '精确分享',
                    icon: const Icon(Icons.timer_outlined),
                    onPressed: () {
                      Get.back();
                      Utils.copyText('$videoUrl$playedTimePos');
                    },
                  )
                : null,
          ),
          ListTile(
            dense: true,
            title: const Text(
              '其它app打开',
              style: TextStyle(fontSize: 14),
            ),
            onTap: () {
              Get.back();
              PiliAndroidHelper.openUrl(videoUrl);
            },
          ),
          if (PlatformUtils.isMobile)
            ListTile(
              dense: true,
              title: const Text(
                '分享视频',
                style: TextStyle(fontSize: 14),
              ),
              onTap: () {
                Get.back();
                ShareUtils.shareText(
                  '${videoDetail.title} '
                  'UP主: ${videoDetail.owner!.name!}'
                  ' - $videoUrl',
                );
              },
            ),
          if (isLogin)
            ListTile(
              dense: true,
              title: const Text(
                '分享至动态',
                style: TextStyle(fontSize: 14),
              ),
              onTap: () {
                Get.back();
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (context) => RepostPanel(
                    rid: videoDetail.aid,
                    dynType: 8,
                    pic: videoDetail.pic,
                    title: videoDetail.title,
                    uname: videoDetail.owner?.name,
                    replyInfo: (
                      oid: videoDetailCtr.aid,
                      replyType: videoDetailCtr.videoType.replyType,
                    ),
                    mentionItem: videoDetail.owner?.mentionItem,
                  ),
                );
              },
            ),
          if (isLogin)
            ListTile(
              dense: true,
              title: const Text(
                '分享至消息',
                style: TextStyle(fontSize: 14),
              ),
              onTap: () {
                Get.back();
                try {
                  PageUtils.pmShare(
                    context,
                    content: {
                      "id": videoDetail.aid!.toString(),
                      "title": videoDetail.title!,
                      "headline": videoDetail.title!,
                      "source": 5,
                      "thumb": videoDetail.pic!,
                      "author": videoDetail.owner!.name!,
                      "author_id": videoDetail.owner!.mid!.toString(),
                    },
                  );
                } catch (e) {
                  SmartDialog.showToast(e.toString());
                }
              },
            ),
        ],
      ),
    );
  }

  // 查询关注状态
  Future<void> queryFollowStatus() async {
    final videoDetail = this.videoDetail.value;
    if (videoDetail.owner == null || videoDetail.staff?.isNotEmpty == true) {
      return;
    }
    final res = await UserHttp.userRelation(videoDetail.owner!.mid!);
    if (res case Success(:final response)) {
      if (response.special == 1) response.attribute = -10;
      followStatus.value = response;
    }
  }

  // 关注/取关up
  Future<void> actionRelationMod(BuildContext context) async {
    if (!isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    final videoDetail = this.videoDetail.value;
    if (videoDetail.staff?.isNotEmpty == true) {
      return;
    }
    int? mid = videoDetail.owner?.mid;
    if (mid == null) {
      return;
    }
    int attr = followStatus.value.attribute ?? 0;
    if (attr == 128) {
      final res = await VideoHttp.relationMod(
        mid: mid,
        act: 6,
        reSrc: 11,
      );
      if (res.isSuccess) {
        followStatus
          ..value.attribute = 0
          ..refresh();
      }
      return;
    } else {
      RequestUtils.actionRelationMod(
        context: context,
        mid: mid,
        isFollow: attr != 0,
        followStatus: followStatus.value,
        afterMod: (attribute) {
          followStatus
            ..value.attribute = attribute
            ..refresh();
          Timer(const Duration(milliseconds: 500), queryFollowStatus);
        },
      );
    }
  }

  // 修改分P或番剧分集
  @override
  Future<bool> onChangeEpisode(
    BaseEpisodeItem episode, {
    bool isStein = false,
  }) async {
    try {
      final String bvid = episode.bvid ?? this.bvid;
      final int aid = episode.aid ?? IdUtils.bv2av(bvid);
      int? cid = episode.cid;
      Dimension? dimension;
      if (cid == null) {
        if (await SearchHttp.ab2cWithDimension(aid: aid, bvid: bvid)
            case final res?) {
          cid = res.cid;
          dimension = res.dimension;
        }
      }
      if (cid == null) {
        return false;
      }

      final String? cover = episode.cover;

      // 重新获取视频资源
      if (videoDetailCtr.isPlayAll) {
        if (videoDetailCtr.mediaList.indexWhere((item) => item.bvid == bvid) ==
            -1) {
          if (dimension == null && episode is EpisodeItem) {
            dimension = episode.page?.dimension;
          }
          PageUtils.toVideoPage(
            bvid: bvid,
            cid: cid,
            cover: cover,
            dimension: dimension,
            title: episode.title,
          );
          return false;
        }
      }

      final lastBvid = videoDetailCtr.bvid;

      videoDetailCtr
        ..plPlayerController.pause()
        ..makeHeartBeat()
        ..updateMediaListHistory(aid)
        ..onReset(isStein: isStein)
        ..bvid = bvid
        ..aid = aid
        ..cid.value = cid
        ..queryVideoUrl();

      if (lastBvid != bvid) {
        reload = true;
        _resetAiState();

        if (cover != null && cover.isNotEmpty) {
          videoDetailCtr.cover.value = cover;
        }

        // 重新请求相关视频
        if (videoDetailCtr.plPlayerController.showRelatedVideo) {
          try {
            Get.find<RelatedController>(tag: heroTag)
              ..bvid = bvid
              ..queryData();
          } catch (_) {}
        }

        // 重新请求评论
        if (videoDetailCtr.showReply) {
          try {
            final replyCtr = Get.find<VideoReplyController>(tag: heroTag);
            if (replyCtr.loadingState.value is! Loading) {
              replyCtr.onReload();
            }
          } catch (_) {}
        }

        hasLater.value = videoDetailCtr.sourceType == SourceType.watchLater;
        queryVideoIntro();
      } else {
        updateIndex();
        if (episode is Part) {
          final videoDetail = this.videoDetail.value;
          videoPlayerServiceHandler?.onVideoDetailChange(
            episode,
            cid,
            heroTag,
            artist: videoDetail.owner?.name,
            cover: videoDetail.pic,
          );
        }
      }

      queryOnlineTotal();
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('ugc onChangeEpisode: $e');
      return false;
    }
  }

  /// 播放上一个
  @override
  bool prevPlay({bool skipPart = false}) {
    final List<BaseEpisodeItem> episodes = <BaseEpisodeItem>[];
    bool isPart = false;
    final videoDetail = this.videoDetail.value;
    if (!skipPart && videoDetail.hasParts) {
      isPart = true;
      episodes.addAll(videoDetail.pages!);
    } else if (videoDetailCtr.isPlayAll) {
      episodes.addAll(videoDetailCtr.mediaList);
    } else if (videoDetail.hasSeason) {
      for (final section in videoDetail.ugcSeason!.sections!) {
        episodes.addAll(section.episodes!);
      }
    }

    final targetCid = skipPart ? seasonCid : this.cid.rawValue;
    final currIndex = episodes.indexWhere((e) => e.cid == targetCid);

    int prevIndex = currIndex - 1;
    final playRepeat = videoDetailCtr.plPlayerController.playRepeat;

    // 列表循环
    if (prevIndex < 0) {
      if (isPart && (videoDetailCtr.isPlayAll || videoDetail.hasSeason)) {
        return prevPlay(skipPart: true);
      }
      if (playRepeat == PlayRepeat.listCycle) {
        prevIndex = episodes.length - 1;
      } else {
        return false;
      }
    }

    int? cid = episodes[prevIndex].cid;
    while (cid == null) {
      prevIndex--;
      if (prevIndex < 0) {
        return false;
      }
      cid = episodes[prevIndex].cid;
    }

    if (cid != this.cid.value) {
      onChangeEpisode(episodes[prevIndex]);
      return true;
    } else {
      return false;
    }
  }

  /// 列表循环或者顺序播放时，自动播放下一个
  @override
  bool nextPlay({bool skipPart = false}) {
    try {
      final List<BaseEpisodeItem> episodes = <BaseEpisodeItem>[];
      bool isPart = false;
      final videoDetail = this.videoDetail.value;

      // part -> playall -> season
      if (!skipPart && videoDetail.hasParts) {
        isPart = true;
        final List<Part> pages = videoDetail.pages!;
        episodes.addAll(pages);
      } else if (videoDetailCtr.isPlayAll) {
        episodes.addAll(videoDetailCtr.mediaList);
      } else if (videoDetail.ugcSeason != null) {
        for (final section in videoDetail.ugcSeason!.sections!) {
          episodes.addAll(section.episodes!);
        }
      }

      final PlayRepeat playRepeat =
          videoDetailCtr.plPlayerController.playRepeat;

      if (episodes.isEmpty) {
        if (playRepeat == PlayRepeat.listCycle) {
          videoDetailCtr.plPlayerController.play(repeat: true);
          return true;
        }
        if (playRepeat == PlayRepeat.autoPlayRelated &&
            videoDetailCtr.plPlayerController.showRelatedVideo) {
          return playRelated();
        }
        return false;
      }

      final targetCid = skipPart ? seasonCid : this.cid.rawValue;
      final currIndex = episodes.indexWhere((e) => e.cid == targetCid);

      int nextIndex = currIndex + 1;

      if (!isPart &&
          videoDetailCtr.isPlayAll &&
          currIndex == episodes.length - 2) {
        videoDetailCtr.getMediaList();
      }

      // 列表循环
      if (nextIndex >= episodes.length) {
        if (isPart &&
            (videoDetailCtr.isPlayAll || videoDetail.ugcSeason != null)) {
          return nextPlay(skipPart: true);
        }

        if (playRepeat == PlayRepeat.listCycle) {
          nextIndex = 0;
        } else if (playRepeat == PlayRepeat.autoPlayRelated &&
            videoDetailCtr.plPlayerController.showRelatedVideo) {
          return playRelated();
        } else {
          return false;
        }
      }

      int? cid = episodes[nextIndex].cid;
      while (cid == null) {
        nextIndex++;
        if (nextIndex >= episodes.length) {
          return false;
        }
        cid = episodes[nextIndex].cid;
      }

      if (cid != this.cid.value) {
        onChangeEpisode(episodes[nextIndex]);
        return true;
      } else {
        return false;
      }
    } catch (_) {
      return false;
    }
  }

  bool playRelated() {
    RelatedController relatedCtr;
    if (Get.isRegistered<RelatedController>(tag: heroTag)) {
      relatedCtr = Get.find<RelatedController>(tag: heroTag);
    } else {
      relatedCtr = Get.put(RelatedController(autoQuery: false), tag: heroTag)
        ..queryData().whenComplete(playRelated);
      return false;
    }

    if (relatedCtr.loadingState.value case Success(:final response)) {
      final firstItem = response?.firstOrNull;
      if (firstItem == null) {
        SmartDialog.showToast('暂无相关视频，停止连播');
        return false;
      }
      onChangeEpisode(
        BaseEpisodeItem(
          aid: firstItem.aid,
          bvid: firstItem.bvid,
          cid: firstItem.cid,
          cover: firstItem.cover,
        ),
      );
      return true;
    }

    return false;
  }

  // ------------------------------------------------------------ AI 总结
  //
  // 顺序：[本地缓存] → [官方接口] → [本地字幕] → [音频转写]。
  // 全程只写「真实进度下界」，tab 页据此画进度条：无法量化的阶段
  // （语音转写、模型生成都是单次 POST）停在下界上，由界面转圈表示仍在跑。

  /// 官方 AI 总结原始响应；`code == -1`（含请求异常）重试一次，网络异常返回 null。
  static Future<Map<String, dynamic>?> _fetchOfficial(
    String bvid,
    int cid,
    int? mid,
  ) async {
    try {
      var data = await VideoHttp.aiConclusionRaw(
        bvid: bvid,
        cid: cid,
        upMid: mid,
      );
      if (data != null && data['code'] == -1) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        data =
            await VideoHttp.aiConclusionRaw(bvid: bvid, cid: cid, upMid: mid) ??
            data;
      }
      return data;
    } catch (_) {
      return null;
    }
  }

  /// 一次性取结果，给没有进度界面的地方用（推荐流长按菜单）。
  /// 失败一律返回 null，由调用方决定要不要提示。
  static Future<AiConclusionResult?> getAiConclusion(
    String bvid,
    int cid,
    int? mid, {
    String? title,
    String? desc,
  }) async {
    final cached = AiSummaryService.readCache(bvid, cid);
    if (cached != null) return cached;

    final data = await _fetchOfficial(bvid, cid, mid);
    Map<String, dynamic>? modelResult;
    if (data != null) {
      modelResult = data['model_result'] is Map
          ? Map<String, dynamic>.from(data['model_result'] as Map)
          : null;
      if (data['code'] == 0) {
        return AiConclusionResult.fromJson(modelResult ?? const {});
      }
    }
    // 2.2.1.58：官方请求异常（data == null）时同样走本地兜底，只要有开关+Key
    if (!Pref.aiSummaryEnabled || AiSummaryService.apiKeyIsEmpty) return null;
    try {
      return await AiSummaryService.generateWithSubtitle(
        bvid: bvid,
        cid: cid,
        title: title,
        desc: desc,
        officialSubtitle: AiSummaryService.subtitleFromOfficial(modelResult),
      );
    } on AiSummaryException {
      return null;
    }
  }

  void _resetAiState() {
    aiResult.value = null;
    aiError.value = null;
    aiRunning.value = false;
    aiProgress.value = 0;
    aiStage.value = '';
    aiFromCache.value = false;
  }

  void _report(String stage, double ratio) {
    if (isClosed) return;
    aiStage.value = stage;
    if (ratio >= 0) aiProgress.value = ratio.clamp(0.0, 1.0).toDouble();
  }

  /// 生成（或读缓存）AI 总结；状态全走 Rx，供 AI 总结 tab 渲染。
  ///
  /// [force] = true 时忽略缓存重新生成（页面上的「重新生成」）。
  Future<void> aiConclusion({bool force = false}) async {
    if (aiRunning.value) return;
    // 已经有结果就别重跑：点图标切到同一 tab 时 TabController 仍会通知一次，
    // 不挡住的话每次点都白调一次付费接口。
    if (!force && aiResult.value != null && aiError.value == null) return;
    final bvid = videoDetail.value.bvid;
    final cid = this.cid.value;
    if (bvid == null) return;

    if (!force) {
      final cached = AiSummaryService.readCache(bvid, cid);
      if (cached != null) {
        aiResult.value = cached;
        aiError.value = null;
        aiFromCache.value = true;
        aiProgress.value = 1;
        aiStage.value = '已读取本地缓存';
        return;
      }
    }

    if (!Accounts.heartbeat.isLogin) {
      aiError.value = '账号未登录，登录后才能使用 AI 总结';
      return;
    }

    final title = videoDetail.value.title;
    final desc = videoDetail.value.desc;
    final duration = videoDetail.value.duration;
    final mid = videoDetail.value.owner?.mid;

    aiResult.value = null;
    aiError.value = null;
    aiFromCache.value = false;
    aiRunning.value = true;
    aiProgress.value = 0.05;
    aiStage.value = '正在请求官方 AI 总结';

    try {
      final data = await _fetchOfficial(bvid, cid, mid);
      if (isClosed) return;
      Map<String, dynamic>? modelResult;
      if (data == null) {
        // 2.2.1.58：官方接口请求异常时，若开了本地兜底且有 Key 也继续走
        // 字幕 / 转写路径，而不是直接报「获取失败」把兜底废掉
        if (!Pref.aiSummaryEnabled || AiSummaryService.apiKeyIsEmpty) {
          aiError.value = '获取失败，请检查网络后重试';
          return;
        }
        _report('官方接口异常，改用本地兜底', 0.1);
      } else {
        final dataCode = data['code'];
        modelResult = data['model_result'] is Map
            ? Map<String, dynamic>.from(data['model_result'] as Map)
            : null;

        if (dataCode == 0) {
          aiResult.value = AiConclusionResult.fromJson(
            modelResult ?? const {},
          );
          aiProgress.value = 1;
          aiStage.value = '官方总结已生成';
          return;
        }

        // 官方没给总结 → 看本地兜底开没开
        if (!Pref.aiSummaryEnabled) {
          aiError.value = dataCode == 1
              ? '该视频没有识别到语音，官方暂无总结\n可在「AI 总结」设置里开启本地模型兜底'
              : '当前视频暂不支持 AI 总结\n可在「AI 总结」设置里开启本地模型兜底';
          return;
        }
        if (AiSummaryService.apiKeyIsEmpty) {
          aiError.value = '官方暂无总结，本地兜底还没填 API Key\n请到「AI 总结」设置里填写';
          return;
        }

        _report('官方暂无总结，改用本地模型', 0.1);
      }

      AiConclusionResult? res;
      try {
        res = await AiSummaryService.generateWithSubtitle(
          bvid: bvid,
          cid: cid,
          title: title,
          desc: desc,
          officialSubtitle: AiSummaryService.subtitleFromOfficial(modelResult),
          onProgress: _report,
        );
      } on AiSummaryException catch (e) {
        // 只有「完全没有字幕轨」才值得再试转写，其它错误直接上抛
        if (!e.noSubtitle) rethrow;
      }
      if (isClosed) return;
      if (res != null) {
        aiResult.value = res;
        aiProgress.value = 1;
        aiStage.value = '本地总结已生成';
        return;
      }

      // 一条字幕轨都没有 → 走音频转写（慢路径，下载段有真实字节进度）
      if ((duration ?? 0) > AiSummaryService.maxAudioDuration) {
        aiError.value = '该视频没有字幕，且超过 1 小时，服务商不接受这么长的音频';
        return;
      }
      _report('该视频没有字幕，开始转写音频', 0.14);
      final transcribed = await AiSummaryService.transcribeAndSummarize(
        bvid: bvid,
        cid: cid,
        title: title,
        desc: desc,
        duration: duration,
        onProgress: _report,
      );
      if (isClosed) return;
      aiResult.value = transcribed;
      aiProgress.value = 1;
      aiStage.value = '转写总结已生成';
    } on AiSummaryException catch (e) {
      if (isClosed) return;
      aiError.value = e.message;
      aiStage.value = '生成失败';
    } catch (e) {
      if (isClosed) return;
      aiError.value = '生成失败：$e';
      aiStage.value = '生成失败';
    } finally {
      if (!isClosed) aiRunning.value = false;
    }
  }

  @override
  void onClose() {
    indexNotifier.dispose();
    super.onClose();
  }
}
