import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:PiliPlus/build_config.dart';
import 'package:PiliPlus/utils/windows/update_manifest.dart';
import 'package:PiliPlus/utils/windows/updater_script.dart';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

/// 发布包固定布局：顶层目录 PiliPlus_max/，可执行文件 PiliPlus max.exe
const String _kRootDirName = 'PiliPlus_max';
const String _kExeName = 'PiliPlus max.exe';
const String _kProductName = 'PiliPlus max';
const int _kBaseVersionCode = 2026120700;
const int _kMaxEntries = 6000;
const int _kMaxTotalBytes = 2 * 1024 * 1024 * 1024; // 2GB，防 zip 炸弹
const String _kResultFileName = 'result.json';
const String _kPendingFileName = 'pending.json';

final RegExp _kDriveRegExp = RegExp(r'^[A-Za-z]:');

/// 压缩包/更新流程中面向用户的错误（message 可直接展示）
class ZipUpdateException implements Exception {
  final String message;
  const ZipUpdateException(this.message);

  @override
  String toString() => message;
}

/// 用户主动取消
class ZipUpdateCancelled implements Exception {
  const ZipUpdateCancelled();
}

/// 内部取消信号（跨 isolate）
class _ZipCancelledException implements Exception {
  const _ZipCancelledException();
}

/// 取消令牌：页面点「取消」或离开页面时触发
class ZipCancelToken {
  bool _cancelled = false;
  void Function()? _onCancel;

  bool get cancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _onCancel?.call();
  }

  void attach(void Function() callback) {
    _onCancel = callback;
    if (_cancelled) callback();
  }

  void detach() {
    _onCancel = null;
  }
}

/// 校验通过的发布包信息
class ZipPackageInfo {
  final String zipPath;
  final String fileName;
  final int zipSize;
  final int entryCount;
  final int totalBytes;
  final String versionName;
  final int versionCode;
  final String exeSha256;

  const ZipPackageInfo({
    required this.zipPath,
    required this.fileName,
    required this.zipSize,
    required this.entryCount,
    required this.totalBytes,
    required this.versionName,
    required this.versionCode,
    required this.exeSha256,
  });

  String get zipSizeText => '${(zipSize / 1024 / 1024).toStringAsFixed(1)} MB';
  String get unpackedSizeText =>
      '${(totalBytes / 1024 / 1024).toStringAsFixed(1)} MB';
}

/// 已解压到临时目录的待替换版本
class ZipStage {
  final ZipPackageInfo info;
  final String stageRoot;
  final String stageNewDir;
  final int fileCount;

  const ZipStage({
    required this.info,
    required this.stageRoot,
    required this.stageNewDir,
    required this.fileCount,
  });
}

/// 更新器回执（result.json）
class ZipUpdateResult {
  final bool success;
  final String stage;
  final String message;
  final String? fromVersion;
  final String? toVersion;
  final int time;

  const ZipUpdateResult({
    required this.success,
    required this.stage,
    required this.message,
    this.fromVersion,
    this.toVersion,
    this.time = 0,
  });
}

class _WorkerSpawn {
  final _ZipWorkerRequest request;
  final SendPort reply;

  const _WorkerSpawn(this.request, this.reply);
}

class _ZipWorkerRequest {
  final String action; // 'verify' | 'extract'
  final String zipPath;
  final String? stageNewDir;
  final int currentVersionCode;
  final String currentVersionName;

  const _ZipWorkerRequest({
    required this.action,
    required this.zipPath,
    this.stageNewDir,
    this.currentVersionCode = 0,
    this.currentVersionName = '',
  });
}

class _ZipLayout {
  final List<ArchiveFile> files;
  final int totalBytes;
  final ArchiveFile exe;
  final ArchiveFile manifest;
  final ArchiveFile manifestSig;

  const _ZipLayout(
    this.files,
    this.totalBytes,
    this.exe,
    this.manifest,
    this.manifestSig,
  );
}

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) {
    value = data;
  }

  @override
  void close() {}
}

class _CappedBytesSink implements Sink<List<int>> {
  final int maxBytes;
  final _builder = BytesBuilder(copy: false);

  _CappedBytesSink(this.maxBytes);

  @override
  void add(List<int> data) {
    if (_builder.length + data.length > maxBytes) {
      throw const ZipUpdateException('压缩包内签名文件大小异常，已拒绝');
    }
    _builder.add(data);
  }

  @override
  void close() {}

  Uint8List takeBytes() => _builder.takeBytes();
}

abstract final class ZipUpdateService {
  static String get currentVersionName => BuildConfig.versionName;
  static int get currentVersionCode => BuildConfig.versionCode;

  /// 当前正在运行的可执行文件与安装目录
  static String get exePath => Platform.resolvedExecutable;
  static String get installDir => p.dirname(exePath);

  static Directory get _updaterTempDir =>
      Directory(p.join(Directory.systemTemp.path, 'PiliPlusUpdater'));

