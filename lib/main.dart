import 'dart:io';

import 'package:PiliPlus/build_config.dart';
import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/common/widgets/back_detector.dart';
import 'package:PiliPlus/common/widgets/custom_toast.dart';
import 'package:PiliPlus/common/widgets/desktop/windows_title_bar.dart';
import 'package:PiliPlus/common/widgets/route_aware_mixin.dart';
import 'package:PiliPlus/common/widgets/scale_app.dart';
import 'package:PiliPlus/common/widgets/scroll_behavior.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/common/theme/theme_color_type.dart';
import 'package:PiliPlus/plugin/mini_player/view.dart';
import 'package:PiliPlus/plugin/mini_window/bootstrap.dart';
import 'package:PiliPlus/plugin/pl_player/utils/fullscreen.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/desktop_header.dart';
import 'package:PiliPlus/router/app_pages.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/services/logger.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/cache_manager.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/desktop/calc_window_position.dart';
import 'package:PiliPlus/utils/desktop/window_controller.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/extension/core_palettes_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/font_utils.dart';
import 'package:PiliPlus/utils/ios/pip_helper.dart';
import 'package:PiliPlus/utils/json_file_handler.dart';
import 'package:PiliPlus/utils/max_screen_size.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/request_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/theme_skin_utils.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:PiliPlus/utils/windows/startup_recovery.dart';
import 'package:PiliPlus/utils/windows/zip_drop_router.dart';
import 'package:PiliPlus/utils/windows/zip_update_service.dart';
import 'package:catcher_2/catcher_2.dart';
import 'package:collection/collection.dart';
import 'package:dynamic_color/dynamic_color.dart' show DynamicColorPlugin;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';
import 'package:window_manager/window_manager.dart';

WebViewEnvironment? webViewEnvironment;

EdgeInsets? tmpPadding;

Future<void> _initDownPath() async {
  if (PlatformUtils.isDesktop) {
    final customDownPath = Pref.downloadPath;
    if (customDownPath != null && customDownPath.isNotEmpty) {
      try {
        final dir = Directory(customDownPath);
        if (!dir.existsSync()) {
          await dir.create(recursive: true);
        }
        downloadPath = customDownPath;
      } catch (e) {
        downloadPath = defDownloadPath;
        await GStorage.setting.delete(SettingBoxKey.downloadPath);
        if (kDebugMode) {
          debugPrint('download path error: $e');
        }
      }
    } else {
      downloadPath = defDownloadPath;
    }
  } else if (Platform.isAndroid) {
    final externalStorageDirPath = (await getExternalStorageDirectory())?.path;
    downloadPath = externalStorageDirPath != null
        ? path.join(externalStorageDirPath, PathUtils.downloadDir)
        : defDownloadPath;
  } else {
    downloadPath = defDownloadPath;
  }
}

Future<void> _initTmpPath() async {
  tmpDirPath = (await getTemporaryDirectory()).path;
}

Future<void> _initAppPath() async {
  // 改名为 PiliPlus max 后 VERSIONINFO 的 ProductName 变了，
  // path_provider 会据此拼出新的数据目录；这里固定沿用改名前的路径，
  // 保证升级后登录态和本地设置都还在。
  if (Platform.isWindows) {
    try {
      final appData = Platform.environment['APPDATA'];
      if (appData != null && appData.isNotEmpty) {
        final dir = Directory('$appData\\PiliPlusBuild\\piliplus');
        if (!dir.existsSync()) dir.createSync(recursive: true);
        appSupportDirPath = dir.path;
        return;
      }
    } catch (e) {
      // 漫游目录只读、企业策略限制等场景：回落系统默认目录，
      // 宁可让用户重新登录，也不能启动即崩。
      if (kDebugMode) debugPrint('固定数据目录不可用，回落默认目录: $e');
    }
  }
  appSupportDirPath = (await getApplicationSupportDirectory()).path;
}

