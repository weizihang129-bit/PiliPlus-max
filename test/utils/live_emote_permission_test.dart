import 'package:PiliPlus/models_new/live/live_emote/emoticon.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('live emote permission handles older and numeric responses', () {
    for (final v in [0, '0']) {
      expect(Emoticon.fromJson({'perm': v}).canSend, isFalse);
    }
    expect(Emoticon.fromJson({}).canSend, isTrue);
    expect(Emoticon.fromJson({'perm': 1}).canSend, isTrue);
  });
}
