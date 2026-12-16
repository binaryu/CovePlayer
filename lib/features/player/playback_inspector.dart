import 'playback_diagnostic.dart';

/// Non-sensitive runtime values shown by the in-player playback inspector.
///
/// This deliberately has no source URL, server address, media title, item ID,
/// request headers, or session identifiers. The same shape is used by the
/// explicit support-bundle copy action, so adding fields here is a privacy
/// review point rather than an incidental UI change.
class PlaybackInspectorSnapshot {
  const PlaybackInspectorSnapshot({
    required this.engine,
    required this.playMethod,
    required this.position,
    required this.duration,
    required this.bufferedPosition,
    required this.isPlaying,
    required this.isBuffering,
    required this.canSeek,
    this.videoCodec,
    this.audioCodec,
    this.videoWidth,
    this.videoHeight,
    this.videoBitrate,
    this.videoHdrFormat,
    this.videoColorSpace,
    this.videoColorRange,
    this.videoColorTransfer,
    this.networkRoute,
    this.videoFrameRate,
    this.videoDecoder,
    this.audioDecoder,
    this.droppedFrames,
    this.audioSampleRate,
    this.audioChannels,
    this.audioBitrate,
    this.transcodingReasons = const [],
    this.sampledAt,
    this.requestedEngine,
    this.engineReason,
    this.engineStage,
    this.decoderRequest,
    this.preloadStatus,
    this.preloadReason,
    this.preloadBytes,
    this.preloadRangeReused = false,
  });

  factory PlaybackInspectorSnapshot.initial({
    required String engine,
    required String playMethod,
  }) => PlaybackInspectorSnapshot(
    engine: engine,
    playMethod: playMethod,
    position: Duration.zero,
    duration: Duration.zero,
    bufferedPosition: Duration.zero,
    isPlaying: true,
    isBuffering: true,
    canSeek: false,
  );

  final String engine;
  final String playMethod;
  final Duration position;
  final Duration duration;
  final Duration bufferedPosition;
  final bool isPlaying;
  final bool isBuffering;
  final bool canSeek;
  final String? videoCodec;
  final String? audioCodec;
  final int? videoWidth;
  final int? videoHeight;
  final int? videoBitrate;
  final String? videoHdrFormat;
  final String? videoColorSpace;
  final String? videoColorRange;
  final String? videoColorTransfer;
  final String? networkRoute;
  final double? videoFrameRate;
  final String? videoDecoder;
  final String? audioDecoder;
  final int? droppedFrames;
  final int? audioSampleRate;
  final int? audioChannels;
  final int? audioBitrate;
  final List<String> transcodingReasons;
  final DateTime? sampledAt;
  final String? requestedEngine;
  final String? engineReason;
  final String? engineStage;
  final String? decoderRequest;
  final String? preloadStatus;
  final String? preloadReason;
  final int? preloadBytes;
  final bool preloadRangeReused;

  Duration get bufferAhead =>
      bufferedPosition > position ? bufferedPosition - position : Duration.zero;

  String? get videoResolution {
    if (videoWidth != null &&
        videoWidth! > 0 &&
        videoHeight != null &&
        videoHeight! > 0) {
      return [videoWidth, videoHeight].join('x');
    }
    return null;
  }

  String? get audioOutput {
    final parts = <String>[];
    if (audioSampleRate != null && audioSampleRate! > 0) {
      parts.add('$audioSampleRate Hz');
    }
    if (audioChannels != null && audioChannels! > 0) {
      parts.add('$audioChannels ch');
    }
    return parts.isEmpty ? null : parts.join(' / ');
  }

