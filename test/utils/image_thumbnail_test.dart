import 'dart:io';

import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  test('动态应用图标不追加缩略参数，普通封面按原规则处理', () {
    const logo = 'https://i0.hdslb.com/app_logo.png';
    expect(ImageUtils.dynamicCoverUrl(logo), logo);
    expect(ImageUtils.dynamicCoverUrl('$logo?v=1'), '$logo?v=1');
    const cover = 'https://i0.hdslb.com/cover.png';
    expect(
      ImageUtils.dynamicCoverUrl(cover),
      ImageUtils.safeThumbnailUrl(cover),
    );
  });
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'piliplus-image-thumbnail-test-',
    );
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.localCache = await Hive.openBox('localCache');
  });

  setUp(() async {
    await GStorage.setting.clear();
    await GStorage.localCache.clear();
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  testWidgets('image thumbnail test', (tester) async {
    GlobalData().imgQuality = 10;
    expect(ImageUtils.thumbnailUrl(_httpImage, 50), '$_httpsImage@50q$_suffix');
    expect(ImageUtils.thumbnailUrl(null), '');
    expect(
      ImageUtils.thumbnailUrl(_httpImage, 1),
      '$_httpsImage@${GlobalData().imgQuality}q$_suffix',
    );
    expect(ImageUtils.thumbnailUrl(_httpImage, 100), _httpsImage);

    GlobalData().imgQuality = 100;
    expect(ImageUtils.thumbnailUrl(_httpImage, 1), _httpsImage);
    expect(ImageUtils.thumbnailUrl(_httpImage, 100), _httpsImage);

    GlobalData().imgQuality = 100;
    expect(ImageUtils.thumbnailUrl(_httpImage2), _httpsImage2);

    GlobalData().imgQuality = 10;
    expect(
      ImageUtils.thumbnailUrl(_httpImage2),
      '$_https${_image2}_${GlobalData().imgQuality}q$_suffix',
    );
  });
}

const _suffix = '.webp';

const _http = 'http';
const _https = 'https';
const _image = '://a.com/b.jpg';
const _httpImage = '$_http$_image';
const _httpsImage = '$_https$_image';

const _image2 = '$_image@10w_@10h';

const _httpImage2 = '$_http$_image2$_suffix';
const _httpsImage2 = '$_https$_image2$_suffix';
