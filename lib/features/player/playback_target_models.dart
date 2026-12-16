part of 'playback_target.dart';

Duration? _durationFromTicks(Object? value) {
  final ticks = (value as num?)?.toInt();
  if (ticks == null || ticks <= 0) return null;
  return Duration(microseconds: ticks ~/ 10);
}

enum PlaybackSubtitleMode { automatic, external, burn }

extension PlaybackSubtitleModeWireValue on PlaybackSubtitleMode {
  String? get wireValue => switch (this) {
    PlaybackSubtitleMode.automatic => null,
    PlaybackSubtitleMode.external => 'External',
    PlaybackSubtitleMode.burn => 'Encode',
  };
}

bool isTextSubtitleCodec(String? value) => const {
  'srt',
  'subrip',
  'ass',
  'ssa',
  'vtt',
  'webvtt',
  'smi',
  'sami',
}.contains(value?.trim().toLowerCase());

class PlaybackOptionalMetadata {
  const PlaybackOptionalMetadata({
    this.mediaSegments = const [],
    this.chapters = const [],
    this.trickplayJson,
  });

  final List<MediaSegment> mediaSegments;
  final List<MediaChapter> chapters;
  final Object? trickplayJson;
}

class PlaybackTarget {
  const PlaybackTarget({
    required this.itemId,
    required this.mediaSourceId,
    required this.playSessionId,
    required this.playMethod,
    required this.source,
    this.headers = const {},
    this.mediaHeaders = const {},
    required this.externalSubtitles,
    this.subtitleDeliveryUrls = const {},
    this.audioStreams = const [],
    this.subtitleStreams = const [],
    this.mediaSources = const [],
    this.mediaSourceCandidateIds = const [],
    this.mediaSegments = const [],
    this.chapters = const [],
    this.mediaSourceFingerprint,
    this.sourceMimeType,
    this.liveStreamId = '',
    this.isLive = false,
    this.reportServerUrl = '',
    this.videoWidth,
    this.videoHeight,
    this.videoBitrate,
    this.videoHdrFormat,
    this.transcodingReasons = const [],
    this.trickplay,
    this.contentLength,
    this.mediaDuration,
    this.isRemoteDirectSource = false,
    required this.resumePosition,
  });

  final String itemId;
  final String mediaSourceId;
  final String playSessionId;
  final String playMethod;
  final Uri source;
  final Map<String, String> headers;

  /// Headers for the primary media URL only. These must never be reused for
  /// subtitles, artwork, danmaku, or server session reporting.
  final Map<String, String> mediaHeaders;
  final List<ExternalSubtitle> externalSubtitles;

  /// Extra subtitle delivery URLs are kept separate from ordinary external
  /// tracks so a secondary subtitle can be added without duplicating menus.
  final Map<int, ExternalSubtitle> subtitleDeliveryUrls;
  final List<MediaStream> audioStreams;
  final List<MediaStream> subtitleStreams;

  /// Display-only candidates returned by the latest PlaybackInfo negotiation.
  /// These models intentionally do not expose any server URL or filesystem path.
  final List<PlaybackMediaSource> mediaSources;

  /// Ordered, selectable source IDs for renderer-open fallback. The current
  /// source is first; remaining values are stable for this negotiation.
  final List<String> mediaSourceCandidateIds;
  final List<MediaSegment> mediaSegments;
  final List<MediaChapter> chapters;
  final PlaybackSourceFingerprint? mediaSourceFingerprint;

  /// MIME hint from the negotiated media source. Some servers expose HLS or
  /// DASH through URLs without a manifest filename suffix, so the native
  /// player must not infer the source type from the URL alone.
  final String? sourceMimeType;
  final String liveStreamId;
  final bool isLive;

  /// The API base that negotiated this playback session.
  ///
  /// Older saved Emya sessions can enter playback with a root host URL while
  /// the compatible API is mounted below `/emby`.
  final String reportServerUrl;
  final int? videoWidth;
  final int? videoHeight;
  final int? videoBitrate;
  final String? videoHdrFormat;
  final List<String> transcodingReasons;
  final TrickplayInfo? trickplay;

  /// Server-provided source size in bytes, used only for offline admission.
  final int? contentLength;

  /// Server-reported runtime for the selected media source. This is stable
  /// playback metadata and should take precedence over a streaming backend's
  /// provisional duration.
  final Duration? mediaDuration;

