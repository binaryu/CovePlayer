part of 'app_preferences.dart';

List<CupertinoHomePageConfiguration> _cupertinoHomePagesFor(String? value) {
  if (value == null) return const [];
  try {
    return CupertinoHomePageConfiguration.listFromJson(jsonDecode(value)) ??
        const [];
  } on FormatException {
    return const [];
  }
}

Map<String, CupertinoHomePageConfiguration> _cupertinoSourceHomePagesFor(
  String? value,
) {
  if (value == null) return const {};
  try {
    return CupertinoHomePageConfiguration.sourceMapFromJson(
          jsonDecode(value),
        ) ??
        const {};
  } on FormatException {
    return const {};
  }
}

CupertinoHomePageSelection? _cupertinoHomePageSelectionFor(String? value) {
  if (value == null) return null;
  try {
    return CupertinoHomePageSelection.fromJson(jsonDecode(value));
  } on FormatException {
    return null;
  }
}

Map<String, MediaDisplayPreference> _mediaDisplayPreferencesFor(String? value) {
  if (value == null) return const {};
  try {
    return _mediaDisplayPreferencesFromBackup(jsonDecode(value)) ?? const {};
  } on FormatException {
    return const {};
  }
}

Map<String, DanmakuMatchMemory> _danmakuMatchMemoriesFor(String? value) {
  if (value == null) return const {};
  try {
    return _danmakuMatchMemoriesFromBackup(jsonDecode(value)) ?? const {};
  } on FormatException {
    return const {};
  }
}

Map<String, PlaybackSelectionPreference> _playbackSelectionPreferencesFor(
  String? value,
) {
  if (value == null) return const {};
  try {
    return _playbackSelectionPreferencesFromBackup(jsonDecode(value)) ??
        const {};
  } on FormatException {
    return const {};
  }
}

Map<String, MediaDisplayPreference> _boundedMediaPreferences(
  Map<String, MediaDisplayPreference> values,
) {
  final result = <String, MediaDisplayPreference>{};
  for (final entry in values.entries.take(
    AppPreferences.maxMediaDisplayPreferences,
  )) {
    if (!entry.value.isEmpty) result[entry.key] = entry.value;
  }
  return Map<String, MediaDisplayPreference>.unmodifiable(result);
}

Map<String, DanmakuMatchMemory> _boundedDanmakuMatchMemories(
  Map<String, DanmakuMatchMemory> values,
) {
  final overflow = values.length - AppPreferences.maxDanmakuMatchMemories;
  return Map<String, DanmakuMatchMemory>.unmodifiable(
    Map<String, DanmakuMatchMemory>.fromEntries(
      values.entries.skip(overflow > 0 ? overflow : 0),
    ),
  );
}

Map<String, PlaybackSelectionPreference> _boundedPlaybackSelectionPreferences(
  Map<String, PlaybackSelectionPreference> values,
) {
  final result = <String, PlaybackSelectionPreference>{};
  for (final entry in values.entries.take(
    AppPreferences.maxPlaybackSelectionPreferences,
  )) {
    if (!entry.value.isEmpty) result[entry.key] = entry.value;
  }
  return Map<String, PlaybackSelectionPreference>.unmodifiable(result);
}

extension AppPreferencesSerialization on AppPreferences {
  Future<void> _writeMediaDisplayPreferences() {
    final snapshot = _mediaDisplayPreferences;
    _savedMediaDisplayPreferences ??= snapshot;
    final previous = _mediaDisplayPreferencesWrite;
    final write = previous.onError((Object _, StackTrace _) {}).then((_) async {
      try {
        await _storage.write(
          key: AppPreferences._mediaDisplayPreferencesKey,
          value: jsonEncode(
            snapshot.entries
                .map(
                  (entry) => entry.value.toJson(
                    serverId: AppPreferences._keyServerId(entry.key),
                    mediaId: entry.key.substring(
                      entry.key.indexOf('\u0000') + 1,
                    ),
                  ),
                )
                .toList(growable: false),
          ),
        );
        _savedMediaDisplayPreferences = snapshot;
      } on Object {
        if (identical(_mediaDisplayPreferences, snapshot)) {
          _mediaDisplayPreferences = _savedMediaDisplayPreferences!;
          notifyListeners();
        }
        rethrow;
      }
    });
    _mediaDisplayPreferencesWrite = write;
    return write;
  }

