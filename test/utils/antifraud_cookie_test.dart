import 'package:PiliPlus/utils/antifraud_cookie.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only auth cookies are sent to biliSendCommAntifraud', () {
    final cookie = buildAntifraudCookie({
      'SESSDATA': 'sess',
      'bili_jct': 'jct',
      'DedeUserID': '100',
      'DedeUserID__ckMd5': 'md5',
      'buvid3': 'tracking',
      'b_nut': 'tracking2',
      'empty': '',
    });
    expect(
      cookie,
      'SESSDATA=sess;bili_jct=jct;DedeUserID=100;DedeUserID__ckMd5=md5',
    );
    expect(cookie.contains('buvid3'), isFalse);
    expect(cookie.contains('b_nut'), isFalse);
    expect(buildAntifraudCookie({'buvid3': 'only'}), isEmpty);
  });
}