  /// True when the negotiated source is a remote URL, or when the server's
  /// direct endpoint redirects to one.
  ///
  /// The value lets the player retry once through the server when a STRM
  /// provider cannot be opened directly.
  final bool isRemoteDirectSource;
  final Duration resumePosition;

  bool subtitleNeedsServerRendering(
    MediaStream stream,
    PlaybackSubtitleMode mode,
  ) {
    if (mode == PlaybackSubtitleMode.burn) return true;
    if (playMethod.toLowerCase() != 'transcode') return false;
    return !isTextSubtitleCodec(stream.codec);
  }

  int? burnedSubtitleStreamIndex(
    int? selectedStreamIndex,
    PlaybackSubtitleMode mode, {
    bool subtitlesDisabled = false,
  }) {
    if (subtitlesDisabled || mode != PlaybackSubtitleMode.burn) return null;
    var effectiveStreamIndex = selectedStreamIndex;
    if (effectiveStreamIndex == null) {
      for (final candidate in subtitleStreams) {
        if (candidate.isDefault && candidate.index != null) {
          effectiveStreamIndex = candidate.index;
          break;
        }
      }
    }
    if (effectiveStreamIndex == null) return null;
    MediaStream? stream;
    for (final candidate in subtitleStreams) {
      if (candidate.index == effectiveStreamIndex) {
        stream = candidate;
        break;
      }
    }
    if (stream == null) return null;
    return stream.index;
  }

  PlaybackTarget copyWith({
    String? itemId,
    String? mediaSourceId,
    String? playSessionId,
    String? playMethod,
    Uri? source,
    Map<String, String>? headers,
    Map<String, String>? mediaHeaders,
    List<ExternalSubtitle>? externalSubtitles,
    Map<int, ExternalSubtitle>? subtitleDeliveryUrls,
    List<MediaStream>? audioStreams,
    List<MediaStream>? subtitleStreams,
    List<PlaybackMediaSource>? mediaSources,
    List<String>? mediaSourceCandidateIds,
    List<MediaSegment>? mediaSegments,
    List<MediaChapter>? chapters,
    PlaybackSourceFingerprint? mediaSourceFingerprint,
    String? sourceMimeType,
    String? liveStreamId,
    bool? isLive,
    String? reportServerUrl,
    int? videoWidth,
    int? videoHeight,
    int? videoBitrate,
    String? videoHdrFormat,
    List<String>? transcodingReasons,
    TrickplayInfo? trickplay,
    int? contentLength,
    Duration? mediaDuration,
    bool? isRemoteDirectSource,
    Duration? resumePosition,
  }) => PlaybackTarget(
    itemId: itemId ?? this.itemId,
    mediaSourceId: mediaSourceId ?? this.mediaSourceId,
    playSessionId: playSessionId ?? this.playSessionId,
    playMethod: playMethod ?? this.playMethod,
    source: source ?? this.source,
    headers: headers ?? this.headers,
    mediaHeaders: mediaHeaders ?? this.mediaHeaders,
    externalSubtitles: externalSubtitles ?? this.externalSubtitles,
    subtitleDeliveryUrls: subtitleDeliveryUrls ?? this.subtitleDeliveryUrls,
    audioStreams: audioStreams ?? this.audioStreams,
    subtitleStreams: subtitleStreams ?? this.subtitleStreams,
    mediaSources: mediaSources ?? this.mediaSources,
    mediaSourceCandidateIds:
        mediaSourceCandidateIds ?? this.mediaSourceCandidateIds,
    mediaSegments: mediaSegments ?? this.mediaSegments,
    chapters: chapters ?? this.chapters,
    mediaSourceFingerprint:
        mediaSourceFingerprint ?? this.mediaSourceFingerprint,
    sourceMimeType: sourceMimeType ?? this.sourceMimeType,
    liveStreamId: liveStreamId ?? this.liveStreamId,
    isLive: isLive ?? this.isLive,
    reportServerUrl: reportServerUrl ?? this.reportServerUrl,
    videoWidth: videoWidth ?? this.videoWidth,
    videoHeight: videoHeight ?? this.videoHeight,
    videoBitrate: videoBitrate ?? this.videoBitrate,
    videoHdrFormat: videoHdrFormat ?? this.videoHdrFormat,
    transcodingReasons: transcodingReasons ?? this.transcodingReasons,
    trickplay: trickplay ?? this.trickplay,
    contentLength: contentLength ?? this.contentLength,
    mediaDuration: mediaDuration ?? this.mediaDuration,
    isRemoteDirectSource: isRemoteDirectSource ?? this.isRemoteDirectSource,
    resumePosition: resumePosition ?? this.resumePosition,
  );
}