  Future<void> _writeDanmakuMatchMemories() {
    final value = jsonEncode(
      _danmakuMatchMemories.entries
          .map(
            (entry) => entry.value.toJson(
              serverId: AppPreferences._keyServerId(entry.key),
              mediaId: entry.key.substring(entry.key.indexOf('\u0000') + 1),
            ),
          )
          .toList(growable: false),
    );
    final ready = _danmakuMatchWriteQueue.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    final operation = ready.then((_) => _storage.write(
      key: AppPreferences._danmakuMatchMemoriesKey,
      value: value,
    ));
    _danmakuMatchWriteQueue = operation;
    return operation;
  }

  Future<void> _writeDanmakuSeasonOffsets() {
    final value = jsonEncode({
      'revision': _danmakuSeasonCacheRevision,
      'rules': _danmakuSeasonOffsets.map((rule) => rule.toJson()).toList(),
    });
    final ready = _danmakuSeasonOffsetWriteQueue.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    final operation = ready.then((_) => _storage.write(
      key: AppPreferences._danmakuSeasonOffsetsKey,
      value: value,
    ));
    _danmakuSeasonOffsetWriteQueue = operation;
    return operation;
  }

  Future<void> _writePlaybackSelectionPreferences() {
    final value = jsonEncode(
      _playbackSelectionPreferences.entries
          .map(
            (entry) => AppPreferences._playbackSelectionBackupEntry(
              entry.key,
              entry.value,
            ),
          )
          .toList(growable: false),
    );
    final ready = _playbackSelectionWriteQueue.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    final operation = ready.then(
      (_) => _storage.write(
        key: AppPreferences._playbackSelectionPreferencesKey,
        value: value,
      ),
    );
    _playbackSelectionWriteQueue = operation;
    return operation;
  }
}

