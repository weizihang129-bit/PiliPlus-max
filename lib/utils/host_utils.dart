abstract final class HostUtils {
  static String _normalize(String host) =>
      host.trim().toLowerCase().replaceFirst(RegExp(r'\.$'), '');

  static bool isHostOrSubdomain(String host, String domain) {
    final h = _normalize(host);
    final d = _normalize(domain);
    if (h.isEmpty || d.isEmpty) return false;
    return h == d || h.endsWith('.$d');
  }

  static bool isBilibiliHost(String host) =>
      isHostOrSubdomain(host, 'bilibili.com');

  static bool isB23Host(String host) => isHostOrSubdomain(host, 'b23.tv');
}