/// Jellyfin's server-advertised Trickplay tile geometry.
///
/// It stays absent for Emby or when the server does not return an explicit
/// Trickplay map. Playback never substitutes captured frames for this data.
class TrickplayInfo {
  const TrickplayInfo({
    required this.width,
    required this.height,
    required this.tileWidth,
    required this.tileHeight,
    required this.intervalMilliseconds,
  });

  final int width;
  final int height;
  final int tileWidth;
  final int tileHeight;
  final int intervalMilliseconds;

  int get tilesPerSheet => tileWidth * tileHeight;

  static TrickplayInfo? fromJson(Object? value, {String? mediaSourceId}) {
    if (value is! Map) return null;
    final direct = _parseWidthMap(value);
    if (direct != null) return direct;
    final preferredId = mediaSourceId?.trim();
    if (preferredId != null && preferredId.isNotEmpty) {
      final scoped = _parseWidthMap(value[preferredId]);
      if (scoped != null) return scoped;
    }
    for (final nested in value.values) {
      final parsed = _parseWidthMap(nested);
      if (parsed != null) return parsed;
    }
    return null;
  }

  static TrickplayInfo? _parseWidthMap(Object? value) {
    if (value is! Map) return null;
    final candidates = <TrickplayInfo>[];
    for (final entry in value.entries) {
      final width = int.tryParse('${entry.key}');
      final raw = entry.value;
      if (width == null || raw is! Map) continue;
      final height = (raw['Height'] as num?)?.toInt();
      final tileWidth = (raw['TileWidth'] as num?)?.toInt();
      final tileHeight = (raw['TileHeight'] as num?)?.toInt();
      final interval = (raw['Interval'] as num?)?.toInt();
      if (height == null ||
          tileWidth == null ||
          tileHeight == null ||
          interval == null ||
          width <= 0 ||
          height <= 0 ||
          tileWidth <= 0 ||
          tileHeight <= 0 ||
          interval <= 0 ||
          tileWidth > 64 ||
          tileHeight > 64 ||
          tileWidth * tileHeight > 4096) {
        continue;
      }
      candidates.add(
        TrickplayInfo(
          width: width,
          height: height,
          tileWidth: tileWidth,
          tileHeight: tileHeight,
          intervalMilliseconds: interval,
        ),
      );
    }
    if (candidates.isEmpty) return null;
    candidates.sort((left, right) => left.width.compareTo(right.width));
    return candidates.first;
  }
}

class MediaChapter {
  const MediaChapter({
    required this.name,
    required this.position,
    this.markerType,
  });

  factory MediaChapter.fromJson(Map<String, dynamic> json) => MediaChapter(
    name: json['Name'] as String? ?? '章节',
    position: Duration(
      microseconds: (json['StartPositionTicks'] as num? ?? 0).toInt() ~/ 10,
    ),
    markerType: _chapterMarkerType(json['MarkerType']),
  );

  final String name;
  final Duration position;
  final String? markerType;
}

String? _chapterMarkerType(Object? value) {
  final normalized = switch (value) {
    String value => value.trim().toLowerCase(),
    num value => switch (value.toInt()) {
      1 => 'introstart',
      2 => 'introend',
      3 => 'creditsstart',
      _ => '',
    },
    _ => '',
  };
  return const {'introstart', 'introend', 'creditsstart'}.contains(normalized)
      ? normalized
      : null;
}

class MediaSegment {
  const MediaSegment({
    required this.type,
    required this.start,
    required this.end,
  });

  factory MediaSegment.fromJson(Map<String, dynamic> json) {
    Duration timestamp(Object? value) =>
        Duration(microseconds: (value as num? ?? 0).toInt() ~/ 10);
    final type = json['Type'] as String? ?? '';
    return MediaSegment(
      type: switch (type.toLowerCase()) {
        'intro' => 'Intro',
        'outro' => 'Outro',
        _ => type,
      },
      start: timestamp(json['StartTicks'] ?? json['StartPositionTicks']),
      end: timestamp(json['EndTicks'] ?? json['EndPositionTicks']),
    );
  }

  final String type;
  final Duration start;
  final Duration end;