  PlaybackInspectorSnapshot copyWith({
    String? engine,
    String? playMethod,
    Duration? position,
    Duration? duration,
    Duration? bufferedPosition,
    bool? isPlaying,
    bool? isBuffering,
    bool? canSeek,
    String? videoCodec,
    String? audioCodec,
    int? videoWidth,
    int? videoHeight,
    int? videoBitrate,
    String? videoHdrFormat,
    String? videoColorSpace,
    String? videoColorRange,
    String? videoColorTransfer,
    String? networkRoute,
    double? videoFrameRate,
    String? videoDecoder,
    String? audioDecoder,
    int? droppedFrames,
    int? audioSampleRate,
    int? audioChannels,
    int? audioBitrate,
    List<String>? transcodingReasons,
    DateTime? sampledAt,
    String? requestedEngine,
    String? engineReason,
    String? engineStage,
    String? decoderRequest,
    String? preloadStatus,
    String? preloadReason,
    int? preloadBytes,
    bool? preloadRangeReused,
    bool clearPreloadDetails = false,
  }) => PlaybackInspectorSnapshot(
    engine: engine ?? this.engine,
    playMethod: playMethod ?? this.playMethod,
    position: position ?? this.position,
    duration: duration ?? this.duration,
    bufferedPosition: bufferedPosition ?? this.bufferedPosition,
    isPlaying: isPlaying ?? this.isPlaying,
    isBuffering: isBuffering ?? this.isBuffering,
    canSeek: canSeek ?? this.canSeek,
    videoCodec: videoCodec ?? this.videoCodec,
    audioCodec: audioCodec ?? this.audioCodec,
    videoWidth: videoWidth ?? this.videoWidth,
    videoHeight: videoHeight ?? this.videoHeight,
    videoBitrate: videoBitrate ?? this.videoBitrate,
    videoHdrFormat: videoHdrFormat ?? this.videoHdrFormat,
    videoColorSpace: videoColorSpace ?? this.videoColorSpace,
    videoColorRange: videoColorRange ?? this.videoColorRange,
    videoColorTransfer: videoColorTransfer ?? this.videoColorTransfer,
    networkRoute: networkRoute ?? this.networkRoute,
    videoFrameRate: videoFrameRate ?? this.videoFrameRate,
    videoDecoder: videoDecoder ?? this.videoDecoder,
    audioDecoder: audioDecoder ?? this.audioDecoder,
    droppedFrames: droppedFrames ?? this.droppedFrames,
    audioSampleRate: audioSampleRate ?? this.audioSampleRate,
    audioChannels: audioChannels ?? this.audioChannels,
    audioBitrate: audioBitrate ?? this.audioBitrate,
    transcodingReasons: transcodingReasons ?? this.transcodingReasons,
    sampledAt: sampledAt ?? this.sampledAt,
    requestedEngine: requestedEngine ?? this.requestedEngine,
    engineReason: engineReason ?? this.engineReason,
    engineStage: engineStage ?? this.engineStage,
    decoderRequest: decoderRequest ?? this.decoderRequest,
    preloadStatus: preloadStatus ?? this.preloadStatus,
    preloadReason: clearPreloadDetails ? preloadReason : preloadReason ?? this.preloadReason,
    preloadBytes: clearPreloadDetails ? preloadBytes : preloadBytes ?? this.preloadBytes,
    preloadRangeReused: preloadRangeReused ?? this.preloadRangeReused,
  );
}

/// Fixed event names prevent arbitrary platform log lines entering a support
/// bundle. Error text enters only through [PlaybackDiagnostic], which redacts
/// sensitive values before this buffer receives it.
enum PlaybackSessionEventKind {
  started,
  ready,
  playing,
  paused,
  buffering,
  retrying,
  sourceLoadError,
  sourceLoadRetry,
  engineSwitch,
  preload,
  stopped,
  error,
}

class PlaybackSessionDiagnosticEvent {
  const PlaybackSessionDiagnosticEvent._({
    required this.kind,
    required this.occurredAt,
    this.category,
    this.failureStage,
    this.message,
    this.resourceKind,
    this.httpStatus,
    this.retryAttempt,
    this.retryDelayMs,
    this.loadCanceled,
    this.fromEngine,
    this.toEngine,
    this.reason,
    this.status,
    this.bytes,
  });

  final PlaybackSessionEventKind kind;
  final DateTime occurredAt;
  final String? category;
  final String? failureStage;
  final String? message;
  final String? resourceKind;
  final int? httpStatus;
  final int? retryAttempt;
  final int? retryDelayMs;
  final bool? loadCanceled;
  final String? fromEngine;
  final String? toEngine;
  final String? reason;
  final String? status;
  final int? bytes;