void main() async {
  ScaledWidgetsFlutterBinding.ensureInitialized();
  try {
    await _startApp();
  } on StartupAborted {
    // 用户在数据锁冲突弹窗里选择退出 / 唤醒旧窗口：不弹错误框直接结束。
    DeviceUtils.exitApp();
  } catch (e, s) {
    // 启动链总兜底：任何抛出（含 runApp 之前）都写日志、弹原生错误框并真正退出，
    // 杜绝「没窗口没托盘却占着数据锁」的僵尸进程。
    await _onStartupFailure(e, s);
  }
}

Future<void> _onStartupFailure(Object error, StackTrace stack) async {
  final logPath = StartupRecovery.writeLog('fatal-startup', error, stack);
  if (Platform.isWindows) {
    StartupRecovery.showFatalError(error, logPath: logPath);
  }
  DeviceUtils.exitApp();
}

Future<void> _startApp() async {
  MediaKit.ensureInitialized();
  if (Platform.isWindows) {
    // 窗口任意位置拖入发布 zip 即可自动开始更新
    ZipDropRouter.init();
  }
  await _initAppPath();
  for (var attempt = 0; ; attempt++) {
    try {
      await GStorage.init();
      break;
    } catch (e) {
      if (!Platform.isWindows ||
          !StartupRecovery.isLockError(e) ||
          attempt >= 3) {
        rethrow;
      }
      if (kDebugMode) {
        debugPrint('GStorage init conflict (attempt $attempt): $e');
      }
      final retry = await StartupRecovery.resolveStorageConflict(
        e,
        attempt: attempt,
      );
      if (!retry) throw const StartupAborted('storage conflict');
    }
  }
  ScaledWidgetsFlutterBinding.instance.scaleFactor = Pref.uiScale;
  await Future.wait([
    _initDownPath(),
    _initTmpPath(),
    CacheManager.ensureInitialized(),
    ?FontUtils.init(),
    ThemeSkinUtils.init(),
  ]);
  Get
    ..lazyPut(AccountService.new)
    ..lazyPut(DownloadService.new);
  HttpOverrides.global = _CustomHttpOverrides();

  if (PlatformUtils.isMobile) {
    if (Platform.isAndroid) MaxScreenSize.init();
    await Future.wait([
      if (Pref.horizontalScreen) ?fullMode() else ?portraitUpMode(),
      setupServiceLocator(),
      if (Platform.isIOS) IOSPipHelper.init(),
    ]);
  } else if (Platform.isWindows) {
    if (await WebViewEnvironment.getAvailableVersion() != null) {
      webViewEnvironment = await WebViewEnvironment.create(
        settings: WebViewEnvironmentSettings(
          userDataFolder: path.join(appSupportDirPath, 'flutter_inappwebview'),
        ),
      );
    }
  } else if (Platform.isMacOS || Platform.isLinux) {
    await setupServiceLocator();
  }

  Request();
  Request.setCookie();
  RequestUtils.syncHistoryStatus();

  SmartDialog.config.toast = SmartConfigToast(displayType: .onlyRefresh);

  FocusManager.instance.addEarlyKeyEventHandler(_onKeyEvent);

  if (PlatformUtils.isMobile) {
    SystemChrome.setEnabledSystemUIMode(.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        statusBarColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      ),
    );
    if (Platform.isAndroid) {
      FlutterDisplayMode.supported.then((mode) {
        final String? storageDisplay = GStorage.setting.get(
          SettingBoxKey.displayMode,
        );
        DisplayMode? displayMode;
        if (storageDisplay != null) {
          displayMode = mode.firstWhereOrNull(
            (e) => e.toString() == storageDisplay,
          );
        }
        FlutterDisplayMode.setPreferredMode(displayMode ?? DisplayMode.auto);
      });
    } else {
      ScreenBrightnessPlatform.instance.setAutoReset(false);
    }
  }

  if (Pref.dynamicColor) {
    await MyApp.initPlatformState();
  }

  if (Pref.enableLog) {
    // 异常捕获 logo记录
    final customParameters = {
      'Build Time': DateFormatUtils.format(
        BuildConfig.buildTime,
        format: DateFormatUtils.longFormatDs,
      ),
      'Commit Hash': BuildConfig.commitHash,
      'MPV Api Version':
          '${NativePlayer.apiVersion >> 16}.${NativePlayer.apiVersion & 0xFFFF}',
    };
    final fileHandler = await JsonFileHandler.init();

    Catcher2(
      [?fileHandler, const ConsoleHandler()],
      const MyApp(),
      logger: logger,
      customParameters: customParameters,
    );
  } else {
    runApp(const MyApp());
  }

  if (Platform.isWindows) {
    _handleZipUpdateResult();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ZipUpdateService.cleanupStale().ignore();
    });
  }

  if (PlatformUtils.isDesktop) {
    final window = WindowManager.instance.getCurrent();
    if (window != null) {
      final showTitleBar = Pref.showWindowTitleBar;
      // macOS 隐藏标题栏时改用 contentUnderTitleBar，保持窗口可拖动
      final useContentUnderTitleBar = Platform.isMacOS && !showTitleBar;
      // Windows：原生标题栏一律隐藏，由自绘 WindowsTitleBar 接管（见标题栏宿主）；
      // 关闭「显示窗口标题栏」时即完全无标题栏。
      final isWindows = Platform.isWindows;
      window
        ..titleBarStyle = isWindows
            ? .hidden
            : (useContentUnderTitleBar || showTitleBar ? .normal : .hidden)
        ..isWindowControlButtonsVisible = true
        ..bounds = calcWindowBounds()
        ..minimumSize = DeviceUtils.desktopMinSize
        ..isVisibleInTaskbar = true
        ..title = Constants.appName;
      if (useContentUnderTitleBar) window.setContentUnderTitleBar(true);
      if (Pref.isWindowMaximized) window.maximize();
      void show([_]) => window
        ..focus()
        ..show();
      switch (WidgetsBinding.instance.schedulerPhase) {
        case .idle || .postFrameCallbacks:
          WidgetsBinding.instance.scheduleFrameCallback(show);
        case .transientCallbacks || .midFrameMicrotasks || .persistentCallbacks:
          WidgetsBinding.instance.addPostFrameCallback(show);
      }
    }
  }
}