  bool contains(Duration position) =>
      isValid && position >= start && position < end;
  bool get isValid => end > start;
  bool get isSkippable => isValid && (type == 'Intro' || type == 'Outro');
  String get label => type == 'Outro' ? '跳过片尾' : '跳过片头';
}

List<MediaSegment> mergeMediaSegmentsWithChapterFallback(
  Iterable<MediaSegment> serverSegments,
  Iterable<MediaChapter> chapters, {
  required Duration duration,
}) {
  final server = serverSegments.where((segment) => segment.isValid).toList();
  if (chapters.isEmpty) return List.unmodifiable(server);
  final serverTypes = server.map((segment) => segment.type).toSet();
  final inferred = inferMediaSegmentsFromChapters(
    chapters,
    duration: duration,
  ).where((segment) => !serverTypes.contains(segment.type));
  final merged = <MediaSegment>[...server, ...inferred]
    ..sort((left, right) => left.start.compareTo(right.start));
  return List.unmodifiable(merged);
}

const _introChapterWholeWords = <String>{'op', 'intro', 'opening', 'avant'};
const _introChapterSubstrings = <String>[
  '片头',
  '片頭',
  '开场',
  '開場',
  'オープニング',
  '主题曲',
  '主題曲',
];
const _outroChapterWholeWords = <String>{'ed', 'outro', 'ending', 'credits'};
const _outroChapterSubstrings = <String>[
  '片尾',
  '结尾',
  '結尾',
  'エンディング',
  'end credit',
  'next episode',
  '预告',
];

bool _chapterNameMatches(
  String name,
  Set<String> wholeWords,
  List<String> substrings,
) {
  final lower = name.toLowerCase();
  final tokens = RegExp(r'[a-z0-9]+')
      .allMatches(lower)
      .map((match) => match.group(0)!)
      .toSet();
  if (wholeWords.any(tokens.contains)) return true;
  return substrings.any(lower.contains);
}

bool _isIntroChapterName(String name) =>
    _chapterNameMatches(name, _introChapterWholeWords, _introChapterSubstrings);

bool _isOutroChapterName(String name) =>
    _chapterNameMatches(name, _outroChapterWholeWords, _outroChapterSubstrings);

/// Derive conservative intro/outro segments when a server exposes chapters
/// but has no dedicated MediaSegments endpoint.
///
/// Chapter names are treated as the start of a segment. Short `OP`/`ED`
/// tokens are matched as whole words so ordinary words such as "Opera" or
/// "Wedding" cannot trigger a skip. Unknown or ambiguous duration boundaries
/// return no inferred segments.
List<MediaSegment> inferMediaSegmentsFromChapters(
  Iterable<MediaChapter> chapters, {
  required Duration duration,
}) {
  if (duration <= Duration.zero) return const [];
  final ordered =
      <({int order, String name, Duration start, String? markerType})>[];
  var order = 0;
  for (final chapter in chapters) {
    final start = chapter.position.isNegative
        ? Duration.zero
        : chapter.position;
    if (start >= duration) {
      order++;
      continue;
    }
    ordered.add((
      order: order++,
      name: chapter.name.trim(),
      start: start,
      markerType: chapter.markerType,
    ));
  }
  ordered.sort((left, right) {
    final start = left.start.compareTo(right.start);
    return start == 0 ? left.order.compareTo(right.order) : start;
  });
  final unique =
      <({int order, String name, Duration start, String? markerType})>[];
  for (final chapter in ordered) {
    if (unique.isNotEmpty && unique.last.start == chapter.start) {
      if (unique.last.markerType == null && chapter.markerType != null) {
        unique[unique.length - 1] = chapter;
      }
      continue;
    }
    unique.add(chapter);
  }
  if (unique.isEmpty) return const [];

  final introLimit = Duration(
    microseconds: (duration.inMicroseconds * .4).round(),
  );
  final outroFloor = Duration(
    microseconds: (duration.inMicroseconds * .75).round(),
  );
  const minimumSegmentLength = Duration(seconds: 1);
  const maximumIntroLength = Duration(minutes: 5);
  final segments = <MediaSegment>[];

  final introStartIndex = unique.indexWhere(
    (chapter) => chapter.markerType == 'introstart',
  );
  final introStart = introStartIndex < 0 ? null : unique[introStartIndex];
  if (introStart != null) {
    final markedEndIndex = unique.indexWhere(
      (chapter) =>
          chapter.markerType == 'introend' && chapter.start > introStart.start,
    );
    final followingIndex = unique.indexWhere(
      (chapter) => chapter.start > introStart.start,
    );
    final markedEnd = markedEndIndex < 0 ? null : unique[markedEndIndex];
    final following = followingIndex < 0 ? null : unique[followingIndex];
    final end = markedEnd?.start ?? following?.start;
    if (end != null && end - introStart.start >= minimumSegmentLength) {
      segments.add(
        MediaSegment(type: 'Intro', start: introStart.start, end: end),
      );
    }
  }

  final creditsStartIndex = unique.indexWhere(
    (chapter) => chapter.markerType == 'creditsstart',
  );
  final creditsStart = creditsStartIndex < 0 ? null : unique[creditsStartIndex];
  if (creditsStart != null &&
      duration - creditsStart.start >= minimumSegmentLength) {
    segments.add(
      MediaSegment(type: 'Outro', start: creditsStart.start, end: duration),
    );
  }

  for (var index = 0; index < unique.length; index++) {
    final current = unique[index];
    final hasFollowingChapter = index + 1 < unique.length;
    final end = index + 1 < unique.length ? unique[index + 1].start : duration;
    final length = end - current.start;
    if (length <= minimumSegmentLength) continue;

    if (hasFollowingChapter &&
        segments.every((segment) => segment.type != 'Intro') &&
        current.start < introLimit &&
        length <= maximumIntroLength &&
        _isIntroChapterName(current.name)) {
      segments.add(MediaSegment(type: 'Intro', start: current.start, end: end));
    }

    if (segments.every((segment) => segment.type != 'Outro') &&
        current.start >= outroFloor &&
        _isOutroChapterName(current.name)) {
      segments.add(MediaSegment(type: 'Outro', start: current.start, end: end));
    }
  }
  segments.sort((left, right) => left.start.compareTo(right.start));
  return List.unmodifiable(segments);
}

