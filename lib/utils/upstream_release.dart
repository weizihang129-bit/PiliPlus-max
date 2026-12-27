import 'package:html/parser.dart' as html;

/// The actual upstream source baseline is separate from our local build number.
/// Update this only after an approved upstream integration.
const integratedUpstreamTag = '2.2.1';

final class UpstreamRelease {
  const UpstreamRelease(this.tag, this.notes);

  final String tag;
  final String notes;

  static final _versionPattern = RegExp(
    r'^v?(\d+(?:\.\d+){1,3})(?:-([0-9A-Za-z.-]+))?$',
    caseSensitive: false,
  );

  static int compareTags(String first, String second) {
    final a = _versionPattern.firstMatch(first);
    final b = _versionPattern.firstMatch(second);
    if (a == null || b == null) {
      throw const FormatException('Invalid upstream release tag');
    }
    final av = a.group(1)!.split('.').map(int.parse).toList();
    final bv = b.group(1)!.split('.').map(int.parse).toList();
    for (var i = 0; i < 4; i++) {
      final result = (i < av.length ? av[i] : 0).compareTo(
        i < bv.length ? bv[i] : 0,
      );
      if (result != 0) return result;
    }
    final ap = a.group(2);
    final bp = b.group(2);
    if (ap == null || bp == null) {
      return ap == bp ? 0 : (ap == null ? 1 : -1);
    }
    final aa = ap.split('.');
    final ba = bp.split('.');
    for (var i = 0; i < aa.length && i < ba.length; i++) {
      final an = int.tryParse(aa[i]);
      final bn = int.tryParse(ba[i]);
      final result = an != null && bn != null
          ? an.compareTo(bn)
          : an != null
          ? -1
          : bn != null
          ? 1
          : aa[i].compareTo(ba[i]);
      if (result != 0) return result;
    }
    return aa.length.compareTo(ba.length);
  }

  bool isNewerThan(String baseline) => compareTags(tag, baseline) > 0;

  /// Notification follows the numeric upstream prefix of the installed fork.
  /// A local build suffix and an upstream pre-release suffix are not updates.
  bool hasNewerPrefixThan(String installedVersion) {
    final upstream = _versionPattern.firstMatch(tag);
    final installed = _versionPattern.firstMatch(installedVersion);
    if (upstream == null || installed == null) {
      throw const FormatException('Invalid version prefix');
    }
    final a = upstream.group(1)!.split('.').map(int.parse).toList();
    final b = installed.group(1)!.split('.').map(int.parse).toList();
    for (var i = 0; i < 3; i++) {
      final result = (i < a.length ? a[i] : 0).compareTo(
        i < b.length ? b[i] : 0,
      );
      if (result != 0) return result > 0;
    }
    return false;
  }

  static UpstreamRelease _latest(Iterable<UpstreamRelease> releases) {
    UpstreamRelease? latest;
    for (final release in releases) {
      if (!_versionPattern.hasMatch(release.tag)) continue;
      if (latest == null || compareTags(release.tag, latest.tag) > 0) {
        latest = release;
      }
    }
    return latest ?? (throw const FormatException('No valid release tags'));
  }

  static UpstreamRelease fromApi(Object? data) {
    if (data is! List) throw const FormatException('Invalid release response');
    return _latest(
      data
          .whereType<Map>()
          .where((item) => item['draft'] != true)
          .map(
            (item) => UpstreamRelease(
              item['tag_name'] is String ? item['tag_name'] as String : '',
              item['body'] is String ? item['body'] as String : '',
            ),
          ),
    );
  }

  /// GitHub's official public Atom feed is independent of API rate limits.
  /// Only accept the canonical repo feed and direct release tag links.
  static UpstreamRelease fromAtom(String source) {
    final document = html.parse(source);
    const repo = 'https://github.com/bggRGjQaUbCoE/PiliPlus/releases';
    final feed = document.querySelector('feed');
    if (feed == null ||
        feed.querySelector('id')?.text.trim() != 'tag:github.com,2008:$repo') {
      throw const FormatException('Invalid upstream feed');
    }
    const prefix = '$repo/tag/';
    return _latest(
      feed.querySelectorAll('entry').map((entry) {
        final url = entry
            .querySelector('link[rel="alternate"]')
            ?.attributes['href'];
        if (url == null || !url.startsWith(prefix)) {
          return const UpstreamRelease('', '');
        }
        final tag = Uri.decodeComponent(url.substring(prefix.length));
        final rawNotes = entry.querySelector('content')?.text ?? '';
        final notes = html.parseFragment(rawNotes).text ?? '';
        return UpstreamRelease(tag, notes.trim());
      }),
    );
  }
}
