import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

/// 启动阶段被用户取消（已选择退出 / 已唤醒其他实例），不弹错误框直接结束。
class StartupAborted implements Exception {
  const StartupAborted([this.reason = '']);
  final String reason;
  @override
  String toString() => 'StartupAborted($reason)';
}

/// 另一个 PiliPlus 进程的信息（用于数据锁冲突时列出真实占用者）。
class PiliProcessInfo {
  const PiliProcessInfo({
    required this.pid,
    required this.name,
    this.path = '',
    this.started = '',
  });

  final int pid;
  final String name;
  final String path;
  final String started;

  String describe() {
    final buffer = StringBuffer('• $name（PID $pid）');
    if (path.isNotEmpty) {
      buffer.write('\n    路径：$path');
    }
    if (started.isNotEmpty) {
      buffer.write('\n    启动：$started');
    }
    return buffer.toString();
  }
}

/// Windows 启动自救：数据目录被其他 PiliPlus 进程占锁时，列出真实占用者并
/// 提供「结束旧进程并继续启动 / 唤醒已运行窗口 / 退出」，以及原生错误框与
/// 启动日志（%APPDATA%\PiliPlusBuild\piliplus\startup_error.log）。
abstract final class StartupRecovery {
  static const _channel = MethodChannel('piliplus/instance');

  static const int _idRetry = 4;
  static const int _idYes = 6;
  static const int _idNo = 7;

  // MessageBoxW flags
  static const int _mbOk = 0x00000000;
  static const int _mbYesNoCancel = 0x00000003;
  static const int _mbRetryCancel = 0x00000005;
  static const int _mbIconError = 0x00000010;
  static const int _mbIconWarning = 0x00000030;
  static const int _mbTopMost = 0x00040000;
  static const int _mbSetForeground = 0x00010000;
  static const int _mbDefButton2 = 0x00000100;

  /// 是否为系统文件锁冲突（共享冲突 32 / 锁冲突 33 或 Hive 的 lock failed）。
  static bool isLockError(Object error) {
    if (error is FileSystemException) {
      final code = error.osError?.errorCode;
      if (code == 32 || code == 33) return true;
    }
    final text = error.toString().toLowerCase();
    return text.contains('lock failed') ||
        text.contains('being used by another process') ||
        text.contains('being used by another') ||
        text.contains('errno = 33') ||
        text.contains('errno = 32') ||
        text.contains('另一个程序正在使用') ||
        text.contains('另一个进程');
  }

  static String logPath() {
    try {
      final appData = Platform.environment['APPDATA'];
      if (appData != null && appData.isNotEmpty) {
        final dir = Directory(p.join(appData, 'PiliPlusBuild', 'piliplus'));
        if (!dir.existsSync()) dir.createSync(recursive: true);
        return p.join(dir.path, 'startup_error.log');
      }
    } catch (_) {}
    return p.join(Directory.systemTemp.path, 'piliplus_startup_error.log');
  }