class MediaStream {
  const MediaStream({
    required this.index,
    required this.type,
    required this.label,
    this.language,
    this.codec,
    this.channelLayout,
    this.isDefault = false,
    this.isForced = false,
    required this.isExternal,
  });

  factory MediaStream.fromJson(Map<String, dynamic> json) => MediaStream(
    index: (json['Index'] as num?)?.toInt(),
    type: json['Type'] as String? ?? '',
    label:
        json['DisplayTitle'] as String? ??
        json['Title'] as String? ??
        json['Language'] as String? ??
        '轨道',
    language: json['Language'] as String?,
    codec: json['Codec'] as String?,
    channelLayout:
        json['ChannelLayout'] as String? ??
        _mediaStreamChannelLayout(json['Channels']),
    isDefault: json['IsDefault'] as bool? ?? false,
    isForced:
        json['IsForced'] as bool? ??
        _subtitleTitleSaysForced(
          json['Title'] as String? ?? json['DisplayTitle'] as String?,
        ),
    isExternal: json['IsExternal'] as bool? ?? false,
  );

  final int? index;
  final String type;
  final String label;
  final String? language;
  final String? codec;
  final String? channelLayout;
  final bool isDefault;
  final bool isForced;
  final bool isExternal;

  PlaybackTrackFingerprint get selectionFingerprint => PlaybackTrackFingerprint(
    type: type.toLowerCase(),
    label: label,
    language: language,
    codec: codec,
    channelLayout: channelLayout,
    isExternal: isExternal,
    isForced: isForced,
  );
}

bool _subtitleTitleSaysForced(String? value) {
  final title = value?.trim().toLowerCase();
  if (title == null || title.isEmpty) return false;
  return RegExp(r'(^|[^a-z])forced([^a-z]|$)').hasMatch(title) ||
      title.contains('强制') ||
      title.contains('強制');
}

String? _mediaStreamChannelLayout(Object? value) {
  final channels = value is num ? value.toInt() : null;
  return channels != null && channels > 0 ? '$channels channels' : null;
}

class ExternalSubtitle {
  const ExternalSubtitle({
    required this.url,
    required this.label,
    this.codec,
    this.streamIndex,
  });

  final Uri url;
  final String label;
  final String? codec;
  final int? streamIndex;
}

class PlaybackException implements Exception {
  const PlaybackException(this.message);

  final String message;

  @override
  String toString() => message;
}

class PlaybackBitrateLimitException extends PlaybackException {
  const PlaybackBitrateLimitException(this.sourceBitrate, this.limit)
    : super('媒体码率超过当前播放上限，服务器也没有提供转码流');

  final int sourceBitrate;
  final int limit;
}
