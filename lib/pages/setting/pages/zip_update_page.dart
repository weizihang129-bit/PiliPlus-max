import 'dart:io' show Platform;

import 'package:PiliPlus/build_config.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/utils/desktop/window_controller.dart';
import 'package:PiliPlus/utils/windows/zip_drop_router.dart';
import 'package:PiliPlus/utils/windows/zip_update_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Windows 专属：设置 → 从压缩包更新
///
/// 路由 `/zipUpdate`，入口在「其它设置」的「检查更新」下方，仅 Windows 显示。
/// 拖入本项目发布的 Windows 压缩包（PiliPlus_max_<版本>_Windows_x64.zip）后：
/// 校验（zip 完整性 / 目录结构 / 签名清单与全量 SHA-256 / exe 版本必须高于当前版本）
/// → 解压准备（临时目录，不动现有程序）→ 应用更新（独立更新器在应用退出后
/// 备份旧目录、替换并拉起新版本，失败自动回滚）→ 重启。
/// 不修改 `%APPDATA%\PiliPlusBuild\piliplus` 下的配置与用户数据。
enum _UpdateStatus {
  idle('待处理'),
  verifying('校验中'),
  extracting('解压准备'),
  applying('更新中'),
  success('成功'),
  failed('失败');

  final String label;
  const _UpdateStatus(this.label);
}

class ZipUpdatePage extends StatefulWidget {
  const ZipUpdatePage({super.key});

  @override
  State<ZipUpdatePage> createState() => _ZipUpdatePageState();
}

class _ZipUpdatePageState extends State<ZipUpdatePage> {
  _UpdateStatus _status = _UpdateStatus.idle;
  String? _message;
  String? _fileName;
  ZipPackageInfo? _package;
  ZipStage? _stage;
  ZipCancelToken? _token;
  int _progressCurrent = 0;
  int _progressTotal = 0;
  int _failStep = 0;

  bool get _isBusy =>
      _status == _UpdateStatus.verifying ||
      _status == _UpdateStatus.extracting ||
      _status == _UpdateStatus.applying;