  String toPlainText() {
    final lines = <String>[
      '${occurredAt.toUtc().toIso8601String()} ${kind.name}',
    ];
    if (category != null) {
      lines.add('category=${_safeTechnicalValue(category)}');
    }
    if (failureStage != null) {
      lines.add('stage=${_safeTechnicalValue(failureStage)}');
    }
    if (message != null) {
      lines.add('message=${PlaybackDiagnostic.redact(message!)}');
    }
    if (resourceKind != null) {
      lines.add('resource=${_safeTechnicalValue(resourceKind)}');
    }
    if (httpStatus != null) lines.add('http_status=$httpStatus');
    if (retryAttempt != null) lines.add('attempt=$retryAttempt');
    if (retryDelayMs != null) lines.add('scheduled_delay_ms=$retryDelayMs');
    if (loadCanceled != null) lines.add('load_canceled=$loadCanceled');
    if (fromEngine != null) lines.add('from=${_safeTechnicalValue(fromEngine)}');
    if (toEngine != null) lines.add('to=${_safeTechnicalValue(toEngine)}');
    if (reason != null) lines.add('reason=${_safeTechnicalValue(reason)}');
    if (status != null) lines.add('status=${_safeTechnicalValue(status)}');
    if (bytes != null) lines.add('bytes=$bytes');
    return lines.join(' ');
  }
}

/// A deliberately in-memory ring buffer for one open player session.
///
/// It never subscribes to raw native logs or writes automatically to disk.
/// A user must explicitly copy the resulting [PlaybackSupportBundle].
class PlaybackSessionDiagnostics {
  PlaybackSessionDiagnostics({int capacity = 24, DateTime Function()? clock})
    : assert(capacity > 0),
      _capacity = capacity,
      _clock = clock ?? DateTime.now;

  final int _capacity;
  final DateTime Function() _clock;
  final List<PlaybackSessionDiagnosticEvent> _events = [];

  List<PlaybackSessionDiagnosticEvent> get events => List.unmodifiable(_events);

  void clear() => _events.clear();

  void begin() {
    clear();
    recordEvent(PlaybackSessionEventKind.started);
  }

  void recordEvent(PlaybackSessionEventKind kind) {
    if (_events.isNotEmpty && _events.last.kind == kind) return;
    _append(
      PlaybackSessionDiagnosticEvent._(
        kind: kind,
        occurredAt: _clock().toUtc(),
      ),
    );
  }

  void recordDiagnostic(PlaybackDiagnostic diagnostic) {
    _append(
      PlaybackSessionDiagnosticEvent._(
        kind: PlaybackSessionEventKind.error,
        occurredAt: diagnostic.occurredAt.toUtc(),
        category: diagnostic.category,
        failureStage: diagnostic.failureStage,
        message: diagnostic.message,
      ),
    );
  }

  void recordSourceLoadError({
    String? category,
    String? failureStage,
    String? resourceKind,
    int? httpStatus,
    bool? loadCanceled,
  }) {
    _append(
      PlaybackSessionDiagnosticEvent._(
        kind: PlaybackSessionEventKind.sourceLoadError,
        occurredAt: _clock().toUtc(),
        category: category,
        failureStage: failureStage,
        resourceKind: resourceKind,
        httpStatus: httpStatus != null && httpStatus >= 100 && httpStatus <= 599
            ? httpStatus
            : null,
        loadCanceled: loadCanceled,
      ),
    );
  }

  void recordSourceLoadRetry({String? resourceKind, int? attempt}) {
    _append(
      PlaybackSessionDiagnosticEvent._(
        kind: PlaybackSessionEventKind.sourceLoadRetry,
        occurredAt: _clock().toUtc(),
        resourceKind: resourceKind,
        retryAttempt: attempt != null && attempt > 0 ? attempt : null,
      ),
    );
  }

  void recordRetry({
    String? category,
    String? failureStage,
    int? attempt,
    int? delayMs,
  }) {
    _append(
      PlaybackSessionDiagnosticEvent._(
        kind: PlaybackSessionEventKind.retrying,
        occurredAt: _clock().toUtc(),
        category: category,
        failureStage: failureStage,
        retryAttempt: attempt != null && attempt > 0 ? attempt : null,
        retryDelayMs: delayMs != null && delayMs >= 0 ? delayMs : null,
      ),
    );
  }

  void recordEngineSwitch({
    required String fromEngine,
    required String toEngine,
    required String reason,
  }) {
    _append(
      PlaybackSessionDiagnosticEvent._(
        kind: PlaybackSessionEventKind.engineSwitch,
        occurredAt: _clock().toUtc(),
        fromEngine: fromEngine,
        toEngine: toEngine,
        reason: reason,
      ),
    );
  }

