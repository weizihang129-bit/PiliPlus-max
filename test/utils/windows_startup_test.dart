import 'dart:io';

import 'package:PiliPlus/utils/desktop/calc_window_position.dart';
import 'package:PiliPlus/utils/windows/zip_update_service.dart';
import 'package:flutter/rendering.dart' show Offset, Rect, Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  group('桌面窗口位置', () {
    const size = Size(800, 600);
    const right = Rect.fromLTWH(1920, 40, 1920, 1040);
    const left = Rect.fromLTWH(-1920, 0, 1920, 1080);
    const above = Rect.fromLTWH(0, -1080, 1920, 1080);
    const below = Rect.fromLTWH(0, 1080, 1920, 1080);

    test('保留各方向副屏中有效的绝对坐标', () {
      for (final (area, position) in const [
        (right, Offset(2100, 100)),
        (left, Offset(-1850, 200)),
        (above, Offset(150, -950)),
        (below, Offset(80, 1200)),
      ]) {
        expect(
          resolveWindowPosition(area, size, [position.dx, position.dy]),
          position,
        );
      }
    });

    test('负坐标副屏拒绝其他屏幕的坐标，并保留 30 像素边距', () {
      for (final position in const <List<double>>[
        [500, 250],
        [-30, 180],
        [-1000, 1050],
      ]) {
        expect(
          resolveWindowPosition(left, size, position),
          const Offset(-1360, 240),
        );
      }
      expect(
        resolveWindowPosition(above, size, [70, 100]),
        const Offset(560, -840),
      );
    });

    test('缺失或残缺坐标居中，过大窗口的标题栏留在工作区', () {
      expect(resolveWindowPosition(right, size, null), const Offset(2480, 260));
      expect(resolveWindowPosition(right, size, [0]), const Offset(2480, 260));
      expect(
        resolveWindowPosition(right, const Size(2500, 1440), null),
        right.topLeft,
      );
    });
  });

  group('Windows 启动清理', () {
    late Directory root;
    late Directory updater;
    final old = DateTime.now().subtract(const Duration(days: 3));
    final stamp = old.millisecondsSinceEpoch;
    final staleName = 'update_$stamp.ps1';

    setUp(() {
      root = Directory.systemTemp.createTempSync('piliplus_startup_test_');
      updater = Directory(p.join(root.path, 'PiliPlusUpdater'))..createSync();
    });

    tearDown(() {
      root.deleteSync(recursive: true);
    });

    File oldFile(Directory dir, String name) => File(p.join(dir.path, name))
      ..writeAsStringSync('fixture')
      ..setLastModifiedSync(old);

    Future<void> cleanup() =>
        ZipUpdateService.cleanupStale(tempDirOverride: updater.path);

    test('首帧回执只写当前启动标识和进程号，无效标识不写入', () async {
      const nonce = '0123456789abcdef0123456789abcdef';
      for (final value in ['', 'abc', 'g' * 32, nonce]) {
        await ZipUpdateService.confirmFirstFrame(
          nonceOverride: value,
          tempDirOverride: updater.path,
        );
      }
      final receipt = updater.listSync().single;
      expect(p.basename(receipt.path), 'ready_$nonce.txt');
      expect(await File(receipt.path).readAsString(), '$pid');
    });

    test('并发清理只删过期脚本，不碰回执、备份、日志或未知文件', () async {
      final stale = oldFile(updater, staleName);
      final now = DateTime.now().millisecondsSinceEpoch;
      final preserved = [
        oldFile(root, staleName),
        oldFile(updater, 'update_$now.ps1'),
        File(p.join(updater.path, 'update_${stamp - 1}.ps1'))
          ..writeAsStringSync('fixture'),
        for (final name in [
          'pending.json',
          'result.json',
          'update.log',
          'other.ps1',
          'update_backup.ps1',
          'update_123.ps1',
          '$staleName.bak',
        ])
          oldFile(updater, name),
        for (final name in [
          'update_${stamp - 2}.ps1',
          '.piliplus_update_$stamp',
          'app.pili_bak_20000101_000000',
          'app.pili_failed_20000101_000000',
        ])
          oldFile(
            Directory(p.join(updater.path, name))..createSync(),
            staleName,
          ),
      ];

      await Future.wait([cleanup(), cleanup()]);

      expect(stale.existsSync(), isFalse);
      for (final file in preserved) {
        expect(file.readAsStringSync(), 'fixture', reason: file.path);
      }
    });

    test('目录名不符或目录已不存在时不操作', () async {
      final other = oldFile(root, staleName);
      await ZipUpdateService.cleanupStale(tempDirOverride: root.path);
      expect(other.existsSync(), isTrue);
      updater.deleteSync();
      await cleanup();
      expect(updater.existsSync(), isFalse);
    });
  });
}
