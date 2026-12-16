import 'danmaku_work_identity.dart';

/// Per-media view choices are scoped by opaque server and media identifiers.
/// They never contain a stream URL, title, account, or authentication value.
class MediaDisplayPreference {
  const MediaDisplayPreference({
    this.resizeMode,
    this.brightness,
    this.videoZoom,
    this.audioDelayMilliseconds,
    this.subtitleDelayMilliseconds,
    this.secondarySubtitleDelayMilliseconds,
    this.subtitleScale,
    this.secondarySubtitleScale,
    this.secondarySubtitlePosition,
    this.secondarySubtitleBold,
    this.secondarySubtitleColor,
    this.subtitleBottomPadding,
    this.subtitleBold,
    this.danmakuTrackOffsets = const {},
    this.disabledDanmakuTrackIds = const {},
  });

  final String? resizeMode;
  final double? brightness;
  final double? videoZoom;
  final int? audioDelayMilliseconds;
  final int? subtitleDelayMilliseconds;
  final int? secondarySubtitleDelayMilliseconds;
  final double? subtitleScale;
  final double? secondarySubtitleScale;
  final int? secondarySubtitlePosition;
  final bool? secondarySubtitleBold;
  final int? secondarySubtitleColor;
  final double? subtitleBottomPadding;
  final bool? subtitleBold;
  final Map<String, int> danmakuTrackOffsets;
  final Set<String> disabledDanmakuTrackIds;

  bool get isEmpty =>
      resizeMode == null &&
      brightness == null &&
      videoZoom == null &&
      audioDelayMilliseconds == null &&
      subtitleDelayMilliseconds == null &&
      secondarySubtitleDelayMilliseconds == null &&
      subtitleScale == null &&
      secondarySubtitleScale == null &&
      secondarySubtitlePosition == null &&
      secondarySubtitleBold == null &&
      secondarySubtitleColor == null &&
      subtitleBottomPadding == null &&
      subtitleBold == null &&
      danmakuTrackOffsets.isEmpty &&
      disabledDanmakuTrackIds.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is MediaDisplayPreference &&
      other.resizeMode == resizeMode &&
      other.brightness == brightness &&
      other.videoZoom == videoZoom &&
      other.audioDelayMilliseconds == audioDelayMilliseconds &&
      other.subtitleDelayMilliseconds == subtitleDelayMilliseconds &&
      other.secondarySubtitleDelayMilliseconds ==
          secondarySubtitleDelayMilliseconds &&
      other.subtitleScale == subtitleScale &&
      other.secondarySubtitleScale == secondarySubtitleScale &&
      other.secondarySubtitlePosition == secondarySubtitlePosition &&
      other.secondarySubtitleBold == secondarySubtitleBold &&
      other.secondarySubtitleColor == secondarySubtitleColor &&
      other.subtitleBottomPadding == subtitleBottomPadding &&
      other.subtitleBold == subtitleBold &&
      _sameIntMap(other.danmakuTrackOffsets, danmakuTrackOffsets) &&
      other.disabledDanmakuTrackIds.length == disabledDanmakuTrackIds.length &&
      other.disabledDanmakuTrackIds.containsAll(disabledDanmakuTrackIds);

  @override
  int get hashCode => Object.hash(
    resizeMode,
    brightness,
    videoZoom,
    audioDelayMilliseconds,
    subtitleDelayMilliseconds,
    secondarySubtitleDelayMilliseconds,
    subtitleScale,
    secondarySubtitleScale,
    secondarySubtitlePosition,
    secondarySubtitleBold,
    secondarySubtitleColor,
    subtitleBottomPadding,
    subtitleBold,
    Object.hashAllUnordered(
      danmakuTrackOffsets.entries.map(
        (entry) => Object.hash(entry.key, entry.value),
      ),
    ),
    Object.hashAllUnordered(disabledDanmakuTrackIds),
  );

