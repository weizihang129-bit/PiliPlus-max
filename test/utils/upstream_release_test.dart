import 'package:PiliPlus/utils/upstream_release.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('uses upstream baseline rather than fork build suffix or time', () {
    final release = UpstreamRelease.fromApi([
      {'tag_name': '2.2.1', 'body': 'old'},
      {
        'tag_name': '2.2.2-pre',
        'body': 'new features',
        'created_at': '2026-12-26T10:20:54Z',
        'prerelease': false,
      },
      {'tag_name': '3.0.0', 'draft': true},
      {'tag_name': 'invalid'},
    ]);
    expect(release.tag, '2.2.2-pre');
    expect(release.isNewerThan(integratedUpstreamTag), isTrue);
    expect(release.isNewerThan('2.2.2-pre'), isFalse);
    expect(release.isNewerThan('2.2.2'), isFalse);
  });

  test('stable, numeric patches and pre-release numeric suffix compare', () {
    expect(UpstreamRelease.compareTags('2.2.2', '2.2.2-pre'), greaterThan(0));
    expect(UpstreamRelease.compareTags('2.2.0.10', '2.2.0.2'), greaterThan(0));
    expect(UpstreamRelease.compareTags('v2.2.1', '2.2.1'), 0);
    expect(
      UpstreamRelease.compareTags('2.2.2-rc.10', '2.2.2-rc.2'),
      greaterThan(0),
    );
  });

  test('notifications compare only the first three numeric segments', () {
    const installed = '2.2.2.98';
    for (final tag in [
      '2.2.2-pre',
      '2.2.2',
      'v2.2.2',
      '2.2.2.100',
      '2.2.1',
      '2.1.99',
    ]) {
      expect(
        UpstreamRelease(tag, '').hasNewerPrefixThan(installed),
        isFalse,
        reason: tag,
      );
    }
    for (final tag in ['2.2.3-pre', '2.2.3', '2.10.0', '3.0.0']) {
      expect(
        UpstreamRelease(tag, '').hasNewerPrefixThan(installed),
        isTrue,
        reason: tag,
      );
    }
    expect(
      const UpstreamRelease('2.2.2-pre', '').hasNewerPrefixThan('2.2.1.97'),
      isTrue,
    );
    expect(
      () =>
          const UpstreamRelease('2.2.2-pre', '').hasNewerPrefixThan('SNAPSHOT'),
      throwsFormatException,
    );
  });

  test('API error object or empty list does not become up to date', () {
    expect(
      () => UpstreamRelease.fromApi({'message': 'rate limit'}),
      throwsFormatException,
    );
    expect(() => UpstreamRelease.fromApi([]), throwsFormatException);
  });

  test('official Atom fallback parses release and notes', () {
    final release = UpstreamRelease.fromAtom('''
<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
  <id>tag:github.com,2008:https://github.com/bggRGjQaUbCoE/PiliPlus/releases</id>
  <entry>
    <id>tag:github.com,2008:Repository/845829920/2.2.2-pre</id>
    <link rel="alternate" href="https://github.com/bggRGjQaUbCoE/PiliPlus/releases/tag/2.2.2-pre"/>
    <title>2.2.2-pre</title>
    <content type="html">&lt;p&gt;修复 HTTP/2&lt;/p&gt;</content>
  </entry>
</feed>
''');
    expect(release.tag, '2.2.2-pre');
    expect(release.notes, '修复 HTTP/2');
  });

  test('unrelated or empty Atom feed is rejected', () {
    expect(
      () => UpstreamRelease.fromAtom('<html>proxy error</html>'),
      throwsFormatException,
    );
  });
}
