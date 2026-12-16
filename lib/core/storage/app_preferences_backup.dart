part of 'app_preferences.dart';

extension AppPreferencesBackup on AppPreferences {
  Map<String, Object?> toBackupJson() => {
    'themeMode': _themeMode.name,
    'materialDynamicColorEnabled': _materialDynamicColorEnabled,
    'miuixMonetEnabled': false,
    'miuixPaletteStyle': _paletteStyle.name,
    'colorSpec': _colorSpec.name,
    'miuixBlurEnabled': false,
    'miuixLiquidGlassEnabled': false,
    'appLocale': _appLocalePreference.name,
    'accentColor': _accentColor,
    'accentColors': List<int>.of(_accentColors),
    'navigationMode': _navigationMode.name,
    'bottomNavigationStyle': _bottomNavigationStyle.name,
    'autoHideBottomNavigation': _autoHideBottomNavigation,
    'showFeaturedCarousel': _showFeaturedCarousel,
    'carouselExclusionRules': _carouselExclusionRules,
    'showPosterRatings': _showPosterRatings,
    'showSeriesEpisodeCounts': _showSeriesEpisodeCounts,
    'autoOpenLastLibraryOnStartup': _autoOpenLastLibraryOnStartup,
    'cupertinoLandscapeMenuBottom': _cupertinoLandscapeMenuBottom,
    'cupertinoGlassStyle': _cupertinoGlassStyle.name,
    'cupertinoGlassIntensity': _cupertinoGlassIntensity.name,
    'cupertinoDetailTransition': _cupertinoDetailTransition.name,
    'cupertinoBottomBarBehavior': _cupertinoBottomBarBehavior.name,
    'cupertinoBackgroundStyle': _cupertinoBackgroundStyle.name,
    'cupertinoHomePages': _cupertinoHomePages
        .map((entry) => entry.toJson())
        .toList(),
    'cupertinoSourceHomePages': {
      for (final entry in _cupertinoSourceHomePages.entries)
        entry.key: entry.value.toJson(),
    },
    'cupertinoHomePageSelection': _cupertinoHomePageSelection?.toJson(),
    'motionPreference': _motionPreference.name,
    'pageTransition': _pageTransition.name,
    'amoledDarkMode': _amoledDarkMode,
    'fontScale': _fontScale.name,
    'posterSize': _posterSize.name,
    'listDensity': _listDensity.name,
    'imageQuality': _imageQuality.name,
    'imageCacheLimit': _imageCacheLimit.name,
    'imageCacheExpiry': _imageCacheExpiry.name,
    'mediaDataCacheEnabled': _mediaDataCacheEnabled,
    'mediaDataCacheExpiry': _mediaDataCacheExpiry.name,
    'showDetailArtwork': _showDetailArtwork,
    'searchHistoryEnabled': _searchHistoryEnabled,
    'aggregateMaxRows': _aggregateMaxRows,
    'showSearchTechnicalTags': _showSearchTechnicalTags,
    'offlineDownloadNetworkPolicy': _offlineDownloadNetworkPolicy.name,
    'offlineDownloadStorageReserve': _offlineDownloadStorageReserve.name,
    'playerEngine': _playerEngine.name,
    'playbackVersionPreference': _playbackVersionPreference.name,
    'livePlaybackPreference': _livePlaybackPreference.name,
    'autoPlayNext': _autoPlayNext,
    'rememberVideoSource': _rememberVideoSource,
    'rememberVideoQuality': _rememberVideoQuality,
    'rememberAudioTrack': _rememberAudioTrack,
    'rememberSubtitleTrack': _rememberSubtitleTrack,
    'calendarPastDays': _calendarPastDays,
    'calendarFutureDays': _calendarFutureDays,
    'calendarHiddenShows': _calendarHiddenShows.map(
      (id, name) => MapEntry('$id', name),
    ),
    'calendarHideWatched': _calendarHideWatched,
    'calendarBangumiEnabled': _calendarBangumiEnabled,
    'calendarPublicTraktUsername': _calendarPublicTraktUsername,
    'calendarServerSources': _calendarServerSources
        .map((source) => source.name)
        .toList(),
    'backgroundPlaybackBehavior': _backgroundPlaybackBehavior.name,
    'autoPictureInPicture': _autoPictureInPicture,
    'mediaSessionEnabled': _mediaSessionEnabled,
    'exoPreloadNextEpisode': _exoPreloadNextEpisode,
    'exoStreamingCacheSize': _exoStreamingCacheSize.name,
    'exoClearCacheAfterPlayback': _exoClearCacheAfterPlayback,
    'introSkipPolicy': _introSkipPolicy.name,
    'outroSkipPolicy': _outroSkipPolicy.name,
    'defaultSpeed': _defaultSpeed,
    'longPressSpeedEnabled': _longPressSpeedEnabled,
    'longPressSpeed': _longPressSpeed,
    'defaultResizeMode': _defaultResizeMode,
    'seekStepSeconds': _seekStepSeconds,
    'seekMode': _seekMode.name,
    'controlOverlayDurationSeconds': _controlOverlayDurationSeconds,
    'playerUiPreferences': _playerUiPreferences.toJson(),
    'anime4kMode': _anime4kMode.name,
    'mpvGpuNextEnabled': _mpvGpuNextEnabled,
    'mpvFastDecodeEnabled': _mpvFastDecodeEnabled,
    'mpvDolbyVisionFixEnabled': _mpvDolbyVisionFixEnabled,
    'mpvStretchImageSubtitlesEnabled': _mpvStretchImageSubtitlesEnabled,
    'audioLanguage': _audioLanguage.name,
    'subtitleLanguage': _subtitleLanguage.name,
    'subtitleChineseConversion': _subtitleChineseConversion.name,
    'subtitleScale': _subtitleScale,
    'secondarySubtitleScale': _secondarySubtitleScale,
    'secondarySubtitleLanguage': _secondarySubtitleLanguage.name,
    'secondarySubtitlePosition': _secondarySubtitlePosition,
    'primaryAssOverride': _primaryAssOverride.name,
    'secondaryAssOverride': _secondaryAssOverride.name,
    'subtitleBottomPadding': _subtitleBottomPadding,
    'subtitleTopPadding': _subtitleTopPadding,
    'subtitleBackgroundColor': _subtitleBackgroundColor,
    'subtitleBackgroundOpacity': _subtitleBackgroundOpacity,
    'subtitleDelayMilliseconds': _subtitleDelayMilliseconds,
    'subtitleColor': _subtitleColor,
    'subtitleOpacity': _subtitleOpacity,
    'subtitleOutlineSize': _subtitleOutlineSize,
    'subtitleShadowOffset': _subtitleShadowOffset,
    'wifiMaxBitrateMbps': _wifiMaxBitrateMbps,
    'mobileMaxBitrateMbps': _mobileMaxBitrateMbps,
    'bufferPreset': _bufferPreset.name,
    'mpvBufferPreset': _mpvBufferPreset.name,
    'exoBufferPreset': _exoBufferPreset.name,
    'exoStartupBufferSeconds': _exoStartupBufferSeconds,
    'exoHlsPrefetchEnabled': _exoHlsPrefetchEnabled,
    'defaultOrientation': _defaultOrientation.name,
    'centerDoubleTapEnabled': _centerDoubleTapEnabled,
    'sideDoubleTapSeekEnabled': _sideDoubleTapSeekEnabled,
    'horizontalSeekGestureEnabled': _horizontalSeekGestureEnabled,
    'brightnessGestureEnabled': _brightnessGestureEnabled,
    'volumeGestureEnabled': _volumeGestureEnabled,
    'serverListSort': _serverListSort.name,
    'serverListLayout': _serverListLayout.name,
    'showServerUserNames': _showServerUserNames,
    'showServerLastOpened': _showServerLastOpened,
    'showPrivateServers': _showPrivateServers,
    'showServerStatistics': _showServerStatistics,
    'showResourceSearch': _showResourceSearch,
    'hideResourceFolderFilter': _hideResourceFolderFilter,
    'serverFolders': Map<String, String>.of(_serverFolders),
    'checkForUpdatesOnStartup': _checkForUpdatesOnStartup,
    'ignoreInvalidCertificates': _ignoreInvalidCertificates,
    'danmakuEnabled': _danmakuEnabled,
    'danmakuFontSize': _danmakuFontSize,
    'danmakuArea': _danmakuArea,
    'danmakuVerticalPosition': _danmakuVerticalPosition,
    'danmakuDuration': _danmakuDuration,
    'danmakuShowTop': _danmakuShowTop,
    'danmakuShowBottom': _danmakuShowBottom,
    'danmakuShowScroll': _danmakuShowScroll,
    'danmakuMaxRows': _danmakuMaxRows,
    'danmakuScrollMaxRows': _danmakuScrollMaxRows,
    'danmakuTopMaxRows': _danmakuTopMaxRows,
    'danmakuBottomMaxRows': _danmakuBottomMaxRows,
    'danmakuHeatmapEnabled': _danmakuHeatmapEnabled,
    'danmakuConvertToSimplified': _danmakuConvertToSimplified,
    'danmakuMatchPolicy': _danmakuMatchPolicy.name,
    'danmuApiEndpoints': _danmuApiEndpoints
        .map((endpoint) => endpoint.toJson())
        .toList(),
    'decoderPreference': _decoderPreference.name,
    'mpvDecoderPreference': _mpvDecoderPreference.name,
    'exoVideoDecoderPreference': _exoVideoDecoderPreference.name,
    'exoAudioDecoderPreference': _exoAudioDecoderPreference.name,
    'exoLibassEnabled': _exoLibassEnabled,
    'bufferTimeLimit': _bufferTimeLimit.name,
    'bufferByteLimit': _bufferByteLimit.name,
    'mpvBufferTimeLimit': _mpvBufferTimeLimit.name,
    'mpvBufferByteLimit': _mpvBufferByteLimit.name,
    'exoBufferTimeLimit': _exoBufferTimeLimit.name,
    'exoBufferByteLimit': _exoBufferByteLimit.name,
    'audioOutputMode': _audioOutputMode.name,
    'musicReplayGainMode': _musicReplayGainMode.name,
    'musicSoundPreferences': _musicSoundPreferences.toJson(),
    'musicCacheEnabled': _musicCacheEnabled,
    'musicCacheSize': _musicCacheSize.name,
    'danmakuOpacity': _danmakuOpacity,
    'danmakuBold': _danmakuBold,
    'danmakuStrokeWidth': _danmakuStrokeWidth,
    'danmakuShadow': _danmakuShadow,
    'danmakuOnBlackBars': _danmakuOnBlackBars,
    'danmakuLineHeight': _danmakuLineHeight,
    'danmakuAvoidOverlap': _danmakuAvoidOverlap,
    'danmakuMergeDuplicates': _danmakuMergeDuplicates,
    'danmakuFilterRules': _danmakuFilterRules
        .map((rule) => rule.toJson())
        .toList(),
    'danmakuTimeOffsetMilliseconds': _danmakuTimeOffsetMilliseconds,
    'mediaDisplayPreferences': _mediaDisplayPreferences.entries
        .map(
          (entry) => entry.value.toJson(
            serverId: AppPreferences._keyServerId(entry.key),
            mediaId: entry.key.substring(entry.key.indexOf('\u0000') + 1),
          ),
        )
        .toList(),
    'danmakuMatchMemories': _danmakuMatchMemories.entries
        .map(
          (entry) => entry.value.toJson(
            serverId: AppPreferences._keyServerId(entry.key),
            mediaId: entry.key.substring(entry.key.indexOf('\u0000') + 1),
          ),
        )
        .toList(),
    'danmakuSeasonOffsets': _danmakuSeasonOffsets.map((rule) => rule.toJson()).toList(),
    'playbackSelectionPreferences': _playbackSelectionPreferences.entries
        .map(
          (entry) => AppPreferences._playbackSelectionBackupEntry(
            entry.key,
            entry.value,
          ),
        )
        .toList(),
  };