Map<String, MediaDisplayPreference>? _mediaDisplayPreferencesFromBackup(
  Object? value,
) {
  if (value is! List ||
      value.length > AppPreferences.maxMediaDisplayPreferences) {
    return null;
  }
  final result = <String, MediaDisplayPreference>{};
  for (final raw in value) {
    if (raw is! Map) return null;
    final serverId = raw['serverId'];
    final mediaId = raw['mediaId'];
    final resizeMode = raw['resizeMode'];
    final brightness = raw['brightness'];
    final videoZoom = raw['videoZoom'];
    final audioDelay = raw['audioDelayMilliseconds'];
    final subtitleDelay = raw['subtitleDelayMilliseconds'];
    final secondarySubtitleDelay = raw['secondarySubtitleDelayMilliseconds'];
    final subtitleScale = raw['subtitleScale'];
    final secondarySubtitleScale = raw['secondarySubtitleScale'];
    final secondarySubtitlePosition = raw['secondarySubtitlePosition'];
    final secondarySubtitleBold = raw['secondarySubtitleBold'];
    final secondarySubtitleColor = raw['secondarySubtitleColor'];
    final subtitleBottomPadding = raw['subtitleBottomPadding'];
    final subtitleBold = raw['subtitleBold'];
    final danmakuOffsets = raw['danmakuTrackOffsets'];
    final disabledDanmakuTrackIds = raw['disabledDanmakuTrackIds'];
    final key = serverId is String && mediaId is String
        ? AppPreferences._mediaKey(serverId, mediaId)
        : '';
    if (key.isEmpty ||
        (resizeMode != null && resizeMode is! String) ||
        (brightness != null && brightness is! num) ||
        (videoZoom != null && videoZoom is! num) ||
        (audioDelay != null && audioDelay is! int) ||
        (subtitleDelay != null && subtitleDelay is! int) ||
        (secondarySubtitleDelay != null && secondarySubtitleDelay is! int) ||
        (subtitleScale != null && subtitleScale is! num) ||
        (secondarySubtitleScale != null && secondarySubtitleScale is! num) ||
        (secondarySubtitlePosition != null &&
            secondarySubtitlePosition is! int) ||
        (secondarySubtitleBold != null && secondarySubtitleBold is! bool) ||
        (secondarySubtitleColor != null && secondarySubtitleColor is! int) ||
        (subtitleBottomPadding != null && subtitleBottomPadding is! num) ||
        (subtitleBold != null && subtitleBold is! bool) ||
        (danmakuOffsets != null && danmakuOffsets is! Map) ||
        (disabledDanmakuTrackIds != null && disabledDanmakuTrackIds is! List)) {
      return null;
    }
    if (resizeMode is String &&
        !const {'fit', 'fill', 'original', 'stretch'}.contains(resizeMode)) {
      return null;
    }
    final brightnessValue = (brightness as num?)?.toDouble();
    if (brightnessValue != null &&
        (!brightnessValue.isFinite ||
            brightnessValue < .05 ||
            brightnessValue > 1)) {
      return null;
    }
    final videoZoomValue = (videoZoom as num?)?.toDouble();
    if (videoZoomValue != null &&
        (!videoZoomValue.isFinite ||
            videoZoomValue < .5 ||
            videoZoomValue > 3)) {
      return null;
    }
    if ((audioDelay is int && (audioDelay < -10000 || audioDelay > 10000)) ||
        (subtitleDelay is int &&
            (subtitleDelay < -10000 || subtitleDelay > 10000)) ||
        (secondarySubtitleDelay is int &&
            (secondarySubtitleDelay < -10000 ||
                secondarySubtitleDelay > 10000))) {
      return null;
    }
    final primaryScaleValue = (subtitleScale as num?)?.toDouble();
    final secondaryScaleValue = (secondarySubtitleScale as num?)?.toDouble();
    if (secondarySubtitlePosition is int &&
        (secondarySubtitlePosition < 0 || secondarySubtitlePosition > 150)) {
      return null;
    }
    if (secondarySubtitleColor is int &&
        !AppPreferences._isSubtitleColor(secondarySubtitleColor)) {
      return null;
    }
    final bottomPaddingValue = (subtitleBottomPadding as num?)?.toDouble();
    if ((primaryScaleValue != null &&
            !AppPreferences._isSubtitleScale(primaryScaleValue)) ||
        (secondaryScaleValue != null &&
            !AppPreferences._isSubtitleScale(secondaryScaleValue)) ||
        (bottomPaddingValue != null &&
            !AppPreferences._isSubtitleBottomPadding(bottomPaddingValue))) {
      return null;
    }
    final normalizedDanmakuOffsets = <String, int>{};
    if (danmakuOffsets is Map) {
      if (danmakuOffsets.length > 32) return null;
      for (final entry in danmakuOffsets.entries) {
        final trackId = entry.key;
        final offset = entry.value;
        if (trackId is! String ||
            trackId.isEmpty ||
            trackId.length > 160 ||
            offset is! int ||
            offset < -10000 ||
            offset > 10000) {
          return null;
        }
        if (offset != 0) normalizedDanmakuOffsets[trackId] = offset;
      }
    }
    final normalizedDisabledTracks = <String>{};
    if (disabledDanmakuTrackIds is List) {
      if (disabledDanmakuTrackIds.length > 32) return null;
      for (final id in disabledDanmakuTrackIds) {
        if (id is! String ||
            id.isEmpty ||
            id.length > 160 ||
            !normalizedDisabledTracks.add(id)) {
          return null;
        }
      }
    }
    final preference = MediaDisplayPreference(
      resizeMode: resizeMode as String?,
      brightness: brightnessValue,
      videoZoom: videoZoomValue,
      audioDelayMilliseconds: audioDelay as int?,
      subtitleDelayMilliseconds: subtitleDelay as int?,
      secondarySubtitleDelayMilliseconds: secondarySubtitleDelay as int?,
      subtitleScale: primaryScaleValue,
      secondarySubtitleScale: secondaryScaleValue,
      secondarySubtitlePosition: secondarySubtitlePosition as int?,
      secondarySubtitleBold: secondarySubtitleBold as bool?,
      secondarySubtitleColor: secondarySubtitleColor as int?,
      subtitleBottomPadding: bottomPaddingValue,
      subtitleBold: subtitleBold as bool?,
      danmakuTrackOffsets: Map.unmodifiable(normalizedDanmakuOffsets),
      disabledDanmakuTrackIds: Set.unmodifiable(normalizedDisabledTracks),
    );
    if (preference.isEmpty || result.containsKey(key)) return null;
    result[key] = preference;
  }
  return Map<String, MediaDisplayPreference>.unmodifiable(result);
}