  MediaDisplayPreference copyWith({
    String? resizeMode,
    bool clearResizeMode = false,
    double? brightness,
    bool clearBrightness = false,
    double? videoZoom,
    bool clearVideoZoom = false,
    int? audioDelayMilliseconds,
    bool clearAudioDelay = false,
    int? subtitleDelayMilliseconds,
    bool clearSubtitleDelay = false,
    int? secondarySubtitleDelayMilliseconds,
    bool clearSecondarySubtitleDelay = false,
    double? subtitleScale,
    bool clearSubtitleScale = false,
    double? secondarySubtitleScale,
    bool clearSecondarySubtitleScale = false,
    int? secondarySubtitlePosition,
    bool clearSecondarySubtitlePosition = false,
    bool? secondarySubtitleBold,
    bool clearSecondarySubtitleBold = false,
    int? secondarySubtitleColor,
    bool clearSecondarySubtitleColor = false,
    double? subtitleBottomPadding,
    bool clearSubtitleBottomPadding = false,
    bool? subtitleBold,
    bool clearSubtitleBold = false,
    Map<String, int>? danmakuTrackOffsets,
    Set<String>? disabledDanmakuTrackIds,
  }) => MediaDisplayPreference(
    resizeMode: clearResizeMode ? null : resizeMode ?? this.resizeMode,
    brightness: clearBrightness ? null : brightness ?? this.brightness,
    videoZoom: clearVideoZoom ? null : videoZoom ?? this.videoZoom,
    audioDelayMilliseconds: clearAudioDelay
        ? null
        : audioDelayMilliseconds ?? this.audioDelayMilliseconds,
    subtitleDelayMilliseconds: clearSubtitleDelay
        ? null
        : subtitleDelayMilliseconds ?? this.subtitleDelayMilliseconds,
    secondarySubtitleDelayMilliseconds: clearSecondarySubtitleDelay
        ? null
        : secondarySubtitleDelayMilliseconds ??
              this.secondarySubtitleDelayMilliseconds,
    subtitleScale: clearSubtitleScale
        ? null
        : subtitleScale ?? this.subtitleScale,
    secondarySubtitleScale: clearSecondarySubtitleScale
        ? null
        : secondarySubtitleScale ?? this.secondarySubtitleScale,
    secondarySubtitlePosition: clearSecondarySubtitlePosition
        ? null
        : secondarySubtitlePosition ?? this.secondarySubtitlePosition,
    secondarySubtitleBold: clearSecondarySubtitleBold
        ? null
        : secondarySubtitleBold ?? this.secondarySubtitleBold,
    secondarySubtitleColor: clearSecondarySubtitleColor
        ? null
        : secondarySubtitleColor ?? this.secondarySubtitleColor,
    subtitleBottomPadding: clearSubtitleBottomPadding
        ? null
        : subtitleBottomPadding ?? this.subtitleBottomPadding,
    subtitleBold: clearSubtitleBold ? null : subtitleBold ?? this.subtitleBold,
    danmakuTrackOffsets: danmakuTrackOffsets ?? this.danmakuTrackOffsets,
    disabledDanmakuTrackIds:
        disabledDanmakuTrackIds ?? this.disabledDanmakuTrackIds,
  );

  Map<String, Object?> toJson({
    required String serverId,
    required String mediaId,
  }) => {
    'serverId': serverId,
    'mediaId': mediaId,
    'resizeMode': resizeMode,
    'brightness': brightness,
    'videoZoom': videoZoom,
    'audioDelayMilliseconds': audioDelayMilliseconds,
    'subtitleDelayMilliseconds': subtitleDelayMilliseconds,
    'secondarySubtitleDelayMilliseconds': secondarySubtitleDelayMilliseconds,
    'subtitleScale': subtitleScale,
    'secondarySubtitleScale': secondarySubtitleScale,
    'secondarySubtitlePosition': secondarySubtitlePosition,
    'secondarySubtitleBold': secondarySubtitleBold,
    'secondarySubtitleColor': secondarySubtitleColor,
    'subtitleBottomPadding': subtitleBottomPadding,
    'subtitleBold': subtitleBold,
    'danmakuTrackOffsets': danmakuTrackOffsets,
    'disabledDanmakuTrackIds': disabledDanmakuTrackIds.toList(),
  };
}

bool _sameIntMap(Map<String, int> left, Map<String, int> right) {
  if (left.length != right.length) return false;
  for (final entry in left.entries) {
    if (right[entry.key] != entry.value) return false;
  }
  return true;
}

enum PlaybackVersionPreference {
  automatic,
  highestQuality,
  directPlay,
  serverOrder,
}

enum LivePlaybackPreference { automatic, preferDirect, preferTranscode }

/// A stable, non-sensitive description of a server media version.
///
/// Media-source IDs are often regenerated by Emby/Jellyfin for adjacent
/// episodes, so persisted choices use media characteristics instead.
class PlaybackSourceFingerprint {
  const PlaybackSourceFingerprint({
    this.label,
    this.container,
    this.videoCodec,
    this.width,
    this.height,
    this.bitDepth,
    this.videoRange,
  });