  Map<String, Object?> toSyncJson() {
    final backup = toBackupJson();
    return <String, Object?>{
      for (final key in AppPreferences.syncPreferenceKeys) key: backup[key],
    };
  }

  Future<void> restoreBackupJson(Map<String, dynamic> value) =>
      _serializeRestoreOperation(() => _restoreBackupJsonImpl(value));

  Future<void> restoreSelectedBackupJson(Map<String, dynamic> selected) =>
      _serializeRestoreOperation(
        () => _restoreBackupJsonImpl({...toBackupJson(), ...selected}),
      );

  Future<bool> restoreSyncJson(
    Map<String, dynamic> value, {
    Map<String, dynamic>? ifUnchangedFrom,
  }) {
    return _serializeRestoreOperation(() async {
      validateSyncJson(value);
      if (ifUnchangedFrom != null &&
          jsonEncode(toSyncJson()) != jsonEncode(ifUnchangedFrom)) {
        return false;
      }
      final merged = <String, dynamic>{...toBackupJson(), ...value};
      await _restoreBackupJsonImpl(merged);
      return true;
    });
  }

  /// Checks a backup payload without changing preferences or persistent state.
  void validateBackupJson(Map<String, dynamic> value) {
    _validateBackupJson(value);
  }

  /// Validates only the reviewed cross-device projection. Server-scoped
  /// preferences, endpoint credentials, paths, sessions and caches never enter
  /// this map and are preserved when it is restored.
  void validateSyncJson(Map<String, dynamic> value) {
    if (value.length != AppPreferences.syncPreferenceKeys.length ||
        !value.keys.every(AppPreferences.syncPreferenceKeys.contains)) {
      _invalidBackupValue('syncPreferences');
    }
    _validateBackupJson(<String, dynamic>{...toBackupJson(), ...value});
  }

  /// Validates the versioned, preference-only local transfer envelope.
  ///
  /// Local clipboard transfer has an explicit version and rejects unexpected
  /// preference keys instead of silently carrying data that this client did
  /// not review.
  void validateLocalConfigurationJson(
    Map<String, dynamic> value, {
    required int version,
  }) {
    if (version != AppPreferences._localConfigurationVersion) {
      _invalidBackupValue('preferences');
    }
    _validateBackupJson(value);
  }

  String _danmakuCacheState() => jsonEncode([
    for (final entry in _danmakuMatchMemories.entries)
      [entry.key, entry.value.toJson(
        serverId: AppPreferences._keyServerId(entry.key),
        mediaId: entry.key.substring(entry.key.indexOf('\u0000') + 1),
      )],
    for (final rule in _danmakuSeasonOffsets) rule.toJson(),
  ]);