KeyEventResult _onKeyEvent(KeyEvent event) {
  if (event is KeyDownEvent && event.logicalKey == .escape) {
    _onBack();
    return .handled;
  }
  return .ignored;
}

void _onBack() {
  if (SmartDialog.checkExist()) {
    SmartDialog.dismiss();
    return;
  }

  final route = Get.routing.route;
  if (route is GetPageRoute) {
    if (route.popDisposition == .doNotPop) {
      route.onPopInvokedWithResult(false, null);
      return;
    }
  }

  final navigator = Get.key.currentState!;
  if (navigator.canPop()) {
    navigator.pop();
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  static ColorScheme? _light, _dark;

  static (ThemeData, ThemeData) getAllTheme() {
    final dynamicColor = _light != null && _dark != null && Pref.dynamicColor;

    final ColorScheme lightScheme, darkScheme;
    if (dynamicColor) {
      lightScheme = _light!;
      darkScheme = _dark!;
    } else {
      final customColor = Pref.customColor;
      final brandColor =
          colorThemeTypes.elementAtOrNull(customColor)?.color ??
          Color(customColor);
      final variant = Pref.schemeVariant;

      lightScheme = brandColor.asColorSchemeSeed(variant, .light);
      darkScheme = brandColor.asColorSchemeSeed(variant, .dark);
    }

    final light = ThemeUtils.getThemeData(
      colorScheme: lightScheme,
      isDynamic: dynamicColor,
    );
    final dark = ThemeUtils.getThemeData(
      isDark: true,
      colorScheme: darkScheme,
      isDynamic: dynamicColor,
    );
    // 主题装扮：命中皮肤时整套换成皮肤色板（每套皮肤同时含浅 / 深两种形态：
    // 浅色槽取该皮肤的 light 形态，深色槽取 dark 形态；深浅切换仍由「外观 → 主题模式」决定）
    final lightSkin = ThemeSkinUtils.forBrightness(Brightness.light);
    final darkSkin = ThemeSkinUtils.forBrightness(Brightness.dark);
    return (
      ThemeUtils.lightTheme = lightSkin == null
          ? light
          : ThemeUtils.getThemeData(
              colorScheme: lightSkin.colorScheme,
              isDynamic: false,
            ),
      ThemeUtils.darkTheme = darkSkin == null
          ? dark
          : ThemeUtils.getThemeData(
              colorScheme: darkSkin.colorScheme,
              isDynamic: false,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final (light, dark) = getAllTheme();
    return GetMaterialApp(
      title: Constants.appName,
      theme: light,
      darkTheme: dark,
      themeMode: ThemeUtils.themeMode = Pref.themeMode,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      locale: const Locale("zh", "CN"),
      fallbackLocale: const Locale("zh", "CN"),
      supportedLocales: const [Locale("zh", "CN"), Locale("en", "US")],
      initialRoute: '/',
      getPages: Routes.getPages,
      defaultTransition: Pref.pageTransition,
      builder: FlutterSmartDialog.init(
        toastBuilder: CustomToast.new,
        loadingBuilder: LoadingWidget.new,
        notifyStyle: const FlutterSmartNotifyStyle(
          warningBuilder: NotifyWarning.new,
        ),
        builder: _builder,
      ),
      navigatorObservers: [
        routeObserver,
        FlutterSmartDialog.observer,
        if (Platform.isWindows) titleBarRouteObserver,
      ],
      scrollBehavior: PlatformUtils.isDesktop
          ? const CustomScrollBehavior()
          : null,
    );
  }

  static Widget _builder(BuildContext context, Widget? child) {
    final uiScale = Pref.uiScale;
    final mediaQuery = MediaQuery.of(context);
    final textScaler = TextScaler.linear(Pref.defaultTextScale);
    if (uiScale != 1.0) {
      child = MediaQuery(
        data: mediaQuery.copyWith(
          textScaler: textScaler,
          size: mediaQuery.size / uiScale,
          padding: tmpPadding ?? mediaQuery.padding / uiScale,
          viewInsets: mediaQuery.viewInsets / uiScale,
          viewPadding: tmpPadding ?? mediaQuery.viewPadding / uiScale,
          devicePixelRatio: mediaQuery.devicePixelRatio * uiScale,
        ),
        child: child!,
      );
    } else {
      child = MediaQuery(
        data: mediaQuery.copyWith(
          textScaler: textScaler,
          padding: tmpPadding,
          viewPadding: tmpPadding,
        ),
        child: child!,
      );
      if (PlatformUtils.isDesktop && !Platform.isMacOS && !Pref.showWindowTitleBar) {
        child = DesktopHeader(
          headerHeight: kToolbarHeight,
          onPanStart: () => WindowController.instance.window?.startDragging(),
          child: child,
        );
      }
    }
    final content = MiniWindowBootstrap(
      child: Stack(
        fit: StackFit.expand,
        children: [
          child,
          const MiniPlayerHost(),
        ],
      ),
    );
    if (PlatformUtils.isDesktop) {
      Widget result = BackDetector(
        onBack: _onBack,
        child: content,
      );
      if (Platform.isWindows && Pref.showWindowTitleBar) {
        // Windows 自绘标题栏：挂在应用根内容上方（位于 UI 缩放之外，不随缩放变形）。
        result = WindowsTitleBarHost(
          onBack: _onBack,
          child: result,
        );
      }
      return result;
    }
    return content;
  }

  /// from [DynamicColorBuilderState.initPlatformState]
  static Future<bool> initPlatformState() async {
    if (_light != null || _dark != null) return true;
    // Platform messages may fail, so we use a try/catch PlatformException.
    try {
      final colors = await DynamicColorPlugin.channel.invokeMethod(
        DynamicColorPlugin.methodName,
      );

      if (colors != null) {
        final corePalettes = CorePalettesExt.fromList(colors.toList());
        if (kDebugMode) {
          debugPrint('dynamic_color: Core palette detected.');
        }
        _light = corePalettes.toColorScheme();
        _dark = corePalettes.toColorScheme(brightness: Brightness.dark);
        return true;
      }
    } on PlatformException {
      if (kDebugMode) {
        debugPrint('dynamic_color: Failed to obtain core palette.');
      }
    }

    try {
      final Color? accentColor = await DynamicColorPlugin.getAccentColor();

      if (accentColor != null) {
        if (kDebugMode) {
          debugPrint('dynamic_color: Accent color detected.');
        }
        final variant = Pref.schemeVariant;
        _light = accentColor.asColorSchemeSeed(variant, .light);
        _dark = accentColor.asColorSchemeSeed(variant, .dark);
        return true;
      }
    } on PlatformException {
      if (kDebugMode) {
        debugPrint('dynamic_color: Failed to obtain accent color.');
      }
    }
    if (kDebugMode) {
      debugPrint('dynamic_color: Dynamic color not detected on this device.');
    }
    GStorage.setting.put(SettingBoxKey.dynamicColor, false);
    return false;
  }
}

class _CustomHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    // ..maxConnectionsPerHost = 32
    /// The default value is 15 seconds.
    //   ..idleTimeout = const Duration(seconds: 15);
    if (kDebugMode || Pref.badCertificateCallback) {
      client.badCertificateCallback = (cert, host, port) => true;
    }
    return client;
  }
}

/// 从压缩包更新后的首次启动：消费更新器回执并提示用户（成功弹窗 / 失败原因）
///
/// 更新器在应用退出后完成备份、替换、拉起新版本，并写入 result.json；
/// 这里读取后立即删除，避免重复提示（超过 1 小时的回执视为过期直接忽略）。
Future<void> _handleZipUpdateResult() async {
  await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
  await ZipUpdateService.confirmFirstFrame();
  final result = await ZipUpdateService.consumeLastResult();
  if (result == null) return;
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  if (result.time > 0 && now - result.time > 3600) return;
  await Future<void>.delayed(const Duration(milliseconds: 1500));
  if (result.success) {
    if (result.toVersion != BuildConfig.versionName) return;
    SmartDialog.show(
      animationType: SmartAnimationType.centerFade_otherSlide,
      builder: (context) {
        final colorScheme = ColorScheme.of(context);
        return AlertDialog(
          title: const Text('从压缩包更新成功'),
          content: Text(
            '已从 v${result.fromVersion ?? '旧版本'} 更新到 v${result.toVersion ?? BuildConfig.versionName}。\n配置与用户数据保持不变。',
            style: const TextStyle(fontSize: 14, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: SmartDialog.dismiss,
              child: Text('好的', style: TextStyle(color: colorScheme.primary)),
            ),
          ],
        );
      },
    );
  } else {
    final unconfirmed = result.stage == 'unconfirmed';
    SmartDialog.show(
      animationType: SmartAnimationType.centerFade_otherSlide,
      builder: (context) {
        final colorScheme = ColorScheme.of(context);
        final detail = result.message.trim();
        final rollbackFailed =
            result.stage == 'rollback' || detail.contains('回滚失败');
        final text = unconfirmed
            ? '$detail\n\n请先检查当前版本能否正常使用，确认之前请保留备份。'
            : detail.isEmpty
            ? (rollbackFailed
                  ? '更新失败且自动回滚未完成，请查看更新日志并手动恢复程序文件；用户数据未受影响。'
                  : '更新未完成，已恢复旧版本。')
            : rollbackFailed
            ? '$detail\n\n自动回滚未完成，请按上方备份目录手动恢复程序文件；用户数据目录未改动。'
            : '$detail\n\n当前仍为 v${BuildConfig.versionName}，原程序与用户数据未受影响。';
        return AlertDialog(
          title: Text(unconfirmed ? '更新启动待确认' : '从压缩包更新失败'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                text,
                style: const TextStyle(fontSize: 14, height: 1.5),
              ),
              const SizedBox(height: 8),
              Text(
                '更新日志：%TEMP%\\PiliPlusUpdater\\update.log',
                style: TextStyle(fontSize: 11.5, color: colorScheme.outline),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: SmartDialog.dismiss,
              child: Text(
                '知道了',
                style: TextStyle(color: colorScheme.primary),
              ),
            ),
          ],
        );
      },
    );
  }
}