  void recordPreload({
    required String status,
    String? reason,
    int? bytes,
    int? httpStatus,
  }) {
    _append(
      PlaybackSessionDiagnosticEvent._(
        kind: PlaybackSessionEventKind.preload,
        occurredAt: _clock().toUtc(),
        status: status,
        reason: reason,
        bytes: bytes != null && bytes >= 0 ? bytes : null,
        httpStatus: httpStatus != null && httpStatus >= 100 && httpStatus <= 599
            ? httpStatus
            : null,
      ),
    );
  }

  PlaybackSupportBundle buildBundle(
    PlaybackInspectorSnapshot snapshot, {
    String? appVersion,
    bool publish = true,
    bool currentSession = false,
  }) {
    final bundle = PlaybackSupportBundle._(
      snapshot: snapshot,
      events: events,
      appVersion: appVersion,
      currentSession: currentSession,
    );
    if (publish) PlaybackSupportBundle.publish(bundle);
    return bundle;
  }

  void _append(PlaybackSessionDiagnosticEvent event) {
    _events.add(event);
    if (_events.length > _capacity) {
      _events.removeAt(0);
    }
  }
}

/// Explicitly copied, plain-text support data for the current player session.
///
/// The bundle has a fixed allow-list of runtime fields. It intentionally does
/// not contain the media title, source URL, server address, headers, tokens,
/// item IDs, media source IDs, or playback session IDs.
class PlaybackSupportBundle {
  const PlaybackSupportBundle._({
    required this.snapshot,
    required this.events,
    required this.currentSession,
    this.appVersion,
  });

  static const unavailable = 'Unavailable';

  static PlaybackSupportBundle? _lastPublished;
  static final _activeCaptures = <Object, PlaybackSupportBundle Function()>{};

  static PlaybackSupportBundle? get lastPublished => _lastPublished;

  static PlaybackSupportBundle? captureForExport() =>
      _activeCaptures.values.lastOrNull?.call() ?? _lastPublished;

  static void attach(Object owner, PlaybackSupportBundle Function() capture) {
    _activeCaptures.remove(owner);
    _activeCaptures[owner] = capture;
  }

  static bool ownsSession(Object owner) =>
      identical(_activeCaptures.keys.lastOrNull, owner);

  static void detach(Object owner) {
    _activeCaptures.remove(owner);
  }

  static void publish(PlaybackSupportBundle bundle) {
    _lastPublished = bundle;
  }

  final PlaybackInspectorSnapshot snapshot;
  final List<PlaybackSessionDiagnosticEvent> events;
  final bool currentSession;
  final String? appVersion;