  factory PlaybackSourceFingerprint.fromJson(Map<String, dynamic> json) {
    final width = _selectionPositiveInt(json['width']);
    final height = _selectionPositiveInt(json['height']);
    final bitDepth = _selectionPositiveInt(json['bitDepth']);
    return PlaybackSourceFingerprint(
      label: _selectionToken(json['label']),
      container: _selectionToken(json['container']),
      videoCodec: _selectionToken(json['videoCodec']),
      width: width,
      height: height,
      bitDepth: bitDepth,
      videoRange: _selectionToken(json['videoRange']),
    );
  }

  final String? label;
  final String? container;
  final String? videoCodec;
  final int? width;
  final int? height;
  final int? bitDepth;
  final String? videoRange;

  bool get isEmpty =>
      label == null &&
      container == null &&
      videoCodec == null &&
      width == null &&
      height == null &&
      bitDepth == null &&
      videoRange == null;

  /// A negative score means the candidate contradicts every known
  /// characteristic; positive scores rank similar media sources.
  int matchScore(PlaybackSourceFingerprint candidate) {
    var score = 0;
    var matchedCharacteristics = 0;

    if (height != null && candidate.height != null) {
      if (height == candidate.height) {
        score += 10;
        matchedCharacteristics++;
      } else if ((height! - candidate.height!).abs() <= 32) {
        score += 6;
        matchedCharacteristics++;
      } else {
        score -= 4;
      }
    }
    if (width != null && candidate.width != null) {
      if (width == candidate.width) {
        score += 4;
        matchedCharacteristics++;
      } else if ((width! - candidate.width!).abs() <= 32) {
        score += 2;
        matchedCharacteristics++;
      } else {
        score -= 2;
      }
    }
    final expectedCodec = _normalizeVideoCodec(videoCodec);
    final actualCodec = _normalizeVideoCodec(candidate.videoCodec);
    if (expectedCodec != null && actualCodec != null) {
      if (expectedCodec == actualCodec) {
        score += 8;
        matchedCharacteristics++;
      } else {
        score -= 3;
      }
    }
    final expectedContainer = _selectionToken(container);
    final actualContainer = _selectionToken(candidate.container);
    if (expectedContainer != null && actualContainer != null) {
      if (expectedContainer == actualContainer) {
        score += 5;
        matchedCharacteristics++;
      } else {
        score -= 2;
      }
    }
    if (bitDepth != null && candidate.bitDepth != null) {
      if (bitDepth == candidate.bitDepth) {
        score += 4;
        matchedCharacteristics++;
      } else {
        score -= 1;
      }
    }
    final expectedRange = _selectionToken(videoRange);
    final actualRange = _selectionToken(candidate.videoRange);
    if (expectedRange != null && actualRange != null) {
      if (expectedRange == actualRange) {
        score += 4;
        matchedCharacteristics++;
      } else {
        score -= 2;
      }
    }
    final expectedLabel = _selectionToken(label);
    final actualLabel = _selectionToken(candidate.label);
    if (expectedLabel != null && actualLabel != null) {
      if (expectedLabel == actualLabel) {
        score += 12;
        matchedCharacteristics++;
      } else {
        final expectedReleaseTokens = _playbackSourceReleaseTokens(expectedLabel);
        final actualReleaseTokens = _playbackSourceReleaseTokens(actualLabel);
        final shared = expectedReleaseTokens
            .intersection(actualReleaseTokens)
            .length;
        if (shared > 0) {
          score += shared > 3 ? 18 : shared * 6;
          matchedCharacteristics++;
        } else if (expectedReleaseTokens.isNotEmpty &&
            actualReleaseTokens.isNotEmpty) {
          score -= 2;
        }
      }
    }
    if (matchedCharacteristics == 0 || score <= 0) return -1;
    return score;
  }

  Map<String, Object?> toJson() => {
    'label': label,
    'container': container,
    'videoCodec': videoCodec,
    'width': width,
    'height': height,
    'bitDepth': bitDepth,
    'videoRange': videoRange,
  };
}

/// A stable description of an audio or subtitle track.
class PlaybackTrackFingerprint {
  const PlaybackTrackFingerprint({
    required this.type,
    this.label,
    this.language,
    this.codec,
    this.channelLayout,
    this.isExternal,
    this.isForced,
  });

  factory PlaybackTrackFingerprint.fromJson(Map<String, dynamic> json) {
    final type = _selectionToken(json['type']);
    if (type != 'audio' && type != 'subtitle') {
      throw const FormatException('Invalid playback track preference.');
    }
    final fingerprint = PlaybackTrackFingerprint(
      type: type!,
      label: _selectionToken(json['label']),
      language: _selectionLanguage(json['language']),
      codec: _selectionToken(json['codec']),
      channelLayout: _selectionToken(json['channelLayout']),
      isExternal: json['isExternal'] as bool?,
      isForced: json['isForced'] as bool?,
    );
    if (fingerprint.isEmpty) {
      throw const FormatException('Invalid playback track preference.');
    }
    return fingerprint;
  }

