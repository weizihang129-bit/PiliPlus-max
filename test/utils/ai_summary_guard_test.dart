import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/services/ai_summary_service.dart';
import 'package:PiliPlus/services/transcription_network.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

class _Cache extends Fake implements Box<dynamic> {
  final items = <String>{};
  bool fail = false;
  bool skip = false;
  @override
  Iterable<String> get keys => items;
  @override
  Future<void> deleteAll(Iterable<dynamic> keys) async {
    if (fail) throw StateError('storage full');
    if (!skip) items.removeAll(keys);
  }
}

class _Transfer implements HttpClientAdapter {
  final started = Completer<void>();
  final interrupted = Completer<void>();
  int attempts = 0;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? data,
    Future<void>? cancelFuture,
  ) async {
    attempts++;
    if (!started.isCompleted) started.complete();
    await cancelFuture!.timeout(const Duration(seconds: 3));
    interrupted.complete();
    throw DioException(requestOptions: options, type: DioExceptionType.cancel);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  final box = _Cache();
  setUpAll(() => GStorage.localCache = box);
  setUp(() {
    box
      ..fail = false
      ..skip = false;
    box.items
      ..clear()
      ..addAll(['aiSum:test', 'unrelated']);
  });
  test('只清除总结，重复清除也成功', () async {
    expect(await AiSummaryService.clearCache(), isTrue);
    expect(await AiSummaryService.clearCache(), isTrue);
    expect(box.items, {'unrelated'});
  });
  test('写入失败或缓存仍在时不能确认清除', () async {
    box.fail = true;
    expect(await AiSummaryService.clearCache(), isFalse);
    box
      ..fail = false
      ..skip = true;
    expect(await AiSummaryService.clearCache(), isFalse);
    expect(AiSummaryService.cacheCount, 1);
  });

  const wifi = [ConnectivityResult.wifi];
  const cellular = [ConnectivityResult.mobile];
  late StreamController<List<ConnectivityResult>> changes;
  late TranscriptionNetwork network;
  late List<ConnectivityResult> current;
  late bool readFails;
  setUp(() {
    current = wifi;
    readFails = false;
    changes = StreamController<List<ConnectivityResult>>.broadcast(sync: true);
    network = TranscriptionNetwork(() async {
      if (readFails) throw StateError('detection failed');
      return current;
    }, changes.stream);
  });
  tearDown(() async {
    await network.close();
    await changes.close();
  });
  test('Wi-Fi 和同时开启的 VPN 可用，结束释放监听', () async {
    await network.check();
    current = [ConnectivityResult.wifi, ConnectivityResult.vpn];
    await network.check();
    expect(changes.hasListener, isTrue);
    expect(network.token.isCancelled, isFalse);
    await network.close();
    expect(changes.hasListener, isFalse);
  });
  test('无法确认网络时拒绝启动', () async {
    readFails = true;
    await expectLater(network.check(), throwsStateError);
    expect(network.token.isCancelled, isTrue);
  });
  test('上传前再次检查，漏报切换也要停止', () async {
    await network.check();
    current = cellular;
    await expectLater(network.check(), throwsStateError);
    expect(network.token.isCancelled, isTrue);
  });
  test('监听异常停止传输', () async {
    await network.check();
    changes.addError(StateError('not available'));
    expect(network.token.isCancelled, isTrue);
  });
  test('网络状态变为未知、混合或移动网络时终止旧请求', () async {
    for (final value in <List<ConnectivityResult>>[
      [],
      cellular,
      [ConnectivityResult.none],
      [ConnectivityResult.wifi, ConnectivityResult.mobile],
    ]) {
      final guard = TranscriptionNetwork(() async => wifi, changes.stream);
      await guard.check();
      changes
        ..add(value)
        ..add(wifi);
      expect(guard.token.isCancelled, isTrue);
      await expectLater(guard.check(), throwsStateError);
      await guard.close();
    }
  });
  for (final probe in [false, true]) {
    test(probe ? '切换移动网络时取消探测并停止尝试其他节点' : '切换移动网络时中止下载并清理残留', () async {
      await network.check();
      final adapter = _Transfer();
      final cdn = Dio()..httpClientAdapter = adapter;
      addTearDown(() => cdn.close(force: true));
      final dir = await Directory.systemTemp.createTemp('ai_wifi_test_');
      addTearDown(() => dir.delete(recursive: true));
      final temp = File('${dir.path}/track');
      await temp.writeAsBytes(utf8.encode('previous'));
      const url = 'https://example.invalid/audio';
      final request = probe
          ? AiSummaryService.probeAudioUrl(
              cdn,
              [url, url],
              'test',
              network: network,
            )
          : AiSummaryService.downloadAudio(
              cdn,
              url,
              'test',
              temp,
              network: network,
            );
      final finished = expectLater(
        request,
        throwsA(anyOf(isA<DioException>(), isA<StateError>())),
      );
      await adapter.started.future.timeout(const Duration(seconds: 3));
      changes.add(cellular);
      await finished;
      await adapter.interrupted.future.timeout(const Duration(seconds: 3));
      expect(adapter.attempts, 1);
      if (!probe) expect(temp.existsSync(), isFalse);
    });
  }
}