  String toPlainText() => [
    'CovePlayer playback support bundle',
    'Session: ${currentSession ? 'current' : 'last'}',
    'Snapshot sampled at: ${snapshot.sampledAt?.toUtc().toIso8601String() ?? unavailable}',
    'App version: ${_safeAppVersion(appVersion)}',
    'Privacy: media titles, URLs, server addresses, headers, tokens, and IDs are excluded.',
    'Requested engine: ${_safeTechnicalValue(snapshot.requestedEngine)}',
    'Active engine: ${_safeTechnicalValue(snapshot.engine)}',
    'Engine stage: ${_safeTechnicalValue(snapshot.engineStage)}',
    'Engine selection reason: ${_safeTechnicalValue(snapshot.engineReason)}',
    'Decoder requested: ${_safeTechnicalValue(snapshot.decoderRequest)}',
    'Display HDR output: $unavailable',
    'Play method: ${_safeTechnicalValue(snapshot.playMethod)}',
    'Transcoding reasons: ${snapshot.transcodingReasons.isEmpty ? unavailable : PlaybackDiagnostic.safeTranscodingReasons(snapshot.transcodingReasons).join(', ')}',
    'Position: ${_formatDuration(snapshot.position)}',
    'Duration: ${_formatDuration(snapshot.duration)}',
    'Buffer ahead: ${_formatDuration(snapshot.bufferAhead)}',
    'Playing: ${snapshot.sampledAt == null ? unavailable : snapshot.isPlaying}',
    'Buffering: ${snapshot.sampledAt == null ? unavailable : snapshot.isBuffering}',
    'Seekable: ${snapshot.sampledAt == null ? unavailable : snapshot.canSeek}',
    'Video codec: ${_safeTechnicalValue(snapshot.videoCodec)}',
    'Resolution: ${_safeTechnicalValue(snapshot.videoResolution)}',
    'Video bitrate: ${_formatBitrate(snapshot.videoBitrate)}',
    'HDR format: ${_safeTechnicalValue(snapshot.videoHdrFormat)}',
    'Color space: ${_safeTechnicalValue(snapshot.videoColorSpace)}',
    'Color range: ${_safeTechnicalValue(snapshot.videoColorRange)}',
    'Color transfer: ${_safeTechnicalValue(snapshot.videoColorTransfer)}',
    'Frame rate: ${_formatFrameRate(snapshot.videoFrameRate)}',
    'Video decoder: ${_safeTechnicalValue(snapshot.videoDecoder)}',
    'Dropped frames: ${snapshot.droppedFrames ?? unavailable}',
    'Audio codec: ${_safeTechnicalValue(snapshot.audioCodec)}',
    'Audio output: ${_safeTechnicalValue(snapshot.audioOutput)}',
    'Audio bitrate: ${_formatBitrate(snapshot.audioBitrate)}',
    'Audio decoder: ${_safeTechnicalValue(snapshot.audioDecoder)}',
    'Network route: ${_safeTechnicalValue(snapshot.networkRoute)}',
    'Next preload: ${_safeTechnicalValue(snapshot.preloadStatus)}',
    'Next preload reason: ${_safeTechnicalValue(snapshot.preloadReason)}',
    'Next preload bytes: ${snapshot.preloadBytes ?? unavailable}',
    'Current playback read cached data within the preloaded range: ${snapshot.preloadRangeReused ? 'observed' : unavailable}',
    'Network status: $unavailable',
    'Session events:',
    if (events.isEmpty)
      'none'
    else
      ...events.map((event) => event.toPlainText()),
  ].join('\n');
}

String _formatDuration(Duration value) {
  final total = value.inSeconds.clamp(0, 99 * 3600 + 59 * 60 + 59);
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = total % 60;
  String two(int value) => value.toString().padLeft(2, '0');
  return hours > 0
      ? '$hours:${two(minutes)}:${two(seconds)}'
      : '${two(minutes)}:${two(seconds)}';
}

String _formatFrameRate(double? frameRate) {
  if (frameRate == null || frameRate <= 0) {
    return PlaybackSupportBundle.unavailable;
  }
  final rounded = frameRate.roundToDouble();
  return '${frameRate == rounded ? frameRate.toStringAsFixed(0) : frameRate.toStringAsFixed(2)} fps';
}

String _formatBitrate(int? bitrate) {
  if (bitrate == null || bitrate <= 0) return PlaybackSupportBundle.unavailable;
  if (bitrate >= 1000000) {
    final megabits = bitrate / 1000000;
    return '${megabits.toStringAsFixed(megabits == megabits.roundToDouble() ? 0 : 1)} Mbps';
  }
  return '${(bitrate / 1000).round()} kbps';
}

/// Allows only technical runtime identifiers into the inspector or export.
///
/// Adapters call this at their boundary because codec labels may originate in
/// server metadata. A value that looks like a URL, credential, or arbitrary
/// display text is treated as unavailable instead of being shown.
String? sanitizePlaybackTechnicalValue(String? value) {
  if (value == null || value.trim().isEmpty) return null;
  final redacted = PlaybackDiagnostic.redact(value);
  if (redacted.length > _maximumTechnicalValueLength ||
      redacted.contains('<media-url>') ||
      redacted.contains('<redacted>')) {
    return null;
  }
  if (_fixedTechnicalValues.contains(redacted) ||
      _isResolution(redacted) ||
      _isAudioOutput(redacted)) {
    return redacted;
  }
  final normalized = redacted.toLowerCase();
  if (_fixedTechnicalValues.contains(normalized)) return normalized;
  final ffmpeg = _ffmpegDecoderPattern.firstMatch(normalized);
  if (ffmpeg != null) return 'ffmpeg-${ffmpeg.group(1)}';
  return _isKnownCodecOrMimeList(normalized) || _isKnownDecoderName(normalized)
      ? normalized
      : null;
}

const _maximumTechnicalValueLength = 96;