Map<String, DanmakuMatchMemory>? _danmakuMatchMemoriesFromBackup(
  Object? value,
) {
  if (value is! List || value.length > AppPreferences.maxDanmakuMatchMemories) {
    return null;
  }
  final result = <String, DanmakuMatchMemory>{};
  for (final raw in value) {
    if (raw is! Map) return null;
    final serverId = raw['serverId'];
    final mediaId = raw['mediaId'];
    final endpointUrl = raw['endpointUrl'];
    final episodeId = raw['episodeId'];
    final seriesId = raw['seriesId'];
    final seasonNumber = raw['seasonNumber'];
    final episodeNumber = raw['episodeNumber'];
    final candidateLabel = raw['candidateLabel'];
    final candidateDescription = raw['candidateDescription'];
    final candidateAnimeTitle = raw['candidateAnimeTitle'];
    final candidateEpisodeNumber = raw['candidateEpisodeNumber'];
    final candidateEpisodeUrl = raw['candidateEpisodeUrl'];
    final mediaSourceId = raw['mediaSourceId'];
    final userId = raw['userId'];
    final seasonId = raw['seasonId'];
    final seasonVersionTag = raw['seasonVersionTag'];
    final shiftMilliseconds = raw['shiftMilliseconds'];
    final sourceName = raw['matchSource'];
    final key = serverId is String && mediaId is String
        ? AppPreferences._mediaKey(serverId, mediaId)
        : '';
    final source = sourceName == null
        ? DanmakuMatchSource.automatic
        : sourceName is String
        ? DanmakuMatchSource.values
              .where((value) => value.name == sourceName)
              .firstOrNull
        : null;
    bool validOptionalText(Object? value, {int maximumLength = 512}) =>
        value == null ||
        (value is String &&
            value.trim().isNotEmpty &&
            value.length <= maximumLength);
    bool validOptionalPositiveInt(Object? value) =>
        value == null || (value is int && value > 0);
    if (key.isEmpty ||
        endpointUrl is! String ||
        DanmuApiEndpoint.tryParse(name: '', baseUrl: endpointUrl) == null ||
        episodeId is! int ||
        episodeId <= 0 ||
        !validOptionalText(seriesId) ||
        !validOptionalPositiveInt(seasonNumber) ||
        !validOptionalPositiveInt(episodeNumber) ||
        !validOptionalText(candidateLabel) ||
        !validOptionalText(candidateDescription, maximumLength: 1024) ||
        !validOptionalText(candidateAnimeTitle) ||
        !validOptionalPositiveInt(candidateEpisodeNumber) ||
        !validOptionalText(candidateEpisodeUrl) ||
        !validOptionalText(mediaSourceId) ||
        !validOptionalText(userId) ||
        !validOptionalText(seasonId) ||
        !validOptionalText(seasonVersionTag, maximumLength: 2048) ||
        (shiftMilliseconds != null && shiftMilliseconds is! int) ||
        source == null ||
        result.containsKey(key)) {
      return null;
    }
    final memory = DanmakuMatchMemory(
      endpointUrl: endpointUrl,
      episodeId: episodeId,
      seriesId: (seriesId as String?)?.trim(),
      seasonNumber: seasonNumber as int?,
      episodeNumber: episodeNumber as int?,
      candidateLabel: (candidateLabel as String?)?.trim(),
      candidateDescription: (candidateDescription as String?)?.trim(),
      candidateAnimeTitle: (candidateAnimeTitle as String?)?.trim(),
      candidateEpisodeNumber: candidateEpisodeNumber as int?,
      candidateEpisodeUrl: (candidateEpisodeUrl as String?)?.trim(),
      mediaSourceId: (mediaSourceId as String?)?.trim(),
      userId: (userId as String?)?.trim(),
      seasonId: (seasonId as String?)?.trim(),
      seasonVersionTag: (seasonVersionTag as String?)?.trim(),
      shiftMilliseconds: shiftMilliseconds as int? ?? 0,
      source: source,
    );
    if (candidateEpisodeUrl != null &&
        memory.workEpisode?.episodeUrl.toString() != candidateEpisodeUrl.trim()) {
      return null;
    }
    result[key] = memory;
  }
  return Map<String, DanmakuMatchMemory>.unmodifiable(result);
}

({int revision, List<DanmakuSeasonOffset> rules}) _danmakuSeasonStateFor(String? value) {
  if (value == null || value.trim().isEmpty) return (revision: 0, rules: const []);
  try {
    final decoded = jsonDecode(value);
    if (decoded is Map && decoded['revision'] is int && decoded['revision'] >= 0) {
      final rules = _danmakuSeasonOffsetsFromBackup(decoded['rules']);
      if (rules != null) return (revision: decoded['revision'] as int, rules: rules);
    }
  } on FormatException {
    // Invalid storage is not promoted into an automatic rule.
  }
  return (revision: DateTime.now().microsecondsSinceEpoch, rules: const []);
}

