import 'dart:io';

import 'package:PiliPlus/build_config.dart';
import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/upstream_release.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

abstract final class Update {
  static const _dialogTag = 'upstreamRelease';
  static bool _checking = false;
  static bool _manualRequested = false;
  static String? _lastAutoNotified;

  /// Separate HTTPS client: do not send Bilibili credentials or use its
  /// shared HTTP/2 transport.
  static Dio _createClient() {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 10),
        headers: {
          'user-agent': 'PiliPlus-max',
          'accept': 'application/vnd.github+json',
        },
      ),
    );
    return dio
      ..httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () {
          final client = HttpClient();
          final port = int.tryParse(Pref.systemProxyPort);
          final host = Pref.systemProxyHost.trim();
          if (Pref.enableSystemProxy && host.isNotEmpty && port != null) {
            client.findProxy = (_) => 'PROXY $host:$port';
          }
          return client;
        },
      );
  }

  static String _failureReason(Object error) {
    if (error is DioException) {
      final status = error.response?.statusCode;
      if (status == 403 || status == 429) return 'GitHub 限流或拒绝访问（$status）';
      if (status != null) return 'HTTP $status';
      return switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.receiveTimeout ||
        DioExceptionType.sendTimeout => '连接超时',
        DioExceptionType.badCertificate => '证书验证失败',
        _ => '无法连接 GitHub',
      };
    }
    return '返回数据无法解析';
  }

  static Future<UpstreamRelease> _latestRelease() async {
    final client = _createClient();
    try {
      try {
        final response = await client.get<dynamic>(
          Api.latestApp,
          queryParameters: {'per_page': 20},
        );
        return UpstreamRelease.fromApi(response.data);
      } catch (apiError) {
        try {
          final response = await client.get<String>(
            '${Constants.sourceCodeUrl}/releases.atom',
            options: Options(
              responseType: ResponseType.plain,
              headers: {'accept': 'application/atom+xml'},
            ),
          );
          return UpstreamRelease.fromAtom(response.data ?? '');
        } catch (feedError) {
          throw _UpstreamCheckException(
            'API：${_failureReason(apiError)}；发布动态：${_failureReason(feedError)}',
          );
        }
      }
    } finally {
      client.close(force: true);
    }
  }

  /// Manual checks always display results. Startup checks respect autoUpdate.
  static Future<void> checkUpdate([bool isAuto = true]) async {
    if (!isAuto) _manualRequested = true;
    if (_checking) return;
    _checking = true;
    try {
      final release = await _latestRelease();
      final manual = _manualRequested;
      if (!release.hasNewerPrefixThan(BuildConfig.versionName)) {
        if (manual) SmartDialog.showToast('已是最新上游版本（${release.tag}）');
        return;
      }
      if (!manual && (!Pref.autoUpdate || _lastAutoNotified == release.tag)) {
        return;
      }
      _lastAutoNotified = release.tag;
      _showRelease(release, isAuto: !manual);
    } catch (error) {
      if (_manualRequested) {
        final reason = error is _UpstreamCheckException
            ? error.message
            : _failureReason(error);
        SmartDialog.showToast('检查更新失败：$reason');
      }
    } finally {
      _manualRequested = false;
      _checking = false;
    }
  }

  static void _showRelease(UpstreamRelease release, {required bool isAuto}) {
    SmartDialog.dismiss(tag: _dialogTag);
    SmartDialog.show(
      tag: _dialogTag,
      animationType: SmartAnimationType.centerFade_otherSlide,
      builder: (context) {
        final colorScheme = ColorScheme.of(context);
        return AlertDialog(
          title: const Text('上游原版有新版本'),
          content: SizedBox(
            height: 330,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(release.tag, style: const TextStyle(fontSize: 20)),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '⚠️ 这是上游原版 PiliPlus，不是 ${Constants.appName}',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onErrorContainer,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '当前改版 ${BuildConfig.versionName}，已纳入上游基线 '
                          '$integratedUpstreamTag。原版与改版不同，仅供查看更新说明。',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            color: colorScheme.onErrorContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(release.notes.isEmpty ? '暂无更新说明' : release.notes),
                  TextButton(
                    onPressed: () => PageUtils.launchURL(
                      '${Constants.sourceCodeUrl}/releases/tag/${Uri.encodeComponent(release.tag)}',
                    ),
                    child: Text(
                      '在浏览器查看原版发布页',
                      style: TextStyle(color: colorScheme.primary),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            if (isAuto)
              TextButton(
                onPressed: () {
                  SmartDialog.dismiss(tag: _dialogTag);
                  GStorage.setting.put(SettingBoxKey.autoUpdate, false);
                },
                child: Text(
                  '不再提醒',
                  style: TextStyle(color: colorScheme.outline),
                ),
              ),
            TextButton(
              onPressed: () => SmartDialog.dismiss(tag: _dialogTag),
              child: Text(
                '知道了',
                style: TextStyle(color: colorScheme.outline),
              ),
            ),
          ],
        );
      },
    );
  }
}

final class _UpstreamCheckException implements Exception {
  const _UpstreamCheckException(this.message);
  final String message;
}
