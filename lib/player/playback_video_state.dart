class PlaybackVideoTrack {
  const PlaybackVideoTrack({
    required this.id,
    required this.label,
    required this.language,
    required this.selected,
    this.streamIndex,
  });

  final String id;
  final String label;
  final String? language;
  final bool selected;
  final int? streamIndex;

  PlaybackVideoTrack copyWith({bool? selected}) => PlaybackVideoTrack(
    id: id,
    label: label,
    language: language,
    selected: selected ?? this.selected,
    streamIndex: streamIndex,
  );
}

class PlaybackVideoTracks {
  const PlaybackVideoTracks({
    required this.audio,
    required this.subtitles,
    this.secondarySubtitleId,
  });

  final List<PlaybackVideoTrack> audio;
  final List<PlaybackVideoTrack> subtitles;
  final String? secondarySubtitleId;
}

class PlaybackVideoSnapshot {
  const PlaybackVideoSnapshot({
    required this.position,
    required this.duration,
    required this.bufferedPosition,
    required this.playing,
    required this.buffering,
    required this.volume,
    this.mediaReady = false,
    this.videoCodec,
    this.audioCodec,
    this.videoWidth,
    this.videoHeight,
    this.videoFrameRate,
    this.videoDecoder,
    this.audioDecoder,
    this.audioSampleRate,
    this.audioChannels,
  });

  final Duration position;
  final Duration duration;
  final Duration bufferedPosition;
  final bool playing;
  final bool buffering;
  final double volume;
  final bool mediaReady;
  final String? videoCodec;
  final String? audioCodec;
  final int? videoWidth;
  final int? videoHeight;
  final double? videoFrameRate;
  final String? videoDecoder;
  final String? audioDecoder;
  final int? audioSampleRate;
  final int? audioChannels;
}

/// 保留结束位置，供播放会话区分正常完成和媒体流提前结束。
class PlaybackUnexpectedEnd {
  const PlaybackUnexpectedEnd({required this.position, required this.duration});

  final Duration position;
  final Duration duration;

  Duration get remaining => duration - position;
}
