import 'dart:async';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/rcmd_source.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/pages/common/common_controller.dart'
    show RefreshImplMixin;
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:PiliPlus/utils/global_ban_filter.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/rcmd_buffer.dart';
import 'package:PiliPlus/utils/recommend_filter.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';

export 'package:PiliPlus/utils/rcmd_buffer.dart' show RcmdMore;

class RcmdController
    extends
        CommonListController<
          List<BaseRcmdVideoItemModel>,
          BaseRcmdVideoItemModel
        >
    with RefreshImplMixin, RcmdBuffer<BaseRcmdVideoItemModel> {
  @override
  late bool enableSaveLastData = Pref.enableSaveLastData;
  late RcmdSource rcmdSource = Pref.rcmdSource;
  @override
  late bool savedRcmdTip = Pref.savedRcmdTip;
  StreamSubscription? _settings;

  @override
  Object get policy => (
    rcmdSource,
    Accounts.get(.recommend),
    Object.hashAllUnordered(GlobalData().blackMids),
    GlobalBanFilter.regExp,
    VideoHttp.zoneRegExp,
    VideoHttp.tagFilter,
    VideoHttp.enableFilter,
    RecommendFilter.rcmdRegExp,
    RecommendFilter.enableFilter,
    RecommendFilter.minDurationForRcmd,
    RecommendFilter.minPlayForRcmd,
    RecommendFilter.minLikeRatioForRecommend,
    RecommendFilter.exemptFilterForFollowed,
  );

  @override
  void onInit() {
    super.onInit();
    _settings = GStorage.setting.watch().listen((_) => checkPolicy());
    queryData();
  }

  @override
  void onClose() {
    _settings?.cancel();
    super.onClose();
  }

  @override
  Future<LoadingState<List<BaseRcmdVideoItemModel>>> customGetData() {
    return switch (rcmdSource) {
      RcmdSource.app => VideoHttp.rcmdVideoListApp(freshIdx: page),
      RcmdSource.desktop => VideoHttp.rcmdVideoList(
        freshIdx: page,
        ps: 30,
        desktop: true,
      ),
      RcmdSource.web => VideoHttp.rcmdVideoList(freshIdx: page, ps: 20),
    };
  }

  void toTopAndRefresh() {
    scrollController.jumpToTop();
    showRefresh();
  }
}
