part of 'app_preferences.dart';

extension AppPreferencesBackupValidation on AppPreferences {
  void _validateBackupJson(Map<String, dynamic> value) {
    final missingKeys = _localConfigurationKeys.difference(value.keys.toSet());
    if (value.length > _localConfigurationKeys.length ||
        !value.keys.every(_localConfigurationKeys.contains) ||
        !missingKeys.every(_optionalBackupKeys.contains)) {
      _invalidBackupValue('preferences');
    }
    _validateEnum(value, 'themeMode', ThemeMode.values);
    _validateBool(value, 'materialDynamicColorEnabled');
    _validateBool(value, 'miuixMonetEnabled');
    _validateEnum(value, 'miuixPaletteStyle', AppPaletteStyle.values);
    _validateEnum(value, 'colorSpec', AppColorSpec.values);
    _validateBool(value, 'miuixBlurEnabled');
    _validateBool(value, 'miuixLiquidGlassEnabled');
    _validateEnum(value, 'appLocale', AppLocalePreference.values);
    _validateAccentColor(value);
    _validateAccentColors(value);
    _validateEnum(value, 'navigationMode', AppNavigationMode.values);
    _validateEnum(
      value,
      'bottomNavigationStyle',
      AppBottomNavigationStyle.values,
    );
    _validateBool(value, 'autoHideBottomNavigation');
    _validateBool(value, 'showFeaturedCarousel');
    _validateString(value, 'carouselExclusionRules');
    final carouselRules = value['carouselExclusionRules'] as String?;
    if (carouselRules != null && carouselRules.length > 1024) {
      _invalidBackupValue('carouselExclusionRules');
    }
    _validateBool(value, 'showPosterRatings');
    _validateBool(value, 'showSeriesEpisodeCounts');
    _validateBool(value, 'autoOpenLastLibraryOnStartup');
    _validateBool(value, 'cupertinoLandscapeMenuBottom');
    _validateEnum(value, 'cupertinoGlassStyle', CupertinoGlassStyle.values);
    _validateEnum(value, 'cupertinoGlassIntensity', CupertinoGlassIntensity.values);
    _validateEnum(value, 'cupertinoDetailTransition', CupertinoDetailTransition.values);
    _validateEnum(value, 'cupertinoBottomBarBehavior', CupertinoBottomBarBehavior.values);
    _validateEnum(value, 'cupertinoBackgroundStyle', CupertinoBackgroundStyle.values);
    final homePages = value['cupertinoHomePages'];
    if (homePages != null &&
        CupertinoHomePageConfiguration.listFromJson(homePages) == null) {
      _invalidBackupValue('cupertinoHomePages');
    }
    final sourceHomePages = value['cupertinoSourceHomePages'];
    if (sourceHomePages != null &&
        CupertinoHomePageConfiguration.sourceMapFromJson(sourceHomePages) ==
            null) {
      _invalidBackupValue('cupertinoSourceHomePages');
    }
    final homePageSelection = value['cupertinoHomePageSelection'];
    if (homePageSelection != null &&
        CupertinoHomePageSelection.fromJson(homePageSelection) == null) {
      _invalidBackupValue('cupertinoHomePageSelection');
    }
    _validateEnum(value, 'motionPreference', AppMotionPreference.values);
    _validateEnum(value, 'pageTransition', AppPageTransition.values);
    _validateBool(value, 'amoledDarkMode');
    _validateEnum(value, 'fontScale', AppFontScale.values);
    _validateEnum(value, 'posterSize', PosterSize.values);
    _validateEnum(value, 'listDensity', ListDensity.values);
    _validateEnum(value, 'imageQuality', ImageQuality.values);
    _validateEnum(value, 'imageCacheLimit', ImageCacheLimit.values);
    _validateEnum(value, 'imageCacheExpiry', CacheExpiry.values);
    _validateBool(value, 'mediaDataCacheEnabled');
    _validateEnum(value, 'mediaDataCacheExpiry', CacheExpiry.values);
    _validateBool(value, 'showDetailArtwork');
    _validateBool(value, 'searchHistoryEnabled');
    _validateAllowedInt(
      value,
      'aggregateMaxRows',
      AppPreferences._aggregateMaxRowsValues,
    );
    _validateBool(value, 'showSearchTechnicalTags');
    _validateEnum(
      value,
      'offlineDownloadNetworkPolicy',
      OfflineDownloadNetworkPolicy.values,
    );
    _validateEnum(
      value,
      'offlineDownloadStorageReserve',
      OfflineDownloadStorageReserve.values,
    );
    _validateEnum(value, 'playerEngine', PlayerEnginePreference.values);
    _validateEnum(
      value,
      'playbackVersionPreference',
      PlaybackVersionPreference.values,
    );
    _validateEnum(
      value,
      'livePlaybackPreference',
      LivePlaybackPreference.values,
    );
    _validateBool(value, 'autoPlayNext');
    _validateBool(value, 'rememberVideoSource');
    _validateBool(value, 'rememberVideoQuality');
    _validateBool(value, 'rememberAudioTrack');
    _validateBool(value, 'rememberSubtitleTrack');
    _validateAllowedInt(value, 'calendarPastDays', const {
      0,
      7,
      14,
      30,
      60,
      90,
    });
    _validateAllowedInt(value, 'calendarFutureDays', const {7, 14, 30, 60, 90});
    final hiddenShows = value['calendarHiddenShows'];
    if (hiddenShows != null &&
        (hiddenShows is! Map ||
            hiddenShows.entries.any(
              (entry) =>
                  entry.key is! String ||
                  (int.tryParse(entry.key as String) ?? 0) <= 0 ||
                  entry.value is! String ||
                  (entry.value as String).trim().isEmpty,
            ))) {
      _invalidBackupValue('calendarHiddenShows');
    }
    _validateBool(value, 'calendarHideWatched');
    _validateBool(value, 'calendarBangumiEnabled');
    _validateString(value, 'calendarPublicTraktUsername');
    final publicUsername = value['calendarPublicTraktUsername'];
    if (publicUsername is String &&
        (publicUsername.length > 64 || publicUsername.contains('/'))) {
      _invalidBackupValue('calendarPublicTraktUsername');
    }
    final serverSources = value['calendarServerSources'];
    if (serverSources != null &&
        (serverSources is! List ||
            serverSources.length > CalendarServerSource.values.length ||
            serverSources.any(
              (source) =>
                  source is! String ||
                  !CalendarServerSource.values.any(
                    (item) => item.name == source,
                  ),
            ))) {
      _invalidBackupValue('calendarServerSources');
    }
    _validateEnum(
      value,
      'backgroundPlaybackBehavior',
      BackgroundPlaybackBehavior.values,
    );
    _validateBool(value, 'mediaSessionEnabled');
    _validateBool(value, 'autoPictureInPicture');
    _validateBool(value, 'exoPreloadNextEpisode');
    _validateEnum(value, 'exoStreamingCacheSize', StreamingCacheSize.values);
    _validateBool(value, 'exoClearCacheAfterPlayback');
    _validateEnum(value, 'introSkipPolicy', SegmentSkipPolicy.values);
    _validateEnum(value, 'outroSkipPolicy', SegmentSkipPolicy.values);
    _validateDoubleRange(value, 'defaultSpeed', 0.5, 8.0);
    _validateBool(value, 'longPressSpeedEnabled');
    _validateAllowedDouble(
      value,
      'longPressSpeed',
      AppPreferences._longPressSpeedValues,
    );
    _validateString(value, 'defaultResizeMode');
    _validateInt(value, 'seekStepSeconds');
    _validateEnum(value, 'seekMode', SeekMode.values);
    _validateAllowedInt(
      value,
      'controlOverlayDurationSeconds',
      AppPreferences._controlOverlayDurationSecondsValues,
    );
    if (value.containsKey('playerUiPreferences') &&
        PlayerUiPreferences.fromJson(value['playerUiPreferences']) == null) {
      _invalidBackupValue('playerUiPreferences');
    }
    _validateAnime4kMode(value);
    _validateBool(value, 'mpvGpuNextEnabled');
    _validateBool(value, 'mpvFastDecodeEnabled');
    _validateBool(value, 'mpvDolbyVisionFixEnabled');
    _validateBool(value, 'mpvStretchImageSubtitlesEnabled');
    _validateEnum(value, 'audioLanguage', TrackLanguagePreference.values);
    _validateEnum(value, 'subtitleLanguage', TrackLanguagePreference.values);
    _validateEnum(value, 'subtitleChineseConversion',
        SubtitleChineseConversionPreference.values);
    _validateEnum(
      value,
      'secondarySubtitleLanguage',
      TrackLanguagePreference.values,
    );
    _validateIntRange(value, 'secondarySubtitlePosition', 0, 150);
    _validateEnum(value, 'primaryAssOverride', SubtitleAssOverride.values);
    _validateEnum(value, 'secondaryAssOverride', SubtitleAssOverride.values);
    _validateDoubleRange(
      value,
      'subtitleScale',
      AppPreferences._subtitleScaleMinimum,
      AppPreferences._subtitleScaleMaximum,
    );
    _validateDoubleRange(
      value,
      'secondarySubtitleScale',
      AppPreferences._subtitleScaleMinimum,
      AppPreferences._subtitleScaleMaximum,
    );
    _validateDoubleRange(
      value,
      'subtitleBottomPadding',
      AppPreferences._subtitleBottomPaddingMinimum,
      AppPreferences._subtitleBottomPaddingMaximum,
    );
    _validateDoubleRange(value, 'subtitleTopPadding', 0, .3);
    final backgroundColor = value['subtitleBackgroundColor'];
    if (backgroundColor != null &&
        (backgroundColor is! int ||
            !AppPreferences._isSubtitleColor(backgroundColor))) {
      _invalidBackupValue('subtitleBackgroundColor');
    }
    _validateDoubleRange(value, 'subtitleBackgroundOpacity', 0, 1);
    _validateIntRange(
      value,
      'subtitleDelayMilliseconds',
      AppPreferences._subtitleDelayMinimum,
      AppPreferences._subtitleDelayMaximum,
    );
    final subtitleColor = value['subtitleColor'];
    if (subtitleColor != null &&
        (subtitleColor is! int ||
            !AppPreferences._isSubtitleColor(subtitleColor))) {
      _invalidBackupValue('subtitleColor');
    }
    _validateDoubleRange(
      value,
      'subtitleOpacity',
      AppPreferences._subtitleOpacityMinimum,
      AppPreferences._subtitleOpacityMaximum,
    );
    _validateDoubleRange(
      value,
      'subtitleOutlineSize',
      AppPreferences._subtitleOutlineMinimum,
      AppPreferences._subtitleOutlineMaximum,
    );
    _validateDoubleRange(
      value,
      'subtitleShadowOffset',
      AppPreferences._subtitleShadowMinimum,
      AppPreferences._subtitleShadowMaximum,
    );
    _validateAllowedInt(
      value,
      'wifiMaxBitrateMbps',
      AppPreferences._maxBitrateMbpsValues,
    );
    _validateAllowedInt(
      value,
      'mobileMaxBitrateMbps',
      AppPreferences._maxBitrateMbpsValues,
    );
    _validateEnum(value, 'bufferPreset', BufferPreset.values);
    _validateEnum(value, 'mpvBufferPreset', BufferPreset.values);
    _validateEnum(value, 'exoBufferPreset', BufferPreset.values);
    _validateAllowedInt(
      value,
      'exoStartupBufferSeconds',
      AppPreferences._exoStartupBufferSecondsValues,
    );
    _validateBool(value, 'exoHlsPrefetchEnabled');
    _validateEnum(value, 'defaultOrientation', PlayerDefaultOrientation.values);
    _validateBool(value, 'centerDoubleTapEnabled');
    _validateBool(value, 'sideDoubleTapSeekEnabled');
    _validateBool(value, 'horizontalSeekGestureEnabled');
    _validateBool(value, 'brightnessGestureEnabled');
    _validateBool(value, 'volumeGestureEnabled');
    _validateEnum(value, 'serverListSort', ServerListSort.values);
    _validateEnum(value, 'serverListLayout', ServerListLayout.values);
    _validateBool(value, 'showServerUserNames');
    _validateBool(value, 'showServerLastOpened');
    _validateBool(value, 'showPrivateServers');
    _validateBool(value, 'showServerStatistics');
    _validateBool(value, 'showResourceSearch');
    _validateBool(value, 'hideResourceFolderFilter');
    if (value.containsKey('serverFolders') &&
        _serverFoldersFromBackup(value['serverFolders']) == null) {
      _invalidBackupValue('serverFolders');
    }
    _validateBool(value, 'checkForUpdatesOnStartup');
    _validateBool(value, 'ignoreInvalidCertificates');
    _validateBool(value, 'danmakuEnabled');
    _validateDoubleRange(value, 'danmakuFontSize', 10, 48);
    _validateAllowedDouble(
      value,
      'danmakuArea',
      AppPreferences._danmakuAreaValues,
    );
    _validateDoubleRange(value, 'danmakuVerticalPosition', 0, .2);
    _validateDoubleRange(value, 'danmakuDuration', 4, 16);
    _validateBool(value, 'danmakuShowTop');
    _validateBool(value, 'danmakuShowBottom');
    _validateBool(value, 'danmakuShowScroll');
    _validateIntRange(value, 'danmakuMaxRows', 0, 20);
    _validateIntRange(value, 'danmakuScrollMaxRows', 0, 20);
    _validateIntRange(value, 'danmakuTopMaxRows', 0, 20);
    _validateIntRange(value, 'danmakuBottomMaxRows', 0, 20);
    _validateBool(value, 'danmakuHeatmapEnabled');
    _validateBool(value, 'danmakuConvertToSimplified');
    _validateEnum(value, 'danmakuMatchPolicy', DanmakuMatchPolicy.values);
    if (value.containsKey('danmuApiEndpoints') &&
        _danmuApiEndpointsFromBackup(value['danmuApiEndpoints']) == null) {
      _invalidBackupValue('danmuApiEndpoints');
    }
    _validateEnum(value, 'decoderPreference', DecoderPreference.values);
    _validateEnum(value, 'mpvDecoderPreference', DecoderPreference.values);
    _validateEnum(value, 'exoVideoDecoderPreference', DecoderPreference.values);
    _validateEnum(value, 'exoAudioDecoderPreference', DecoderPreference.values);
    _validateEnum(value, 'bufferTimeLimit', BufferTimeLimit.values);
    _validateEnum(value, 'bufferByteLimit', BufferByteLimit.values);
    _validateEnum(value, 'mpvBufferTimeLimit', BufferTimeLimit.values);
    _validateEnum(value, 'mpvBufferByteLimit', BufferByteLimit.values);
    _validateEnum(value, 'exoBufferTimeLimit', BufferTimeLimit.values);
    _validateEnum(value, 'exoBufferByteLimit', BufferByteLimit.values);
    _validateEnum(value, 'audioOutputMode', AudioOutputMode.values);
    _validateEnum(value, 'musicReplayGainMode', MusicReplayGainMode.values);
    if (value.containsKey('musicSoundPreferences') &&
        MusicSoundPreferences.fromJson(value['musicSoundPreferences']) ==
            null) {
      _invalidBackupValue('musicSoundPreferences');
    }
    _validateBool(value, 'musicCacheEnabled');
    _validateEnum(value, 'musicCacheSize', MusicCacheSize.values);
    _validateDoubleRange(value, 'danmakuOpacity', 0, 1);
    _validateBool(value, 'danmakuBold');
    _validateAllowedDouble(
      value,
      'danmakuStrokeWidth',
      AppPreferences._danmakuStrokeWidthValues,
    );
    _validateAllowedDouble(
      value,
      'danmakuShadow',
      AppPreferences._danmakuShadowValues,
    );
    _validateBool(value, 'danmakuOnBlackBars');
    _validateDoubleRange(value, 'danmakuLineHeight', 1, 2.5);
    _validateBool(value, 'danmakuAvoidOverlap');
    _validateBool(value, 'danmakuMergeDuplicates');
    if (AppPreferences._danmakuFilterRulesFromBackup(
          value['danmakuFilterRules'],
        ) ==
        null) {
      _invalidBackupValue('danmakuFilterRules');
    }
    _validateIntRange(
      value,
      'danmakuTimeOffsetMilliseconds',
      AppPreferences._danmakuTimeOffsetMinimum,
      AppPreferences._danmakuTimeOffsetMaximum,
    );
    if (_mediaDisplayPreferencesFromBackup(value['mediaDisplayPreferences']) ==
        null) {
      _invalidBackupValue('mediaDisplayPreferences');
    }
    if (value.containsKey('danmakuMatchMemories') &&
        _danmakuMatchMemoriesFromBackup(value['danmakuMatchMemories']) == null) {
      _invalidBackupValue('danmakuMatchMemories');
    }
    if (value.containsKey('danmakuSeasonOffsets') &&
        _danmakuSeasonOffsetsFromBackup(value['danmakuSeasonOffsets']) == null) {
      _invalidBackupValue('danmakuSeasonOffsets');
    }
    if (value.containsKey('playbackSelectionPreferences') &&
        _playbackSelectionPreferencesFromBackup(
              value['playbackSelectionPreferences'],
            ) ==
            null) {
      _invalidBackupValue('playbackSelectionPreferences');
    }
  }
}
