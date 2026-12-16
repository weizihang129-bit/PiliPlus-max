import 'package:PiliPlus/grpc/reply.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/ban_word_store.dart';
import 'package:PiliPlus/models/dynamics/result.dart'
    show DynamicsDataModel;
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/utils/global_ban_filter.dart';
import 'package:PiliPlus/utils/recommend_filter.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/video_tag_filter.dart';

/// 2.2.1.57：设置 / 规则被整体导入替换后，重建各处缓存的静态 RegExp 与开关。
///
/// 这些值平时只在进程启动或屏蔽页保存时更新；只调 `GStorage.importAllJsonSettings`
/// 会留下旧规则继续生效，直到重启 App。导入归档、导入设置、WebDAV 恢复都调这里。
abstract final class RuntimeFilterReload {
  static void reloadAll() {
    final rcmd = BanWordStore.load(
      SettingBoxKey.banWordForRecommend,
    ).buildRegExp();
    RecommendFilter.rcmdRegExp = rcmd;
    RecommendFilter.enableFilter = rcmd.pattern.isNotEmpty;

    final zone = BanWordStore.load(SettingBoxKey.banWordForZone).buildRegExp();
    VideoHttp.zoneRegExp = zone;
    VideoHttp.enableFilter = zone.pattern.isNotEmpty;
    VideoHttp.tagFilter = Pref.filterRcmdByVideoTag;

    RecommendFilter.minDurationForRcmd = Pref.minDurationForRcmd;
    RecommendFilter.minPlayForRcmd = Pref.minPlayForRcmd;
    RecommendFilter.minLikeRatioForRecommend = Pref.minLikeRatioForRecommend;
    RecommendFilter.exemptFilterForFollowed = Pref.exemptFilterForFollowed;
    RecommendFilter.applyFilterToRelatedVideos =
        Pref.applyFilterToRelatedVideos;

    final reply = BanWordStore.load(
      SettingBoxKey.banWordForReply,
    ).buildRegExp();
    ReplyGrpc.replyRegExp = reply;
    ReplyGrpc.enableFilter = reply.pattern.isNotEmpty;
    ReplyGrpc.antiGoodsReply = Pref.antiGoodsReply;
    ReplyGrpc.blockAtOnlyReply = Pref.blockAtOnlyReply;
    ReplyGrpc.blockReplyAtCount = Pref.blockReplyAtCount;
    ReplyGrpc.replyShieldLevel = Pref.replyShieldLevel;

    final dyn = BanWordStore.load(
      SettingBoxKey.banWordForDyn,
    ).buildRegExp();
    DynamicsDataModel.banWordForDyn = dyn;
    DynamicsDataModel.enableFilter = dyn.pattern.isNotEmpty;
    DynamicsDataModel.antiGoodsDyn = Pref.antiGoodsDyn;

    GlobalBanFilter.reload();
    VideoTagFilter.clear();

    // 播放器的弹幕/评论词过滤在构造时求值一次；有实例就同步重建
    final player = PlPlayerController.instance;
    if (player != null) {
      player.filters = PlPlayerController.buildRuleFilter();
    }
  }
}
