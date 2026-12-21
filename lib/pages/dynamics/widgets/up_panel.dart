import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/models/common/dynamic/up_panel_position.dart';
import 'package:PiliPlus/models/dynamics/up.dart';
import 'package:PiliPlus/pages/dynamics/controller.dart';
import 'package:PiliPlus/pages/live_follow/view.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/theme_skin_utils.dart';
import 'package:PiliPlus/utils/up_unread.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class UpPanel extends StatefulWidget {
  const UpPanel({
    super.key,
    required this.upData,
    required this.dynamicsController,
  });

  final FollowUpModel upData;
  final DynamicsController dynamicsController;

  @override
  State<UpPanel> createState() => _UpPanelState();
}

class _UpPanelState extends State<UpPanel> {
  late final controller = widget.dynamicsController;
  late final isTop = controller.upPanelPosition == UpPanelPosition.top;

  /// 按「有红点」分区后的展示列表缓存。
  ///
  /// 点击某个 UP 会把 hasUpdate 置 false，但这里不重算签名，
  /// 避免头像在点击瞬间跳到下面去。
  List<UpItem>? _ordered;
  int _orderedSig = -1;

  /// 「有未读视频但不在关注 UP 栏名单里」的博主，固定放在最前面。
  ///
  /// 服务端的关注 UP 栏一次只给 50 位（关注几百人时远远不全），刚发片的
  /// 博主很可能不在其中，于是底栏有数字、左栏却没有任何头像能亮。
  /// 这里把他们补到最前面，保证「底栏几条」= 「左栏几个红点」。
  /// 点击后只是消掉圆点，条目本身留着不跳位；离开动态页重算后不再补。
  List<UpItem> _pinned = const [];

  void toFollowPage() => Get.to(const LiveFollowPage());

  /// 圆点判定
  ///
  /// 优先用底栏那次统计顺带算出的 mid 集合（同源，数字与圆点必然一致）。
  /// 集合为 null（关掉「只统计视频」/ 没基准 / 请求失败）时才回退旧判定：
  /// 服务端说「有更新」+ 该 UP 确实发过视频 + 本地没读过更新的。
  /// 服务端 `has_update` 不会因为客户端看过就清零，所以旧路径要靠本地
  /// 已读基准（`UpUnread`）按动态 id 比新旧，否则下拉刷新后圆点必然复亮。
  bool _hasDot(UpItem e) {
    final byMid = controller.unreadVideoByMid.value;
    if (byMid != null) {
      if ((byMid[e.mid] ?? 0) > 0) {
        // 分桶表来自统计快照；本地已读基准可能已前进（点过该 UP），
        // 再用基准兜底一次，避免旧快照让圆点残留
        return UpUnread.isUnread(
          e.mid,
          controller.unreadVideoNewest.value?[e.mid],
        );
      }
      // 兜底：mid 没能从接口里解析出来时，改用「该 UP 在关注流里的最新
      // 视频动态 id 是否落在未读视频集合里」，保证底栏有数字时头像能亮
      final latest = controller.latestVideoDynId[e.mid];
      final ids = controller.unreadVideoDynIds.value;
      return latest != null &&
          ids != null &&
          ids.contains(latest) &&
          UpUnread.isUnread(e.mid, latest);
    }
    return (e.hasUpdate ?? false) &&
        controller.videoUpMids.contains(e.mid) &&
        UpUnread.isUnread(e.mid, controller.latestVideoDynId[e.mid]);
  }

  /// 有圆点的排前面，组内保持服务端原顺序（两轮遍历做稳定分区，不用 sort）
  List<UpItem> _orderByDot(List<UpItem> src) {
    final withDot = <UpItem>[];
    final others = <UpItem>[];
    for (final e in src) {
      (_hasDot(e) ? withDot : others).add(e);
    }
    return withDot..addAll(others);
  }

  /// 只在「换了一批数据」或「视频集合变了」时重排。
  ///
  /// identityHashCode 必须参与签名：下拉刷新会换一个新的 List 实例，
  /// 但 length 可能完全相同，只用 length 会漏掉刷新、红点永远不重排。
  List<UpItem>? _orderedList(List<UpItem>? raw) {
    if (raw == null || raw.isEmpty) return raw;
    final sig = Object.hash(
      identityHashCode(raw),
      raw.length,
      controller.videoUpMids.length,
      controller.latestVideoDynId.length,
      // 只在底栏重新算出集合时变：点击头像改集合但不改它，避免头像跳位
      controller.unreadVideoVer.value,
    );
    if (sig == _orderedSig) return _ordered;
    _orderedSig = sig;
    return _ordered = _build(raw);
  }

