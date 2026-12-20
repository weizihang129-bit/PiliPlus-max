import 'package:PiliPlus/common/widgets/scroll_physics.dart' show tabBarView;
import 'package:PiliPlus/common/widgets/theme_skin_deco.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/dynamic/dynamics_type.dart';
import 'package:PiliPlus/models/common/dynamic/up_panel_position.dart';
import 'package:PiliPlus/models/dynamics/up.dart';
import 'package:PiliPlus/models/theme_skin.dart';
import 'package:PiliPlus/pages/common/common_page.dart';
import 'package:PiliPlus/pages/dynamics/controller.dart';
import 'package:PiliPlus/pages/dynamics/widgets/up_panel.dart';
import 'package:PiliPlus/pages/dynamics_create/view.dart';
import 'package:PiliPlus/pages/dynamics_tab/view.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/theme_skin_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' hide DraggableScrollableSheet;

class DynamicsPage extends StatefulWidget {
  const DynamicsPage({super.key});

  @override
  State<DynamicsPage> createState() => _DynamicsPageState();
}

class _DynamicsPageState extends CommonPageState<DynamicsPage>
    with AutomaticKeepAliveClientMixin {
  final _dynamicsController = Get.putOrFind(DynamicsController.new);
  UpPanelPosition get upPanelPosition => _dynamicsController.upPanelPosition;
  late final MainController _mainController = Get.find<MainController>();

  @override
  bool get wantKeepAlive => true;

  Widget _createDynamicBtn(
    ColorScheme colorScheme, {
    bool isRight = true,
    ThemeSkin? skin,
  }) => Container(
    width: 34,
    height: 34,
    margin: isRight ? const .only(right: 16) : const .only(left: 16),
    decoration: skin == null
        ? null
        : BoxDecoration(
            shape: BoxShape.circle,
            color: skin.cardColor,
            border: Border.all(
              color: skin.tailSelected.withValues(alpha: 0.55),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: skin.isDark ? 0.35 : 0.14,
                ),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
    child: IconButton(
      tooltip: '发布动态',
      style: ButtonStyle(
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        backgroundColor: WidgetStatePropertyAll(
          skin == null ? colorScheme.secondaryContainer : Colors.transparent,
        ),
      ),
      onPressed: () => CreateDynPanel.onCreateDyn(context),
      icon: Icon(
        Icons.add,
        size: 18,
        color: skin == null
            ? colorScheme.onSecondaryContainer
            : skin.tailSelected,
      ),
    ),
  );

  Widget upPanelPart(ColorScheme colorScheme, ThemeSkin? skin) {
    final isTop = upPanelPosition == .top;
    final needBg = upPanelPosition.index > 2;
    return Material(
      type: needBg ? .canvas : .transparency,
      color: needBg
          ? (skin == null
                ? colorScheme.surface
                : skin.cardColor.withValues(alpha: 0.94))
          : null,
      child: SizedBox(
        width: isTop ? null : 64,
        height: isTop ? 76 : null,
        child: NotificationListener<ScrollEndNotification>(
          onNotification: (notification) {
            final metrics = notification.metrics;
            if (metrics.pixels >= metrics.maxScrollExtent - 300) {
              _dynamicsController.onLoadMore();
            }
            return false;
          },
          child: Obx(
            () => _buildUpPanel(_dynamicsController.loadingState.value),
          ),
        ),
      ),
    );
  }

  Widget _buildUpPanel(LoadingState<FollowUpModel> upState) {
    return switch (upState) {
      Loading() => const SizedBox.shrink(),
      Success(:final response) => UpPanel(
        upData: response,
        dynamicsController: _dynamicsController,
      ),
      Error() => Center(
        child: IconButton(
          icon: const Icon(Icons.refresh),
          onPressed: _dynamicsController.onReload,
        ),
      ),
    };
  }

  bool get checkPage =>
      _mainController.navigationBars[0] != .dynamics &&
      _mainController.selectedIndex.value == 0;

  @override
  bool onNotificationType1(UserScrollNotification notification) {
    if (checkPage) {
      return false;
    }
    return super.onNotificationType1(notification);
  }

  @override
  bool onNotificationType2(ScrollNotification notification) {
    if (checkPage) {
      return false;
    }
    return super.onNotificationType2(notification);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colorScheme = ColorScheme.of(context);
    final skin = ThemeSkinUtils.current;

    Widget? drawer;
    Widget? endDrawer;

    Widget? leading;
    Widget actions;

    Widget child = tabBarView(
      controller: _dynamicsController.tabController,
      children: DynamicsTabType.values
          .map((e) => DynamicsTabPage(dynamicsType: e))
          .toList(),
    );

    switch (upPanelPosition) {
      case .top:
        child = Column(
          children: [
            upPanelPart(colorScheme, skin),
            Expanded(child: child),
          ],
        );
        actions = _createDynamicBtn(colorScheme, skin: skin);
      case .leftFixed:
        child = Row(
          children: [
            upPanelPart(colorScheme, skin),
            Expanded(child: child),
          ],
        );
        actions = _createDynamicBtn(colorScheme, skin: skin);
      case .rightFixed:
        child = Row(
          children: [
            Expanded(child: child),
            upPanelPart(colorScheme, skin),
          ],
        );
        actions = _createDynamicBtn(colorScheme, skin: skin);
      case .leftDrawer:
        drawer = upPanelPart(colorScheme, skin);
        actions = _createDynamicBtn(colorScheme, skin: skin);
        leading = const DrawerButton();
      case .rightDrawer:
        endDrawer = upPanelPart(colorScheme, skin);
        leading = _createDynamicBtn(colorScheme, isRight: false, skin: skin);
        actions = const EndDrawerButton();
    }

    final appBarRow = Row(
          children: [
            ?leading,
            Expanded(
              child: TabBar(
                dividerHeight: 0,
                isScrollable: true,
                tabAlignment: .start,
                dividerColor: Colors.transparent,
                labelColor: skin == null ? colorScheme.primary : skin.fg,
                indicatorColor: skin == null
                    ? colorScheme.primary
                    : skin.tailSelected,
                indicatorSize: skin == null ? null : TabBarIndicatorSize.label,
                indicator: skin == null
                    ? null
                    : UnderlineTabIndicator(
                        borderSide: BorderSide(
                          width: 3,
                          color: skin.tailSelected,
                        ),
                        insets: const EdgeInsets.symmetric(horizontal: 6),
                        borderRadius: const BorderRadius.all(
                          Radius.circular(2),
                        ),
                      ),
                controller: _dynamicsController.tabController,
                unselectedLabelColor: skin == null
                    ? colorScheme.onSurface
                    : skin.fg.withValues(alpha: 0.78),
                labelStyle: skin == null
                    ? (TabBarTheme.of(context).labelStyle?.copyWith(
                            fontSize: 13,
                          ) ??
                          const TextStyle(fontSize: 13))
                    : const TextStyle(fontSize: 13, fontWeight: .w600),
                tabs: DynamicsTabType.values
                    .map((e) => Tab(text: e.label))
                    .toList(),
                onTap: (index) {
                  if (!_dynamicsController.tabController.indexIsChanging) {
                    _dynamicsController.animateToTop();
                  }
                },
              ),
            ),
            actions,
          ],
        );
    final decoSkin = skin != null && showWideSkinDeco(context) ? skin : null;
    return Scaffold(
      primary: false,
      resizeToAvoidBottomInset: false,
      backgroundColor: Colors.transparent,
      appBar: PreferredSize(
        preferredSize: const .fromHeight(50),
        child: decoSkin == null
            ? appBarRow
            : Stack(
                children: [
                  appBarRow,
                  Positioned(
                    right: 58,
                    top: 10,
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: ThemeSkinRowOrnament(
                          skin: decoSkin,
                          iconPath: decoSkin.iconDynamic,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
      drawer: drawer,
      endDrawer: endDrawer,
      body: onBuild(child),
    );
  }
}
