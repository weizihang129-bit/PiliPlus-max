import 'package:PiliPlus/utils/android/mini_window_channel.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('com.example.piliplus/mini_window');
  const videoUrls = ['https://example.invalid/video.mp4'];
  const cid = 4900000000;

  Future<bool> openWindow({List<String> urls = videoUrls}) =>
      MiniWindowChannel.open(
        videoUrls: urls,
        audioUrls: const [],
        title: '测试',
        bvid: 'BV1Test',
        cid: cid,
        positionMs: 77500,
        videoW: 16,
        videoH: 9,
      );

  setUp(() {
    MiniWindowChannel.debugSupportedOverride = true;
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    MiniWindowChannel.debugSupportedOverride = null;
  });

  test('open 接受原生 null 成功回包，保留进度和长 cid', () async {
    MethodCall? request;
    messenger.setMockMethodCallHandler(channel, (call) async {
      request = call;
      return null;
    });
    expect(await openWindow(), isTrue);
    expect(request?.method, 'open');
    expect(request?.arguments, {
      'videoUrls': videoUrls,
      'audioUrls': [],
      'title': '测试',
      'bvid': 'BV1Test',
      'cid': cid,
      'position': 77500,
      'vw': 16,
      'vh': 9,
    });
  });

  test('open 在服务被拒或通道缺失时返回失败', () async {
    messenger.setMockMethodCallHandler(
      channel,
      (call) => Future<Object?>.error(PlatformException(code: 'start_failed')),
    );
    expect(await openWindow(), isFalse);
    messenger.setMockMethodCallHandler(channel, null);
    expect(await openWindow(), isFalse);
  });

  test('没有播放地址或非 Android 平台时不启动原生服务', () async {
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls++;
      return null;
    });
    expect(await openWindow(urls: const []), isFalse);
    MiniWindowChannel.debugSupportedOverride = false;
    expect(await openWindow(), isFalse);
    expect(calls, 0);
  });

  test('close 依次取回 positionMs、bvid、长 cid，未显示时返回 null', () async {
    final methods = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      methods.add(call.method);
      return methods.length == 1 ? ['77500', 'BV1Test', '4900000000'] : null;
    });
    final info = await MiniWindowChannel.close();
    expect(info?.positionMs, 77500);
    expect(info?.bvid, 'BV1Test');
    expect(info?.cid, cid);
    expect(await MiniWindowChannel.close(), isNull);
    expect(methods, ['close', 'close']);
  });
}
