import 'dart:io';

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/floating_navigation_bar.dart';
import 'package:PiliPlus/common/widgets/flutter/pop_scope.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/main_layout.dart';
import 'package:PiliPlus/common/widgets/route_aware_mixin.dart';
import 'package:PiliPlus/common/widgets/theme_skin_bottom_bar.dart';
import 'package:PiliPlus/common/widgets/theme_skin_deco.dart';
import 'package:PiliPlus/common/widgets/theme_skin_header.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/models/theme_skin.dart';
import 'package:PiliPlus/pages/home/view.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/desktop/tray_controller.dart';
import 'package:PiliPlus/utils/desktop/window_controller.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/mobile_observer.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/theme_skin_utils.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nativeapi/nativeapi.dart' as nativeapi;

class MainApp extends StatefulWidget {
  const MainApp({super.key});

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends PopScopeState<MainApp>
    with RouteAware, RouteAwareMixin, WidgetsBindingObserver {
  final _mainController = Get.put(MainController());
  late EdgeInsets _padding;
  late ColorScheme _colorScheme;
  Brightness? _brightness;

  @override
  bool get initCanPop => false;

  @override
  void initState() {
    super.initState();
    addObserverMobile(this);
    if (Platform.isMacOS) {
      HardwareKeyboard.instance.addHandler(_handleKeyEvent);
    }
    if (PlatformUtils.isDesktop) {
      WindowController.instance.init();
      TrayController.instance.init();
    }
    if (!Platform.isMacOS) {
      PiliScheme.init();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _padding = MediaQuery.viewPaddingOf(context);
    _colorScheme = ColorScheme.of(context);
    final brightness = _colorScheme.brightness;
    NetworkImgLayer.reduce =
        NetworkImgLayer.reduceLuxColor != null && brightness.isDark;
    if (PlatformUtils.isDesktop) {
      if (_brightness != brightness) {
        _brightness = brightness;
        nativeapi.Application.instance.setBrightness(
          brightness == .dark ? .dark : .light,
        );
      }
    }
    if (!_mainController.useSideBar) {
      _mainController.useBottomNav = MediaQuery.isPortraitOf(context);
    }
  }

  @override
  void didPopNext() {
    addObserverMobile(this);
    _mainController
      ..checkUnreadDynamic()
      ..checkDefaultSearch(true)
      ..checkUnread(_mainController.useBottomNav);
    super.didPopNext();
  }

  @override
  void didPushNext() {
    removeObserverMobile(this);
    super.didPushNext();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _mainController
        ..checkUnreadDynamic()
        ..checkDefaultSearch(true)
        ..checkUnread(_mainController.useBottomNav);
    }
  }

  @override
  void dispose() {
    if (Platform.isMacOS) {
      HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    }
    if (PlatformUtils.isDesktop) {
      WindowController.instance.dispose();
      TrayController.instance.dispose();
    }
    removeObserverMobile(this);
    PiliScheme.listener?.cancel();
    GStorage.close();
    super.dispose();
  }

  bool _handleKeyEvent(KeyEvent event) {
    return event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.keyR &&
        HardwareKeyboard.instance.isMetaPressed &&
        _mainController.refreshRecommendations();
  }

  @pragma('vm:prefer-inline')
  static void _onBack() {
    if (Platform.isAndroid) {
      AndroidHelper.back();
    }
  }

  @override
  void onPopInvokedWithResult(bool didPop, Object? result) {
    if (_mainController.directExitOnBack) {
      _onBack();
    } else {
      if (_mainController.selectedIndex.value != 0) {
        _mainController
          ..setIndex(0)
          ..barOffset?.value = 0.0
          ..showBottomBar?.value = true
          ..setSearchBar();
      } else {
        _onBack();
      }
    }
  }

  Widget? get _bottomNav {
    Widget? bottomNav;
    if (_mainController.navigationBars.length > 1) {
      final skin = ThemeSkinUtils.current;
      if (skin != null) {
        // 主题装扮：插画底栏 + 取自插画的圆形图标
        bottomNav = ThemeSkinBottomBar(
          skin: skin,
          controller: _mainController,
        );
      } else if (_mainController.floatingNavBar) {
        bottomNav = Obx(
          () => FloatingNavigationBar(
            onDestinationSelected: _mainController.setIndex,
            selectedIndex: _mainController.selectedIndex.value,
            destinations: _mainController.navigationBars
                .map(
                  (e) => FloatingNavigationDestination(
                    label: e.label,
                    icon: _buildIcon(type: e),
                    selectedIcon: _buildIcon(type: e, selected: true),
                  ),
                )
                .toList(),
          ),
        );
      } else if (_mainController.enableMYBar) {
        bottomNav = Obx(
          () => NavigationBar(
            maintainBottomViewPadding: true,
            onDestinationSelected: _mainController.setIndex,
            selectedIndex: _mainController.selectedIndex.value,
            destinations: _mainController.navigationBars
                .map(
                  (e) => NavigationDestination(
                    label: e.label,
                    icon: _buildIcon(type: e),
                    selectedIcon: _buildIcon(type: e, selected: true),
                  ),
                )
                .toList(),
          ),
        );
      } else {
        bottomNav = Obx(
          () => BottomNavigationBar(
            currentIndex: _mainController.selectedIndex.value,
            onTap: _mainController.setIndex,
            iconSize: 16,
            selectedFontSize: 12,
            unselectedFontSize: 12,
            type: .fixed,
            items: _mainController.navigationBars
                .map(
                  (e) => BottomNavigationBarItem(
                    label: e.label,
                    icon: _buildIcon(type: e),
                    activeIcon: _buildIcon(type: e, selected: true),
                  ),
                )
                .toList(),
          ),
        );
      }

      if (_mainController.hideBottomBar) {
        if (_mainController.barOffset case final barOffset?) {
          return Obx(
            () => FractionalTranslation(
              translation: Offset(
                0.0,
                barOffset.value / Style.topBarHeight,
              ),
              child: bottomNav,
            ),
          );
        }
        if (_mainController.showBottomBar case final showBottomBar?) {
          return Obx(
            () => AnimatedSlide(
              curve: Curves.easeInOutCubicEmphasized,
              duration: const Duration(milliseconds: 500),
              offset: Offset(0, showBottomBar.value ? 0 : 1),
              child: bottomNav,
            ),
          );
        }
      }
    }

    return bottomNav;
  }

  /// 2.2.1.88：Windows 宽屏 + 侧栏布局 + 命中主题皮肤（侧栏皮肤化 / 留白装饰的生效条件）。
  bool get _isWinSkinSide =>
      Platform.isWindows &&
      ThemeSkinUtils.current != null &&
      !_mainController.useBottomNav;

  /// 2.2.1.88：侧栏底饰（S1）—— 原生空白（最后一项导航以下）里的无卡片融合插画。
  Widget _skinSideBar(ThemeSkin skin) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // 原生空白：内容高 − 头部区(4/9) − 导航块 198 − 12 → 110~196dp
        final contentH = constraints.maxHeight;
        final decoH = (contentH * 5 / 9 - 210).clamp(110.0, 196.0);
        return Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: ThemeSkinRailArt(skin: skin, height: decoH),
                ),
              ),
            ),
            _sideBar(),
          ],
        );
      },
    );
  }

  Widget _sideBar() {
    if (_mainController.navigationBars.length > 1) {
      if (MediaQuery.isTabletOf(context) && _mainController.optTabletNav) {
        return Padding(
          padding: const .only(top: 25),
          child: MediaQuery.removePadding(
            context: context,
            removeRight: true,
            child: Obx(() {
              final skin = _isWinSkinSide ? ThemeSkinUtils.current : null;
              final selected = _mainController.selectedIndex.value;
              final bars = _mainController.navigationBars;
              final radius = _mainController.hideSideBarLabel ? 12.0 : 16.0;
              return DrawerTheme(
                data: DrawerThemeData(
                  width:
                      (_mainController.hideSideBarLabel ? 80 : 130) +
                      _padding.left,
                ),
                child: NavigationDrawer(
                  /// apply `lib/scripts/navigation_drawer.patch`
                  flex: 5,
                  backgroundColor: Colors.transparent,
                  indicatorColor: skin == null
                      ? null
                      : _colorScheme.primaryContainer,
                  onDestinationSelected: _mainController.setIndex,
                  selectedIndex: selected,
                  header: Expanded(flex: 4, child: userAndSearchVertical()),
                  tilePadding: const .symmetric(vertical: 5, horizontal: 12),
                  indicatorShape: RoundedRectangleBorder(
                    borderRadius: .all(.circular(radius)),
                    side: skin == null
                        ? BorderSide.none
                        : BorderSide(
                            color: _colorScheme.primary.withValues(
                              alpha: 0.28,
                            ),
                          ),
                  ),
                  children: [
                    for (var i = 0; i < bars.length; i++)
                      NavigationDrawerDestination(
                        label: _mainController.hideSideBarLabel
                            ? Semantics(
                                label: bars[i].label,
                                child: const SizedBox.shrink(),
                              )
                            : Text(
                                bars[i].label,
                                style: skin == null
                                    ? null
                                    : TextStyle(
                                        fontSize: 13,
                                        height: 1.1,
                                        fontWeight: i == selected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: i == selected
                                            ? skin.tailOn
                                            : skin.tail,
                                      ),
                              ),
                        icon: _buildIcon(type: bars[i]),
                        selectedIcon: _buildIcon(
                          type: bars[i],
                          selected: true,
                        ),
                      ),
                  ],
                ),
              );
            }),
          ),
        );
      }
      return Obx(() {
        final skin = _isWinSkinSide ? ThemeSkinUtils.current : null;
        final selected = _mainController.selectedIndex.value;
        final bars = _mainController.navigationBars;
        return NavigationRail(
          groupAlignment: 0.5,
          labelType: _mainController.hideSideBarLabel ? .none : .selected,
          leading: userAndSearchVertical(),
          backgroundColor: Colors.transparent,
          indicatorColor: skin == null ? null : Colors.transparent,
          onDestinationSelected: _mainController.setIndex,
          selectedIndex: selected,
          destinations: [
            for (var i = 0; i < bars.length; i++)
              NavigationRailDestination(
                label: Text(
                  bars[i].label,
                  style: skin == null
                      ? null
                      : TextStyle(
                          fontSize: 12,
                          fontWeight: i == selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: i == selected ? skin.tailOn : skin.tail,
                        ),
                ),
                icon: _buildIcon(type: bars[i]),
                selectedIcon: _buildIcon(type: bars[i], selected: true),
              ),
          ],
        );
      });
    }
    return Container(
      width: 80,
      margin: .only(top: 12 + _padding.top, left: _padding.left),
      child: userAndSearchVertical(),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget child;
    if (_mainController.mainTabBarView) {
      child = TabBarView(
        controller: _mainController.controller,
        physics: const NeverScrollableScrollPhysics(),
        scrollDirection: _mainController.useBottomNav ? .horizontal : .vertical,
        children: _mainController.navigationBars.map((i) => i.page).toList(),
      );
    } else {
      child = PageView(
        controller: _mainController.controller,
        physics: const NeverScrollableScrollPhysics(),
        children: _mainController.navigationBars.map((i) => i.page).toList(),
      );
    }

    final skin = ThemeSkinUtils.current;
    final winSkin = Platform.isWindows && skin != null;
    Widget? sideBar;
    Widget? bottomNav;
    final EdgeInsets padding;
    if (_mainController.useBottomNav) {
      bottomNav = _bottomNav;
      if (bottomNav != null) {
        bottomNav = MediaQuery.removePadding(
          context: context,
          removeTop: true,
          child: bottomNav,
        );
      }
      padding = _padding.copyWith(bottom: 0);
    } else {
      sideBar = winSkin
          ? DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    _colorScheme.primaryContainer,
                    _colorScheme.surface,
                  ],
                  stops: const [0.0, 0.46],
                ),
                border: Border(
                  right: BorderSide(
                    color: _colorScheme.primary.withValues(alpha: 0.20),
                  ),
                ),
              ),
              child: _skinSideBar(skin),
            )
          : DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  right: BorderSide(
                    color: _colorScheme.outline.withValues(alpha: 0.06),
                  ),
                ),
              ),
              child: _sideBar(),
            );
      padding = .only(top: _padding.top, right: _padding.right);
    }

    Widget body = Padding(padding: padding, child: child);
    if (winSkin && !_mainController.useBottomNav) {
      // 2.2.1.88 Windows 宽屏主题装扮：右下/左下融合页脚插画（位于页面内容之下，
      // 只在各页原生底部留白 100/150dp 与卡片缝隙露出；不改任何布局）。
      final s = skin;
      body = Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: Obx(() {
                  final bars = _mainController.navigationBars;
                  final index = _mainController.selectedIndex.value;
                  final isMine =
                      index >= 0 &&
                      index < bars.length &&
                      bars[index] == NavigationBarType.mine;
                  return ThemeSkinFooterArt(
                    skin: s,
                    height: isMine ? 150 : 100,
                  );
                }),
              ),
            ),
          ),
          Positioned.fill(child: body),
        ],
      );
    }
    if (skin != null &&
        !_mainController.useSideBar &&
        MediaQuery.isPortraitOf(context)) {
      // 主题装扮：页头插画铺到状态栏后面，按当前选中页切换首页 / 动态 / 我的三种页头
      body = Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Obx(() {
              final bars = _mainController.navigationBars;
              final index = _mainController.selectedIndex.value;
              if (index < 0 || index >= bars.length) {
                return const SizedBox.shrink();
              }
              final variant = switch (bars[index]) {
                NavigationBarType.home => ThemeSkinHeaderVariant.home,
                NavigationBarType.dynamics => ThemeSkinHeaderVariant.dynamics,
                NavigationBarType.mine => ThemeSkinHeaderVariant.mine,
              };
              return IgnorePointer(
                child: ThemeSkinHeader(skin: skin, variant: variant),
              );
            }),
          ),
          Positioned.fill(child: body),
        ],
      );
    }

    child = Material(
      child: MainLayout(
        sideBar: sideBar,
        bottomNav: bottomNav,
        body: body,
      ),
    );

    if (PlatformUtils.isMobile) {
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarBrightness: _colorScheme.brightness,
          statusBarIconBrightness: _colorScheme.brightness.reverse,
          systemStatusBarContrastEnforced: false,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: _colorScheme.brightness.reverse,
        ),
        child: child,
      );
    }

    return child;
  }

  Widget _buildIcon({required NavigationBarType type, bool selected = false}) {
    final skin = _isWinSkinSide ? ThemeSkinUtils.current : null;
    final icon = skin != null
        ? ThemeSkinNavMedallion(
            skin: skin,
            iconPath: switch (type) {
              NavigationBarType.home => skin.iconMain,
              NavigationBarType.dynamics => skin.iconDynamic,
              NavigationBarType.mine => skin.iconMyself,
            },
            selected: selected,
          )
        : (selected ? type.selectIcon : type.icon);
    return type == .dynamics
        ? Obx(
            () {
              // 数字取「各 UP 未读条数之和」：点掉某个 UP 的头像后
              // 那一桶被删掉，徽标立刻减去该 UP 的条数，不用等周期重算
              final dynCount = _mainController.dynBadgeCount;
              return Badge(
                isLabelVisible: dynCount > 0,
                label: _mainController.dynamicBadgeMode == .number
                    ? Text(dynCount > 99 ? '99+' : dynCount.toString())
                    : null,
                // 纯红点也放大到 8dp，否则在侧边栏图标上几乎看不见
                smallSize: 8,
                padding: const .symmetric(horizontal: 6),
                child: icon,
              );
            },
          )
        : icon;
  }

  Widget userAndSearchVertical() {
    final skin = _isWinSkinSide ? ThemeSkinUtils.current : null;
    return Column(
      children: [
        userAvatar(colorScheme: _colorScheme, mainController: _mainController),
        const SizedBox(height: 8),
        msgBadge(_mainController),
        IconButton(
          tooltip: '搜索',
          style: skin == null
              ? null
              : IconButton.styleFrom(
                  backgroundColor: skin.cardColor,
                  foregroundColor: skin.tailSelected,
                  side: BorderSide(
                    color: skin.tailSelected.withValues(alpha: 0.55),
                    width: 1.2,
                  ),
                ),
          icon: const Icon(
            Icons.search_outlined,
            semanticLabel: '搜索',
          ),
          onPressed: () => Get.toNamed('/search'),
        ),
      ],
    );
  }
}
