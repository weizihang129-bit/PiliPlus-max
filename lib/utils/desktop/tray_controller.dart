import 'dart:async' show unawaited;
import 'dart:io' show Platform;

import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/utils/desktop/window_controller.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/services.dart';
import 'package:tray_manager/tray_manager.dart' as tray_manager show Image;
import 'package:tray_manager/tray_manager.dart';

class TrayController {
  TrayController._();
  static TrayController get instance => _instance;
  static final TrayController _instance = TrayController._();

  /// Windows 托盘由 runner 原生实现（LoadImage 取 exe 内嵌的 IDI_APP_ICON），
  /// 避开 tray_manager/cnativeapi 经 GDI+ GetHICON 造成的圆角暗边。
  static const _windowsChannel = MethodChannel('piliplus/tray');
  bool _windowsTrayActive = false;

  TrayIcon? _trayIcon;
  tray_manager.Image? _icon;
  int? _trayListenerId;
  Menu? _trayMenu;
  final List<(MenuItem, int)> _trayMenuItems = <(MenuItem, int)>[];

  final bool showTrayIcon = Pref.showTrayIcon;

  void init() {
    if (!showTrayIcon) return;

    if (Platform.isWindows) {
      _initWindowsTray();
      return;
    }

    assert(_trayIcon == null);

    final trayIcon = TrayIcon.create();
    if (trayIcon == null) return;

    _trayIcon = trayIcon;
    _trayListenerId = trayIcon.addListener(_trayListener);
    _icon = ImageAsset.fromAsset(
      Platform.isWindows ? Assets.logoIco : Assets.logoLarge,
    );
    trayIcon
      ..icon = _icon
      ..setTooltip(Constants.appName);

    final trayMenu = Menu.create();
    if (trayMenu != null) {
      _trayMenu = trayMenu;
      _addTrayMenuItem(trayMenu, '显示窗口', WindowController.instance.show);
      trayMenu.addSeparator();
      _addTrayMenuItem(
        trayMenu,
        '退出 ${Constants.appName}',
        WindowController.instance.onClose,
      );
      trayIcon.setContextMenu(_trayMenu);
    }

    trayIcon.setVisible(true);

    // "KDE: Activate on a click, ContextMenu on a right click"。
    if (Platform.isLinux) {
      trayIcon.setContextMenuTrigger(.rightClicked);
    }
  }

  Future<void> _initWindowsTray() async {
    if (_windowsTrayActive) return;
    _windowsTrayActive = true;
    _windowsChannel.setMethodCallHandler(_onWindowsTrayCall);
    try {
      await _windowsChannel.invokeMethod('show', {
        'tooltip': Constants.appName,
        'showLabel': '显示窗口',
        'exitLabel': '退出 ${Constants.appName}',
      });
    } on MissingPluginException {
      // 无原生实现（如单元测试）时静默跳过。
      _windowsTrayActive = false;
      _windowsChannel.setMethodCallHandler(null);
    }
  }

  /// Windows 隐藏到托盘后首次弹一次气泡提示（每次运行只提示一次）。
  bool _hideTipShown = false;
  void showHideTip() {
    if (!Platform.isWindows || !_windowsTrayActive || _hideTipShown) return;
    _hideTipShown = true;
    unawaited(
      _windowsChannel.invokeMethod<void>('balloon', {
        'title': Constants.appName,
        'message': '${Constants.appName} 仍在后台运行，单击托盘图标恢复，右键可退出',
      }).catchError((_) {}),
    );
  }

  Future<void> _onWindowsTrayCall(MethodCall call) async {
    switch (call.method) {
      case 'click':
        WindowController.instance.toggleVisibility();
      case 'show':
        WindowController.instance.show();
      case 'exit':
        unawaited(WindowController.instance.onClose());
    }
  }

  void _addTrayMenuItem(Menu menu, String label, void Function() onTap) {
    final item = MenuItem.createWithLabelAndType(label, .normal);
    if (item == null) return;
    final id = item.addListener((MenuEvent event) {
      if (event is MenuItemClickedEvent) {
        onTap();
      }
    });
    _trayMenuItems.add((item, id));
    menu.addItem(item);
  }

  Future<void> _trayListener(TrayIconEvent event) async {
    switch (event) {
      case TrayIconClickedEvent():
        WindowController.instance.toggleVisibility();
      case TrayIconRightClickedEvent():
        _trayIcon!.openContextMenu();
      case TrayIconDoubleClickedEvent():
    }
  }

  void dispose() {
    if (Platform.isWindows) {
      if (!_windowsTrayActive) return;
      _windowsTrayActive = false;
      _windowsChannel.setMethodCallHandler(null);
      unawaited(
        _windowsChannel.invokeMethod<void>('destroy').catchError((_) {}),
      );
      return;
    }

    if (!showTrayIcon) return;

    for (final (item, id) in _trayMenuItems) {
      item
        ..removeListener(id)
        ..dispose();
    }
    _trayMenuItems.clear();

    _trayMenu?.dispose();
    _trayMenu = null;

    _icon?.dispose();
    _icon = null;

    _trayIcon
      ?..removeListener(_trayListenerId!)
      ..dispose();
    _trayIcon = null;
  }
}