  static String writeLog(
    String stage,
    Object error, [
    StackTrace? stack,
  ]) {
    final path = logPath();
    try {
      final buffer = StringBuffer()
        ..writeln('[${DateTime.now().toIso8601String()}] $stage')
        ..writeln('error: $error');
      if (stack != null) buffer.writeln('stack:\n$stack');
      buffer.writeln('-' * 60);
      File(path).writeAsStringSync(
        buffer.toString(),
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {}
    return path;
  }

  static int _messageBox(String text, String title, int flags) {
    try {
      final msgBox = ffi.DynamicLibrary.open('user32.dll').lookupFunction<
        ffi.Int32 Function(
          ffi.IntPtr,
          ffi.Pointer<Utf16>,
          ffi.Pointer<Utf16>,
          ffi.Uint32,
        ),
        int Function(
          int,
          ffi.Pointer<Utf16>,
          ffi.Pointer<Utf16>,
          int,
        )
      >('MessageBoxW');
      final textPtr = text.toNativeUtf16();
      final titlePtr = title.toNativeUtf16();
      try {
        return msgBox(0, textPtr, titlePtr, flags);
      } finally {
        calloc
          ..free(textPtr)
          ..free(titlePtr);
      }
    } catch (_) {
      return 0;
    }
  }

  /// 启动任意阶段抛出的致命异常：写日志 + 原生错误框（Windows）。
  static void showFatalError(Object error, {String? logPath}) {
    final detail = logPath == null
        ? '$error'
        : '$error\n\n启动日志：\n$logPath';
    _messageBox(
      'PiliPlus max 启动失败，程序将退出。\n\n$detail',
      'PiliPlus 启动失败',
      _mbOk | _mbIconError | _mbTopMost | _mbSetForeground,
    );
  }

  /// 数据目录被占用时的恢复流程。
  ///
  /// 返回 true：已结束占用进程，调用方应重试 `GStorage.init()`；
  /// 返回 false：用户选择唤醒旧窗口或退出，调用方应抛 [StartupAborted]。
  static Future<bool> resolveStorageConflict(
    Object error, {
    int attempt = 0,
  }) async {
    final holders = await listOtherPiliPlusProcesses();
    final log = StringBuffer()
      ..writeln('storage conflict attempt=$attempt error=$error')
      ..writeln(
        'holders: ${holders.map((e) => '${e.name}#${e.pid}@${e.path}').join(' | ')}',
      );

    if (holders.isEmpty) {
      final result = _messageBox(
        '无法打开本地数据文件夹：\n$error\n\n'
        '未检测到其他 PiliPlus 进程，可能是上一次实例正在退出。\n\n'
        '【重试】立即重试\n【取消】退出本程序',
        'PiliPlus 启动失败',
        _mbRetryCancel |
            _mbIconWarning |
            _mbTopMost |
            _mbSetForeground |
            (attempt > 0 ? _mbDefButton2 : 0),
      );
      writeLog('storage-conflict', '$log\nresult=$result');
      return result == _idRetry;
    }

    final holderText = holders.map((e) => e.describe()).join('\n\n');
    final result = _messageBox(
      '本地数据文件夹正被另一个 PiliPlus 进程占用，无法打开。\n\n'
      '占用进程：\n$holderText\n\n'
      '【是】结束以上进程并继续启动\n'
      '      （该进程里未保存的播放进度可能丢失）\n'
      '【否】尝试唤醒已运行的窗口（本程序随后退出）\n'
      '【取消】退出本程序',
      'PiliPlus 启动失败',
      _mbYesNoCancel |
          _mbIconWarning |
          _mbTopMost |
          _mbSetForeground |
          _mbDefButton2,
    );
    log.writeln('dialog result=$result');
    writeLog('storage-conflict-dialog', log.toString());

    if (result == _idYes) {
      final killed = await killProcesses(holders);
      log.writeln('killProcesses=$killed');
      writeLog('storage-conflict-kill', log.toString());
      if (!killed) {
        _messageBox(
          '无法结束占用进程，请手动退出托盘里的 PiliPlus 后重试。\n\n'
          '仍占用：\n$holderText',
          'PiliPlus 启动失败',
          _mbOk | _mbIconError | _mbTopMost | _mbSetForeground,
        );
        return false;
      }
      return true;
    }
    if (result == _idNo) {
      var woke = false;
      for (final holder in holders) {
        if (!Platform.isWindows) break;
        try {
          final ok = await _channel.invokeMethod<bool>(
            'activatePid',
            holder.pid,
          );
          if (ok == true) {
            woke = true;
            break;
          }
        } catch (_) {}
      }
      log.writeln('wake=$woke');
      writeLog('storage-conflict-wake', log.toString());
      if (!woke) {
        _messageBox(
          '未能找到可唤醒的窗口，请手动在任务管理器/托盘中退出旧的 PiliPlus 后重试。',
          'PiliPlus 启动失败',
          _mbOk | _mbIconWarning | _mbTopMost | _mbSetForeground,
        );
      }
      return false;
    }
    return false;
  }

  /// 列出其他 PiliPlus 进程（排除自身）；优先 PowerShell CIM 取路径与启动时间，
  /// 失败时回退 tasklist 只取名称与 PID。
  static Future<List<PiliProcessInfo>> listOtherPiliPlusProcesses() async {
    if (!Platform.isWindows) return const [];
    final selfPid = pid;
    try {
      const script = r'''
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$items = @(Get-CimInstance Win32_Process | Where-Object { $_.Name -match '(?i)piliplus' } | ForEach-Object {
  [pscustomobject]@{
    pid = [int]$_.ProcessId
    name = [string]$_.Name
    path = [string]$_.ExecutablePath
    started = if ($_.CreationDate) { $_.CreationDate.ToString('yyyy-MM-dd HH:mm:ss') } else { '' }
  }
})
ConvertTo-Json -InputObject $items -Compress
''';
      final result = await Process.run(
        'powershell',
        [
          '-NoProfile',
          '-NonInteractive',
          '-ExecutionPolicy',
          'Bypass',
          '-Command',
          script,
        ],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(const Duration(seconds: 8));
      final out = (result.stdout as String).trim();
      if (result.exitCode == 0 && out.isNotEmpty) {
        final decoded = jsonDecode(out);
        final list = decoded is List
            ? decoded
            : decoded is Map
            ? [decoded]
            : const [];
        final items = <PiliProcessInfo>[];
        for (final raw in list) {
          if (raw is! Map) continue;
          final id = (raw['pid'] as num?)?.toInt() ?? 0;
          final name = (raw['name'] as String?) ?? '';
          if (id <= 0 || id == selfPid) continue;
          if (!name.toLowerCase().contains('piliplus')) continue;
          items.add(
            PiliProcessInfo(
              pid: id,
              name: name,
              path: (raw['path'] as String?) ?? '',
              started: (raw['started'] as String?) ?? '',
            ),
          );
        }
        return items;
      }
    } catch (_) {}

    // 回退：tasklist 只有名称与 PID
    try {
      final result = await Process.run(
        'tasklist',
        ['/FO', 'CSV', '/NH'],
      ).timeout(const Duration(seconds: 6));
      final out = result.stdout as String;
      final items = <PiliProcessInfo>[];
      final re = RegExp(r'^"([^"]+)","(\d+)"', multiLine: true);
      for (final match in re.allMatches(out)) {
        final name = match.group(1)!;
        final id = int.tryParse(match.group(2)!) ?? 0;
        if (id <= 0 || id == selfPid) continue;
        if (!name.toLowerCase().contains('piliplus')) continue;
        items.add(PiliProcessInfo(pid: id, name: name));
      }
      return items;
    } catch (_) {
      return const [];
    }
  }

  static Future<List<int>> _alivePids(Set<int> candidates) async {
    if (candidates.isEmpty) return const [];
    try {
      final result = await Process.run(
        'tasklist',
        ['/FO', 'CSV', '/NH'],
      ).timeout(const Duration(seconds: 6));
      final out = result.stdout as String;
      final alive = <int>[];
      final re = RegExp(r'^"([^"]+)","(\d+)"', multiLine: true);
      for (final match in re.allMatches(out)) {
        final name = match.group(1)!;
        final id = int.tryParse(match.group(2)!) ?? 0;
        if (candidates.contains(id) && name.toLowerCase().contains('piliplus')) {
          alive.add(id);
        }
      }
      return alive;
    } catch (_) {
      return const [];
    }
  }

  /// 结束给定进程（仅作用于列出的 PiliPlus 进程），并等待系统释放文件锁。
  static Future<bool> killProcesses(List<PiliProcessInfo> procs) async {
    if (!Platform.isWindows) return false;
    final pids = procs.map((e) => e.pid).toSet();
    for (final proc in procs) {
      try {
        await Process.run(
          'taskkill',
          ['/PID', '${proc.pid}', '/T', '/F'],
        ).timeout(const Duration(seconds: 6));
      } catch (_) {}
    }
    for (var i = 0; i < 25; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final alive = await _alivePids(pids);
      if (alive.isEmpty) return true;
    }
    return false;
  }
}
