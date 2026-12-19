import 'package:PiliPlus/utils/host_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'trusted bilibili and b23 hosts only allow exact domain or subdomain',
    () {
      expect(HostUtils.isBilibiliHost('www.bilibili.com'), isTrue);
      expect(HostUtils.isBilibiliHost('bilibili.com'), isTrue);
      expect(HostUtils.isBilibiliHost('BILIBILI.COM.'), isTrue);
      expect(HostUtils.isBilibiliHost('notbilibili.com'), isFalse);
      expect(HostUtils.isBilibiliHost('bilibili.com.evil.com'), isFalse);
      expect(HostUtils.isBilibiliHost('evilbilibili.com'), isFalse);
      expect(HostUtils.isB23Host('b23.tv'), isTrue);
      expect(HostUtils.isB23Host('b23.tv.evil.com'), isFalse);
      expect(HostUtils.isB23Host('notb23.tv'), isFalse);
    },
  );
}
