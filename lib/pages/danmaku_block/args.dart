import 'package:PiliPlus/plugin/pl_player/controller.dart';

/// 弹幕屏蔽页入参
///
/// [player] 为空表示从设置入口进入：只读写账号规则与本地缓存，
/// 不即时刷新某个正在播放的实例；非空表示从播放器顶栏进入。
///
/// 用专门的参数类型而不是直接传 `PlPlayerController`，是为了让
/// `Get.arguments` 残留旧值时能被类型判断挡掉，避免误用已销毁的实例。
class DanmakuBlockArgs {
  final PlPlayerController? player;

  const DanmakuBlockArgs(this.player);
}
