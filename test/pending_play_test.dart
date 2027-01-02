import 'package:PiliPlus/pages/video/pending_play.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('manual playback requires a tap and consumes repeated taps once', () {
    final pending = PendingPlay();
    var starts = 0;
    pending
      ..finish(true)
      ..request(() => starts++)
      ..request(() => starts++);
    expect(starts, 0);
    pending
      ..finish(true)
      ..finish(true);
    expect(starts, 1);
  });

  test('cancelled or failed requests cannot play on a later page', () {
    final pending = PendingPlay();
    var starts = 0;
    pending
      ..request(() => starts++)
      ..cancel()
      ..finish(true)
      ..request(() => starts++)
      ..finish(false)
      ..finish(true);
    expect(starts, 0);
  });
}
