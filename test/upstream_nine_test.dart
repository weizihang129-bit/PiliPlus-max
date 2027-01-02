import 'package:PiliPlus/common/widgets/image_grid/image_grid_builder.dart';
import 'package:PiliPlus/common/widgets/image_grid/image_grid_view.dart'
    show ImageModel;
import 'package:PiliPlus/models_new/sponsor_block/segment_item.dart';
import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/pages/audio/next_part.dart';
import 'package:PiliPlus/pages/video/pay_coins/coin_effect_frame.dart';
import 'package:PiliPlus/plugin/pl_player/gesture_bounds.dart';
import 'package:PiliPlus/plugin/pl_player/windows_vod_range.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const a = 'https://upos-hz-mirrorakam.akamaized.net/v.m4s?t=1';
  const b = 'https://upos-sz-mirrorali.bilivideo.com/v.m4s';
  Map<String, String> opts(String video, String? audio, [bool only = false]) =>
      androidVodRangeOptions(video: video, audio: audio, onlyAudio: only);
  test(
    'Android mirror reads reuse connections without forcing range sizes',
    () {
      for (final track in [b, b.replaceFirst('.com/', '.com:4483/')]) {
        final options = androidDashReadOptions(track, b);
        expect(
          options['stream-lavf-o'],
          '"multiple_requests=1,short_seek_size=65536"',
        );
        expect(options['demuxer-hysteresis-secs'], '0');
      }
      for (final bad in [
        a,
        'bad',
        b.replaceFirst('.com', '.com.fake'),
        b.replaceFirst('https', 'http'),
        b.replaceFirst('m4s', 'mp4'),
        b.replaceFirst('.com/', '.com:1234/'),
        '$b#fragment',
      ]) {
        expect(androidDashReadOptions(bad, b), isEmpty);
        expect(androidDashReadOptions(b, bad), isEmpty);
      }
    },
  );
  test('安卓只对实际全为目标线路的音视频启用分段', () {
    for (final o in [
      opts(a, a),
      opts(a, null),
      opts(a, ''),
      opts(b, a, true),
      opts(a, null, true),
    ]) {
      expect(o, {
        'stream-lavf-o': '"request_size=4194304,multiple_requests=1"',
      });
    }
    for (final o in [
      opts(a, b),
      opts(b, a),
      opts(a, b, true),
      opts(b, null),
      opts(a.replaceFirst('https', 'http'), null),
      opts(a.replaceFirst('.net/', '.net.fake/'), null),
      opts(a.replaceFirst('m4s', 'mp4'), null),
      opts('invalid', null),
    ]) {
      expect(o, isEmpty);
    }
  });
  test('方向按有效尺寸和旋转标记，4:3与正方形不当竖屏', () {
    for (final wh in [
      [4, 3],
      [1, 1],
      [16, 9],
    ]) {
      expect(Dimension(width: wh.first, height: wh.last).isVertical, isFalse);
    }
    expect(
      Dimension.fromJson({'width': 16, 'height': 9, 'rotate': 1}).isVertical,
      isTrue,
    );
    for (final w in [null, 0, -1]) {
      final d = Dimension(width: w, height: 1080);
      expect(d.hasSize, isFalse);
      expect(d.isVertical, isFalse);
      expect(d.cacheWidth, isNull);
    }
  });
  test('缩放手势仅放宽非全屏左右边界，仍避开顶栏与进度条', () {
    bool allowed(double x, double y, [bool full = false]) =>
        allowPlayerScaleStart(
          Offset(x, y),
          const Size(320, 180),
          fullScreen: full,
        );
    expect(allowed(14, 25), isTrue);
    expect(allowed(13, 25), isFalse);
    expect(allowed(306, 155), isTrue);
    expect(allowed(307, 155), isFalse);
    expect(allowed(14, 25, true), isFalse);
    expect(allowed(25, 25, true), isTrue);
    expect(allowed(30, 24), isFalse);
    expect(allowed(40, 156), isFalse);
    expect(allowed(double.nan, 50), isFalse);
  });
  test('空降数据坏项隔离，保留精彩时刻与正常片段', () {
    Map<String, dynamic> clip(List<dynamic> times) => {
      'category': 'sponsor',
      'UUID': 'u',
      'segment': times,
    };
    final rows = [
      null,
      'bad',
      clip([1]),
      clip([3, 2]),
      clip([0, double.nan]),
      clip(['1', 3]),
      {
        ...clip([1, 2]),
        'votes': 'bad',
      },
      {
        ...clip([1.25, 2]),
        'cid': 8,
      },
      {
        ...clip([5, 5]),
        'actionType': 'poi',
        'category': 'poi_highlight',
      },
    ];
    final list = SegmentItemModel.parseRemote(rows);
    expect(list.length, 2);
    expect(list.first.cid, '8');
    expect(list.first.segment, [1250, 2000]);
    expect(list.last.segment, [5000, 5000]);
    expect(SegmentItemModel.parseRemote([]), isEmpty);
  });
  test('听视频分段只从当前项往后，末尾与找不到当前项时交还播放列表', () {
    int? next(int? id) => nextAudioPartIndex([8, 11, 19], id, (e) => e);
    expect(next(8), 1);
    expect(next(11), 2);
    expect(next(19), isNull);
    expect(next(null), isNull);
    expect(next(10), isNull);
  });
  testWidgets('图片网格只变高度不重建，更改宽度或数据时重算', (tester) async {
    var builds = 0;
    final dims = ValueNotifier(const Size(320, 150));
    addTearDown(dims.dispose);
    final model = ImageModel(width: double.nan, height: -3, url: 'test');
    expect(model.width, 1);
    expect(model.height, 1);
    Widget grid() => ImageGridBuilder(
      picArr: [model],
      onTap: (_) {},
      onSecondaryTapUp: null,
      onLongPressStart: null,
      builder: (_, info) {
        builds++;
        expect(info.size.width, greaterThanOrEqualTo(0));
        expect(info.size.height.isFinite, isTrue);
        return [LayoutId(id: 0, child: const SizedBox())];
      },
    );
    Widget tree() => Center(
      child: ValueListenableBuilder(
        valueListenable: dims,
        child: grid(),
        builder: (_, d, c) => SizedBox.fromSize(size: d, child: c),
      ),
    );
    await tester.pumpWidget(tree());
    expect(builds, 1);
    dims.value = const Size(320, 160);
    await tester.pump();
    expect(builds, 1);
    dims.value = const Size(8, 160);
    await tester.pump();
    expect(builds, 2);
    await tester.pumpWidget(tree());
    expect(builds, 3);
  });
  testWidgets('投币特效对齐选择器，不拦截手势', (tester) async {
    for (final w in [260.0, 425.0, 525.0]) {
      var taps = 0;
      const k = ValueKey('effect');
      await tester.pumpWidget(
        Center(
          child: SizedBox(
            width: w,
            height: 100,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => taps++,
                  ),
                ),
                const Positioned.fill(
                  child: CoinEffectFrame(child: SizedBox(key: k, height: 300)),
                ),
              ],
            ),
          ),
        ),
      );
      expect(tester.getSize(find.byKey(k)).width, w.clamp(0, 425));
      expect(tester.getCenter(find.byKey(k)), const Offset(400, 300));
      await tester.tapAt(const Offset(400, 300));
      expect(taps, 1);
    }
  });
}