  Future<void> _restoreBackupJsonImpl(Map<String, dynamic> value) async {
    validateBackupJson(value);
    final previousDanmakuCacheState = _danmakuCacheState();
    final theme = value['themeMode'] as String?;
    final materialDynamicColorEnabled =
        value['materialDynamicColorEnabled'] as bool?;
    final miuixPaletteStyle = value['miuixPaletteStyle'] as String?;
    final colorSpec = value['colorSpec'] as String?;
    final appLocale = value['appLocale'] as String?;
    final navigationMode = value['navigationMode'] as String?;
    final bottomNavigationStyle = value['bottomNavigationStyle'] as String?;
    final autoHideBottomNavigation = value['autoHideBottomNavigation'] as bool?;
    final autoOpenLastLibraryOnStartup =
        value['autoOpenLastLibraryOnStartup'] as bool?;
    final motionPreference = value['motionPreference'] as String?;
    final pageTransition = value['pageTransition'] as String?;
    final engine = value['playerEngine'] as String?;
    _themeMode = _themeModeFor(theme) ?? _themeMode;
    _materialDynamicColorEnabled =
        materialDynamicColorEnabled ?? _materialDynamicColorEnabled;
    _paletteStyle = _paletteStyleFor(miuixPaletteStyle) ?? _paletteStyle;
    _colorSpec = _colorSpecFor(colorSpec) ?? _colorSpec;
    _appLocalePreference = _appLocaleFor(appLocale) ?? _appLocalePreference;
    final hasAccentColors = value.containsKey('accentColors');
    final hasAccentColor = value.containsKey('accentColor');
    final backupAccentColors = hasAccentColors
        ? AppPreferences._accentColorsFromBackup(value['accentColors'])!
        : null;
    final backupAccentColor = hasAccentColor
        ? value['accentColor'] as int?
        : null;
    if (backupAccentColors != null) {
      _accentColors = backupAccentColors;
    }
    if (hasAccentColor) {
      _accentColor = backupAccentColor;
      if (backupAccentColor != null &&
          !_accentColors.contains(backupAccentColor)) {
        _accentColors = [..._accentColors, backupAccentColor];
      }
    }
    _navigationMode = _navigationModeFor(navigationMode) ?? _navigationMode;
    _bottomNavigationStyle =
        _bottomNavigationStyleFor(bottomNavigationStyle) ??
        _bottomNavigationStyle;
    _autoHideBottomNavigation =
        autoHideBottomNavigation ?? _autoHideBottomNavigation;
    _showFeaturedCarousel =
        value['showFeaturedCarousel'] as bool? ?? _showFeaturedCarousel;
    _carouselExclusionRules =
        value['carouselExclusionRules'] as String? ?? _carouselExclusionRules;
    _showPosterRatings =
        value['showPosterRatings'] as bool? ?? _showPosterRatings;
    _showSeriesEpisodeCounts =
        value['showSeriesEpisodeCounts'] as bool? ?? _showSeriesEpisodeCounts;
    _autoOpenLastLibraryOnStartup =
        autoOpenLastLibraryOnStartup ?? _autoOpenLastLibraryOnStartup;
    _cupertinoLandscapeMenuBottom = value['cupertinoLandscapeMenuBottom'] as bool? ??
        _cupertinoLandscapeMenuBottom;
    if (value.containsKey('cupertinoGlassStyle')) {
      _cupertinoGlassStyle = AppPreferences._enumFor(
        value['cupertinoGlassStyle'] as String?, CupertinoGlassStyle.values,
      ) ?? _cupertinoGlassStyle;
      _hasCupertinoGlassStylePreference = true;
    }
    _cupertinoGlassIntensity = AppPreferences._enumFor(
      value['cupertinoGlassIntensity'] as String?, CupertinoGlassIntensity.values,
    ) ?? _cupertinoGlassIntensity;
    _cupertinoDetailTransition = AppPreferences._enumFor(
      value['cupertinoDetailTransition'] as String?, CupertinoDetailTransition.values,
    ) ?? _cupertinoDetailTransition;
    _cupertinoBottomBarBehavior = AppPreferences._enumFor(
      value['cupertinoBottomBarBehavior'] as String?, CupertinoBottomBarBehavior.values,
    ) ?? _cupertinoBottomBarBehavior;
    _cupertinoBackgroundStyle = AppPreferences._enumFor(
      value['cupertinoBackgroundStyle'] as String?, CupertinoBackgroundStyle.values,
    ) ?? _cupertinoBackgroundStyle;
    _cupertinoHomePages =
        CupertinoHomePageConfiguration.listFromJson(
          value['cupertinoHomePages'],
        ) ??
        _cupertinoHomePages;
    _cupertinoSourceHomePages =
        CupertinoHomePageConfiguration.sourceMapFromJson(
          value['cupertinoSourceHomePages'],
        ) ??
        _cupertinoSourceHomePages;
    if (value.containsKey('cupertinoHomePageSelection')) {
      _cupertinoHomePageSelection = CupertinoHomePageSelection.fromJson(
        value['cupertinoHomePageSelection'],
      );
    }
    _motionPreference =
        _motionPreferenceFor(motionPreference) ?? _motionPreference;
    _pageTransition = _pageTransitionFor(pageTransition) ?? _pageTransition;
    _amoledDarkMode = value['amoledDarkMode'] as bool? ?? _amoledDarkMode;
    _fontScale = _fontScaleFor(value['fontScale'] as String?) ?? _fontScale;
    _posterSize = _posterSizeFor(value['posterSize'] as String?) ?? _posterSize;
    _listDensity =
        _listDensityFor(value['listDensity'] as String?) ?? _listDensity;
    _imageQuality =
        _imageQualityFor(value['imageQuality'] as String?) ?? _imageQuality;
    _imageCacheLimit =
        _imageCacheLimitFor(value['imageCacheLimit'] as String?) ??
        _imageCacheLimit;
    _imageCacheExpiry =
        _cacheExpiryFor(value['imageCacheExpiry'] as String?) ??
        _imageCacheExpiry;
    _mediaDataCacheEnabled =
        value['mediaDataCacheEnabled'] as bool? ?? _mediaDataCacheEnabled;
    _mediaDataCacheExpiry =
        _cacheExpiryFor(value['mediaDataCacheExpiry'] as String?) ??
        _mediaDataCacheExpiry;
    _showDetailArtwork =
        value['showDetailArtwork'] as bool? ?? _showDetailArtwork;
    _searchHistoryEnabled =
        value['searchHistoryEnabled'] as bool? ?? _searchHistoryEnabled;
    final aggregateMaxRows = value['aggregateMaxRows'] as int?;
    _aggregateMaxRows =
        AppPreferences._aggregateMaxRowsValues.contains(aggregateMaxRows)
        ? aggregateMaxRows!
        : _aggregateMaxRows;
    _showSearchTechnicalTags =
        value['showSearchTechnicalTags'] as bool? ?? _showSearchTechnicalTags;
    _offlineDownloadNetworkPolicy =
        _offlineDownloadNetworkPolicyFor(
          value['offlineDownloadNetworkPolicy'] as String?,
        ) ??
        _offlineDownloadNetworkPolicy;
    _offlineDownloadStorageReserve =
        _offlineDownloadStorageReserveFor(
          value['offlineDownloadStorageReserve'] as String?,
        ) ??
        _offlineDownloadStorageReserve;
    _playerEngine = _engineFor(engine) ?? _playerEngine;
    _playbackVersionPreference = _playbackVersionPreferenceFor(
      value['playbackVersionPreference'] as String?,
    );
    _livePlaybackPreference = AppPreferences._livePlaybackPreferenceFor(
      value['livePlaybackPreference'] as String?,
    );
    _autoPlayNext = value['autoPlayNext'] as bool? ?? _autoPlayNext;
    _rememberVideoSource =
        value['rememberVideoSource'] as bool? ?? _rememberVideoSource;
    _rememberVideoQuality = value['rememberVideoQuality'] as bool? ?? false;
    _rememberAudioTrack =
        value['rememberAudioTrack'] as bool? ?? _rememberAudioTrack;
    _rememberSubtitleTrack =
        value['rememberSubtitleTrack'] as bool? ?? _rememberSubtitleTrack;
    _calendarPastDays = value['calendarPastDays'] as int? ?? _calendarPastDays;
    _calendarFutureDays =
        value['calendarFutureDays'] as int? ?? _calendarFutureDays;
    final hiddenShows = value['calendarHiddenShows'];
    if (hiddenShows is Map) {
      _calendarHiddenShows = {
        for (final entry in hiddenShows.entries)
          int.parse(entry.key as String): entry.value as String,
      };
    }
    _calendarHideWatched =
        value['calendarHideWatched'] as bool? ?? _calendarHideWatched;
    _calendarBangumiEnabled =
        value['calendarBangumiEnabled'] as bool? ?? _calendarBangumiEnabled;
    _calendarPublicTraktUsername =
        value['calendarPublicTraktUsername'] as String? ??
        _calendarPublicTraktUsername;
    final serverSources = value['calendarServerSources'];
    if (serverSources is List) {
      _calendarServerSources = Set.unmodifiable(
        serverSources.cast<String>().map(CalendarServerSource.values.byName),
      );
    }
    _backgroundPlaybackBehavior =
        _backgroundPlaybackBehaviorFor(
          value['backgroundPlaybackBehavior'] as String?,
        ) ??
        _backgroundPlaybackBehavior;
    _autoPictureInPicture =
        value['autoPictureInPicture'] as bool? ?? _autoPictureInPicture;
    _mediaSessionEnabled =
        value['mediaSessionEnabled'] as bool? ?? _mediaSessionEnabled;
    _exoPreloadNextEpisode =
        value['exoPreloadNextEpisode'] as bool? ?? _exoPreloadNextEpisode;
    _exoStreamingCacheSize =
        _streamingCacheSizeFor(value['exoStreamingCacheSize'] as String?) ??
        _exoStreamingCacheSize;
    _exoClearCacheAfterPlayback =
        value['exoClearCacheAfterPlayback'] as bool? ??
        _exoClearCacheAfterPlayback;
    _introSkipPolicy =
        _segmentSkipPolicyFor(value['introSkipPolicy'] as String?) ??
        SegmentSkipPolicy.off;
    _outroSkipPolicy =
        _segmentSkipPolicyFor(value['outroSkipPolicy'] as String?) ??
        SegmentSkipPolicy.off;
    final defaultSpeed = value['defaultSpeed'];
    if (defaultSpeed is num) {
      _defaultSpeed = _defaultSpeedFor(defaultSpeed.toDouble());
    }
    _longPressSpeedEnabled =
        value['longPressSpeedEnabled'] as bool? ?? _longPressSpeedEnabled;
    final longPressSpeed = value['longPressSpeed'];
    if (longPressSpeed is num &&
        AppPreferences._longPressSpeedValues.contains(
          longPressSpeed.toDouble(),
        )) {
      _longPressSpeed = longPressSpeed.toDouble();
    }
    _defaultResizeMode =
        value['defaultResizeMode'] as String? ?? _defaultResizeMode;
    _seekStepSeconds = value['seekStepSeconds'] as int? ?? _seekStepSeconds;
    _seekMode = _seekModeFor(value['seekMode'] as String?) ?? SeekMode.precise;
    _anime4kMode =
        _anime4kModeFor(value['anime4kMode'] as String?) ?? _anime4kMode;
    _mpvGpuNextEnabled =
        value['mpvGpuNextEnabled'] as bool? ?? _mpvGpuNextEnabled;
    _mpvFastDecodeEnabled =
        value['mpvFastDecodeEnabled'] as bool? ?? _mpvFastDecodeEnabled;
    _mpvDolbyVisionFixEnabled =
        value['mpvDolbyVisionFixEnabled'] as bool? ?? _mpvDolbyVisionFixEnabled;
    _mpvStretchImageSubtitlesEnabled =
        value['mpvStretchImageSubtitlesEnabled'] as bool? ??
        _mpvStretchImageSubtitlesEnabled;
    _audioLanguage =
        _trackLanguageFor(value['audioLanguage'] as String?) ?? _audioLanguage;
    _subtitleLanguage =
        _trackLanguageFor(value['subtitleLanguage'] as String?) ??
        _subtitleLanguage;
    _subtitleChineseConversion = SubtitleChineseConversionPreference.values
            .where((entry) => entry.name == value['subtitleChineseConversion'])
            .firstOrNull ??
        SubtitleChineseConversionPreference.off;
    _savedSubtitleChineseConversion = _subtitleChineseConversion;
    final subtitleScale = (value['subtitleScale'] as num?)?.toDouble();
    if (AppPreferences._isSubtitleScale(subtitleScale)) {
      _subtitleScale = subtitleScale!;
    }
    final secondarySubtitleScale = (value['secondarySubtitleScale'] as num?)
        ?.toDouble();
    if (AppPreferences._isSubtitleScale(secondarySubtitleScale)) {
      _secondarySubtitleScale = secondarySubtitleScale!;
    }
    _secondarySubtitleLanguage =
        _trackLanguageFor(value['secondarySubtitleLanguage'] as String?) ??
        TrackLanguagePreference.system;
    _secondarySubtitlePosition =
        value['secondarySubtitlePosition'] as int? ?? 0;
    _primaryAssOverride =
        SubtitleAssOverride.values
            .where((entry) => entry.name == value['primaryAssOverride'])
            .firstOrNull ??
        SubtitleAssOverride.no;
    _secondaryAssOverride =
        SubtitleAssOverride.values
            .where((entry) => entry.name == value['secondaryAssOverride'])
            .firstOrNull ??
        SubtitleAssOverride.strip;
    final subtitleBottomPadding = (value['subtitleBottomPadding'] as num?)
        ?.toDouble();
    if (AppPreferences._isSubtitleBottomPadding(subtitleBottomPadding)) {
      _subtitleBottomPadding = subtitleBottomPadding!;
    }
    final topPadding = (value['subtitleTopPadding'] as num?)?.toDouble();
    if (topPadding != null && topPadding >= 0 && topPadding <= .3) {
      _subtitleTopPadding = topPadding;
    }
    final backgroundColor = value['subtitleBackgroundColor'];
    if (backgroundColor is int &&
        AppPreferences._isSubtitleColor(backgroundColor)) {
      _subtitleBackgroundColor = backgroundColor;
    }
    final backgroundOpacity = (value['subtitleBackgroundOpacity'] as num?)
        ?.toDouble();
    if (backgroundOpacity != null &&
        backgroundOpacity >= 0 &&
        backgroundOpacity <= 1) {
      _subtitleBackgroundOpacity = backgroundOpacity;
    }
    final subtitleDelay = value['subtitleDelayMilliseconds'];
    if (subtitleDelay is int &&
        AppPreferences._isSubtitleDelay(subtitleDelay)) {
      _subtitleDelayMilliseconds = subtitleDelay;
    }
    final subtitleColor = value['subtitleColor'];
    if (subtitleColor is int &&
        AppPreferences._isSubtitleColor(subtitleColor)) {
      _subtitleColor = subtitleColor;
    }
    final subtitleOpacity = (value['subtitleOpacity'] as num?)?.toDouble();
    if (AppPreferences._isSubtitleOpacity(subtitleOpacity)) {
      _subtitleOpacity = subtitleOpacity!;
    }
    final subtitleOutlineSize = (value['subtitleOutlineSize'] as num?)
        ?.toDouble();
    if (AppPreferences._isSubtitleOutlineSize(subtitleOutlineSize)) {
      _subtitleOutlineSize = subtitleOutlineSize!;
    }
    final subtitleShadowOffset = (value['subtitleShadowOffset'] as num?)
        ?.toDouble();
    if (AppPreferences._isSubtitleShadowOffset(subtitleShadowOffset)) {
      _subtitleShadowOffset = subtitleShadowOffset!;
    }
    final wifiMaxBitrateMbps = value['wifiMaxBitrateMbps'];
    if (wifiMaxBitrateMbps is int &&
        AppPreferences._maxBitrateMbpsValues.contains(wifiMaxBitrateMbps)) {
      _wifiMaxBitrateMbps = wifiMaxBitrateMbps;
    }
    final mobileMaxBitrateMbps = value['mobileMaxBitrateMbps'];
    if (mobileMaxBitrateMbps is int &&
        AppPreferences._maxBitrateMbpsValues.contains(mobileMaxBitrateMbps)) {
      _mobileMaxBitrateMbps = mobileMaxBitrateMbps;
    }
    final controlOverlayDurationSeconds =
        value['controlOverlayDurationSeconds'];
    _controlOverlayDurationSeconds =
        controlOverlayDurationSeconds is int &&
            AppPreferences._controlOverlayDurationSecondsValues.contains(
              controlOverlayDurationSeconds,
            )
        ? controlOverlayDurationSeconds
        : 4;
    _playerUiPreferences =
        PlayerUiPreferences.fromJson(value['playerUiPreferences']) ??
        _playerUiPreferences;
    _bufferPreset =
        _bufferPresetFor(value['bufferPreset'] as String?) ?? _bufferPreset;
    _mpvBufferPreset =
        _bufferPresetFor(value['mpvBufferPreset'] as String?) ?? _bufferPreset;
    _exoBufferPreset =
        _bufferPresetFor(value['exoBufferPreset'] as String?) ?? _bufferPreset;
    final exoStartupBufferSeconds = value['exoStartupBufferSeconds'] as int?;
    _exoStartupBufferSeconds =
        AppPreferences._exoStartupBufferSecondsValues.contains(
          exoStartupBufferSeconds,
        )
        ? exoStartupBufferSeconds!
        : 0;
    _exoHlsPrefetchEnabled = value['exoHlsPrefetchEnabled'] as bool? ?? false;
    _defaultOrientation =
        _playerDefaultOrientationFor(value['defaultOrientation'] as String?) ??
        PlayerDefaultOrientation.sensorLandscape;
    _centerDoubleTapEnabled =
        value['centerDoubleTapEnabled'] as bool? ?? _centerDoubleTapEnabled;
    _sideDoubleTapSeekEnabled =
        value['sideDoubleTapSeekEnabled'] as bool? ?? _sideDoubleTapSeekEnabled;
    _horizontalSeekGestureEnabled =
        value['horizontalSeekGestureEnabled'] as bool? ??
        _horizontalSeekGestureEnabled;
    _brightnessGestureEnabled =
        value['brightnessGestureEnabled'] as bool? ?? _brightnessGestureEnabled;
    _volumeGestureEnabled =
        value['volumeGestureEnabled'] as bool? ?? _volumeGestureEnabled;
    _serverListSort =
        _serverListSortFor(value['serverListSort'] as String?) ??
        _serverListSort;
    _serverListLayout =
        _serverListLayoutFor(value['serverListLayout'] as String?) ??
        _serverListLayout;
    _showServerUserNames =
        value['showServerUserNames'] as bool? ?? _showServerUserNames;
    _showServerLastOpened =
        value['showServerLastOpened'] as bool? ?? _showServerLastOpened;
    _showPrivateServers =
        value['showPrivateServers'] as bool? ?? _showPrivateServers;
    _showServerStatistics =
        value['showServerStatistics'] as bool? ?? _showServerStatistics;
    _showResourceSearch =
        value['showResourceSearch'] as bool? ?? _showResourceSearch;
    _hideResourceFolderFilter =
        value['hideResourceFolderFilter'] as bool? ?? _hideResourceFolderFilter;
    final serverFolders = _serverFoldersFromBackup(value['serverFolders']);
    if (serverFolders != null) _serverFolders = serverFolders;
    _checkForUpdatesOnStartup =
        value['checkForUpdatesOnStartup'] as bool? ?? _checkForUpdatesOnStartup;
    _ignoreInvalidCertificates =
        value['ignoreInvalidCertificates'] as bool? ??
        _ignoreInvalidCertificates;
    _danmakuEnabled = value['danmakuEnabled'] as bool? ?? _danmakuEnabled;
    final danmakuFontSize = (value['danmakuFontSize'] as num?)?.toDouble();
    if (AppPreferences._validDanmakuFontSize(danmakuFontSize)) {
      _danmakuFontSize = danmakuFontSize!;
    }
    final danmakuArea = (value['danmakuArea'] as num?)?.toDouble();
    if (AppPreferences._danmakuAreaValues.contains(danmakuArea)) {
      _danmakuArea = danmakuArea!;
    }
    final verticalPosition = (value['danmakuVerticalPosition'] as num?)
        ?.toDouble();
    _danmakuVerticalPosition =
        verticalPosition != null &&
            verticalPosition.isFinite &&
            verticalPosition >= 0 &&
            verticalPosition <= .2
        ? verticalPosition
        : 0;
    final danmakuDuration = (value['danmakuDuration'] as num?)?.toDouble();
    if (AppPreferences._validDanmakuDuration(danmakuDuration)) {
      _danmakuDuration = danmakuDuration!;
    }
    _danmakuShowTop = value['danmakuShowTop'] as bool? ?? _danmakuShowTop;
    _danmakuShowBottom =
        value['danmakuShowBottom'] as bool? ?? _danmakuShowBottom;
    _danmakuShowScroll =
        value['danmakuShowScroll'] as bool? ?? _danmakuShowScroll;
    final danmakuMaxRows = value['danmakuMaxRows'] as int?;
    _danmakuMaxRows = AppPreferences._validDanmakuMaxRows(danmakuMaxRows)
        ? danmakuMaxRows!
        : 0;
    final danmakuScrollMaxRows = value['danmakuScrollMaxRows'] as int?;
    final danmakuTopMaxRows = value['danmakuTopMaxRows'] as int?;
    final danmakuBottomMaxRows = value['danmakuBottomMaxRows'] as int?;
    _danmakuScrollMaxRows =
        AppPreferences._validDanmakuMaxRows(danmakuScrollMaxRows)
        ? danmakuScrollMaxRows!
        : _danmakuMaxRows;
    _danmakuTopMaxRows = AppPreferences._validDanmakuMaxRows(danmakuTopMaxRows)
        ? danmakuTopMaxRows!
        : _danmakuMaxRows;
    _danmakuBottomMaxRows =
        AppPreferences._validDanmakuMaxRows(danmakuBottomMaxRows)
        ? danmakuBottomMaxRows!
        : _danmakuMaxRows;
    _danmakuHeatmapEnabled = value['danmakuHeatmapEnabled'] as bool? ?? false;
    _danmakuConvertToSimplified =
        value['danmakuConvertToSimplified'] as bool? ?? false;
    _danmakuMatchPolicy = AppPreferences._danmakuMatchPolicyFor(
      value['danmakuMatchPolicy'] as String?,
    );
    if (value.containsKey('danmuApiEndpoints')) {
      _danmuApiEndpoints = _danmuApiEndpointsFromBackup(value['danmuApiEndpoints'])!;
    }
    _decoderPreference =
        _decoderPreferenceFor(value['decoderPreference'] as String?) ??
        DecoderPreference.automatic;
    _mpvDecoderPreference =
        _decoderPreferenceFor(value['mpvDecoderPreference'] as String?) ??
        _decoderPreference;
    _exoVideoDecoderPreference =
        _decoderPreferenceFor(value['exoVideoDecoderPreference'] as String?) ??
        _decoderPreference;
    _exoAudioDecoderPreference =
        _decoderPreferenceFor(value['exoAudioDecoderPreference'] as String?) ??
        _decoderPreference;
    _exoLibassEnabled = value['exoLibassEnabled'] as bool? ?? true;
    _bufferTimeLimit =
        _bufferTimeLimitFor(value['bufferTimeLimit'] as String?) ??
        BufferTimeLimit.seconds60;
    _bufferByteLimit =
        _bufferByteLimitFor(value['bufferByteLimit'] as String?) ??
        BufferByteLimit.mib64;
    _mpvBufferTimeLimit =
        _bufferTimeLimitFor(value['mpvBufferTimeLimit'] as String?) ??
        _bufferTimeLimit;
    _mpvBufferByteLimit =
        _bufferByteLimitFor(value['mpvBufferByteLimit'] as String?) ??
        _bufferByteLimit;
    _exoBufferTimeLimit =
        _bufferTimeLimitFor(value['exoBufferTimeLimit'] as String?) ??
        _bufferTimeLimit;
    _exoBufferByteLimit =
        _bufferByteLimitFor(value['exoBufferByteLimit'] as String?) ??
        _bufferByteLimit;
    _audioOutputMode =
        _audioOutputModeFor(value['audioOutputMode'] as String?) ??
        AudioOutputMode.automatic;
    _musicReplayGainMode =
        AppPreferences._enumFor(
          value['musicReplayGainMode'] as String?,
          MusicReplayGainMode.values,
        ) ??
        MusicReplayGainMode.off;
    _musicSoundPreferences =
        MusicSoundPreferences.fromJson(value['musicSoundPreferences']) ??
        const MusicSoundPreferences();
    _musicCacheEnabled = value['musicCacheEnabled'] as bool? ?? false;
    _musicCacheSize =
        AppPreferences._enumFor(
          value['musicCacheSize'] as String?,
          MusicCacheSize.values,
        ) ??
        MusicCacheSize.mb512;
    final danmakuOpacity = (value['danmakuOpacity'] as num?)?.toDouble();
    _danmakuOpacity = AppPreferences._validDanmakuOpacity(danmakuOpacity)
        ? danmakuOpacity!
        : .96;
    _danmakuBold = value['danmakuBold'] as bool? ?? false;
    final danmakuStrokeWidth = (value['danmakuStrokeWidth'] as num?)
        ?.toDouble();
    _danmakuStrokeWidth =
        AppPreferences._danmakuStrokeWidthValues.contains(danmakuStrokeWidth)
        ? danmakuStrokeWidth!
        : 1.5;
    final danmakuShadow = (value['danmakuShadow'] as num?)?.toDouble();
    _danmakuShadow = AppPreferences._danmakuShadowValues.contains(danmakuShadow)
        ? danmakuShadow!
        : 0;
    _danmakuOnBlackBars = value['danmakuOnBlackBars'] as bool? ?? true;
    final danmakuLineHeight = (value['danmakuLineHeight'] as num?)?.toDouble();
    _danmakuLineHeight =
        AppPreferences._validDanmakuLineHeight(danmakuLineHeight)
        ? danmakuLineHeight!
        : 1.6;
    _danmakuAvoidOverlap = value['danmakuAvoidOverlap'] as bool? ?? true;
    _danmakuMergeDuplicates = value['danmakuMergeDuplicates'] as bool? ?? false;
    _danmakuFilterRules = AppPreferences._danmakuFilterRulesFromBackup(
      value['danmakuFilterRules'],
    )!;
    _danmakuTimeOffsetMilliseconds = AppPreferences._validDanmakuTimeOffset(
      value['danmakuTimeOffsetMilliseconds'],
    );
    _savedMediaDisplayPreferences ??= _mediaDisplayPreferences;
    _mediaDisplayPreferences = _mediaDisplayPreferencesFromBackup(
      value['mediaDisplayPreferences'],
    )!;
    if (value.containsKey('danmakuMatchMemories')) {
      _danmakuMatchMemories = _danmakuMatchMemoriesFromBackup(value['danmakuMatchMemories'])!;
    }
    final restoredSeasonOffsets =
        _danmakuSeasonOffsetsFromBackup(value['danmakuSeasonOffsets']) ?? const [];
    _danmakuSeasonOffsets = restoredSeasonOffsets;
    if (_danmakuCacheState() != previousDanmakuCacheState) {
      _advanceDanmakuSeasonCacheRevision();
    }
    _playbackSelectionPreferences =
        _playbackSelectionPreferencesFromBackup(
          value['playbackSelectionPreferences'],
        ) ??
        const {};
    await Future.wait([
      _storage.write(key: AppPreferences._themeModeKey, value: _themeMode.name),
      _storage.write(
        key: AppPreferences._materialDynamicColorEnabledKey,
        value: _materialDynamicColorEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._paletteStyleKey,
        value: _paletteStyle.name,
      ),
      _storage.write(key: AppPreferences._colorSpecKey, value: _colorSpec.name),
      _storage.write(
        key: AppPreferences._appLocaleKey,
        value: _appLocalePreference.name,
      ),
      _storage.write(
        key: AppPreferences._accentColorKey,
        value: _accentColor?.toString() ?? 'system',
      ),
      _storage.write(
        key: AppPreferences._accentColorsKey,
        value: jsonEncode(_accentColors),
      ),
      _storage.write(
        key: AppPreferences._navigationModeKey,
        value: _navigationMode.name,
      ),
      _storage.write(
        key: AppPreferences._bottomNavigationStyleKey,
        value: _bottomNavigationStyle.name,
      ),
      _storage.write(
        key: AppPreferences._autoHideBottomNavigationKey,
        value: _autoHideBottomNavigation.toString(),
      ),
      _storage.write(
        key: AppPreferences._showFeaturedCarouselKey,
        value: _showFeaturedCarousel.toString(),
      ),
      _storage.write(
        key: AppPreferences._carouselExclusionRulesKey,
        value: _carouselExclusionRules,
      ),
      _storage.write(
        key: AppPreferences._showPosterRatingsKey,
        value: _showPosterRatings.toString(),
      ),
      _storage.write(
        key: AppPreferences._showSeriesEpisodeCountsKey,
        value: _showSeriesEpisodeCounts.toString(),
      ),
      _storage.write(
        key: AppPreferences._autoOpenLastLibraryOnStartupKey,
        value: _autoOpenLastLibraryOnStartup.toString(),
      ),
      if (value.containsKey('cupertinoLandscapeMenuBottom'))
        _storage.write(key: AppPreferences._cupertinoLandscapeMenuBottomKey, value: _cupertinoLandscapeMenuBottom.toString()),
      if (value.containsKey('cupertinoGlassStyle'))
        _storage.write(key: AppPreferences._cupertinoGlassStyleKey, value: _cupertinoGlassStyle.name),
      if (value.containsKey('cupertinoGlassIntensity'))
        _storage.write(key: AppPreferences._cupertinoGlassIntensityKey, value: _cupertinoGlassIntensity.name),
      if (value.containsKey('cupertinoDetailTransition'))
        _storage.write(key: AppPreferences._cupertinoDetailTransitionKey, value: _cupertinoDetailTransition.name),
      if (value.containsKey('cupertinoBottomBarBehavior'))
        _storage.write(key: AppPreferences._cupertinoBottomBarBehaviorKey, value: _cupertinoBottomBarBehavior.name),
      if (value.containsKey('cupertinoBackgroundStyle'))
        _storage.write(key: AppPreferences._cupertinoBackgroundStyleKey, value: _cupertinoBackgroundStyle.name),
      _storage.write(
        key: AppPreferences._cupertinoHomePagesKey,
        value: jsonEncode(
          _cupertinoHomePages.map((entry) => entry.toJson()).toList(),
        ),
      ),
      _storage.write(
        key: AppPreferences._cupertinoSourceHomePagesKey,
        value: jsonEncode({
          for (final entry in _cupertinoSourceHomePages.entries)
            entry.key: entry.value.toJson(),
        }),
      ),
      if (_cupertinoHomePageSelection == null)
        _storage.delete(key: AppPreferences._cupertinoHomePageSelectionKey)
      else
        _storage.write(
          key: AppPreferences._cupertinoHomePageSelectionKey,
          value: jsonEncode(_cupertinoHomePageSelection!.toJson()),
        ),
      _storage.write(
        key: AppPreferences._motionPreferenceKey,
        value: _motionPreference.name,
      ),
      _storage.write(
        key: AppPreferences._pageTransitionKey,
        value: _pageTransition.name,
      ),
      _storage.write(
        key: AppPreferences._amoledDarkModeKey,
        value: _amoledDarkMode.toString(),
      ),
      _storage.write(key: AppPreferences._fontScaleKey, value: _fontScale.name),
      _storage.write(
        key: AppPreferences._posterSizeKey,
        value: _posterSize.name,
      ),
      _storage.write(
        key: AppPreferences._listDensityKey,
        value: _listDensity.name,
      ),
      _storage.write(
        key: AppPreferences._imageQualityKey,
        value: _imageQuality.name,
      ),
      _storage.write(
        key: AppPreferences._imageCacheLimitKey,
        value: _imageCacheLimit.name,
      ),
      _storage.write(
        key: AppPreferences._imageCacheExpiryKey,
        value: _imageCacheExpiry.name,
      ),
      _storage.write(
        key: AppPreferences._mediaDataCacheEnabledKey,
        value: _mediaDataCacheEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._mediaDataCacheExpiryKey,
        value: _mediaDataCacheExpiry.name,
      ),
      _storage.write(
        key: AppPreferences._showDetailArtworkKey,
        value: _showDetailArtwork.toString(),
      ),
      _storage.write(
        key: AppPreferences._searchHistoryEnabledKey,
        value: _searchHistoryEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._aggregateMaxRowsKey,
        value: _aggregateMaxRows.toString(),
      ),
      _storage.write(
        key: AppPreferences._showSearchTechnicalTagsKey,
        value: _showSearchTechnicalTags.toString(),
      ),
      _storage.write(
        key: AppPreferences._offlineDownloadNetworkPolicyKey,
        value: _offlineDownloadNetworkPolicy.name,
      ),
      _storage.write(
        key: AppPreferences._offlineDownloadStorageReserveKey,
        value: _offlineDownloadStorageReserve.name,
      ),
      _storage.write(
        key: AppPreferences._playerEngineKey,
        value: _playerEngine.name,
      ),
      _storage.write(
        key: AppPreferences._playbackVersionPreferenceKey,
        value: _playbackVersionPreference.name,
      ),
      _storage.write(
        key: AppPreferences._livePlaybackPreferenceKey,
        value: _livePlaybackPreference.name,
      ),
      _storage.write(
        key: AppPreferences._autoPlayNextKey,
        value: _autoPlayNext.toString(),
      ),
      _storage.write(
        key: AppPreferences._rememberVideoSourceKey,
        value: '$_rememberVideoSource',
      ),
      _storage.write(
        key: AppPreferences._rememberVideoQualityKey,
        value: '$_rememberVideoQuality',
      ),
      _storage.write(
        key: AppPreferences._rememberAudioTrackKey,
        value: '$_rememberAudioTrack',
      ),
      _storage.write(
        key: AppPreferences._rememberSubtitleTrackKey,
        value: '$_rememberSubtitleTrack',
      ),
      _storage.write(
        key: AppPreferences._calendarPastDaysKey,
        value: '$_calendarPastDays',
      ),
      _storage.write(
        key: AppPreferences._calendarFutureDaysKey,
        value: '$_calendarFutureDays',
      ),
      _storage.write(
        key: AppPreferences._calendarHiddenShowsKey,
        value: jsonEncode(
          _calendarHiddenShows.map((id, name) => MapEntry('$id', name)),
        ),
      ),
      _storage.write(
        key: AppPreferences._calendarHideWatchedKey,
        value: '$_calendarHideWatched',
      ),
      _storage.write(
        key: AppPreferences._calendarBangumiEnabledKey,
        value: '$_calendarBangumiEnabled',
      ),
      _storage.write(
        key: AppPreferences._calendarPublicTraktUsernameKey,
        value: _calendarPublicTraktUsername,
      ),
      _storage.write(
        key: AppPreferences._calendarServerSourcesKey,
        value: jsonEncode(
          _calendarServerSources.map((source) => source.name).toList(),
        ),
      ),
      _storage.write(
        key: AppPreferences._backgroundPlaybackBehaviorKey,
        value: _backgroundPlaybackBehavior.name,
      ),
      _storage.write(
        key: AppPreferences._autoPictureInPictureKey,
        value: '$_autoPictureInPicture',
      ),
      _storage.write(
        key: AppPreferences._mediaSessionEnabledKey,
        value: '$_mediaSessionEnabled',
      ),
      _storage.write(
        key: AppPreferences._exoPreloadNextEpisodeKey,
        value: '$_exoPreloadNextEpisode',
      ),
      _storage.write(
        key: AppPreferences._exoStreamingCacheSizeKey,
        value: _exoStreamingCacheSize.name,
      ),
      _storage.write(
        key: AppPreferences._exoClearCacheAfterPlaybackKey,
        value: '$_exoClearCacheAfterPlayback',
      ),
      _storage.write(
        key: AppPreferences._introSkipPolicyKey,
        value: _introSkipPolicy.name,
      ),
      _storage.write(
        key: AppPreferences._outroSkipPolicyKey,
        value: _outroSkipPolicy.name,
      ),
      _storage.write(
        key: AppPreferences._defaultSpeedKey,
        value: _defaultSpeed.toString(),
      ),
      _storage.write(
        key: AppPreferences._longPressSpeedEnabledKey,
        value: _longPressSpeedEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._longPressSpeedKey,
        value: _longPressSpeed.toString(),
      ),
      _storage.write(
        key: AppPreferences._defaultResizeModeKey,
        value: _defaultResizeMode,
      ),
      _storage.write(
        key: AppPreferences._seekStepSecondsKey,
        value: _seekStepSeconds.toString(),
      ),
      _storage.write(key: AppPreferences._seekModeKey, value: _seekMode.name),
      _storage.write(
        key: AppPreferences._controlOverlayDurationSecondsKey,
        value: _controlOverlayDurationSeconds.toString(),
      ),
      _storage.write(
        key: AppPreferences._playerUiPreferencesKey,
        value: jsonEncode(_playerUiPreferences.toJson()),
      ),
      _storage.write(
        key: AppPreferences._anime4kModeKey,
        value: _anime4kMode.name,
      ),
      _storage.write(
        key: AppPreferences._mpvGpuNextEnabledKey,
        value: _mpvGpuNextEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._mpvFastDecodeEnabledKey,
        value: _mpvFastDecodeEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._mpvDolbyVisionFixEnabledKey,
        value: _mpvDolbyVisionFixEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._mpvStretchImageSubtitlesEnabledKey,
        value: _mpvStretchImageSubtitlesEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._audioLanguageKey,
        value: _audioLanguage.name,
      ),
      _storage.write(
        key: AppPreferences._subtitleLanguageKey,
        value: _subtitleLanguage.name,
      ),
      _storage.write(
        key: AppPreferences._subtitleChineseConversionKey,
        value: _subtitleChineseConversion.name,
      ),
      _storage.write(
        key: AppPreferences._subtitleScaleKey,
        value: _subtitleScale.toString(),
      ),
      _storage.write(
        key: AppPreferences._secondarySubtitleScaleKey,
        value: _secondarySubtitleScale.toString(),
      ),
      _storage.write(
        key: AppPreferences._secondarySubtitleLanguageKey,
        value: _secondarySubtitleLanguage.name,
      ),
      _storage.write(
        key: AppPreferences._secondarySubtitlePositionKey,
        value: '$_secondarySubtitlePosition',
      ),
      _storage.write(
        key: AppPreferences._primaryAssOverrideKey,
        value: _primaryAssOverride.name,
      ),
      _storage.write(
        key: AppPreferences._secondaryAssOverrideKey,
        value: _secondaryAssOverride.name,
      ),
      _storage.write(
        key: AppPreferences._subtitleBottomPaddingKey,
        value: _subtitleBottomPadding.toString(),
      ),
      _storage.write(
        key: AppPreferences._subtitleTopPaddingKey,
        value: '$_subtitleTopPadding',
      ),
      _storage.write(
        key: AppPreferences._subtitleBackgroundColorKey,
        value: '$_subtitleBackgroundColor',
      ),
      _storage.write(
        key: AppPreferences._subtitleBackgroundOpacityKey,
        value: '$_subtitleBackgroundOpacity',
      ),
      _storage.write(
        key: AppPreferences._subtitleDelayKey,
        value: _subtitleDelayMilliseconds.toString(),
      ),
      _storage.write(
        key: AppPreferences._subtitleColorKey,
        value: _subtitleColor.toString(),
      ),
      _storage.write(
        key: AppPreferences._subtitleOpacityKey,
        value: _subtitleOpacity.toString(),
      ),
      _storage.write(
        key: AppPreferences._subtitleOutlineSizeKey,
        value: _subtitleOutlineSize.toString(),
      ),
      _storage.write(
        key: AppPreferences._subtitleShadowOffsetKey,
        value: _subtitleShadowOffset.toString(),
      ),
      _storage.write(
        key: AppPreferences._wifiMaxBitrateMbpsKey,
        value: _wifiMaxBitrateMbps.toString(),
      ),
      _storage.write(
        key: AppPreferences._mobileMaxBitrateMbpsKey,
        value: _mobileMaxBitrateMbps.toString(),
      ),
      _storage.write(
        key: AppPreferences._bufferPresetKey,
        value: _bufferPreset.name,
      ),
      _storage.write(
        key: AppPreferences._mpvBufferPresetKey,
        value: _mpvBufferPreset.name,
      ),
      _storage.write(
        key: AppPreferences._exoBufferPresetKey,
        value: _exoBufferPreset.name,
      ),
      _storage.write(
        key: AppPreferences._exoStartupBufferSecondsKey,
        value: '$_exoStartupBufferSeconds',
      ),
      _storage.write(
        key: AppPreferences._exoHlsPrefetchEnabledKey,
        value: '$_exoHlsPrefetchEnabled',
      ),
      _storage.write(
        key: AppPreferences._defaultOrientationKey,
        value: _defaultOrientation.name,
      ),
      _storage.write(
        key: AppPreferences._centerDoubleTapEnabledKey,
        value: _centerDoubleTapEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._sideDoubleTapSeekEnabledKey,
        value: _sideDoubleTapSeekEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._horizontalSeekGestureEnabledKey,
        value: _horizontalSeekGestureEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._brightnessGestureEnabledKey,
        value: _brightnessGestureEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._volumeGestureEnabledKey,
        value: _volumeGestureEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._serverListSortKey,
        value: _serverListSort.name,
      ),
      _storage.write(
        key: AppPreferences._serverListLayoutKey,
        value: _serverListLayout.name,
      ),
      _storage.write(
        key: AppPreferences._showServerUserNamesKey,
        value: '$_showServerUserNames',
      ),
      _storage.write(
        key: AppPreferences._showServerLastOpenedKey,
        value: '$_showServerLastOpened',
      ),
      _storage.write(
        key: AppPreferences._showPrivateServersKey,
        value: '$_showPrivateServers',
      ),
      _storage.write(
        key: AppPreferences._showServerStatisticsKey,
        value: '$_showServerStatistics',
      ),
      _storage.write(
        key: AppPreferences._showResourceSearchKey,
        value: '$_showResourceSearch',
      ),
      _storage.write(
        key: AppPreferences._hideResourceFolderFilterKey,
        value: '$_hideResourceFolderFilter',
      ),
      _storage.write(
        key: AppPreferences._serverFoldersKey,
        value: jsonEncode(_serverFolders),
      ),
      _storage.write(
        key: AppPreferences._checkForUpdatesOnStartupKey,
        value: '$_checkForUpdatesOnStartup',
      ),
      _storage.write(
        key: _ignoreInvalidCertificatesKey,
        value: '$_ignoreInvalidCertificates',
      ),
      _storage.write(
        key: AppPreferences._danmakuEnabledKey,
        value: '$_danmakuEnabled',
      ),
      _storage.write(
        key: AppPreferences._danmakuFontSizeKey,
        value: _danmakuFontSize.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuAreaKey,
        value: _danmakuArea.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuVerticalPositionKey,
        value: _danmakuVerticalPosition.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuDurationKey,
        value: _danmakuDuration.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuShowTopKey,
        value: '$_danmakuShowTop',
      ),
      _storage.write(
        key: AppPreferences._danmakuShowBottomKey,
        value: '$_danmakuShowBottom',
      ),
      _storage.write(
        key: AppPreferences._danmakuShowScrollKey,
        value: '$_danmakuShowScroll',
      ),
      _storage.write(
        key: AppPreferences._danmakuMaxRowsKey,
        value: _danmakuMaxRows.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuScrollMaxRowsKey,
        value: _danmakuScrollMaxRows.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuTopMaxRowsKey,
        value: _danmakuTopMaxRows.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuBottomMaxRowsKey,
        value: _danmakuBottomMaxRows.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuHeatmapEnabledKey,
        value: '$_danmakuHeatmapEnabled',
      ),
      _storage.write(
        key: AppPreferences._danmakuConvertToSimplifiedKey,
        value: '$_danmakuConvertToSimplified',
      ),
      _storage.write(
        key: AppPreferences._danmakuMatchPolicyKey,
        value: _danmakuMatchPolicy.name,
      ),
      _storage.write(
        key: AppPreferences._danmuApiEndpointsKey,
        value: jsonEncode(
          _danmuApiEndpoints.map((endpoint) => endpoint.toJson()).toList(),
        ),
      ),
      _storage.write(
        key: AppPreferences._decoderPreferenceKey,
        value: _decoderPreference.name,
      ),
      _storage.write(
        key: AppPreferences._mpvDecoderPreferenceKey,
        value: _mpvDecoderPreference.name,
      ),
      _storage.write(
        key: AppPreferences._exoVideoDecoderPreferenceKey,
        value: _exoVideoDecoderPreference.name,
      ),
      _storage.write(
        key: AppPreferences._exoAudioDecoderPreferenceKey,
        value: _exoAudioDecoderPreference.name,
      ),
      _storage.write(
        key: AppPreferences._bufferTimeLimitKey,
        value: _bufferTimeLimit.name,
      ),
      _storage.write(
        key: AppPreferences._bufferByteLimitKey,
        value: _bufferByteLimit.name,
      ),
      _storage.write(
        key: AppPreferences._mpvBufferTimeLimitKey,
        value: _mpvBufferTimeLimit.name,
      ),
      _storage.write(
        key: AppPreferences._mpvBufferByteLimitKey,
        value: _mpvBufferByteLimit.name,
      ),
      _storage.write(
        key: AppPreferences._exoBufferTimeLimitKey,
        value: _exoBufferTimeLimit.name,
      ),
      _storage.write(
        key: AppPreferences._exoBufferByteLimitKey,
        value: _exoBufferByteLimit.name,
      ),
      _storage.write(
        key: AppPreferences._audioOutputModeKey,
        value: _audioOutputMode.name,
      ),
      _storage.write(
        key: AppPreferences._musicReplayGainModeKey,
        value: _musicReplayGainMode.name,
      ),
      _storage.write(
        key: AppPreferences._musicSoundPreferencesKey,
        value: jsonEncode(_musicSoundPreferences.toJson()),
      ),
      _storage.write(
        key: AppPreferences._musicCacheEnabledKey,
        value: '$_musicCacheEnabled',
      ),
      _storage.write(
        key: AppPreferences._musicCacheSizeKey,
        value: _musicCacheSize.name,
      ),
      _storage.write(
        key: AppPreferences._danmakuOpacityKey,
        value: _danmakuOpacity.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuBoldKey,
        value: _danmakuBold.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuStrokeWidthKey,
        value: '$_danmakuStrokeWidth',
      ),
      _storage.write(
        key: AppPreferences._danmakuShadowKey,
        value: '$_danmakuShadow',
      ),
      _storage.write(
        key: AppPreferences._danmakuOnBlackBarsKey,
        value: '$_danmakuOnBlackBars',
      ),
      _storage.write(
        key: AppPreferences._danmakuLineHeightKey,
        value: '$_danmakuLineHeight',
      ),
      _storage.write(
        key: AppPreferences._danmakuAvoidOverlapKey,
        value: '$_danmakuAvoidOverlap',
      ),
      _storage.write(
        key: AppPreferences._danmakuMergeDuplicatesKey,
        value: _danmakuMergeDuplicates.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuFilterRulesKey,
        value: jsonEncode(
          _danmakuFilterRules.map((rule) => rule.toJson()).toList(),
        ),
      ),
      _storage.write(
        key: AppPreferences._danmakuTimeOffsetKey,
        value: _danmakuTimeOffsetMilliseconds.toString(),
      ),
      _writeMediaDisplayPreferences(),
      _writeDanmakuMatchMemories(),
      _writeDanmakuSeasonOffsets(),
      _writePlaybackSelectionPreferences(),
    ]);
    _savedDanmakuValues.clear();
    notifyListeners();
  }
}