  /// 校验压缩包：zip 完整性、目录结构、RSA-SHA256 签名清单、全量 SHA-256、exe 版本。
  /// 校验过程只读压缩包，不改动任何程序文件。
  static Future<ZipPackageInfo> verifyPackage(
    String zipPath, {
    void Function(int current, int total)? onProgress,
    ZipCancelToken? cancelToken,
    int? currentVersionCodeOverride,
    String? currentVersionNameOverride,
    bool checkPowerShell = true,
  }) async {
    if (!zipPath.toLowerCase().endsWith('.zip')) {
      throw const ZipUpdateException(
        '只支持 .zip 压缩包（请选择 PiliPlus_max_<版本>_Windows_x64.zip）',
      );
    }
    final type = FileSystemEntity.typeSync(zipPath);
    if (type == FileSystemEntityType.notFound) {
      throw const ZipUpdateException('找不到压缩包文件，可能已被移动或删除');
    }
    if (type == FileSystemEntityType.directory) {
      throw const ZipUpdateException('请选择 .zip 压缩包文件，而不是文件夹');
    }
    if (checkPowerShell) {
      await _ensurePowerShell();
    }
    final res = await _runWorker(
      _ZipWorkerRequest(
        action: 'verify',
        zipPath: zipPath,
        currentVersionCode:
            currentVersionCodeOverride ?? BuildConfig.versionCode,
        currentVersionName:
            currentVersionNameOverride ?? BuildConfig.versionName,
      ),
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
    _throwIfFailed(res);
    return ZipPackageInfo(
      zipPath: zipPath,
      fileName: p.basename(zipPath),
      zipSize: res['zipSize'] as int? ?? 0,
      entryCount: res['entryCount'] as int? ?? 0,
      totalBytes: res['totalBytes'] as int? ?? 0,
      versionName: res['versionName'] as String? ?? '',
      versionCode: res['versionCode'] as int? ?? 0,
      exeSha256: res['exeSha256'] as String? ?? '',
    );
  }

  /// 解压到安装目录同卷的临时目录（`<安装目录父级>\.piliplus_update_<ts>\new\PiliPlus_max`）。
  /// 解压前做写权限/磁盘空间预检；任何失败或取消都会清掉临时目录，不动现有程序。
  static Future<ZipStage> prepareStage(
    ZipPackageInfo info, {
    void Function(int current, int total)? onProgress,
    ZipCancelToken? cancelToken,
    String? installDirOverride,
    String? stageRootOverride,
  }) async {
    final install = installDirOverride ?? installDir;
    final parent = p.dirname(install);
    final ts = DateTime.now().millisecondsSinceEpoch;
    final stageRoot =
        stageRootOverride ?? p.join(parent, '.piliplus_update_$ts');

    // 写权限预检：在安装目录父级建/删临时探针目录
    final probeParent = Directory(p.dirname(stageRoot));
    try {
      if (!probeParent.existsSync()) {
        probeParent.createSync(recursive: true);
      }
      Directory(p.join(probeParent.path, '.piliplus_probe_$ts'))
        ..createSync()
        ..deleteSync();
    } catch (e) {
      throw ZipUpdateException(
        '当前安装目录没有写入权限，无法自动更新（请把程序移到可写目录，或以管理员身份运行后重试）：${_describeError(e)}',
      );
    }

    // 磁盘空间预检：解压体积 × 1.15 + 64MB 余量
    final free = _freeDiskBytes(p.dirname(stageRoot));
    final required = (info.totalBytes * 1.15).ceil() + 64 * 1024 * 1024;
    if (free != null && free < required) {
      throw ZipUpdateException(
        '磁盘空间不足：解压需要约 ${_fmtMb(required)}，当前可用 ${_fmtMb(free)}，已取消更新',
      );
    }

    final stageNewDir = p.join(stageRoot, 'new', _kRootDirName);
    final stageRootDir = Directory(stageRoot);
    final res = await _runWorker(
      _ZipWorkerRequest(
        action: 'extract',
        zipPath: info.zipPath,
        stageNewDir: stageNewDir,
      ),
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
    try {
      _throwIfFailed(res);
    } catch (_) {
      try {
        if (stageRootDir.existsSync()) stageRootDir.deleteSync(recursive: true);
      } catch (_) {}
      rethrow;
    }

    final fileCount = res['fileCount'] as int? ?? 0;
    final stage = ZipStage(
      info: info,
      stageRoot: stageRoot,
      stageNewDir: stageNewDir,
      fileCount: fileCount,
    );
    try {
      File(p.join(stageRoot, 'manifest.json')).writeAsStringSync(
        jsonEncode({
          'fromVersion': BuildConfig.versionName,
          'fromVersionCode': BuildConfig.versionCode,
          'toVersion': info.versionName,
          'toVersionCode': info.versionCode,
          'fileCount': fileCount,
          'exeSha256': info.exeSha256,
          'zipName': info.fileName,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        }),
        flush: true,
      );
    } catch (_) {
      // manifest 仅作记录，写失败不影响更新
    }
    return stage;
  }

  /// 清理尚未应用的临时解压目录
  static void discardStage(ZipStage? stage) {
    if (stage == null) return;
    try {
      final dir = Directory(stage.stageRoot);
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    } catch (_) {}
  }

  /// 启动独立更新器（PowerShell，退出应用后替换文件并拉起新版本）。
  /// 必须在调用后立即退出当前进程（WindowController.onClose）。
  static Future<void> launchUpdater(
    ZipStage stage, {
    int? parentPidOverride,
    String? tempDirOverride,
  }) async {
    final psExe = await _ensurePowerShell();
    final tempDir = tempDirOverride == null
        ? _updaterTempDir
        : Directory(tempDirOverride);
    try {
      if (!tempDir.existsSync()) tempDir.createSync(recursive: true);
    } catch (e) {
      throw ZipUpdateException('无法创建临时目录：${_describeError(e)}');
    }
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final scriptFile = File(p.join(tempDir.path, 'update_$stamp.ps1'));
    final resultFile = File(p.join(tempDir.path, _kResultFileName));
    final pendingFile = File(p.join(tempDir.path, _kPendingFileName));
    final logFile = File(p.join(tempDir.path, 'update.log'));
    try {
      if (resultFile.existsSync()) resultFile.deleteSync();
      // Windows PowerShell 5.1 需要 BOM 才能正确读取 UTF-8 中文
      scriptFile.writeAsBytesSync(
        [0xEF, 0xBB, 0xBF, ...utf8.encode(kZipUpdaterScript)],
        flush: true,
      );
      // 待消费标记：新版本启动后据此轮询等待更新器写回执（更新器要观察
      // 新进程存活 5 秒后才写 success）
      pendingFile.writeAsStringSync(
        jsonEncode({
          'fromVersion': BuildConfig.versionName,
          'toVersion': stage.info.versionName,
          'installDir': installDir,
          'time': DateTime.now().millisecondsSinceEpoch ~/ 1000,
        }),
        flush: true,
      );
    } catch (e) {
      throw ZipUpdateException('无法写入更新脚本：${_describeError(e)}');
    }
    final args = [
      '-NoProfile',
      '-NonInteractive',
      '-ExecutionPolicy',
      'Bypass',
      '-WindowStyle',
      'Hidden',
      '-File',
      scriptFile.path,
      '-ParentPid',
      '${parentPidOverride ?? pid}',
      '-InstallDir',
      installDir,
      '-StageNewDir',
      stage.stageNewDir,
      '-ExeName',
      _kExeName,
      '-FromVersion',
      BuildConfig.versionName,
      '-ToVersion',
      stage.info.versionName,
      '-ResultFile',
      resultFile.path,
      '-LogFile',
      logFile.path,
    ];
    try {
      // 不能用 ProcessStartMode.detached：Windows 上 detached 启动 PowerShell
      // 时进程会立刻退出、-File 脚本完全不执行（脚本不写 update.log / 不替换
      // 目录，应用退出后重启仍是旧版）。normal 模式启动后不等待其退出，
      // 本进程随即被 onClose/exitApp 结束，子进程会继续完成替换并拉起新版本。
      await Process.start(
        psExe,
        args,
        workingDirectory: tempDir.path,
        mode: ProcessStartMode.normal,
        runInShell: false,
      );
    } catch (e) {
      throw ZipUpdateException('无法启动更新程序（PowerShell）：${_describeError(e)}');
    }
  }

  /// 读取并删除上次更新的回执（由更新器写入，新旧版本启动时都会消费一次）
  ///
  /// 只有存在「待消费标记」pending.json（launchUpdater 启动更新器前写入）时
  /// 才认为本次启动来自压缩包更新：新版本进程会先于更新器写回执启动，因此
  /// 这里需要轮询等待（最多约 20 秒）；超时或标记过期则放弃并保持静默。
  static Future<ZipUpdateResult?> consumeLastResult() async {
    final dir = _updaterTempDir;
    final resultFile = File(p.join(dir.path, _kResultFileName));
    final pendingFile = File(p.join(dir.path, _kPendingFileName));
    try {
      if (!pendingFile.existsSync()) {
        // 不是更新后启动：丢弃可能残留的旧回执，避免误提示
        _tryDelete(resultFile);
        return null;
      }
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      var pendingTime = 0;
      try {
        final pending = jsonDecode(pendingFile.readAsStringSync());
        if (pending is Map && pending['time'] is num) {
          pendingTime = (pending['time'] as num).toInt();
        }
      } catch (_) {}
      if (pendingTime > 0 && now - pendingTime > 300) {
        // 5 分钟前的待消费标记视为失效（更新器被中断/被杀）
        _tryDelete(pendingFile);
        _tryDelete(resultFile);
        return null;
      }
      final deadline = DateTime.now().add(const Duration(seconds: 20));
      while (!resultFile.existsSync() && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
      if (!resultFile.existsSync()) {
        _tryDelete(pendingFile);
        return null;
      }
      final text = resultFile.readAsStringSync();
      _tryDelete(pendingFile);
      _tryDelete(resultFile);
      final map = jsonDecode(text);
      if (map is! Map) return null;
      final install = map['installDir'];
      if (install is String && install.isNotEmpty) {
        if (!_samePath(install, installDir)) return null;
      }
      final status = '${map['status'] ?? ''}';
      return ZipUpdateResult(
        success: status == 'success',
        stage: '${map['stage'] ?? ''}',
        message: '${map['message'] ?? ''}',
        fromVersion: map['fromVersion']?.toString(),
        toVersion: map['toVersion']?.toString(),
        time: map['time'] is num ? (map['time'] as num).toInt() : 0,
      );
    } catch (_) {
      return null;
    }
  }

  static void _tryDelete(File file) {
    try {
      if (file.existsSync()) file.deleteSync();
    } catch (_) {}
  }

  /// 清理残留：过期更新脚本/日志、超过 30 分钟的临时解压目录与旧备份目录
  static Future<void> cleanupStale() async {
    try {
      final now = DateTime.now();
      final dir = _updaterTempDir;
      if (dir.existsSync()) {
        final cutoff = now.subtract(const Duration(days: 1));
        for (final e in dir.listSync(followLinks: false)) {
          try {
            final base = p.basename(e.path);
            if (base == _kResultFileName || base == _kPendingFileName) {
              if (e.statSync().modified.isBefore(
                now.subtract(const Duration(minutes: 10)),
              )) {
                e.deleteSync();
              }
              continue;
            }
            if (e.statSync().modified.isBefore(cutoff)) {
              e.deleteSync(recursive: true);
            }
          } catch (_) {}
        }
      }
      final parent = Directory(p.dirname(installDir));
      if (!parent.existsSync()) return;
      final installExists = Directory(installDir).existsSync();
      final cutoff = now.subtract(const Duration(days: 1));
      final stageCutoff = now.subtract(const Duration(minutes: 30));
      final bakReg = RegExp(r'\.pili_(?:bak|failed)_(\d{8})_(\d{6})$');
      for (final e in parent.listSync(followLinks: false)) {
        final name = p.basename(e.path);
        if (_samePath(e.path, installDir)) continue;
        try {
          if (name.startsWith('.piliplus_update_')) {
            if (e.statSync().modified.isBefore(stageCutoff)) {
              e.deleteSync(recursive: true);
            }
            continue;
          }
          final m = bakReg.firstMatch(name);
          if (m != null && installExists) {
            final t = _parseStamp(m.group(1)!, m.group(2)!);
            if (t != null && t.isBefore(cutoff)) {
              e.deleteSync(recursive: true);
            }
          }
        } catch (_) {}
      }
    } catch (_) {}
  }

  // ---------------- 以下为内部实现 ----------------

  static Future<Map<String, Object?>> _runWorker(
    _ZipWorkerRequest req, {
    void Function(int current, int total)? onProgress,
    ZipCancelToken? cancelToken,
  }) async {
    final receive = ReceivePort();
    final completer = Completer<Map<String, Object?>>();
    SendPort? control;
    final sub = receive.listen((message) {
      if (completer.isCompleted) return;
      if (message is SendPort) {
        control = message;
        cancelToken?.attach(() => control?.send('cancel'));
        return;
      }
      if (message is List) {
        completer.complete({
          'ok': false,
          'message': '更新任务异常终止：${message.isEmpty ? '未知错误' : message.first}',
        });
        return;
      }
      if (message is Map) {
        final type = message['type'];
        if (type == 'progress') {
          onProgress?.call(
            message['current'] as int? ?? 0,
            message['total'] as int? ?? 0,
          );
        } else if (type == 'done') {
          completer.complete(Map<String, Object?>.from(message));
        }
      }
    });
    Isolate? isolate;
    try {
      isolate = await Isolate.spawn<_WorkerSpawn>(
        _zipWorkerMain,
        _WorkerSpawn(req, receive.sendPort),
        onError: receive.sendPort,
      );
      return await completer.future;
    } finally {
      cancelToken?.detach();
      await sub.cancel();
      receive.close();
      isolate?.kill(priority: Isolate.immediate);
    }
  }

  static void _throwIfFailed(Map<String, Object?> res) {
    if (res['ok'] == true) return;
    if (res['cancelled'] == true) throw const ZipUpdateCancelled();
    throw ZipUpdateException((res['message'] as String?) ?? '操作失败');
  }

  static String _resolvePowerShell() {
    final root = Platform.environment['SystemRoot'] ?? r'C:\Windows';
    final full = p.join(
      root,
      'System32',
      'WindowsPowerShell',
      'v1.0',
      'powershell.exe',
    );
    if (File(full).existsSync()) return full;
    return 'powershell.exe';
  }

  static Future<String> _ensurePowerShell() async {
    final exe = _resolvePowerShell();
    try {
      final res = await Process.run(
        exe,
        const ['-NoProfile', '-NonInteractive', '-Command', 'exit 0'],
      ).timeout(const Duration(seconds: 15));
      if (res.exitCode != 0) {
        throw const ZipUpdateException(
          '系统 PowerShell 无法运行（可能被安全策略禁用），无法自动完成更新',
        );
      }
      return exe;
    } on ZipUpdateException {
      rethrow;
    } catch (_) {
      throw const ZipUpdateException('系统 PowerShell 不可用，无法自动完成更新');
    }
  }
}

// ---------------- isolate 内的实际工作 ----------------

Future<void> _zipWorkerMain(_WorkerSpawn args) async {
  final req = args.request;
  final reply = args.reply;
  final control = ReceivePort();
  var cancelled = false;
  control.listen((message) {
    if (message == 'cancel') cancelled = true;
  });
  reply.send(control.sendPort);
  bool isCancelled() => cancelled;
  try {
    Map<String, Object?> data;
    if (req.action == 'verify') {
      data = await _verifyZip(req, reply, isCancelled);
    } else {
      data = await _extractZip(req, reply, isCancelled);
    }
    if (cancelled) {
      reply.send({
        'type': 'done',
        'ok': false,
        'cancelled': true,
        'message': '已取消',
      });
    } else {
      reply.send({'type': 'done', ...data});
    }
  } on _ZipCancelledException {
    reply.send({
      'type': 'done',
      'ok': false,
      'cancelled': true,
      'message': '已取消',
    });
  } on ZipUpdateException catch (e) {
    reply.send({'type': 'done', 'ok': false, 'message': e.message});
  } catch (e) {
    reply.send({
      'type': 'done',
      'ok': false,
      'message': '处理失败：${_describeError(e)}',
    });
  } finally {
    control.close();
  }
}

Future<Map<String, Object?>> _verifyZip(
  _ZipWorkerRequest req,
  SendPort reply,
  bool Function() isCancelled,
) async {
  final zipFile = File(req.zipPath);
  if (!zipFile.existsSync()) {
    throw const ZipUpdateException('找不到压缩包文件，可能已被移动或删除');
  }
  final zipSize = zipFile.lengthSync();
  if (zipSize < 22) {
    throw const ZipUpdateException('文件太小，不是有效的 zip 压缩包');
  }
  InputFileStream? input;
  Archive? archive;
  try {
    try {
      input = InputFileStream(req.zipPath);
    } catch (e) {
      throw ZipUpdateException(
        '无法读取压缩包（可能正被其它程序占用或没有读取权限）：${_describeError(e)}',
      );
    }
    try {
      archive = ZipDecoder().decodeStream(input, verify: true);
    } on ArchiveException catch (e) {
      throw ZipUpdateException('压缩包已损坏或不是有效的 zip 文件（${e.message}）');
    } catch (e) {
      throw ZipUpdateException('压缩包已损坏或不是有效的 zip 文件（${_describeError(e)}）');
    }
    final layout = _inspectArchive(archive);
    final manifest = _verifyAndLoadManifest(layout);
    if (req.currentVersionCode <= 1) {
      throw const ZipUpdateException('当前为开发构建，无法比较版本号，不支持从压缩包更新');
    }
    if (manifest.versionCode == req.currentVersionCode) {
      throw ZipUpdateException('压缩包版本与当前版本相同（${manifest.versionName}），无需更新');
    }
    if (manifest.versionCode < req.currentVersionCode) {
      throw ZipUpdateException(
        '压缩包版本 ${manifest.versionName} 低于当前版本 ${req.currentVersionName}，不允许降级，已拒绝',
      );
    }
    _payloadEntriesBySub(layout, manifest);

    const prefix = '$_kRootDirName/';
    final tmpDir = Directory.systemTemp.createTempSync('piliplus_ver_');
    try {
      final tmpExe = p.join(tmpDir.path, 'app.exe');
      _writeArchiveFileToFile(layout.exe, tmpExe);
      final info = _readExeVersionInfo(tmpExe);
      if (info == null) {
        throw const ZipUpdateException(
          '无法读取包内版本信息，不是 PiliPlus max 的 Windows 发布包',
        );
      }
      final product = info.productName.trim();
      if (product != _kProductName) {
        throw ZipUpdateException(
          '不是 PiliPlus max 的 Windows 发布包（程序标识：${product.isEmpty ? '未知' : product}）',
        );
      }
      final parsed = _parseExeVersion(info.fileVersion);
      if (parsed == null) {
        final shown = info.fileVersion.trim();
        throw ZipUpdateException(
          '包内版本信息格式无法识别（${shown.isEmpty ? '空' : shown}），已拒绝',
        );
      }
      final (versionName, versionCode) = parsed;
      if (versionName != manifest.versionName ||
          versionCode != manifest.versionCode) {
        throw const ZipUpdateException('包内程序版本与更新签名清单不一致，已拒绝更新');
      }

      // 全量 SHA-256 校验：逐条流式解压到摘要输出，不落盘、不整文件进内存
      final total = layout.files.length;
      var done = 0;
      for (final f in layout.files) {
        if (isCancelled()) throw const _ZipCancelledException();
        final sub = f.name.substring(prefix.length);
        final expected = manifest.files[sub];
        if (expected == null) {
          throw ZipUpdateException('更新包包含清单之外的文件：$sub');
        }
        final String actual;
        try {
          actual = _hashArchiveFile(f);
        } catch (e) {
          if (e is ZipUpdateException) rethrow;
          throw ZipUpdateException(
            '压缩包数据损坏（条目 ${f.name}）：${_describeError(e)}',
          );
        }
        if (actual != expected) {
          throw ZipUpdateException('压缩包文件校验失败（$sub 哈希不一致），已拒绝');
        }
        done++;
        if (done == total || done % 8 == 0) {
          reply.send({'type': 'progress', 'current': done, 'total': total});
          await Future<void>.delayed(Duration.zero);
        }
      }
      return {
        'ok': true,
        'fileName': p.basename(req.zipPath),
        'zipSize': zipSize,
        'entryCount': total,
        'totalBytes': layout.totalBytes,
        'versionName': versionName,
        'versionCode': versionCode,
        'exeSha256': manifest.files[_kExeName] ?? '',
      };
    } finally {
      try {
        tmpDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  } finally {
    try {
      archive?.clearSync();
    } catch (_) {}
    try {
      input?.closeSync();
    } catch (_) {}
  }
}

Future<Map<String, Object?>> _extractZip(
  _ZipWorkerRequest req,
  SendPort reply,
  bool Function() isCancelled,
) async {
  final stageNewDirPath = req.stageNewDir;
  if (stageNewDirPath == null || stageNewDirPath.isEmpty) {
    throw const ZipUpdateException('内部错误：缺少解压目录');
  }
  final newDir = Directory(p.dirname(stageNewDirPath));
  final stageRoot = Directory(p.dirname(newDir.path));
  final targetDir = Directory(stageNewDirPath);
  final targetCanon = p.canonicalize(targetDir.path);
  InputFileStream? input;
  Archive? archive;
  var ok = false;
  try {
    if (stageRoot.existsSync()) stageRoot.deleteSync(recursive: true);
    newDir.createSync(recursive: true);
    targetDir.createSync(recursive: true);
    try {
      input = InputFileStream(req.zipPath);
    } catch (e) {
      throw ZipUpdateException(
        '无法读取压缩包（可能正被其它程序占用或没有读取权限）：${_describeError(e)}',
      );
    }
    try {
      archive = ZipDecoder().decodeStream(input, verify: true);
    } on ArchiveException catch (e) {
      throw ZipUpdateException('压缩包已损坏或不是有效的 zip 文件（${e.message}）');
    }
    final layout = _inspectArchive(archive);
    final manifest = _verifyAndLoadManifest(layout);
    _payloadEntriesBySub(layout, manifest);

    const prefix = '$_kRootDirName/';
    final total = layout.files.length;
    var done = 0;
    var fileCount = 0;
    for (final e in layout.files) {
      if (isCancelled()) throw const _ZipCancelledException();
      final rel = e.name.substring(prefix.length);
      // 落盘路径不能用 p.canonicalize：package:path 在 Windows 上会把每段转小写
      // （WindowsStyle.canonicalizePart => toLowerCase），导致含大写字母的文件
      // （PiliPlus max.exe / AssetManifest.bin / WebView2Loader.dll 等）落盘后
      // 与签名清单大小写不一致，解压后复核误报「清单之外的文件」。
      // 落盘用保留大小写的 normalize；canonicalize 只用于包含校验（两边同为小写）。
      final outPath = p.normalize(
        p.joinAll([targetDir.path, ...rel.split('/')]),
      );
      if (!p.isWithin(targetCanon, p.canonicalize(outPath))) {
        throw ZipUpdateException('压缩包内包含非法路径：${e.name}');
      }
      final parentDir = Directory(p.dirname(outPath));
      if (!parentDir.existsSync()) parentDir.createSync(recursive: true);
      final out = OutputFileStream(outPath, bufferSize: 1 << 20);
      try {
        e.writeContent(out);
      } finally {
        out.closeSync();
      }
      fileCount++;
      done++;
      if (done == total || done % 4 == 0) {
        reply.send({'type': 'progress', 'current': done, 'total': total});
        await Future<void>.delayed(Duration.zero);
      }
    }
    reply.send({'type': 'progress', 'current': total, 'total': total});

    // 解压后全量复核：文件集合必须与签名清单完全一致，且逐文件流式哈希一致
    final extracted = <String, File>{};
    for (final entity in targetDir.listSync(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is Link) {
        throw ZipUpdateException('解压结果包含符号链接，已清理临时目录：${entity.path}');
      }
      if (entity is Directory) continue;
      if (entity is! File) {
        throw const ZipUpdateException('解压结果包含不支持的文件类型，已清理临时目录');
      }
      final rel = p
          .relative(entity.path, from: targetDir.path)
          .replaceAll(p.separator, '/');
      if (rel.isEmpty ||
          rel == '..' ||
          rel.startsWith('../') ||
          p.isAbsolute(rel)) {
        throw ZipUpdateException('解压结果包含非法路径：$rel');
      }
      if (!manifest.files.containsKey(rel)) {
        throw ZipUpdateException('解压结果包含清单之外的文件：$rel');
      }
      extracted[rel] = entity;
    }
    if (extracted.length != manifest.files.length) {
      throw const ZipUpdateException('解压结果文件数量与签名清单不一致，已清理临时目录');
    }
    for (final entry in manifest.files.entries) {
      if (isCancelled()) throw const _ZipCancelledException();
      final file = extracted[entry.key];
      if (file == null || !file.existsSync()) {
        throw ZipUpdateException('解压后缺少文件：${entry.key}，已清理临时目录');
      }
      final String actual;
      try {
        actual = _sha256File(file);
      } catch (e) {
        throw ZipUpdateException(
          '解压后校验读取失败（${entry.key}）：${_describeError(e)}',
        );
      }
      if (actual != entry.value) {
        throw ZipUpdateException('解压后校验失败（${entry.key} 哈希不一致），已清理临时目录');
      }
    }
    ok = true;
    return {'ok': true, 'fileCount': fileCount};
  } catch (e) {
    if (e is ZipUpdateException || e is _ZipCancelledException) rethrow;
    throw ZipUpdateException('解压失败：${_describeError(e)}');
  } finally {
    try {
      archive?.clearSync();
    } catch (_) {}
    try {
      input?.closeSync();
    } catch (_) {}
    if (!ok) {
      try {
        if (stageRoot.existsSync()) stageRoot.deleteSync(recursive: true);
      } catch (_) {}
    }
  }
}

UpdateManifest _verifyAndLoadManifest(_ZipLayout layout) {
  final manifestBytes = _readArchiveBytes(
    layout.manifest,
    kUpdateManifestMaxBytes,
  );
  final sigBytes = _readArchiveBytes(
    layout.manifestSig,
    kUpdateSignatureMaxBytes,
  );
  final String signature;
  try {
    signature = utf8.decode(sigBytes).trim();
  } catch (_) {
    throw const ZipUpdateException('更新签名文件编码无效，已拒绝');
  }
  if (signature.isEmpty ||
      !verifyUpdateManifestSignature(manifestBytes, signature)) {
    throw const ZipUpdateException(
      '更新包签名校验失败：不是本项目私钥签名的发布包，已拒绝',
    );
  }
  try {
    return UpdateManifest.parse(manifestBytes);
  } on UpdateManifestException catch (e) {
    throw ZipUpdateException('更新签名清单无效：${e.message}');
  }
}

List<int> _readArchiveBytes(ArchiveFile file, int maxBytes) {
  if (file.size > maxBytes) {
    throw ZipUpdateException('压缩包内 ${file.name} 大小异常，已拒绝');
  }
  final capped = _CappedBytesSink(maxBytes);
  final out = SinkOutputStream(capped);
  try {
    file.writeContent(out);
    out.closeSync();
  } catch (e) {
    if (e is ZipUpdateException) rethrow;
    throw ZipUpdateException(
      '读取压缩包内 ${file.name} 失败：${_describeError(e)}',
    );
  }
  return capped.takeBytes();
}

Map<String, ArchiveFile> _payloadEntriesBySub(
  _ZipLayout layout,
  UpdateManifest manifest,
) {
  const prefix = '$_kRootDirName/';
  final map = <String, ArchiveFile>{};
  for (final f in layout.files) {
    final sub = f.name.substring(prefix.length);
    if (map.containsKey(sub)) {
      throw ZipUpdateException('压缩包包含重复文件：$sub');
    }
    map[sub] = f;
  }
  if (manifest.files.length != map.length) {
    throw ZipUpdateException(
      '更新清单文件数量（${manifest.files.length}）与实际文件数量（${map.length}）不一致，已拒绝',
    );
  }
  for (final key in manifest.files.keys) {
    if (!map.containsKey(key)) {
      throw ZipUpdateException('更新包缺少签名清单中的文件：$key');
    }
  }
  for (final key in map.keys) {
    if (!manifest.files.containsKey(key)) {
      throw ZipUpdateException('更新包包含签名清单之外的文件：$key');
    }
  }
  return map;
}

String _hashArchiveFile(ArchiveFile file) {
  final digestSink = _DigestSink();
  final cryptoSink = sha256.startChunkedConversion(digestSink);
  final out = SinkOutputStream(cryptoSink);
  try {
    file.writeContent(out);
    out.closeSync();
  } catch (e) {
    if (e is ZipUpdateException) rethrow;
    throw ZipUpdateException('压缩包数据损坏（条目 ${file.name}）：${_describeError(e)}');
  }
  final digest = digestSink.value;
  if (digest == null) {
    throw ZipUpdateException('压缩包条目摘要计算失败：${file.name}');
  }
  return digest.toString();
}

void _writeArchiveFileToFile(ArchiveFile file, String path) {
  final out = OutputFileStream(path, bufferSize: 1 << 20);
  try {
    file.writeContent(out);
  } catch (e) {
    try {
      out.closeSync();
    } catch (_) {}
    throw ZipUpdateException('读取包内可执行文件失败：${_describeError(e)}');
  }
  try {
    out.closeSync();
  } catch (e) {
    throw ZipUpdateException('写入包内可执行文件失败：${_describeError(e)}');
  }
}

String _sha256File(File file) {
  final raf = file.openSync();
  final digestSink = _DigestSink();
  final sink = sha256.startChunkedConversion(digestSink);
  try {
    while (true) {
      final chunk = raf.readSync(1 << 20);
      if (chunk.isEmpty) break;
      sink.add(chunk);
    }
    sink.close();
  } finally {
    raf.closeSync();
  }
  final digest = digestSink.value;
  if (digest == null) throw const FormatException('hash failed');
  return digest.toString();
}

/// 检查 zip 结构：单顶层目录、无越界路径/符号链接/重复条目、必含签名清单与运行文件
_ZipLayout _inspectArchive(Archive archive) {
  final rawEntries = archive.files;
  if (rawEntries.isEmpty) {
    throw const ZipUpdateException('压缩包是空的，不是有效的发布包');
  }
  if (rawEntries.length > _kMaxEntries) {
    throw ZipUpdateException('压缩包文件数量异常（${rawEntries.length} 个），已拒绝');
  }
  const prefix = '$_kRootDirName/';
  final files = <ArchiveFile>[];
  final seenNames = <String>{};
  var totalBytes = 0;
  ArchiveFile? exeEntry;
  ArchiveFile? manifestEntry;
  ArchiveFile? sigEntry;
  var hasFlutterDll = false;
  var hasAppSo = false;
  var hasIcu = false;
  var hasAssets = false;
  for (final e in rawEntries) {
    final name = e.name;
    if (name.isEmpty ||
        name.startsWith('/') ||
        name.contains('\\') ||
        _kDriveRegExp.hasMatch(name)) {
      throw ZipUpdateException('压缩包内包含非法路径：$name');
    }
    final checkName = name.endsWith('/')
        ? name.substring(0, name.length - 1)
        : name;
    if (checkName.isEmpty) {
      throw ZipUpdateException('压缩包内包含非法路径：$name');
    }
    final segs = checkName.split('/');
    if (segs.any((s) => s.isEmpty || s == '..' || s == '.')) {
      throw ZipUpdateException('压缩包内包含非法路径（目录跳转）：$name');
    }
    if (!seenNames.add(checkName)) {
      throw ZipUpdateException('压缩包包含重复条目：$name');
    }
    if (e.isSymbolicLink) {
      throw ZipUpdateException('压缩包内包含符号链接，已拒绝：$name');
    }
    if (name == _kRootDirName || name == prefix) continue;
    if (!name.startsWith(prefix)) {
      throw const ZipUpdateException(
        '不是 PiliPlus max 的 Windows 发布包（压缩包顶层应只有 PiliPlus_max/ 目录）',
      );
    }
    if (e.isDirectory || name.endsWith('/')) continue;
    final sub = name.substring(prefix.length);
    if (sub == kUpdateManifestFileName) {
      if (manifestEntry != null) {
        throw const ZipUpdateException('压缩包包含重复的更新签名清单');
      }
      manifestEntry = e;
      continue;
    }
    if (sub == kUpdateManifestSigFileName) {
      if (sigEntry != null) {
        throw const ZipUpdateException('压缩包包含重复的更新签名文件');
      }
      sigEntry = e;
      continue;
    }
    files.add(e);
    totalBytes += e.size;
    if (totalBytes > _kMaxTotalBytes) {
      throw const ZipUpdateException('压缩包解压后体积异常，已拒绝');
    }
    if (sub == _kExeName) {
      exeEntry = e;
    } else if (sub == 'flutter_windows.dll') {
      hasFlutterDll = true;
    } else if (sub == 'data/app.so') {
      hasAppSo = true;
    } else if (sub == 'data/icudtl.dat') {
      hasIcu = true;
    } else if (sub.startsWith('data/flutter_assets/')) {
      hasAssets = true;
    }
  }
  if (manifestEntry == null || sigEntry == null) {
    throw const ZipUpdateException(
      '发布包缺少签名清单（update_manifest.json / update_manifest.sig），只接受本项目签名的 Windows 发布包',
    );
  }
  if (exeEntry == null) {
    throw const ZipUpdateException(
      '不是 PiliPlus max 的 Windows 发布包（缺少 PiliPlus_max/PiliPlus max.exe）',
    );
  }
  if (!hasFlutterDll || !hasAppSo || !hasIcu || !hasAssets) {
    throw const ZipUpdateException(
      '发布包不完整：缺少运行所需文件（flutter_windows.dll / data/app.so / data/icudtl.dat / data/flutter_assets）',
    );
  }
  return _ZipLayout(
    files,
    totalBytes,
    exeEntry,
    manifestEntry,
    sigEntry,
  );
}

/// 把 exe 版本资源字符串解析成 (versionName, versionCode)
/// 形如 `2.2.1+2026120772`（flutter 从 pubspec version 生成）或 `2.2.1.72`
(String, int)? _parseExeVersion(String raw) {
  final m = RegExp(
    r'^(\d+)\.(\d+)\.(\d+)(?:\.(\d+))?(?:\+(\d+))?$',
  ).firstMatch(raw.trim());
  if (m == null) return null;
  final major = int.parse(m.group(1)!);
  final minor = int.parse(m.group(2)!);
  final patch = int.parse(m.group(3)!);
  final seg4 = m.group(4);
  final build = m.group(5);
  int code;
  String name;
  if (build != null) {
    code = int.parse(build);
    final nn = code - _kBaseVersionCode;
    if (nn > 0 && nn < 1000) {
      name = '$major.$minor.$patch.$nn';
    } else {
      name = '$major.$minor.$patch+$code';
    }
  } else if (seg4 != null) {
    final nn = int.parse(seg4);
    code = _kBaseVersionCode + nn;
    name = '$major.$minor.$patch.$nn';
  } else {
    return null;
  }
  if (code <= 0) return null;
  return (name, code);
}

class _ExeVersionInfo {
  final String productName;
  final String fileVersion;

  const _ExeVersionInfo(this.productName, this.fileVersion);
}

/// 用 version.dll 读取 exe 的 VERSIONINFO 字符串（FileVersion / ProductName）。
/// 读取 StringFileInfo 里的字符串而不是 VS_FIXEDFILEINFO：构建号 2026120771
/// 超出 16 位，在固定版本信息里被截断了。
_ExeVersionInfo? _readExeVersionInfo(String exePath) {
  try {
    final versionDll = ffi.DynamicLibrary.open('version.dll');
    final getSize = versionDll
        .lookupFunction<
          ffi.Uint32 Function(ffi.Pointer<Utf16>, ffi.Pointer<ffi.Uint32>),
          int Function(
            ffi.Pointer<Utf16>,
            ffi.Pointer<ffi.Uint32>,
          )
        >('GetFileVersionInfoSizeW');
    final getInfo = versionDll
        .lookupFunction<
          ffi.Int32 Function(
            ffi.Pointer<Utf16>,
            ffi.Uint32,
            ffi.Uint32,
            ffi.Pointer<ffi.Void>,
          ),
          int Function(
            ffi.Pointer<Utf16>,
            int,
            int,
            ffi.Pointer<ffi.Void>,
          )
        >('GetFileVersionInfoW');
    final query = versionDll
        .lookupFunction<
          ffi.Int32 Function(
            ffi.Pointer<ffi.Void>,
            ffi.Pointer<Utf16>,
            ffi.Pointer<ffi.Pointer<ffi.Void>>,
            ffi.Pointer<ffi.Uint32>,
          ),
          int Function(
            ffi.Pointer<ffi.Void>,
            ffi.Pointer<Utf16>,
            ffi.Pointer<ffi.Pointer<ffi.Void>>,
            ffi.Pointer<ffi.Uint32>,
          )
        >('VerQueryValueW');

    final pathPtr = exePath.toNativeUtf16();
    final handlePtr = calloc<ffi.Uint32>();
    try {
      final size = getSize(pathPtr, handlePtr);
      if (size == 0) return null;
      final block = calloc<ffi.Uint8>(size);
      try {
        if (getInfo(pathPtr, 0, size, block.cast()) == 0) return null;

        String hex4(int v) => v.toRadixString(16).padLeft(4, '0');
        var langHex = '0409';
        var codePageHex = '04b0';

        final transSub = r'\VarFileInfo\Translation'.toNativeUtf16();
        final transPtr = calloc<ffi.Pointer<ffi.Void>>();
        final transLen = calloc<ffi.Uint32>();
        try {
          if (query(block.cast(), transSub, transPtr, transLen) != 0 &&
              transPtr.value != ffi.nullptr &&
              transLen.value >= 4) {
            final words = transPtr.value.cast<ffi.Uint16>();
            langHex = hex4(words[0]);
            codePageHex = hex4(words[1]);
          }
        } finally {
          calloc
            ..free(transSub)
            ..free(transPtr)
            ..free(transLen);
        }

        String? queryString(String key) {
          final subPtr = '\\StringFileInfo\\$langHex$codePageHex\\$key'
              .toNativeUtf16();
          final valPtr = calloc<ffi.Pointer<ffi.Void>>();
          final valLen = calloc<ffi.Uint32>();
          try {
            if (query(block.cast(), subPtr, valPtr, valLen) == 0) return null;
            if (valPtr.value == ffi.nullptr) return null;
            return valPtr.value.cast<Utf16>().toDartString();
          } finally {
            calloc
              ..free(subPtr)
              ..free(valPtr)
              ..free(valLen);
          }
        }

        return _ExeVersionInfo(
          queryString('ProductName') ?? '',
          queryString('FileVersion') ?? '',
        );
      } finally {
        calloc.free(block);
      }
    } finally {
      calloc
        ..free(pathPtr)
        ..free(handlePtr);
    }
  } catch (_) {
    return null;
  }
}

int? _freeDiskBytes(String path) {
  try {
    final kernel32 = ffi.DynamicLibrary.open('kernel32.dll');
    final getFree = kernel32
        .lookupFunction<
          ffi.Int32 Function(
            ffi.Pointer<Utf16>,
            ffi.Pointer<ffi.Uint64>,
            ffi.Pointer<ffi.Uint64>,
            ffi.Pointer<ffi.Uint64>,
          ),
          int Function(
            ffi.Pointer<Utf16>,
            ffi.Pointer<ffi.Uint64>,
            ffi.Pointer<ffi.Uint64>,
            ffi.Pointer<ffi.Uint64>,
          )
        >('GetDiskFreeSpaceExW');
    final pathPtr = path.toNativeUtf16();
    final freeBytes = calloc<ffi.Uint64>();
    final totalBytes = calloc<ffi.Uint64>();
    final totalFree = calloc<ffi.Uint64>();
    try {
      if (getFree(pathPtr, freeBytes, totalBytes, totalFree) == 0) return null;
      return freeBytes.value;
    } finally {
      calloc
        ..free(pathPtr)
        ..free(freeBytes)
        ..free(totalBytes)
        ..free(totalFree);
    }
  } catch (_) {
    return null;
  }
}

String _fmtMb(int bytes) => '${(bytes / 1024 / 1024).toStringAsFixed(0)} MB';

String _describeError(Object e) {
  if (e is FileSystemException) {
    final code = e.osError?.errorCode;
    if (code == 112 || code == 39 || code == 28) return '磁盘空间不足';
    if (code == 5) return '没有写入权限（拒绝访问）';
    if (code == 32 || code == 33) return '文件被其它程序占用';
    final detail = e.osError?.message ?? e.message;
    return detail.isEmpty ? '文件读写失败' : detail;
  }
  if (e is FormatException) return e.message;
  return e.toString();
}

bool _samePath(String a, String b) {
  String norm(String v) {
    var s = p.normalize(p.absolute(v));
    while (s.length > 3 && (s.endsWith(r'\') || s.endsWith('/'))) {
      s = s.substring(0, s.length - 1);
    }
    return s.toLowerCase();
  }

  return norm(a) == norm(b);
}

DateTime? _parseStamp(String ymd, String hms) {
  if (ymd.length != 8 || hms.length != 6) return null;
  final y = int.tryParse(ymd.substring(0, 4));
  final mo = int.tryParse(ymd.substring(4, 6));
  final d = int.tryParse(ymd.substring(6, 8));
  final h = int.tryParse(hms.substring(0, 2));
  final mi = int.tryParse(hms.substring(2, 4));
  final s = int.tryParse(hms.substring(4, 6));
  if (y == null ||
      mo == null ||
      d == null ||
      h == null ||
      mi == null ||
      s == null) {
    return null;
  }
  return DateTime(y, mo, d, h, mi, s);
}
