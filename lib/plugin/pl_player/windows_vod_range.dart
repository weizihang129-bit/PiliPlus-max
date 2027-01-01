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
  return const {'stream-lavf-o': 'request_size=4194304'};
}