  final String type;
  final String? label;
  final String? language;
  final String? codec;
  final String? channelLayout;
  final bool? isExternal;
  final bool? isForced;

  bool get isEmpty =>
      label == null &&
      language == null &&
      codec == null &&
      channelLayout == null &&
      isExternal == null &&
      isForced == null;

  int matchScore(PlaybackTrackFingerprint candidate) {
    if (type != candidate.type) return -1;
    var score = 0;
    final expectedLanguage = _selectionLanguage(language);
    final actualLanguage = _selectionLanguage(candidate.language);
    if (expectedLanguage != null && actualLanguage != null) {
      if (expectedLanguage == actualLanguage) {
        score += 12;
      } else {
        return -1;
      }
    }

    final expectedScript = playbackTrackScriptVariant(
      label: label,
      language: language,
    );
    final actualScript = playbackTrackScriptVariant(
      label: candidate.label,
      language: candidate.language,
    );
    if (expectedScript.script != null && actualScript.script != null) {
      score += expectedScript.script == actualScript.script ? 8 : -6;
    }
    if (expectedScript.bilingual != null && actualScript.bilingual != null) {
      score += expectedScript.bilingual == actualScript.bilingual ? 4 : -1;
    }

    final expectedLabel = _selectionToken(label);
    final actualLabel = _selectionToken(candidate.label);
    if (expectedLabel != null && actualLabel != null) {
      if (expectedLabel == actualLabel) {
        score += 8;
      } else if (expectedLabel.contains(actualLabel) ||
          actualLabel.contains(expectedLabel)) {
        score += 4;
      } else {
        final shared = playbackTrackLabelTokens(expectedLabel)
            .intersection(playbackTrackLabelTokens(actualLabel))
            .length;
        if (shared > 0) score += shared > 2 ? 6 : shared * 3;
      }
    }

    final expectedCodec = _selectionToken(codec);
    final actualCodec = _selectionToken(candidate.codec);
    if (expectedCodec != null && actualCodec != null) {
      score += expectedCodec == actualCodec ? 3 : -1;
    }
    final expectedLayout = _selectionToken(channelLayout);
    final actualLayout = _selectionToken(candidate.channelLayout);
    if (expectedLayout != null && actualLayout != null) {
      score += expectedLayout == actualLayout ? 2 : -1;
    }
    if (isExternal != null && candidate.isExternal != null) {
      score += isExternal == candidate.isExternal ? 2 : -2;
    }
    if (isForced != null && candidate.isForced != null) {
      score += isForced == candidate.isForced ? 2 : -2;
    }
    if (score <= 0) {
      if (expectedLanguage != null && expectedLanguage == actualLanguage) {
        return 1;
      }
      return -1;
    }
    return score;
  }

  Map<String, Object?> toJson() => {
    'type': type,
    'label': label,
    'language': language,
    'codec': codec,
    'channelLayout': channelLayout,
    'isExternal': isExternal,
    'isForced': isForced,
  };
}

/// A partial preference for one account, series, or media item.
///
/// Individual fields intentionally stay nullable. This lets a more specific
/// scope override only the value the user changed while inheriting the rest.
enum PlaybackSelectionScope { account, series, item }

class PlaybackSelectionPreference {
  const PlaybackSelectionPreference({
    this.source,
    this.sourceDefault,
    this.maxStreamingBitrateMbps,
    this.audio,
    this.audioDefault,
    this.primarySubtitle,
    this.primarySubtitleDefault,
    this.secondarySubtitle,
    this.secondarySubtitleDisabled,
    this.subtitlesDisabled,
  });

