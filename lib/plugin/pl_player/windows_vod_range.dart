import 'package:PiliPlus/models/common/video/cdn_type.dart';

/// This edge may reject open-ended reads (bytes=0-) even for a valid URL.
/// Let libavformat advance the range and handle seeks on both EDL tracks.
/// media_kit joins loadfile options with commas, so quote the nested list.
Map<String, String> windowsVodRangeOptions({
  required String? video,
  required String? audio,
}) {
  bool affected(String? url) {
    if (url == null) return false;
    final uri = Uri.tryParse(url);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host == CDNService.akamai.host &&
        uri.port == 443 &&
        uri.userInfo.isEmpty &&
        !uri.hasFragment &&
        uri.path.endsWith('.m4s');
  }

  if (!affected(video) && !affected(audio)) return const {};
  return const {
    'stream-lavf-o': '"request_size=1048576,multiple_requests=1"',
  };
}
