import 'package:PiliPlus/common/skeleton/video_card_v.dart';
import 'package:PiliPlus/common/sliver_single_child_delegate.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_v.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/home/controller.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/pages/rcmd/controller.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class RcmdPage extends StatefulWidget {
  const RcmdPage({super.key});

  @override
  State<RcmdPage> createState() => _RcmdPageState();
}

class _RcmdPageState extends State<RcmdPage>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  final controller = Get.put(RcmdController());
  final _home = Get.find<HomeController>();
  final _main = Get.find<MainController>();
  late final Worker _navigation;
  bool _routeVisible = false;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _home.tabController.addListener(_updateActivity);
    _navigation = ever(_main.selectedIndex, (_) => _updateActivity());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeVisible = ModalRoute.isCurrentOf(context) ?? true;
    _updateActivity();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _updateActivity();
  }

  void _updateActivity() {
    final index = _main.selectedIndex.value;
    final active =
        _foreground &&
        _routeVisible &&
        index < _main.navigationBars.length &&
        _main.navigationBars[index] == .home &&
        _home.tabs[_home.tabController.index] == .rcmd;
    if (active == controller.active) return;
    controller.active = active;
    if (active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && controller.active) {
          controller.resumeFeed();
          setState(() {});
        }
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _home.tabController.removeListener(_updateActivity);
    _navigation.dispose();
    super.dispose();
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colorScheme = ColorScheme.of(context);
    final child = Container(
      clipBehavior: .hardEdge,
      margin: const .symmetric(horizontal: Style.safeSpace),
      decoration: const BoxDecoration(borderRadius: Style.mdRadius),
      child: refreshIndicator(
        key: controller.refreshKey,
        onRefresh: controller.onRefresh,
        child: CustomScrollView(
          controller: controller.scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          scrollCacheExtent: const ScrollCacheExtent.viewport(.85),
          slivers: [
            SliverPadding(
              padding: const .only(top: Style.cardSpace),
              sliver: Obx(() {
                final state = controller.loadingState.value;
                final body = _buildBody(colorScheme, state);
                if (state.dataOrNull?.isNotEmpty != true) return body;
                return SliverLayoutBuilder(
                  builder: (_, constraints) {
                    if (controller.active &&
                        constraints.viewportMainAxisExtent > 0 &&
                        constraints.crossAxisExtent > 0) {
                      final layout = gridDelegate.getLayout(constraints);
                      final height = constraints.viewportMainAxisExtent;
                      final screen =
                          layout.getMaxChildIndexForScrollOffset(height) + 1;
                      final end =
                          layout.getMaxChildIndexForScrollOffset(
                            constraints.scrollOffset + height,
                          ) +
                          1;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) controller.viewport(end, screen);
                      });
                    }
                    return body;
                  },
                );
              }),
            ),
            SliverToBoxAdapter(
              child: Obx(() {
                final status = controller.more.value;
                if (controller.loadingState.value.dataOrNull?.isNotEmpty !=
                    true) {
                  return const SizedBox.shrink();
                }
                return SizedBox(
                  height: 100,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: switch (status) {
                      RcmdMore.idle => const SizedBox.shrink(),
                      RcmdMore.loading => const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text('正在筛选更多推荐…'),
                      ),
                      RcmdMore.filtered => TextButton(
                        onPressed: controller.onLoadMore,
                        child: const Text('暂无符合条件的新视频，点击继续筛选'),
                      ),
                      RcmdMore.failed => TextButton(
                        onPressed: controller.onLoadMore,
                        child: const Text('加载失败，点击重试'),
                      ),
                    },
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    );
    if (PlatformUtils.isDesktop && Pref.showRefreshFAB) {
      return ScaffoldLayout(
        body: child,
        fab: Padding(
          padding: const .only(
            right: kFloatingActionButtonMargin,
            bottom: 80 + kFloatingActionButtonMargin,
          ),
          child: FloatingActionButton(
            tooltip: '刷新',
            onPressed: controller.toTopAndRefresh,
            backgroundColor: colorScheme.secondaryContainer,
            foregroundColor: colorScheme.onSecondaryContainer,
            child: const Icon(Icons.refresh),
          ),
        ),
      );
    }
    return child;
  }

  late final gridDelegate = SliverGridDelegateWithExtentAndRatio(
    mainAxisSpacing: Style.cardSpace,
    crossAxisSpacing: Style.cardSpace,
    maxCrossAxisExtent: Pref.recommendCardWidth,
    childAspectRatio: Style.aspectRatio,
    mainAxisExtent: MediaQuery.textScalerOf(context).scale(90),
  );

  Widget _buildBody(
    ColorScheme colorScheme,
    LoadingState<List<dynamic>?> loadingState,
  ) {
    return switch (loadingState) {
      Loading() => _buildSkeleton,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverGrid.builder(
                gridDelegate: gridDelegate,
                itemBuilder: (context, index) {
                  final split = controller.lastRefreshAt;
                  if (split == index) {
                    return GestureDetector(
                      onTap: () => controller
                        ..animateToTop()
                        ..onRefresh(),
                      child: Card(
                        child: Container(
                          alignment: Alignment.center,
                          padding: const .symmetric(horizontal: 10),
                          child: Text(
                            '上次看到这里\n点击刷新',
                            textAlign: .center,
                            style: TextStyle(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    );
                  }
                  final item =
                      response[split != null && index > split
                          ? index - 1
                          : index];
                  return VideoCardV(
                    videoItem: item,
                    onRemove: () => controller.removeCard(item),
                  );
                },
                itemCount: controller.lastRefreshAt != null
                    ? response.length + 1
                    : response.length,
              )
            : HttpError(onReload: controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: controller.onLoadMore,
      ),
    };
  }

  Widget get _buildSkeleton => SliverGrid(
    gridDelegate: gridDelegate,
    delegate: const SliverSingleChildDelegate(
      count: 10,
      child: VideoCardVSkeleton(),
    ),
  );
}