  factory PlaybackSelectionPreference.fromJson(Map<String, dynamic> json) {
    PlaybackSourceFingerprint? sourceFor(Object? value) {
      if (value == null) return null;
      if (value is! Map) {
        throw const FormatException('Invalid playback source preference.');
      }
      final source = PlaybackSourceFingerprint.fromJson(
        Map<String, dynamic>.from(value),
      );
      if (source.isEmpty) {
        throw const FormatException('Invalid playback source preference.');
      }
      return source;
    }

    PlaybackTrackFingerprint? trackFor(Object? value) {
      if (value == null) return null;
      if (value is! Map) {
        throw const FormatException('Invalid playback track preference.');
      }
      return PlaybackTrackFingerprint.fromJson(
        Map<String, dynamic>.from(value),
      );
    }

    final disabled = json['subtitlesDisabled'];
    final sourceDefault = json['sourceDefault'];
    final audioDefault = json['audioDefault'];
    final primarySubtitleDefault = json['primarySubtitleDefault'];
    final secondarySubtitleDisabled = json['secondarySubtitleDisabled'];
    final maxStreamingBitrateMbps = json['maxStreamingBitrateMbps'];
    if (maxStreamingBitrateMbps != null &&
        (maxStreamingBitrateMbps is! int ||
            !const {
              0,
              2,
              5,
              10,
              20,
              40,
              80,
              120,
            }.contains(maxStreamingBitrateMbps))) {
      throw const FormatException('Invalid playback bitrate preference.');
    }
    if ([
      disabled,
      sourceDefault,
      audioDefault,
      primarySubtitleDefault,
      secondarySubtitleDisabled,
    ].any((value) => value != null && value != true)) {
      throw const FormatException('Invalid subtitle preference.');
    }
    final preference = PlaybackSelectionPreference(
      source: sourceFor(json['source']),
      sourceDefault: sourceDefault as bool?,
      maxStreamingBitrateMbps: maxStreamingBitrateMbps as int?,
      audio: trackFor(json['audio']),
      audioDefault: audioDefault as bool?,
      primarySubtitle: trackFor(json['primarySubtitle']),
      primarySubtitleDefault: primarySubtitleDefault as bool?,
      secondarySubtitle: trackFor(json['secondarySubtitle']),
      secondarySubtitleDisabled: secondarySubtitleDisabled as bool?,
      subtitlesDisabled: disabled as bool?,
    );
    if (preference.isEmpty ||
        (preference.source != null && preference.sourceDefault == true) ||
        (preference.audio != null && preference.audioDefault == true) ||
        [
              preference.primarySubtitle != null,
              preference.primarySubtitleDefault == true,
              preference.subtitlesDisabled == true,
            ].where((value) => value).length >
            1 ||
        (preference.secondarySubtitle != null &&
            preference.secondarySubtitleDisabled == true) ||
        preference.audio?.type == 'subtitle' ||
        preference.primarySubtitle?.type == 'audio' ||
        preference.secondarySubtitle?.type == 'audio') {
      throw const FormatException('Invalid playback selection preference.');
    }
    return preference;
  }

  final PlaybackSourceFingerprint? source;
  final bool? sourceDefault;

  /// Zero explicitly selects the network default bitrate limit.
  final int? maxStreamingBitrateMbps;
  final PlaybackTrackFingerprint? audio;
  final bool? audioDefault;
  final PlaybackTrackFingerprint? primarySubtitle;
  final bool? primarySubtitleDefault;
  final PlaybackTrackFingerprint? secondarySubtitle;
  final bool? secondarySubtitleDisabled;
  final bool? subtitlesDisabled;

  bool get isEmpty =>
      source == null &&
      sourceDefault == null &&
      maxStreamingBitrateMbps == null &&
      audio == null &&
      audioDefault == null &&
      primarySubtitle == null &&
      primarySubtitleDefault == null &&
      secondarySubtitle == null &&
      secondarySubtitleDisabled == null &&
      subtitlesDisabled == null;

  PlaybackSelectionPreference onlyEnabled({
    required bool source,
    required bool quality,
    required bool audio,
    required bool subtitle,
  }) => PlaybackSelectionPreference(
    source: source ? this.source : null,
    sourceDefault: source ? sourceDefault : null,
    maxStreamingBitrateMbps: quality ? maxStreamingBitrateMbps : null,
    audio: audio ? this.audio : null,
    audioDefault: audio ? audioDefault : null,
    primarySubtitle: subtitle ? primarySubtitle : null,
    primarySubtitleDefault: subtitle ? primarySubtitleDefault : null,
    secondarySubtitle: subtitle ? secondarySubtitle : null,
    secondarySubtitleDisabled: subtitle ? secondarySubtitleDisabled : null,
    subtitlesDisabled: subtitle ? subtitlesDisabled : null,
  );

