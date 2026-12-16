import 'dart:convert';

import 'media_source.dart';
import 'subtitle_cue_parser.dart';
import '../../player/subtitle_playback_policy.dart';

typedef SubtitleBytesLoader = Future<List<int>> Function(Uri uri);

/// Browsers cannot expose app-owned file URIs to the player. Keep sidecar
/// locations unchanged and let the browser playback surface decide support.
class LocalSubtitleTextCache {
  LocalSubtitleTextCache({Object? cacheDirectory});

  static const maximumSubtitleBytes =
      SubtitlePlaybackPolicy.maximumSubtitleBytes;
  static const maximumSubtitleCues = SubtitlePlaybackPolicy.maximumTimelineCues;
  static const _timelineTextCodecs = {
    'srt',
    'subrip',
    'vtt',
    'webvtt',
    'ass',
    'ssa',
    'smi',
    'sami',
    'sub',
    'microdvd',
  };

  Future<List<MediaExternalSubtitle>> normalize(
    Iterable<MediaExternalSubtitle> subtitles, {
    SubtitleBytesLoader? bytesLoader,
  }) async {
    final result = <MediaExternalSubtitle>[];
    for (final subtitle in subtitles) {
      final codec = subtitle.codec?.toLowerCase();
      if (bytesLoader == null ||
          !{'srt', 'vtt', 'ass', 'ssa'}.contains(codec)) {
        result.add(subtitle);
        continue;
      }
      try {
        final bytes = await bytesLoader(subtitle.uri);
        if (bytes.isEmpty || bytes.length > maximumSubtitleBytes) {
          throw const FormatException('Subtitle size is invalid.');
        }
        final text = utf8.decode(bytes);
        result.add(
          MediaExternalSubtitle(
            uri: subtitle.uri,
            label: subtitle.label,
            codec: subtitle.codec,
            selectedByDefault: subtitle.selectedByDefault,
            cues: parseSubtitleCues(
              text,
              codec: codec!,
              maximumCues: maximumSubtitleCues,
            ),
          ),
        );
      } on Object {
        result.add(subtitle);
      }
    }
    return List.unmodifiable(result);
  }

  String decodeText(List<int> bytes) {
    if (bytes.isEmpty || bytes.length > maximumSubtitleBytes) {
      throw const FormatException('Subtitle size is invalid.');
    }
    return utf8.decode(bytes).replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  }

  /// Parses cue timing while retaining the caller's URI and subtitle metadata.
  Future<MediaExternalSubtitle> prepareForTimeline(
    MediaExternalSubtitle subtitle, {
    required SubtitleBytesLoader bytesLoader,
    double? videoFrameRate,
  }) async {
    final codec = subtitle.codec?.toLowerCase();
    if (!_timelineTextCodecs.contains(codec)) return subtitle;
    try {
      final bytes = await bytesLoader(subtitle.uri);
      if (bytes.isEmpty || bytes.length > maximumSubtitleBytes) {
        throw const FormatException('Subtitle size is invalid.');
      }
      final text = utf8
          .decode(bytes)
          .replaceAll('\r\n', '\n')
          .replaceAll('\r', '\n');
      return MediaExternalSubtitle(
        uri: subtitle.uri,
        label: subtitle.label,
        codec: subtitle.codec,
        selectedByDefault: subtitle.selectedByDefault,
        cues: parseSubtitleCues(
          text,
          codec: codec!,
          maximumCues: maximumSubtitleCues,
          frameRate: videoFrameRate,
          subtitleLabel: subtitle.label,
        ),
      );
    } on Object {
      return subtitle;
    }
  }
}
