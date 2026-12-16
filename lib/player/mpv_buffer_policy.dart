import '../core/storage/app_preferences.dart';

class MpvBufferPlan {
  const MpvBufferPlan({
    required this.maxBytes,
    required this.maxBackBytes,
    required this.readAheadSeconds,
  });

  final int maxBytes;
  final int maxBackBytes;
  final int readAheadSeconds;

  List<List<String>> get commands => [
    ['set', 'demuxer-max-bytes', maxBytes.toString()],
    ['set', 'demuxer-max-back-bytes', maxBackBytes.toString()],
    ['set', 'demuxer-readahead-secs', readAheadSeconds.toString()],
  ];
}

/// Maps the app's coarse presets to bounded libmpv cache settings.
class MpvBufferPolicy {
  MpvBufferPolicy._();

  static const maximumBytes = 128 * 1024 * 1024;
  static const maximumBackBytes = 16 * 1024 * 1024;
  static const maximumReadAheadSeconds = 90;

  static MpvBufferPlan resolve(
    BufferPreset preset, {
    BufferTimeLimit timeLimit = BufferTimeLimit.seconds60,
    BufferByteLimit byteLimit = BufferByteLimit.mib64,
  }) {
    final presetReadAhead = switch (preset) {
      BufferPreset.dataSaver => 5,
      BufferPreset.balanced => 15,
      BufferPreset.lessStalls => maximumReadAheadSeconds,
    };
    final boundedBytes = byteLimit.bytes.clamp(1, maximumBytes).toInt();
    return MpvBufferPlan(
      maxBytes: boundedBytes,
      maxBackBytes: (boundedBytes ~/ 4).clamp(0, maximumBackBytes).toInt(),
      // The coarse preset remains responsible for startup/rebuffer behaviour;
      // the explicit cap prevents libmpv from reading beyond the user's limit.
      readAheadSeconds: presetReadAhead.clamp(1, timeLimit.seconds).toInt(),
    );
  }
}
