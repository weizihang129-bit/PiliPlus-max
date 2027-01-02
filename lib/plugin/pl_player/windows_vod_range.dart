import 'package:PiliPlus/models/common/video/cdn_type.dart';

/// This edge may reject open-ended reads (bytes=0-) even for a valid URL.
/// Let libavformat advance the range and handle seeks on both EDL tracks.
/// media_kit joins loadfile options with commas, so quote the nested list.
Map<String, String> windowsVodRangeOptions({
  required String? video,
  required String? audio,
}) {
  if (!_isAkamaiTrack(video) && !_isAkamaiTrack(audio)) return const {};
  return const {
    'stream-lavf-o': '"request_size=1048576,multiple_requests=1"',
  };
}

bool _isAkamaiTrack(String? url) {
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

// A resumed DASH file reads its index before seeking to a distant fragment.
// Reuse HTTP connections where supported. Do not change range boundaries on
// ordinary mirrors, or apply this to arbitrary URLs supplied by a user.
Map<String, String> androidDashReadOptions(String video, String? audio) {
  bool mirror(String url) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.userInfo.isEmpty &&
        !uri.hasFragment &&
        uri.host.endsWith('.bilivideo.com') &&
        CDNService.values.any((cdn) => cdn.host == uri.host) &&
        (uri.port == 443 || uri.port == 4483) &&
        uri.path.endsWith('.m4s');
  }

  if (!mirror(video) || (audio != null && audio.isNotEmpty && !mirror(audio))) {
    return const {};
  }
  return const {
    'stream-lavf-o': '"multiple_requests=1,short_seek_size=65536"',
    // Refill as soon as space is available, within the existing user caps.
    'demuxer-hysteresis-secs': '0',
  };
}

// Android: the option applies to the entire media entry, including audio.
// Leave mixed origins on their original request policy.
Map<String, String> androidVodRangeOptions({
  required String video,
  required String? audio,
  required bool onlyAudio,
}) {
  final hasAudio = audio != null && audio.isNotEmpty;
  if (hasAudio && !_isAkamaiTrack(audio)) return const {};
  if (!(onlyAudio && hasAudio) && !_isAkamaiTrack(video)) return const {};
  return const {
    'stream-lavf-o': '"request_size=4194304,multiple_requests=1"',
  };
}