  PlaybackSelectionPreference mergeOver(PlaybackSelectionPreference fallback) {
    final overridesSource = source != null || sourceDefault != null;
    final overridesAudio = audio != null || audioDefault != null;
    final overridesPrimarySubtitle =
        primarySubtitle != null ||
        primarySubtitleDefault != null ||
        subtitlesDisabled != null;
    final overridesSecondarySubtitle =
        secondarySubtitle != null || secondarySubtitleDisabled != null;
    return PlaybackSelectionPreference(
      source: overridesSource ? source : fallback.source,
      sourceDefault: overridesSource ? sourceDefault : fallback.sourceDefault,
      maxStreamingBitrateMbps:
          maxStreamingBitrateMbps ?? fallback.maxStreamingBitrateMbps,
      audio: overridesAudio ? audio : fallback.audio,
      audioDefault: overridesAudio ? audioDefault : fallback.audioDefault,
      primarySubtitle: overridesPrimarySubtitle
          ? primarySubtitle
          : fallback.primarySubtitle,
      primarySubtitleDefault: overridesPrimarySubtitle
          ? primarySubtitleDefault
          : fallback.primarySubtitleDefault,
      secondarySubtitle: overridesSecondarySubtitle
          ? secondarySubtitle
          : fallback.secondarySubtitle,
      secondarySubtitleDisabled: overridesSecondarySubtitle
          ? secondarySubtitleDisabled
          : fallback.secondarySubtitleDisabled,
      subtitlesDisabled: overridesPrimarySubtitle
          ? subtitlesDisabled
          : fallback.subtitlesDisabled,
    );
  }

  PlaybackSelectionPreference copyWith({
    PlaybackSourceFingerprint? source,
    bool clearSource = false,
    bool? sourceDefault,
    bool clearSourceDefault = false,
    int? maxStreamingBitrateMbps,
    PlaybackTrackFingerprint? audio,
    bool clearAudio = false,
    bool? audioDefault,
    bool clearAudioDefault = false,
    PlaybackTrackFingerprint? primarySubtitle,
    bool clearPrimarySubtitle = false,
    bool? primarySubtitleDefault,
    bool clearPrimarySubtitleDefault = false,
    PlaybackTrackFingerprint? secondarySubtitle,
    bool clearSecondarySubtitle = false,
    bool? secondarySubtitleDisabled,
    bool clearSecondarySubtitleDisabled = false,
    bool? subtitlesDisabled,
    bool clearSubtitlesDisabled = false,
  }) => PlaybackSelectionPreference(
    source: clearSource ? null : source ?? this.source,
    sourceDefault: clearSourceDefault
        ? null
        : sourceDefault ?? this.sourceDefault,
    maxStreamingBitrateMbps:
        maxStreamingBitrateMbps ?? this.maxStreamingBitrateMbps,
    audio: clearAudio ? null : audio ?? this.audio,
    audioDefault: clearAudioDefault ? null : audioDefault ?? this.audioDefault,
    primarySubtitle: clearPrimarySubtitle
        ? null
        : primarySubtitle ?? this.primarySubtitle,
    primarySubtitleDefault: clearPrimarySubtitleDefault
        ? null
        : primarySubtitleDefault ?? this.primarySubtitleDefault,
    secondarySubtitle: clearSecondarySubtitle
        ? null
        : secondarySubtitle ?? this.secondarySubtitle,
    secondarySubtitleDisabled: clearSecondarySubtitleDisabled
        ? null
        : secondarySubtitleDisabled ?? this.secondarySubtitleDisabled,
    subtitlesDisabled: clearSubtitlesDisabled
        ? null
        : subtitlesDisabled ?? this.subtitlesDisabled,
  );

  Map<String, Object?> toJson() => {
    'source': source?.toJson(),
    'sourceDefault': sourceDefault,
    'maxStreamingBitrateMbps': maxStreamingBitrateMbps,
    'audio': audio?.toJson(),
    'audioDefault': audioDefault,
    'primarySubtitle': primarySubtitle?.toJson(),
    'primarySubtitleDefault': primarySubtitleDefault,
    'secondarySubtitle': secondarySubtitle?.toJson(),
    'secondarySubtitleDisabled': secondarySubtitleDisabled,
    'subtitlesDisabled': subtitlesDisabled,
  };
}

String? _selectionToken(Object? value) {
  if (value is! String) return null;
  final normalized = value.trim().toLowerCase();
  return normalized.isEmpty ? null : normalized;
}

String? normalizePlaybackLanguageCode(Object? value) =>
    _selectionLanguage(value);

String? _selectionLanguage(Object? value) {
  final normalized = _selectionToken(value)?.replaceAll('_', '-');
  final primary = normalized?.split('-').first;
  return switch (primary) {
    'chi' || 'zho' || 'chinese' => 'zh',
    'jpn' || 'japanese' => 'ja',
    'eng' || 'english' => 'en',
    'kor' || 'korean' => 'ko',
    'fre' || 'fra' || 'french' => 'fr',
    'ger' || 'deu' || 'german' => 'de',
    'spa' || 'spanish' => 'es',
    _ => primary,
  };
}

