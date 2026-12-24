import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/services/ai_summary_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _AudioAdapter implements HttpClientAdapter {
  _AudioAdapter(this.respond);

  final ResponseBody Function(RequestOptions) respond;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => respond(options);

  @override
  void close({bool force = false}) {}
}

void main() {
  const url = 'https://example.invalid/audio';
  const bvid = 'BV1Test';
  const limit = 50 * 1024 * 1024;
  final tooLarge = throwsA(
    isA<AiSummaryException>().having(
      (e) => e.message,
      'message',
      '音轨超过 50MB，服务商不接受',
    ),
  );

  Dio mockCdn(ResponseBody Function(RequestOptions) respond) {
    final cdn = Dio()..httpClientAdapter = _AudioAdapter(respond);
    addTearDown(() => cdn.close(force: true));
    return cdn;
  }

  Future<File> tempFile() async {
    final dir = await Directory.systemTemp.createTemp('ai_audio_test_');
    addTearDown(() => dir.delete(recursive: true));
    return File('${dir.path}/audio.m4a');
  }

  test('探测跳过失败与空响应，忽略 Range 的节点收到首个非空块即取消上游', () async {
    final requests = <RequestOptions>[];
    final source = StreamController<Uint8List>()
      ..add(Uint8List(0))
      ..add(Uint8List(8));
    addTearDown(source.close);
    final cdn = mockCdn((options) {
      requests.add(options);
      return switch (requests.length) {
        1 => ResponseBody.fromString('not found', 404),
        2 => ResponseBody.fromBytes([], 206),
        _ => ResponseBody(source.stream, 200),
      };
    });
    final picked = await AiSummaryService.probeAudioUrl(
      cdn,
      ['$url/404', '$url/empty', url, '$url/unused'],
      bvid,
    ).timeout(const Duration(seconds: 3));
    expect(picked, url);
    expect(requests, hasLength(3));
    expect(source.hasListener, isFalse);
    for (final request in requests) {
      expect(request.responseType, ResponseType.stream);
      expect(request.headers['Range'], 'bytes=0-1023');
      expect(request.headers.containsKey('Cookie'), isFalse);
      expect(request.headers.containsKey('Authorization'), isFalse);
    }
  });

  test('声明长度超限时不等待响应体，不留下临时文件', () async {
    final tmp = await tempFile();
    final source = StreamController<Uint8List>();
    addTearDown(source.close);
    final cdn = mockCdn(
      (_) => ResponseBody(
        source.stream,
        200,
        headers: {
          Headers.contentLengthHeader: ['${limit + 1}'],
        },
      ),
    );
    await expectLater(
      AiSummaryService.downloadAudio(
        cdn,
        url,
        bvid,
        tmp,
      ).timeout(const Duration(seconds: 3)),
      tooLarge,
    );
    expect(source.hasListener, isFalse);
    expect(tmp.existsSync(), isFalse);
  });

  test('无长度头时累计真实流量，超限立即停止并清理已写分块', () async {
    final tmp = await tempFile();
    final source = StreamController<Uint8List>()
      ..add(Uint8List(1024))
      ..add(Uint8List(limit));
    addTearDown(source.close);
    final cdn = mockCdn((_) => ResponseBody(source.stream, 200));
    await expectLater(
      AiSummaryService.downloadAudio(
        cdn,
        url,
        bvid,
        tmp,
      ).timeout(const Duration(seconds: 3)),
      tooLarge,
    );
    expect(source.hasListener, isFalse);
    expect(tmp.existsSync(), isFalse);
  });

  test('分块下载写入完整文件并保留原进度区间', () async {
    final tmp = await tempFile();
    final progress = <double>[];
    final cdn = mockCdn(
      (_) => ResponseBody(
        Stream.fromIterable([Uint8List(512), Uint8List(512)]),
        200,
        headers: {
          Headers.contentLengthHeader: ['1024'],
        },
      ),
    );
    await AiSummaryService.downloadAudio(
      cdn,
      url,
      bvid,
      tmp,
      onProgress: (stage, ratio) => progress.add(ratio),
    );
    expect(await tmp.length(), 1024);
    expect(progress, [0.38, 0.5]);
  });

  test('不足 1024 字节时保留下载失败提示并清理文件', () async {
    final tmp = await tempFile();
    final cdn = mockCdn((_) => ResponseBody.fromBytes(Uint8List(1023), 200));
    await expectLater(
      AiSummaryService.downloadAudio(cdn, url, bvid, tmp),
      throwsA(
        isA<AiSummaryException>().having((e) => e.message, 'message', '音轨下载失败'),
      ),
    );
    expect(tmp.existsSync(), isFalse);
  });
}
