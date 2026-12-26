import 'package:PiliPlus/plugin/pl_player/windows_vod_range.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const host = 'upos-hz-mirrorakam.akamaized.net';
  const edge = 'https://$host/dir/v.m4s?x=%2b&x=%2B&hdnts=test';
  const other = 'https://upos-sz-mirrorcosov.bilivideo.com/dir/a.m4s';

  test('either active DASH track enables one quoted per-file option', () {
    for (final pair in [
      (edge, other),
      (other, edge),
      (edge, edge),
      (edge, null),
      (null, edge),
    ]) {
      final options = windowsVodRangeOptions(video: pair.$1, audio: pair.$2);
      expect(options, {
        'stream-lavf-o': '"request_size=1048576,multiple_requests=1"',
      });
    }
  });

  test('unrelated tracks and subsequent loads retain their defaults', () {
    for (final url in [
      null,
      other,
      'http://$host/a.m4s',
      'https://$host:4483/a.m4s',
      'https://$host.invalid/a.m4s',
      'https://$host@other.invalid/a.m4s',
      'https://user@$host/a.m4s',
      'https://$host/a.m4s#end',
      'https://$host/live.flv?file=a.m4s',
      'https://$host/v.mp4',
      'https://[invalid',
    ]) {
      expect(windowsVodRangeOptions(video: url, audio: other), isEmpty);
    }
  });
}