String? _normalizeVideoCodec(String? codec) {
  final normalized = _selectionToken(codec);
  return switch (normalized) {
    'hevc' || 'h265' || 'x265' => 'hevc',
    'h264' || 'avc' || 'avc1' || 'x264' => 'h264',
    _ => normalized,
  };
}

Set<String> _playbackSourceReleaseTokens(String value) {
  final rawTokens = value
      .replaceAll(RegExp(r'[\s._/\\|,:;!?+&()\[\]{}<>\-]+'), ' ')
      .split(RegExp(r'\s+'))
      .where((token) => token.isNotEmpty);
  final result = <String>{};
  for (final token in rawTokens) {
    if (RegExp(r'^\d+$').hasMatch(token) ||
        RegExp(r'^(s\d{1,2})?e\d{1,3}$').hasMatch(token) ||
        RegExp(r'^ep?\d{1,3}$').hasMatch(token) ||
        RegExp(r'^\d{3,4}p$').hasMatch(token) ||
        const {
          'h264',
          'h265',
          'hevc',
          'x264',
          'x265',
          'av1',
          'aac',
          'flac',
          'opus',
          'ac3',
          'eac3',
          '10bit',
          '8bit',
          'mkv',
          'mp4',
        }.contains(token)) {
      continue;
    }
    result.add(token);
  }
  return result;
}

({String? script, bool? bilingual}) playbackTrackScriptVariant({
  String? label,
  String? language,
}) {
  final combined = '${language ?? ''} ${label ?? ''}'.trim().toLowerCase();
  if (combined.isEmpty) return (script: null, bilingual: null);
  final tokens = playbackTrackLabelTokens(combined);
  final hasHans =
      combined.contains('hans') ||
      combined.contains('zh-cn') ||
      combined.contains('zh_cn') ||
      combined.contains('zh-sg') ||
      combined.contains('简体') ||
      combined.contains('简中') ||
      combined.contains('简日') ||
      combined.contains('简英') ||
      combined.contains('简繁') ||
      tokens.any(const {'chs', 'sc', 'gb'}.contains);
  final hasHant =
      combined.contains('hant') ||
      combined.contains('zh-tw') ||
      combined.contains('zh_tw') ||
      combined.contains('zh-hk') ||
      combined.contains('zh-mo') ||
      combined.contains('繁体') ||
      combined.contains('繁中') ||
      combined.contains('繁日') ||
      combined.contains('繁英') ||
      tokens.any(const {'cht', 'tc', 'big5'}.contains);
  final isBilingual =
      combined.contains('双语') ||
      combined.contains('雙語') ||
      combined.contains('简日') ||
      combined.contains('繁日') ||
      combined.contains('简英') ||
      combined.contains('繁英') ||
      tokens.contains('dual');
  final script = hasHans && !hasHant
      ? 'hans'
      : hasHant && !hasHans
      ? 'hant'
      : null;
  return (script: script, bilingual: isBilingual ? true : null);
}

Set<String> playbackTrackLabelTokens(String value) => value
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'[\s._/\\|,:;!?+&()\[\]{}<>\-]+'), ' ')
    .split(RegExp(r'\s+'))
    .where((token) => token.length > 1)
    .toSet();

int? _selectionPositiveInt(Object? value) {
  final result = switch (value) {
    num value => value.toInt(),
    _ => null,
  };
  return result != null && result > 0 ? result : null;
}

enum DanmakuMatchSource { automatic, userConfirmed, adjacentInference }

/// A danmu_api match selection for one media item and endpoint.
class DanmakuMatchMemory {
  const DanmakuMatchMemory({
    required this.endpointUrl,
    required this.episodeId,
    this.seriesId,
    this.seasonNumber,
    this.episodeNumber,
    this.candidateLabel,
    this.candidateDescription,
    this.candidateAnimeTitle,
    this.candidateEpisodeNumber,
    this.candidateEpisodeUrl,
    this.mediaSourceId,
    this.userId,
    this.seasonId,
    this.seasonVersionTag,
    this.shiftMilliseconds = 0,
    this.source = DanmakuMatchSource.automatic,
  });

  final String endpointUrl;
  final int episodeId;
  final String? seriesId;
  final int? seasonNumber;
  final int? episodeNumber;
  final String? candidateLabel;
  final String? candidateDescription;
  final String? candidateAnimeTitle;
  final int? candidateEpisodeNumber;
  final String? candidateEpisodeUrl;
  final String? mediaSourceId;
  final String? userId;
  final String? seasonId;
  final String? seasonVersionTag;
  final int shiftMilliseconds;
  final DanmakuMatchSource source;