const _fixedTechnicalValues = <String>{
  'Media3',
  'MPV',
  'MDK',
  'DirectPlay',
  'DirectStream',
  'Transcode',
  'network',
  'decoder',
  'decoder_resources_reclaimed',
  'security',
  'tls',
  'proxy',
  'resume_stall',
  'authentication',
  'forbidden',
  'stream_expired',
  'stream_ended',
  'source_load',
  'server_busy',
  'server_unavailable',
  'first_frame_timeout',
  'unknown',
  'mpv',
  'negotiation',
  'queue',
  'engine-switch',
  'source-open',
  'stream-read',
  'subtitle',
  'transcode',
  'hdr10',
  'hdr10+',
  'hlg',
  'pq',
  'sdr',
  'dolby vision',
  'bt.601',
  'bt.709',
  'bt.2020',
  'full',
  'limited',
  'remote-direct',
  'server-direct',
  'server-transcode',
  'first-frame',
  'primary',
  'hls_playlist',
  'hls_main',
  'hls_video',
  'hls_audio',
  'hls_subtitle',
  'hls_key_main',
  'hls_key_video',
  'hls_key_audio',
  'hls_key_subtitle',
  'dash_manifest',
  'dash_init_video',
  'dash_init_audio',
  'dash_init_subtitle',
  'dash_video',
  'dash_audio',
  'dash_subtitle',
  'sidecar_subtitle',
  'hls-playlist',
  'hls-main',
  'hls-video',
  'hls-audio',
  'hls-subtitle',
  'hls-key-main',
  'hls-key-video',
  'hls-key-audio',
  'hls-key-subtitle',
  'dash-manifest',
  'dash-init-video',
  'dash-init-audio',
  'dash-init-subtitle',
  'dash-video',
  'dash-audio',
  'dash-subtitle',
  'sidecar-subtitle',
  'manual',
  'automatic',
  'Web',
  'platform_fallback',
  'decoder_error',
  'preferhardware',
  'hardwarecopy',
  'prefersoftware',
  'software (dv)',
  'offline_playback',
  'negotiation_fallback',
  'hardware',
  'software',
  'preparing',
  'first_frame',
  'video_size_available',
  'resolving',
  'in_progress',
  'cancel_requested',
  'started',
  'completed',
  'skipped',
  'canceled',
  'failed',
  'unsupported_playback',
  'disabled',
  'cache_disabled',
  'cache_clear_requested',
  'cache_cleared_after_playback',
  'no_next_episode',
  'audio',
  'live',
  'unsupported_source',
  'target_changed',
  'session_changed',
  'cache_unavailable',
  'unsupported_stream',
  'invalid_length',
  'cache_incomplete',
  'preload_negotiation_failed',
  'preload_request_failed',
  'preload_io_error',
  'preload_failed',
  'connected',
  'buffering',
  'ffmpeg',
  'mediacodec',
  'h264',
  'h265',
  'hevc',
  'av1',
  'vp9',
  'vp8',
  'aac',
  'ac3',
  'eac3',
  'dts',
  'truehd',
  'flac',
  'opus',
  'vorbis',
  'mp3',
  'pcm',
};

const _knownMimeTypes = <String>{
  'audio/3gpp',
  'audio/ac3',
  'audio/ac4',
  'audio/alac',
  'audio/eac3',
  'audio/flac',
  'audio/mpeg',
  'audio/mp4a-latm',
  'audio/opus',
  'audio/raw',
  'audio/true-hd',
  'audio/vnd.dts',
  'audio/vnd.dts.hd',
  'audio/vorbis',
  'video/3gpp',
  'video/av01',
  'video/avc',
  'video/dolby-vision',
  'video/hevc',
  'video/mp4v-es',
  'video/mpeg',
  'video/mpeg2',
  'video/vp8',
  'video/vp9',
  'video/x-vnd.on2.vp9',
};

const _knownCodecTokens = <String>{
  'ac-3',
  'ac-4',
  'aac',
  'alac',
  'avc1',
  'avc3',
  'dtsc',
  'dtse',
  'dtsh',
  'dtsl',
  'dtsx',
  'ec-3',
  'flac',
  'h264',
  'h265',
  'hevc',
  'mlpa',
  'mp3',
  'opus',
  'pcm',
  'truehd',
  'vorbis',
  'vp8',
  'vp9',
};