List<DanmakuSeasonOffset>? _danmakuSeasonOffsetsFromBackup(Object? value) {
  if (value is! List || value.length > AppPreferences.maxDanmakuSeasonOffsets) {
    return null;
  }
  final result = <DanmakuSeasonOffset>[];
  for (final raw in value) {
    if (raw is! Map) return null;
    bool validText(Object? value, {int maximum = 512}) =>
        value is String && value.isNotEmpty && value == value.trim() &&
        value.length <= maximum && !value.contains('\u0000');
    final serverId = raw['serverId'];
    final userId = raw['userId'];
    final seriesId = raw['seriesId'];
    final seasonId = raw['seasonId'];
    final seasonNumber = raw['seasonNumber'];
    final endpointUrl = raw['endpointUrl'];
    final anchorEpisodeUrl = raw['anchorEpisodeUrl'];
    final versionTag = raw['versionTag'];
    final mediaEpisode = raw['mediaEpisode'];
    final providerEpisode = raw['providerEpisode'];
    if (!validText(serverId) || !validText(userId) || !validText(seriesId) ||
        !validText(seasonId) || !validText(endpointUrl) ||
        !validText(anchorEpisodeUrl) || !validText(versionTag, maximum: 2048) ||
        seasonNumber is! int || seasonNumber <= 0 || seasonNumber > 999 ||
        mediaEpisode is! int || mediaEpisode <= 0 || mediaEpisode > 9999 ||
        providerEpisode is! int || providerEpisode <= 0 || providerEpisode > 9999) {
      return null;
    }
    final endpoint = DanmuApiEndpoint.tryParse(name: '', baseUrl: endpointUrl as String);
    if (endpoint == null || endpoint.protocol != DanmuApiProtocol.logVarV2) {
      return null;
    }
    final rule = DanmakuSeasonOffset(
      serverId: serverId as String,
      userId: userId as String,
      seriesId: seriesId as String,
      seasonId: seasonId as String,
      seasonNumber: seasonNumber,
      endpointUrl: endpointUrl,
      anchorEpisodeUrl: anchorEpisodeUrl as String,
      versionTag: versionTag as String,
      mediaEpisode: mediaEpisode,
      providerEpisode: providerEpisode,
    );
    if (rule.workEpisode?.episodeUrl.toString() != anchorEpisodeUrl) return null;
    result.add(rule);
  }
  return List.unmodifiable(result);
}

Map<String, String> _serverFoldersFor(String? value) {
  if (value == null || value.trim().isEmpty) return <String, String>{};
  try {
    final decoded = jsonDecode(value);
    return _serverFoldersFromBackup(decoded) ?? <String, String>{};
  } on FormatException {
    return <String, String>{};
  }
}

Map<String, String>? _serverFoldersFromBackup(Object? value) {
  if (value is! Map || value.length > 512) return null;
  final result = <String, String>{};
  for (final entry in value.entries) {
    if (entry.key is! String || entry.value is! String) return null;
    final serverId = (entry.key as String).trim();
    final folder = (entry.value as String).trim();
    if (serverId.isEmpty || folder.isEmpty || folder.length > 32) {
      return null;
    }
    result[serverId] = folder;
  }
  return result;
}

Map<String, PlaybackSelectionPreference>?
_playbackSelectionPreferencesFromBackup(Object? value) {
  if (value is! List ||
      value.length > AppPreferences.maxPlaybackSelectionPreferences) {
    return null;
  }
  final result = <String, PlaybackSelectionPreference>{};
  for (final raw in value) {
    if (raw is! Map) return null;
    final serverId = raw['serverId'];
    final userId = raw['userId'];
    final scopeName = raw['scope'];
    final scopeId = raw['scopeId'];
    final selection = raw['selection'];
    if (serverId is! String ||
        userId is! String ||
        scopeName is! String ||
        (scopeId != null && scopeId is! String) ||
        selection is! Map) {
      return null;
    }
    final scope = PlaybackSelectionScope.values
        .where((candidate) => candidate.name == scopeName)
        .firstOrNull;
    if (scope == null) return null;
    final key = AppPreferences._playbackSelectionKey(
      serverId,
      userId,
      scope,
      scopeId as String?,
    );
    if (key.isEmpty || result.containsKey(key)) return null;
    try {
      final preference = PlaybackSelectionPreference.fromJson(
        Map<String, dynamic>.from(selection),
      );
      result[key] = preference;
    } on FormatException {
      return null;
    }
  }
  return Map<String, PlaybackSelectionPreference>.unmodifiable(result);
}