  DanmakuWorkEpisode? get workEpisode =>
      DanmakuWorkEpisode.parse(candidateEpisodeUrl);

  @override
  bool operator ==(Object other) =>
      other is DanmakuMatchMemory &&
      other.endpointUrl == endpointUrl &&
      other.episodeId == episodeId &&
      other.seriesId == seriesId &&
      other.seasonNumber == seasonNumber &&
      other.episodeNumber == episodeNumber &&
      other.candidateLabel == candidateLabel &&
      other.candidateDescription == candidateDescription &&
      other.candidateAnimeTitle == candidateAnimeTitle &&
      other.candidateEpisodeNumber == candidateEpisodeNumber &&
      other.candidateEpisodeUrl == candidateEpisodeUrl &&
      other.mediaSourceId == mediaSourceId &&
      other.userId == userId &&
      other.seasonId == seasonId &&
      other.seasonVersionTag == seasonVersionTag &&
      other.shiftMilliseconds == shiftMilliseconds &&
      other.source == source;

  @override
  int get hashCode => Object.hash(
    endpointUrl,
    episodeId,
    seriesId,
    seasonNumber,
    episodeNumber,
    candidateLabel,
    candidateDescription,
    candidateAnimeTitle,
    candidateEpisodeNumber,
    candidateEpisodeUrl,
    mediaSourceId,
    userId,
    seasonId,
    seasonVersionTag,
    shiftMilliseconds,
    source,
  );

  bool get isTrustedSeriesAnchor =>
      source == DanmakuMatchSource.userConfirmed &&
      seriesId != null &&
      seasonNumber != null &&
      episodeNumber != null &&
      candidateAnimeTitle != null &&
      candidateEpisodeNumber != null &&
      userId?.isNotEmpty == true &&
      seasonId?.isNotEmpty == true &&
      seasonVersionTag?.isNotEmpty == true &&
      mediaSourceId?.isNotEmpty == true &&
      workEpisode != null;

  Map<String, Object?> toJson({
    required String serverId,
    required String mediaId,
  }) => {
    'serverId': serverId,
    'mediaId': mediaId,
    'endpointUrl': endpointUrl,
    'episodeId': episodeId,
    if (seriesId != null) 'seriesId': seriesId,
    if (seasonNumber != null) 'seasonNumber': seasonNumber,
    if (episodeNumber != null) 'episodeNumber': episodeNumber,
    if (candidateLabel != null) 'candidateLabel': candidateLabel,
    if (candidateDescription != null)
      'candidateDescription': candidateDescription,
    if (candidateAnimeTitle != null) 'candidateAnimeTitle': candidateAnimeTitle,
    if (candidateEpisodeNumber != null)
      'candidateEpisodeNumber': candidateEpisodeNumber,
    if (candidateEpisodeUrl != null) 'candidateEpisodeUrl': candidateEpisodeUrl,
    if (mediaSourceId != null) 'mediaSourceId': mediaSourceId,
    if (userId != null) 'userId': userId,
    if (seasonId != null) 'seasonId': seasonId,
    if (seasonVersionTag != null) 'seasonVersionTag': seasonVersionTag,
    if (shiftMilliseconds != 0) 'shiftMilliseconds': shiftMilliseconds,
    'matchSource': source.name,
  };
}

/// An explicitly confirmed season mapping, separate from single-episode choices.
class DanmakuSeasonOffset {
  const DanmakuSeasonOffset({
    required this.serverId,
    required this.userId,
    required this.seriesId,
    required this.seasonId,
    required this.seasonNumber,
    required this.endpointUrl,
    required this.anchorEpisodeUrl,
    required this.versionTag,
    required this.mediaEpisode,
    required this.providerEpisode,
  });

  final String serverId;
  final String userId;
  final String seriesId;
  final String seasonId;
  final int seasonNumber;
  final String endpointUrl;
  final String anchorEpisodeUrl;
  final String versionTag;
  final int mediaEpisode;
  final int providerEpisode;

  DanmakuWorkEpisode? get workEpisode => DanmakuWorkEpisode.parse(anchorEpisodeUrl);
  int get episodeOffset => providerEpisode - mediaEpisode;

  Map<String, Object?> toJson() => {
    'serverId': serverId,
    'userId': userId,
    'seriesId': seriesId,
    'seasonId': seasonId,
    'seasonNumber': seasonNumber,
    'endpointUrl': endpointUrl,
    'anchorEpisodeUrl': anchorEpisodeUrl,
    'versionTag': versionTag,
    'mediaEpisode': mediaEpisode,
    'providerEpisode': providerEpisode,
  };
}