final _knownCodecPatterns = <RegExp>[
  RegExp(r'^avc[13]\.[0-9a-f]{6}$'),
  RegExp(r'^(?:hvc1|hev1)\.\d+\.\d+\.[lh]\d+(?:\.[0-9a-f]+){0,6}$'),
  RegExp(r'^vp09\.\d{2}\.\d{2}\.\d{2}(?:\.\d{2}){0,5}$'),
  RegExp(r'^av01\.\d\.\d{2}[mh]\.\d{2}(?:\.\d{2}){0,5}$'),
  RegExp(r'^mp4a\.\d{1,3}\.\d{1,3}$'),
  RegExp(r'^mp4v\.\d{1,3}\.\d{1,3}$'),
  RegExp(r'^dv(?:he|av|h1|a1)\.\d{2}\.\d{2}$'),
];

final _ffmpegDecoderPattern = RegExp(
  r'^ffmpeg[0-9A-Za-z._+]*-(vorbis|opus|flac|alac|pcm_mulaw|pcm_alaw|mp3|amrnb|amrwb|aac|ac3|eac3|dca|mlp|truehd)$',
);

final _knownDecoderPatterns = <RegExp>[
  RegExp(
    r'^c2\.(?:android|google|qti|qcom|exynos|mtk|amlogic|rk|hisi|sprd|intel|nvidia)\.(?:avc|h264|hevc|h265|vp8|vp9|av1|mpeg2|mpeg4|aac|ac3|eac3|opus|vorbis|flac|mp3|pcm|raw|dts|truehd)\.decoder$',
  ),
  RegExp(
    r'^omx\.(?:google|qti|qcom|exynos|mtk|amlogic|rk|hisi|sprd|intel|nvidia)\.(?:avc|h264|hevc|h265|vp8|vp9|av1|mpeg2|mpeg4|aac|ac3|eac3|opus|vorbis|flac|mp3|pcm|raw|dts|truehd)\.decoder$',
  ),
  RegExp(
    r'^omx\.(?:qti|qcom|exynos|mtk|amlogic|rk|hisi|sprd|intel|nvidia)\.(?:video|audio)\.decoder\.(?:avc|h264|hevc|h265|vp8|vp9|av1|mpeg2|mpeg4|aac|ac3|eac3|opus|vorbis|flac|mp3|pcm|raw|dts|truehd)$',
  ),
];

bool _isResolution(String value) {
  final match = RegExp(r'^([1-9]\d{0,4})x([1-9]\d{0,4})$').firstMatch(value);
  if (match == null) return false;
  return int.parse(match.group(1)!) <= 16384 &&
      int.parse(match.group(2)!) <= 16384;
}

bool _isAudioOutput(String value) {
  final match = RegExp(r'^(?:([1-9]\d{3,5}) Hz)?(?: / )?(?:([1-9]\d?) ch)?$')
      .firstMatch(value);
  if (match == null || (match.group(1) == null && match.group(2) == null)) {
    return false;
  }
  if (match.group(1) != null && int.parse(match.group(1)!) > 768000) return false;
  if (match.group(2) != null && int.parse(match.group(2)!) > 64) return false;
  return value == [
    if (match.group(1) != null) '${match.group(1)} Hz',
    if (match.group(2) != null) '${match.group(2)} ch',
  ].join(' / ');
}

bool _isKnownCodecOrMimeList(String value) {
  final values = value.split(' / ');
  return values.length <= 2 &&
      values.isNotEmpty &&
      values.every(_isKnownCodecOrMime);
}

bool _isKnownCodecOrMime(String value) =>
    _knownMimeTypes.contains(value) ||
    _knownCodecTokens.contains(value) ||
    _knownCodecPatterns.any((pattern) => pattern.hasMatch(value));

bool _isKnownDecoderName(String value) =>
    _knownDecoderPatterns.any((pattern) => pattern.hasMatch(value));

String _safeTechnicalValue(String? value) {
  return sanitizePlaybackTechnicalValue(value) ??
      PlaybackSupportBundle.unavailable;
}

String _safeAppVersion(String? value) {
  if (value == null || value.trim().isEmpty) {
    return PlaybackSupportBundle.unavailable;
  }
  final normalized = value.trim();
  if (normalized.length > 48 ||
      !RegExp(r'^[0-9A-Za-z][0-9A-Za-z.+_-]*$').hasMatch(normalized)) {
    return PlaybackSupportBundle.unavailable;
  }
  return normalized;
}