  /// 重排 + 补漏：有未读但不在名单里的博主排在最前面。
  List<UpItem> _build(List<UpItem> raw) {
    final present = <int>{for (final e in raw) e.mid};
    final ordered = _orderByDot(raw);
    final byMid = controller.unreadVideoByMid.value;
    final authors = controller.unreadVideoAuthors.value;
    final current = controller.currentMid.value;
    final merged = <int, UpItem>{};
    if (byMid != null && authors != null) {
      // 已有补充条目：还是未读、或正被选中，就留着。
      // 点过的条目靠「正被选中」留在原位——只消圆点、不跳位、不消失
      for (final e in _pinned) {
        if (present.contains(e.mid)) continue;
        if (byMid.containsKey(e.mid) || e.mid == current) merged[e.mid] = e;
      }
      // 新增的补充条目：按 byMid 的插入顺序（关注流由新到旧）排在后面
      for (final mid in byMid.keys) {
        if (present.contains(mid) || merged.containsKey(mid)) continue;
        final info = authors[mid];
        if (info == null) continue;
        merged[mid] = UpItem(
          mid: mid,
          // 昵称可能为空，但 upItemBuild 里有 item.uname! 的断言，必须兜底
          uname: info.name.isEmpty ? 'UP$mid' : info.name,
          face: info.face,
          hasUpdate: true,
        );
      }
    }
    _pinned = merged.values.toList();
    return [..._pinned, ...ordered];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final upData = widget.upData;
    final liveList = upData.liveUsers?.items;
    return Obx(() {
      // 订阅选中项：下拉刷新把 currentMid 重置为 -1 时，左侧高亮要同步消失
      controller.currentMid.value;
      // 订阅「发过视频的 UP」集合：关注流加载完后集合变化，圆点才能跟着刷新
      controller.videoUpMids.length;
      // 订阅本地已读基准与各 UP 最新视频 id：点击/进入后圆点要立刻消失
      controller.latestVideoDynId.length;
      // 订阅底栏算出的分桶表：数字变化、点头像删桶后圆点要跟着刷新
      controller.unreadVideoVer.value;
      controller.unreadVideoByMid.value;
      // 订阅「未读博主的昵称头像」：补进左栏的条目要靠它画出来
      controller.unreadVideoAuthors.value;
      UpUnread.tick.value;
      // 排序必须在这里面算：放在 Obx 外面则集合变化时不会重排
      final upList = _orderedList(upData.upList);
      return CustomScrollView(
        scrollDirection: isTop ? .horizontal : .vertical,
        physics: const AlwaysScrollableScrollPhysics(),
        controller: controller.scrollController,
        slivers: [
          SliverToBoxAdapter(
            child: InkWell(
              onTap: () => setState(() {
                controller.showLiveUp = !controller.showLiveUp;
              }),
              onLongPress: toFollowPage,
              onSecondaryTap: PlatformUtils.isMobile ? null : toFollowPage,
              child: Container(
                alignment: .center,
                height: isTop ? 76 : 60,
                padding: isTop ? const .only(left: 12, right: 6) : null,
                child: Text.rich(
                  textAlign: .center,
                  style: TextStyle(
                    fontSize: 13,
                    color: theme.colorScheme.primary,
                  ),
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'Live(${upData.liveUsers?.count ?? 0})',
                      ),
                      if (!isTop) ...[
                        const TextSpan(text: '\n'),
                        WidgetSpan(
                          alignment: .middle,
                          child: Icon(
                            controller.showLiveUp
                                ? Icons.expand_less
                                : Icons.expand_more,
                            size: 12,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ] else
                        WidgetSpan(
                          alignment: .middle,
                          child: Icon(
                            controller.showLiveUp
                                ? Icons.keyboard_arrow_right
                                : Icons.keyboard_arrow_left,
                            color: theme.colorScheme.primary,
                            size: 14,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (controller.showLiveUp && liveList != null && liveList.isNotEmpty)
            SliverList.builder(
              itemCount: liveList.length,
              itemBuilder: (context, index) {
                return upItemBuild(theme, liveList[index]);
              },
            ),
          SliverToBoxAdapter(
            child: upItemBuild(theme, UpItem(face: '', uname: '全部动态', mid: -1)),
          ),
          SliverToBoxAdapter(
            child: Obx(
              () => upItemBuild(
                theme,
                UpItem(
                  uname: '我',
                  face: controller.accountService.face.value,
                  mid: Accounts.main.mid,
                ),
              ),
            ),
          ),
          if (upList != null && upList.isNotEmpty)
            SliverList.builder(
              itemCount: upList.length,
              itemBuilder: (context, index) {
                return upItemBuild(theme, upList[index]);
              },
            ),
          if (!isTop) const SliverToBoxAdapter(child: SizedBox(height: 200)),
        ],
      );
    });
  }

  void _onSelect(UpItem item) {
    // 先把「已读到哪儿」落盘，再消掉内存标记：下拉刷新会重建 UpItem，
    // 只看内存标记的话圆点会重新亮起来。补进左栏的博主不在关注流名单里，
    // 用统计时顺带记下的「他最新那条未读视频 id」才准。
    // 「全部动态」(-1) 不是真实 UP，不写已读基准
    if (item.mid > 0) {
      UpUnread.markRead(
        item.mid,
        controller.unreadVideoNewest.value?[item.mid] ??
            controller.latestVideoDynId[item.mid],
      );
    }
    item.hasUpdate = false;
    // 与底栏同源的分桶表里删掉自己这一桶，圆点立刻消失、底栏数字同步减去
    // 该 UP 的条数；故意不动 unreadVideoVer，所以这里只消点、头像不跳位
    final byMid = controller.unreadVideoByMid.value;
    if (byMid != null && byMid.containsKey(item.mid)) {
      controller.unreadVideoByMid.value = Map<int, int>.of(byMid)
        ..remove(item.mid);
    }
    // 兜底链路用的是动态 id，也要一起删，否则兜底路径会把圆点又点亮
    final ids = controller.unreadVideoDynIds.value;
    final latest = controller.latestVideoDynId[item.mid];
    if (ids != null && latest != null && ids.contains(latest)) {
      controller.unreadVideoDynIds.value = Set<String>.of(ids)..remove(latest);
    }
    controller.onSelectUp(item.mid);
    setState(() {});
  }

  Widget upItemBuild(ThemeData theme, UpItem item) {
    final currentMid = controller.currentMid.value;
    final isLive = item is LiveUserItem;

    final isAll = item.mid == -1;
    void toMemberPage() => Get.toNamed('/member?mid=${item.mid}');

    final skin = ThemeSkinUtils.current;
    Widget avatar;
    if (isAll) {
      // 主题装扮：全部 UP 头像走 3.0 样张的 acc2→acc 对角渐变（未装皮肤保持原绿色）
      avatar = DecoratedBox(
        decoration: skin == null
            ? const BoxDecoration(
                shape: .circle,
                color: Color(0xFF5CB67B),
              )
            : BoxDecoration(
                shape: .circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [skin.accent2, skin.tailSelected],
                ),
              ),
        child: Image.asset(
          width: 38,
          height: 38,
          cacheWidth: 38.cacheSize(context),
          Assets.logo2,
          color: Colors.white,
        ),
      );
    } else {
      avatar = Padding(
        padding: const .symmetric(horizontal: 4),
        child: NetworkImgLayer(
          width: 38,
          height: 38,
          src: item.face,
          type: .avatar,
        ),
      );
      if (isLive) {
        avatar = Stack(
          clipBehavior: .none,
          children: [
            avatar,
            Positioned(
              top: isLive && !isTop ? -5 : 0,
              right: -6,
              child: Badge(
                label: const Text(' Live '),
                textColor: theme.colorScheme.onSecondaryContainer,
                backgroundColor: theme.colorScheme.secondaryContainer
                    .withValues(alpha: 0.75),
              ),
            ),
          ],
        );
      } else if (_hasDot(item)) {
        avatar = Stack(
          clipBehavior: .none,
          children: [
            avatar,
            Positioned(
              top: 0,
              right: 4,
              child: Badge(
                smallSize: 8,
                backgroundColor: theme.colorScheme.primary,
              ),
            ),
          ],
        );
      }
    }

    // 当前选中的 UP：整格铺一层系统主题色作背景板（直角、无描边），内容保持原色
    final isSelected =
        !isAll && !isLive && currentMid != -1 && currentMid == item.mid;
    if (skin != null && (isSelected || (isAll && currentMid == -1))) {
      // 主题装扮：选中头像加卡片底托 + 主题强调色细环（与底栏图标、首页头像同一语言）
      avatar = Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: skin.cardColor,
          border: Border.all(color: skin.tailSelected, width: 1.6),
          boxShadow: [
            BoxShadow(
              color: skin.tailSelected.withValues(alpha: 0.35),
              blurRadius: 5,
            ),
          ],
        ),
        child: avatar,
      );
    }

    return SizedBox(
      height: 76,
      width: isTop ? 70 : null,
      child: InkWell(
        onTap: () {
          feedBack();
          if (isLive) {
            PageUtils.toLiveRoom(item.roomId);
          } else {
            _onSelect(item);
          }
        },
        // onDoubleTap: isLive ? () => _onSelect(data) : null,
        onLongPress: !isAll ? toMemberPage : null,
        onSecondaryTap: !isAll && !PlatformUtils.isMobile ? toMemberPage : null,
        // 选中只换背景板，头像与名字保持原有色彩（不要用前景层压色）
        child: DecoratedBox(
          decoration: isSelected
              ? (skin == null
                    ? BoxDecoration(
                        color: theme.colorScheme.primary.withValues(
                          alpha: 0.24,
                        ),
                      )
                    : BoxDecoration(
                        color: skin.cardColor.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: skin.tailSelected.withValues(alpha: 0.28),
                          width: 1,
                        ),
                      ))
              : const BoxDecoration(),
          child: Column(
            spacing: 4,
            mainAxisSize: .min,
            mainAxisAlignment: .center,
            children: [
              avatar,
              Padding(
                padding: const .symmetric(horizontal: 4),
                child: Text(
                  isTop ? '${item.uname}\n' : item.uname!,
                  maxLines: 2,
                  textAlign: .center,
                  overflow: .ellipsis,
                  style: TextStyle(
                    // 未选中与选中同色，选中态只由整块底色表达
                    color: isAll && currentMid == -1
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outline,
                    height: 1.1,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
