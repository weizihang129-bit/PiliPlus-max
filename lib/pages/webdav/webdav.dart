import 'dart:convert';
import 'dart:math' show Random;
import 'dart:typed_data';

import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/common/widgets/pair.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/runtime_filter_reload.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart' show listEquals, visibleForTesting;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:webdav_client/webdav_client.dart' as webdav;

typedef _WebDavConfig = ({
  String uri,
  String username,
  String password,
  String directory,
});

class WebDav {
  _WebDavConfig? _clientConfig;
  webdav.Client? _client;

  WebDav._internal();
  static final WebDav _instance = WebDav._internal();
  factory WebDav() => _instance;

  _WebDavConfig _getConfig() {
    String directory = Pref.webdavDirectory;
    if (!directory.endsWith('/')) {
      directory += '/';
    }
    return (
      uri: Pref.webdavUri,
      username: Pref.webdavUsername,
      password: Pref.webdavPassword,
      directory: '$directory${Constants.appId}',
    );
  }

  Future<webdav.Client> _connect(
    _WebDavConfig config, {
    bool force = false,
  }) async {
    final cachedClient = _client;
    if (!force && cachedClient != null && _clientConfig == config) {
      return cachedClient;
    }

    final client =
        webdav.newClient(
            config.uri,
            user: config.username,
            password: config.password,
          )
          ..setHeaders({'accept-charset': 'utf-8'})
          ..setConnectTimeout(12000)
          ..setReceiveTimeout(12000)
          ..setSendTimeout(12000);

    await client.mkdirAll(config.directory);
    _clientConfig = config;
    _client = client;
    return client;
  }

  Future<Pair<bool, String?>> init() async {
    try {
      await _connect(_getConfig(), force: true);

      return Pair(first: true, second: null);
    } catch (e) {
      return Pair(first: false, second: e.toString());
    }
  }

  String _getFileName() {
    return 'piliplus_settings_${DeviceUtils.platformName}.json';
  }

  bool _backingUp = false;

  @visibleForTesting
  static Future<void> writeVerified(
    webdav.Client client,
    String path,
    Uint8List data,
  ) async {
    final nonce = Random.secure().nextInt(1 << 32);
    final temp = '$path.${DateTime.now().microsecondsSinceEpoch}.$nonce.tmp';
    var moved = false;
    try {
      await client.write(temp, data);
      if (!listEquals(await client.read(temp), data)) {
        throw StateError('备份临时文件校验失败');
      }
      // 库内 rename 会接受未解析的 207，并在 409 时递归重试。
      // 只请求一次服务器端替换，不支持 MOVE 时不回退为先删后写。
      final base = client.uri.replaceFirst(RegExp(r'/+$'), '');
      final target = path.replaceFirst(RegExp(r'^/+'), '');
      final result = await client.c.req<void>(
        client,
        'MOVE',
        temp,
        optionsHandler: (options) {
          options.headers!['destination'] = Uri.parse('$base/$target')
              .toString();
          options.headers!['overwrite'] = 'T';
        },
      );
      if (result.statusCode != 201 && result.statusCode != 204) {
        throw StateError('服务器未确认替换备份');
      }
      moved = true;
      if (!listEquals(await client.read(path), data)) {
        throw StateError('备份文件校验失败');
      }
    } finally {
      if (!moved) {
        try {
          await client.remove(temp);
        } catch (_) {
          // 仅清理本次临时文件，保留原始错误。
        }
      }
    }
  }

  Future<void> backup() async {
    if (_backingUp) {
      SmartDialog.showToast('备份正在进行中');
      return;
    }
    _backingUp = true;
    try {
      final config = _getConfig();
      final data = utf8.encode(GStorage.exportAllSettings());
      final client = await _connect(config);
      final path = '${config.directory}/${_getFileName()}';
      await writeVerified(client, path, data);
      SmartDialog.showToast('备份成功');
    } catch (_) {
      SmartDialog.showToast('备份未确认，请检查网络、远端文件及服务器 MOVE 支持');
    } finally {
      _backingUp = false;
    }
  }

  Future<void> restore() async {
    final config = _getConfig();
    final webdav.Client client;
    try {
      client = await _connect(config);
    } catch (e) {
      SmartDialog.showToast('恢复失败，请检查配置: $e');
      return;
    }
    try {
      final path = '${config.directory}/${_getFileName()}';
      final data = await client.read(path);
      await GStorage.importAllSettings(utf8.decode(data));
      RuntimeFilterReload.reloadAll();
      SmartDialog.showToast('恢复成功');
    } catch (e) {
      SmartDialog.showToast('恢复失败: $e');
    }
  }
}