  @override
  void initState() {
    super.initState();
    if (Platform.isWindows) {
      ZipDropRouter.attachPage(_handleDropFiles);
      // 全局任意位置拖入时：由路由器带 zip 路径跳到本页并自动开始
      final args = Get.arguments;
      if (args is String && args.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _status == _UpdateStatus.idle) {
            _startUpdate(args);
          }
        });
      }
    }
  }

  @override
  void dispose() {
    if (Platform.isWindows) {
      ZipDropRouter.detachPage(_handleDropFiles);
    }
    if (_status == _UpdateStatus.verifying ||
        _status == _UpdateStatus.extracting) {
      _token?.cancel();
    } else if (_status != _UpdateStatus.applying) {
      ZipUpdateService.discardStage(_stage);
    }
    super.dispose();
  }

  Future<void> _handleDropFiles(List<String> paths) async {
    if (!mounted || paths.isEmpty) return;
    final zip = paths.firstWhere(
      (e) => e.toLowerCase().endsWith('.zip'),
      orElse: () => '',
    );
    if (zip.isEmpty) {
      SmartDialog.showToast(
        '请拖入 .zip 格式的 Windows 发布压缩包（PiliPlus_max_<版本>_Windows_x64.zip）',
      );
      return;
    }
    await _startUpdate(zip);
  }

  Future<void> _pickFile() async {
    if (_isBusy) return;
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['zip'],
        dialogTitle: '选择 Windows 发布压缩包',
      );
      if (!mounted || files.isEmpty) return;
      final path = files.first.path;
      if (path != null && path.isNotEmpty) {
        await _startUpdate(path);
      }
    } catch (e) {
      if (mounted) SmartDialog.showToast('选择文件失败：$e');
    }
  }

  void _cancel() {
    if (_status != _UpdateStatus.verifying &&
        _status != _UpdateStatus.extracting) {
      return;
    }
    _token?.cancel();
    setState(() => _message = '正在取消…');
  }

  Future<void> _startUpdate(String zipPath) async {
    if (_isBusy) {
      SmartDialog.showToast('正在${_status.label}，请等待本次处理结束或先取消');
      return;
    }
    final oldStage = _stage;
    _stage = null;
    ZipUpdateService.discardStage(oldStage);
    final token = ZipCancelToken();
    _token?.detach();
    _token = token;
    setState(() {
      _status = _UpdateStatus.verifying;
      _message = null;
      _fileName = zipPath.split(Platform.pathSeparator).last;
      _package = null;
      _progressCurrent = 0;
      _progressTotal = 0;
      _failStep = 0;
    });

    try {
      final info = await ZipUpdateService.verifyPackage(
        zipPath,
        cancelToken: token,
        onProgress: (cur, total) {
          if (!mounted || !identical(_token, token)) return;
          setState(() {
            _progressCurrent = cur;
            _progressTotal = total;
          });
        },
      );
      if (!mounted || token.cancelled) {
        _resetCancelled(token);
        return;
      }
      setState(() {
        _package = info;
        _status = _UpdateStatus.extracting;
        _progressCurrent = 0;
        _progressTotal = info.entryCount;
      });

      final ZipStage stage;
      try {
        stage = await ZipUpdateService.prepareStage(
          info,
          cancelToken: token,
          onProgress: (cur, total) {
            if (!mounted || !identical(_token, token)) return;
            setState(() {
              _progressCurrent = cur;
              _progressTotal = total;
            });
          },
        );
      } on ZipUpdateCancelled {
        _resetCancelled(token);
        return;
      } on ZipUpdateException catch (e) {
        _fail(token, e.message, step: 1);
        return;
      } catch (e) {
        _fail(token, '解压准备失败：$e', step: 1);
        return;
      }

      if (!mounted || token.cancelled) {
        ZipUpdateService.discardStage(stage);
        _resetCancelled(token);
        return;
      }
      _stage = stage;
      await _applyUpdate(stage);
    } on ZipUpdateCancelled {
      _resetCancelled(token);
    } on ZipUpdateException catch (e) {
      _fail(token, e.message, step: 0);
    } catch (e) {
      _fail(token, '校验失败：$e', step: 0);
    }
  }

  void _resetCancelled(ZipCancelToken token) {
    if (!mounted || !identical(_token, token)) return;
    setState(() {
      _status = _UpdateStatus.idle;
      _message = '已取消更新，未改动任何文件';
      _progressCurrent = 0;
      _progressTotal = 0;
    });
  }

  void _fail(ZipCancelToken token, String message, {required int step}) {
    if (!mounted || !identical(_token, token)) return;
    setState(() {
      _status = _UpdateStatus.failed;
      _message = message;
      _failStep = step;
    });
  }

  Future<void> _applyUpdate(ZipStage stage) async {
    setState(() {
      _status = _UpdateStatus.applying;
      _message = null;
    });
    // 留出一帧时间让界面进入「更新中」
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    try {
      await ZipUpdateService.launchUpdater(stage);
    } on ZipUpdateException catch (e) {
      _fail(_token!, e.message, step: 2);
      return;
    } catch (e) {
      _fail(_token!, '启动更新程序失败：$e', step: 2);
      return;
    }
    // 更新器已独立启动：正常收尾并退出当前进程，由更新器完成替换、拉起新版本
    await WindowController.instance.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    if (!Platform.isWindows) {
      return SimpleScaffold(
        appBar: AppBar(title: const Text('从压缩包更新')),
        body: const Center(child: Text('仅 Windows 版支持从压缩包更新')),
      );
    }
    return SimpleScaffold(
      appBar: AppBar(title: const Text('从压缩包更新')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          MediaQuery.viewPaddingOf(context).bottom + 24,
        ),
        children: [
          _buildVersionCard(colorScheme),
          const SizedBox(height: 12),
          _buildDropZone(colorScheme),
          const SizedBox(height: 12),
          _buildStatusCard(colorScheme),
          const SizedBox(height: 12),
          _buildNotes(colorScheme),
        ],
      ),
    );
  }

  Widget _buildVersionCard(ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(Icons.system_update_alt, size: 26, color: colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '当前版本',
                  style: TextStyle(fontSize: 12, color: colorScheme.outline),
                ),
                const SizedBox(height: 2),
                const Text(
                  'v${BuildConfig.versionName}',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '构建号',
                style: TextStyle(fontSize: 12, color: colorScheme.outline),
              ),
              const SizedBox(height: 2),
              Text(
                '${BuildConfig.versionCode}',
                style: TextStyle(fontSize: 13, color: colorScheme.outline),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDropZone(ColorScheme colorScheme) {
    final busy = _isBusy;
    final failed = _status == _UpdateStatus.failed;
    final borderColor = busy
        ? colorScheme.primary
        : failed
        ? colorScheme.error
        : colorScheme.outlineVariant;
    final icon = busy
        ? Icons.hourglass_top_rounded
        : failed
        ? Icons.error_outline_rounded
        : Icons.folder_zip_outlined;
    final title = busy
        ? '正在${_status.label}…'
        : failed
        ? '更新未完成，可重新拖入压缩包重试'
        : '把 Windows 发布压缩包拖到这里';
    final subtitle = busy
        ? '${_fileName ?? ''}\n请保持程序运行，不要关闭窗口'
        : '支持 PiliPlus_max_<版本>_Windows_x64.zip · 也可直接把 zip 拖到软件窗口任意位置，或点击下方按钮选择';
    return GestureDetector(
      onTap: busy ? null : _pickFile,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(18, 26, 18, 22),
        decoration: BoxDecoration(
          color: busy
              ? colorScheme.primaryContainer.withValues(alpha: .35)
              : colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor, width: 1.4),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              size: 46,
              color: busy ? colorScheme.primary : colorScheme.outline,
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.outline,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.tonalIcon(
              onPressed: busy ? null : _pickFile,
              icon: const Icon(Icons.file_open_outlined, size: 18),
              label: const Text('选择 zip 文件'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusCard(ColorScheme colorScheme) {
    final busy = _isBusy;
    final failed = _status == _UpdateStatus.failed;
    final ratio = _progressTotal > 0
        ? (_progressCurrent / _progressTotal).clamp(0.0, 1.0)
        : 0.0;
    final statusColor = switch (_status) {
      _UpdateStatus.failed => colorScheme.error,
      _UpdateStatus.success || _UpdateStatus.applying => colorScheme.primary,
      _UpdateStatus.verifying ||
      _UpdateStatus.extracting => colorScheme.primary,
      _UpdateStatus.idle => colorScheme.outline,
    };
    final statusText = switch (_status) {
      _UpdateStatus.idle => _message ?? '等待拖入 Windows 发布压缩包',
      _UpdateStatus.verifying =>
        '正在校验压缩包完整性、目录结构、签名清单与版本信息…${_progressTotal > 0 ? '（$_progressCurrent / $_progressTotal）' : ''}',
      _UpdateStatus.extracting =>
        '校验通过：v${_package?.versionName ?? ''}${_package == null ? '' : '（当前 v${BuildConfig.versionName}）'}，正在解压到临时目录…${_progressTotal > 0 ? '（$_progressCurrent / $_progressTotal）' : ''}',
      _UpdateStatus.applying => '正在应用更新：应用即将自动退出并完成替换、重启…',
      _UpdateStatus.success => '更新成功',
      _UpdateStatus.failed => '',
    };

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh.withValues(alpha: .75),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: statusColor,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '状态：${_status.label}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (_package != null)
                Text(
                  '${_package!.fileName}  v${_package!.versionName}',
                  style: TextStyle(fontSize: 12, color: colorScheme.outline),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _buildSteps(colorScheme),
          if (busy &&
              (_status == _UpdateStatus.verifying ||
                  _status == _UpdateStatus.extracting)) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: ratio, minHeight: 6),
            ),
          ],
          if (_status == _UpdateStatus.applying) ...[
            const SizedBox(height: 12),
            const ClipRRect(
              borderRadius: BorderRadius.all(Radius.circular(4)),
              child: LinearProgressIndicator(minHeight: 6),
            ),
          ],
          if (!failed && statusText.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              statusText,
              style: TextStyle(
                fontSize: 12.5,
                color: colorScheme.outline,
                height: 1.45,
              ),
            ),
          ],
          if (failed) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(
                color: colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 16,
                        color: colorScheme.onErrorContainer,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '无法更新（现有程序与文件未受影响）',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onErrorContainer,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _message ?? '未知原因',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: colorScheme.onErrorContainer,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_status == _UpdateStatus.verifying ||
              _status == _UpdateStatus.extracting) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: _cancel,
                icon: const Icon(Icons.close, size: 16),
                label: const Text('取消'),
              ),
            ),
          ],
          if (failed) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: _pickFile,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('重新选择文件'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSteps(ColorScheme colorScheme) {
    final active = switch (_status) {
      _UpdateStatus.idle => -1,
      _UpdateStatus.verifying => 0,
      _UpdateStatus.extracting => 1,
      _UpdateStatus.applying => 2,
      _UpdateStatus.success => 4,
      _UpdateStatus.failed => _failStep,
    };
    const labels = ['校验', '解压准备', '应用更新', '重启'];
    final failed = _status == _UpdateStatus.failed;
    return Row(
      children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: Column(
              children: [
                Icon(
                  failed && i == active
                      ? Icons.cancel_rounded
                      : i < active || _status == _UpdateStatus.success
                      ? Icons.check_circle_rounded
                      : i == active
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 18,
                  color: failed && i == active
                      ? colorScheme.error
                      : i <= active || _status == _UpdateStatus.success
                      ? colorScheme.primary
                      : colorScheme.outlineVariant,
                ),
                const SizedBox(height: 4),
                Text(
                  labels[i],
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: i == active ? FontWeight.w600 : null,
                    color: failed && i == active
                        ? colorScheme.error
                        : i <= active || _status == _UpdateStatus.success
                        ? colorScheme.primary
                        : colorScheme.outline,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildNotes(ColorScheme colorScheme) {
    const notes = [
      '直接拖到软件窗口任意位置即可自动进入并开始更新，无需先打开本页',
      '只接受带本项目签名清单的 Windows 发布包（PiliPlus_max_<版本>_Windows_x64.zip），包内版本必须高于当前版本且文件哈希一致',
      '未签名、被篡改、同版本、低版本、损坏包与无关压缩包都会被拒绝，现有程序与文件不受影响',
      '应用更新时程序会自动退出并重启；替换失败会自动恢复旧版本',
      '不会改动 %APPDATA%\\PiliPlusBuild\\piliplus 下的配置与用户数据',
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final n in notes)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Icon(
                      Icons.circle,
                      size: 5,
                      color: colorScheme.outline,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      n,
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.outline,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
