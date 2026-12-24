import 'dart:convert';

import 'package:PiliPlus/models/common/ban_word_set.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('旧词库保持原义，普通词按字面匹配，正则允许斜杠外壳', () {
    final words = BanWordSet.decodeV2(
      jsonEncode({
        'v': 2,
        'plain': [' C++ ', '1.5'],
        'regex': ['/abc/'],
      }),
    );
    expect(words.hasGlobal, isFalse);
    final matcher = words.buildRegExp();
    expect(matcher.hasMatch('1a5'), isFalse);
    expect(matcher.hasMatch('C++'), isTrue);
    expect(matcher.hasMatch('ABC'), isTrue);
  });

  test('大词库全站标记去掉孤立词，保留顺序、重复项及正则规范化', () {
    final words = List.generate(8000, (i) => 'word-$i');
    final data = BanWordSet(
      plain: words,
      regex: const ['/abc/', 'xyz'],
      globalPlain: [...words.reversed, 'missing', 'word-3'],
      globalRegex: const ['xyz', '/abc/', 'missing'],
    );
    final loaded = BanWordSet.decodeV2(data.encode());
    expect(loaded.globalPlain, [...words.reversed, 'word-3']);
    expect(loaded.globalRegex, ['xyz', 'abc']);
    expect(BanWordSet.decodeV2(loaded.encode()).encode(), loaded.encode());
  });
}
