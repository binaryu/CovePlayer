part of 'app_preferences.dart';

extension AppPreferencesRestore on AppPreferences {
  Future<void> _restoreImpl(int revisionAtStart) async {
    _hasRestoreFailure = false;
    final values = <String, String?>{};
    final failedKeys = <String>[];
    const keys = <String>[
      AppPreferences._themeModeKey,
      AppPreferences._materialDynamicColorEnabledKey,
      AppPreferences._amoledDarkModeKey,
      AppPreferences._fontScaleKey,
      AppPreferences._posterSizeKey,
      AppPreferences._listDensityKey,
      AppPreferences._imageQualityKey,
      AppPreferences._playerEngineKey,
      AppPreferences._autoPlayNextKey,
      AppPreferences._rememberVideoSourceKey,
      AppPreferences._rememberVideoQualityKey,
      AppPreferences._rememberAudioTrackKey,
      AppPreferences._rememberSubtitleTrackKey,
      AppPreferences._calendarPastDaysKey,
      AppPreferences._calendarFutureDaysKey,
      AppPreferences._calendarHiddenShowsKey,
      AppPreferences._calendarHideWatchedKey,
      AppPreferences._calendarBangumiEnabledKey,
      AppPreferences._calendarPublicTraktUsernameKey,
      AppPreferences._calendarServerSourcesKey,
      AppPreferences._backgroundPlaybackBehaviorKey,
      AppPreferences._autoPictureInPictureKey,
      AppPreferences._mediaSessionEnabledKey,
      AppPreferences._exoPreloadNextEpisodeKey,
      AppPreferences._exoStreamingCacheSizeKey,
      AppPreferences._exoClearCacheAfterPlaybackKey,
      AppPreferences._introSkipPolicyKey,
      AppPreferences._outroSkipPolicyKey,
      AppPreferences._defaultSpeedKey,
      AppPreferences._longPressSpeedEnabledKey,
      AppPreferences._longPressSpeedKey,
      AppPreferences._defaultResizeModeKey,
      AppPreferences._seekStepSecondsKey,
      AppPreferences._seekModeKey,
      AppPreferences._controlOverlayDurationSecondsKey,
      AppPreferences._playerUiPreferencesKey,
      AppPreferences._anime4kModeKey,
      AppPreferences._mpvCustomConfigurationKey,
      AppPreferences._mpvGpuNextEnabledKey,
      AppPreferences._mpvFastDecodeEnabledKey,
      AppPreferences._mpvDolbyVisionFixEnabledKey,
      AppPreferences._mpvStretchImageSubtitlesEnabledKey,
      AppPreferences._audioLanguageKey,
      AppPreferences._subtitleLanguageKey,
      AppPreferences._subtitleChineseConversionKey,
      AppPreferences._subtitleScaleKey,
      AppPreferences._secondarySubtitleScaleKey,
      AppPreferences._secondarySubtitleLanguageKey,
      AppPreferences._secondarySubtitlePositionKey,
      AppPreferences._primaryAssOverrideKey,
      AppPreferences._secondaryAssOverrideKey,
      AppPreferences._subtitleBottomPaddingKey,
      AppPreferences._subtitleTopPaddingKey,
      AppPreferences._subtitleBackgroundColorKey,
      AppPreferences._subtitleBackgroundOpacityKey,
      AppPreferences._wifiMaxBitrateMbpsKey,
      AppPreferences._mobileMaxBitrateMbpsKey,
      AppPreferences._bufferPresetKey,
      AppPreferences._mpvBufferPresetKey,
      AppPreferences._exoBufferPresetKey,
      AppPreferences._exoStartupBufferSecondsKey,
      AppPreferences._exoHlsPrefetchEnabledKey,
      AppPreferences._accentColorKey,
      AppPreferences._accentColorsKey,
      AppPreferences._navigationModeKey,
      AppPreferences._bottomNavigationStyleKey,
      AppPreferences._motionPreferenceKey,
      AppPreferences._imageCacheLimitKey,
      AppPreferences._imageCacheExpiryKey,
      AppPreferences._mediaDataCacheEnabledKey,
      AppPreferences._mediaDataCacheExpiryKey,
      AppPreferences._showDetailArtworkKey,
      AppPreferences._searchHistoryEnabledKey,
      AppPreferences._aggregateMaxRowsKey,
      AppPreferences._showSearchTechnicalTagsKey,
      AppPreferences._networkProxyRoutesKey,
      AppPreferences._tmdbUserTokenKey,
      AppPreferences._tmdbApiBaseUrlKey,
      AppPreferences._tmdbImageBaseUrlKey,
      AppPreferences._tmdbLanguageKey,
      AppPreferences._aiSubtitleApiBaseUrlKey,
      AppPreferences._aiSubtitleApiKeyKey,
      AppPreferences._aiSubtitleModelKey,
      AppPreferences._aiSubtitleTargetLanguageKey,
      AppPreferences._aiSubtitleBilingualKey,
      AppPreferences._aiSubtitleBatchSizeKey,
      AppPreferences._aiSubtitleCustomPromptKey,
      AppPreferences._aiSubtitleUsedTokensKey,
      AppPreferences._skipAiSubtitleCostWarningKey,
      AppPreferences._aiSpeechApiBaseUrlKey,
      AppPreferences._aiSpeechApiKeyKey,
      AppPreferences._aiSpeechModelKey,
      AppPreferences._aiSpeechLanguageKey,
      AppPreferences._aiSpeechTranslateAfterRecognitionKey,
      AppPreferences._appLocaleKey,
      AppPreferences._offlineDownloadNetworkPolicyKey,
      AppPreferences._offlineDownloadStorageReserveKey,
      AppPreferences._pageTransitionKey,
      AppPreferences._serverListSortKey,
      AppPreferences._serverListLayoutKey,
      AppPreferences._showServerUserNamesKey,
      AppPreferences._showServerLastOpenedKey,
      AppPreferences._showPrivateServersKey,
      AppPreferences._showServerStatisticsKey,
      AppPreferences._showResourceSearchKey,
      AppPreferences._hideResourceFolderFilterKey,
      AppPreferences._paletteStyleKey,
      AppPreferences._colorSpecKey,
      AppPreferences._danmakuEnabledKey,
      AppPreferences._danmakuFontSizeKey,
      AppPreferences._danmakuAreaKey,
      AppPreferences._danmakuVerticalPositionKey,
      AppPreferences._danmakuDurationKey,
      AppPreferences._danmakuShowTopKey,
      AppPreferences._danmakuShowBottomKey,
      AppPreferences._danmakuShowScrollKey,
      AppPreferences._danmakuMaxRowsKey,
      AppPreferences._danmakuScrollMaxRowsKey,
      AppPreferences._danmakuTopMaxRowsKey,
      AppPreferences._danmakuBottomMaxRowsKey,
      AppPreferences._danmakuHeatmapEnabledKey,
      AppPreferences._danmakuConvertToSimplifiedKey,
      AppPreferences._danmakuMatchPolicyKey,
      AppPreferences._danmuApiEndpointsKey,
      AppPreferences._defaultOrientationKey,
      AppPreferences._centerDoubleTapEnabledKey,
      AppPreferences._sideDoubleTapSeekEnabledKey,
      AppPreferences._horizontalSeekGestureEnabledKey,
      AppPreferences._brightnessGestureEnabledKey,
      AppPreferences._volumeGestureEnabledKey,
      AppPreferences._decoderPreferenceKey,
      AppPreferences._bufferTimeLimitKey,
      AppPreferences._bufferByteLimitKey,
      AppPreferences._mpvDecoderPreferenceKey,
      AppPreferences._exoVideoDecoderPreferenceKey,
      AppPreferences._exoAudioDecoderPreferenceKey,
      AppPreferences._mpvBufferTimeLimitKey,
      AppPreferences._mpvBufferByteLimitKey,
      AppPreferences._exoBufferTimeLimitKey,
      AppPreferences._exoBufferByteLimitKey,
      AppPreferences._audioOutputModeKey,
      AppPreferences._musicReplayGainModeKey,
      AppPreferences._musicSoundPreferencesKey,
      AppPreferences._musicCacheEnabledKey,
      AppPreferences._musicCacheSizeKey,
      AppPreferences._danmakuOpacityKey,
      AppPreferences._danmakuBoldKey,
      AppPreferences._danmakuStrokeWidthKey,
      AppPreferences._danmakuShadowKey,
      AppPreferences._danmakuOnBlackBarsKey,
      AppPreferences._danmakuLineHeightKey,
      AppPreferences._danmakuAvoidOverlapKey,
      AppPreferences._danmakuMergeDuplicatesKey,
      AppPreferences._danmakuTimeOffsetKey,
      AppPreferences._mediaDisplayPreferencesKey,
      AppPreferences._danmakuMatchMemoriesKey,
      AppPreferences._danmakuSeasonOffsetsKey,
      AppPreferences._playbackVersionPreferenceKey,
      AppPreferences._livePlaybackPreferenceKey,
      AppPreferences._subtitleDelayKey,
      AppPreferences._updateChannelKey,
      AppPreferences._checkForUpdatesOnStartupKey,
      _ignoreInvalidCertificatesKey,
      AppPreferences._autoHideBottomNavigationKey,
      AppPreferences._showFeaturedCarouselKey,
      AppPreferences._carouselExclusionRulesKey,
      AppPreferences._autoOpenLastLibraryOnStartupKey,
      AppPreferences._cupertinoLandscapeMenuBottomKey,
      AppPreferences._cupertinoGlassStyleKey,
      AppPreferences._cupertinoGlassIntensityKey,
      AppPreferences._cupertinoDetailTransitionKey,
      AppPreferences._cupertinoBottomBarBehaviorKey,
      AppPreferences._cupertinoBackgroundStyleKey,
      AppPreferences._cupertinoFontPathKey,
      AppPreferences._cupertinoFontNameKey,
      AppPreferences._cupertinoLauncherIconKey,
      AppPreferences._impellerEnabledKey,
      AppPreferences._mediaHttp2EnabledKey,
      AppPreferences._playbackSelectionPreferencesKey,
      AppPreferences._subtitleColorKey,
      AppPreferences._subtitleOpacityKey,
      AppPreferences._subtitleOutlineSizeKey,
      AppPreferences._subtitleShadowOffsetKey,
      AppPreferences._subtitleFontPathKey,
      AppPreferences._subtitleFontFamilyKey,
      AppPreferences._subtitleFontFileNameKey,
      AppPreferences._danmakuFilterRulesKey,
      AppPreferences._serverFoldersKey,
      AppPreferences._showPosterRatingsKey,
      AppPreferences._showSeriesEpisodeCountsKey,
      AppPreferences._cupertinoHomePagesKey,
      AppPreferences._cupertinoSourceHomePagesKey,
      AppPreferences._cupertinoHomePageSelectionKey,
    ];
    try {
      final stored = await _storage.readAll();
      for (final key in keys) {
        values[key] = stored[key];
      }
    } on Object {
      // Android stores these values in one private document. A damaged
      // document affects every preference, so report it once and retain the
      // existing default-value recovery behavior.
      failedKeys.addAll(keys);
    }
    if (_changeRevision != revisionAtStart) return;
    _themeMode =
        _themeModeFor(values[AppPreferences._themeModeKey]) ?? ThemeMode.system;
    _materialDynamicColorEnabled =
        values[AppPreferences._materialDynamicColorEnabledKey] != 'false';
    _amoledDarkMode = values[AppPreferences._amoledDarkModeKey] == 'true';
    _fontScale =
        _fontScaleFor(values[AppPreferences._fontScaleKey]) ??
        AppFontScale.standard;
    _posterSize =
        _posterSizeFor(values[AppPreferences._posterSizeKey]) ??
        PosterSize.standard;
    _listDensity =
        _listDensityFor(values[AppPreferences._listDensityKey]) ??
        ListDensity.standard;
    _imageQuality =
        _imageQualityFor(values[AppPreferences._imageQualityKey]) ??
        ImageQuality.standard;
    _networkProxyRoutes = _proxyRoutesFor(
      values[AppPreferences._networkProxyRoutesKey],
    );
    _playerEngine =
        _engineFor(values[AppPreferences._playerEngineKey]) ??
        PlayerEnginePreference.automatic;
    _autoPlayNext = values[AppPreferences._autoPlayNextKey] != 'false';
    _rememberVideoSource =
        values[AppPreferences._rememberVideoSourceKey] != 'false';
    _rememberVideoQuality =
        values[AppPreferences._rememberVideoQualityKey] == 'true';
    _rememberAudioTrack =
        values[AppPreferences._rememberAudioTrackKey] != 'false';
    _rememberSubtitleTrack =
        values[AppPreferences._rememberSubtitleTrackKey] != 'false';
    final pastDays = int.tryParse(
      values[AppPreferences._calendarPastDaysKey] ?? '',
    );
    _calendarPastDays = pastDays != null && pastDays >= 0 && pastDays <= 90
        ? pastDays
        : 14;
    final futureDays = int.tryParse(
      values[AppPreferences._calendarFutureDaysKey] ?? '',
    );
    _calendarFutureDays =
        futureDays != null && futureDays >= 7 && futureDays <= 90
        ? futureDays
        : 60;
    final hiddenShowsRaw = values[AppPreferences._calendarHiddenShowsKey];
    final hiddenShows = hiddenShowsRaw == null
        ? null
        : jsonDecode(hiddenShowsRaw);
    _calendarHiddenShows = hiddenShows is Map
        ? {
            for (final entry in hiddenShows.entries)
              if (int.tryParse('${entry.key}') case final id? when id > 0)
                if (entry.value is String && (entry.value as String).isNotEmpty)
                  id: entry.value as String,
          }
        : {};
    _calendarHideWatched =
        values[AppPreferences._calendarHideWatchedKey] == 'true';
    _calendarBangumiEnabled =
        values[AppPreferences._calendarBangumiEnabledKey] == 'true';
    final publicUsername =
        values[AppPreferences._calendarPublicTraktUsernameKey] ?? '';
    _calendarPublicTraktUsername =
        publicUsername.length <= 64 && !publicUsername.contains('/')
        ? publicUsername
        : '';
    final serverSourcesRaw = values[AppPreferences._calendarServerSourcesKey];
    final serverSources = serverSourcesRaw == null
        ? null
        : jsonDecode(serverSourcesRaw);
    _calendarServerSources = serverSources is List
        ? Set.unmodifiable([
            for (final value in serverSources)
              if (CalendarServerSource.values.any(
                (source) => source.name == value,
              ))
                CalendarServerSource.values.byName(value as String),
          ])
        : const {};
    _backgroundPlaybackBehavior =
        _backgroundPlaybackBehaviorFor(
          values[AppPreferences._backgroundPlaybackBehaviorKey],
        ) ??
        BackgroundPlaybackBehavior.pause;
    _autoPictureInPicture =
        values[AppPreferences._autoPictureInPictureKey] == 'true';
    _mediaSessionEnabled =
        values[AppPreferences._mediaSessionEnabledKey] != 'false';
    _exoPreloadNextEpisode =
        values[AppPreferences._exoPreloadNextEpisodeKey] == 'true';
    _exoStreamingCacheSize =
        _streamingCacheSizeFor(
          values[AppPreferences._exoStreamingCacheSizeKey],
        ) ??
        StreamingCacheSize.off;
    _exoClearCacheAfterPlayback =
        values[AppPreferences._exoClearCacheAfterPlaybackKey] == 'true';
    _introSkipPolicy =
        _segmentSkipPolicyFor(values[AppPreferences._introSkipPolicyKey]) ??
        SegmentSkipPolicy.off;
    _outroSkipPolicy =
        _segmentSkipPolicyFor(values[AppPreferences._outroSkipPolicyKey]) ??
        SegmentSkipPolicy.off;
    final storedDefaultSpeed = double.tryParse(
      values[AppPreferences._defaultSpeedKey] ?? '',
    );
    _defaultSpeed = _defaultSpeedFor(storedDefaultSpeed);
    if (storedDefaultSpeed != null && storedDefaultSpeed != _defaultSpeed) {
      try {
        await _storage.write(
          key: AppPreferences._defaultSpeedKey,
          value: '1.0',
        );
      } on Object {
        failedKeys.add(AppPreferences._defaultSpeedKey);
      }
    }
    _longPressSpeedEnabled =
        values[AppPreferences._longPressSpeedEnabledKey] != 'false';
    _longPressSpeed = _longPressSpeedFor(
      double.tryParse(values[AppPreferences._longPressSpeedKey] ?? ''),
    );
    _defaultResizeMode = values[AppPreferences._defaultResizeModeKey] ?? 'fit';
    _seekStepSeconds =
        int.tryParse(values[AppPreferences._seekStepSecondsKey] ?? '') ?? 10;
    _seekMode =
        _seekModeFor(values[AppPreferences._seekModeKey]) ?? SeekMode.precise;
    _controlOverlayDurationSeconds = _controlOverlayDurationSecondsFor(
      values[AppPreferences._controlOverlayDurationSecondsKey],
    );
    final playerUiJson = values[AppPreferences._playerUiPreferencesKey];
    _playerUiPreferences = playerUiJson == null
        ? const PlayerUiPreferences()
        : PlayerUiPreferences.fromJson(jsonDecode(playerUiJson)) ??
              const PlayerUiPreferences();
    _savedPlayerUiPreferences = _playerUiPreferences;
    _anime4kMode =
        _anime4kModeFor(values[AppPreferences._anime4kModeKey]) ??
        Anime4kMode.off;
    _mpvCustomConfiguration =
        values[AppPreferences._mpvCustomConfigurationKey] ?? '';
    _mpvGpuNextEnabled = values[AppPreferences._mpvGpuNextEnabledKey] == 'true';
    _mpvFastDecodeEnabled =
        values[AppPreferences._mpvFastDecodeEnabledKey] == 'true';
    _mpvDolbyVisionFixEnabled =
        values[AppPreferences._mpvDolbyVisionFixEnabledKey] != 'false';
    _mpvStretchImageSubtitlesEnabled =
        values[AppPreferences._mpvStretchImageSubtitlesEnabledKey] == 'true';
    _audioLanguage =
        _trackLanguageFor(values[AppPreferences._audioLanguageKey]) ??
        TrackLanguagePreference.system;
    _subtitleLanguage =
        _trackLanguageFor(values[AppPreferences._subtitleLanguageKey]) ??
        TrackLanguagePreference.system;
    _subtitleChineseConversion = SubtitleChineseConversionPreference.values
            .where((entry) =>
                entry.name == values[AppPreferences._subtitleChineseConversionKey])
            .firstOrNull ??
        SubtitleChineseConversionPreference.off;
    _savedSubtitleChineseConversion = _subtitleChineseConversion;
    _subtitleScale = _subtitleScaleFor(
      values[AppPreferences._subtitleScaleKey],
    );
    _secondarySubtitleScale = _subtitleScaleFor(
      values[AppPreferences._secondarySubtitleScaleKey],
    );
    _secondarySubtitleLanguage =
        _trackLanguageFor(
          values[AppPreferences._secondarySubtitleLanguageKey],
        ) ??
        TrackLanguagePreference.system;
    final secondaryPosition = int.tryParse(
      values[AppPreferences._secondarySubtitlePositionKey] ?? '',
    );
    _secondarySubtitlePosition =
        secondaryPosition != null &&
            secondaryPosition >= 0 &&
            secondaryPosition <= 150
        ? secondaryPosition
        : 0;
    _primaryAssOverride =
        SubtitleAssOverride.values
            .where(
              (value) =>
                  value.name == values[AppPreferences._primaryAssOverrideKey],
            )
            .firstOrNull ??
        SubtitleAssOverride.no;
    _secondaryAssOverride =
        SubtitleAssOverride.values
            .where(
              (value) =>
                  value.name == values[AppPreferences._secondaryAssOverrideKey],
            )
            .firstOrNull ??
        SubtitleAssOverride.strip;
    _subtitleBottomPadding = _subtitleBottomPaddingFor(
      values[AppPreferences._subtitleBottomPaddingKey],
    );
    final topPadding = double.tryParse(
      values[AppPreferences._subtitleTopPaddingKey] ?? '',
    );
    _subtitleTopPadding =
        topPadding != null && topPadding >= 0 && topPadding <= .3
        ? topPadding
        : .05;
    _subtitleBackgroundColor = _subtitleColorFor(
      values[AppPreferences._subtitleBackgroundColorKey],
    );
    if (values[AppPreferences._subtitleBackgroundColorKey] == null) {
      _subtitleBackgroundColor = 0xFF000000;
    }
    final backgroundOpacity = double.tryParse(
      values[AppPreferences._subtitleBackgroundOpacityKey] ?? '',
    );
    _subtitleBackgroundOpacity =
        backgroundOpacity != null &&
            backgroundOpacity >= 0 &&
            backgroundOpacity <= 1
        ? backgroundOpacity
        : 0;
    _wifiMaxBitrateMbps = _maxBitrateMbpsFor(
      values[AppPreferences._wifiMaxBitrateMbpsKey],
      fallback: 120,
    );
    _mobileMaxBitrateMbps = _maxBitrateMbpsFor(
      values[AppPreferences._mobileMaxBitrateMbpsKey],
      fallback: 12,
    );
    _bufferPreset =
        _bufferPresetFor(values[AppPreferences._bufferPresetKey]) ??
        BufferPreset.balanced;
    _mpvBufferPreset =
        _bufferPresetFor(values[AppPreferences._mpvBufferPresetKey]) ??
        _bufferPreset;
    _exoBufferPreset =
        _bufferPresetFor(values[AppPreferences._exoBufferPresetKey]) ??
        _bufferPreset;
    final exoStartupBufferSeconds = int.tryParse(
      values[AppPreferences._exoStartupBufferSecondsKey] ?? '',
    );
    _exoStartupBufferSeconds =
        AppPreferences._exoStartupBufferSecondsValues.contains(
          exoStartupBufferSeconds,
        )
        ? exoStartupBufferSeconds!
        : 0;
    _exoHlsPrefetchEnabled =
        values[AppPreferences._exoHlsPrefetchEnabledKey] == 'true';
    final restoredAccentColors =
        AppPreferences._accentColorsFor(
          values[AppPreferences._accentColorsKey],
        ) ??
        List<int>.of(AppPreferences.defaultAccentColors);
    final restoredAccentColor = AppPreferences._accentColorFor(
      values[AppPreferences._accentColorKey],
    );
    if (restoredAccentColor != null &&
        !restoredAccentColors.contains(restoredAccentColor)) {
      restoredAccentColors.add(restoredAccentColor);
    }
    _accentColor = restoredAccentColor;
    _accentColors = restoredAccentColors;
    _navigationMode =
        _navigationModeFor(values[AppPreferences._navigationModeKey]) ??
        AppNavigationMode.automatic;
    _bottomNavigationStyle =
        _bottomNavigationStyleFor(
          values[AppPreferences._bottomNavigationStyleKey],
        ) ??
        AppBottomNavigationStyle.floating;
    _motionPreference =
        _motionPreferenceFor(values[AppPreferences._motionPreferenceKey]) ??
        AppMotionPreference.standard;
    _imageCacheLimit =
        _imageCacheLimitFor(values[AppPreferences._imageCacheLimitKey]) ??
        ImageCacheLimit.mb512;
    _imageCacheExpiry =
        _cacheExpiryFor(values[AppPreferences._imageCacheExpiryKey]) ??
        CacheExpiry.days30;
    _mediaDataCacheEnabled =
        values[AppPreferences._mediaDataCacheEnabledKey] != 'false';
    _mediaDataCacheExpiry =
        _cacheExpiryFor(values[AppPreferences._mediaDataCacheExpiryKey]) ??
        CacheExpiry.days30;
    _showDetailArtwork =
        values[AppPreferences._showDetailArtworkKey] != 'false';
    _searchHistoryEnabled =
        values[AppPreferences._searchHistoryEnabledKey] != 'false';
    _aggregateMaxRows = _aggregateMaxRowsFor(
      values[AppPreferences._aggregateMaxRowsKey],
    );
    _showSearchTechnicalTags =
        values[AppPreferences._showSearchTechnicalTagsKey] == 'true';
    _appLocalePreference =
        _appLocaleFor(values[AppPreferences._appLocaleKey]) ??
        AppLocalePreference.system;
    _offlineDownloadNetworkPolicy =
        _offlineDownloadNetworkPolicyFor(
          values[AppPreferences._offlineDownloadNetworkPolicyKey],
        ) ??
        OfflineDownloadNetworkPolicy.wifiOnly;
    _offlineDownloadStorageReserve =
        _offlineDownloadStorageReserveFor(
          values[AppPreferences._offlineDownloadStorageReserveKey],
        ) ??
        OfflineDownloadStorageReserve.mb512;
    _pageTransition =
        _pageTransitionFor(values[AppPreferences._pageTransitionKey]) ??
        AppPageTransition.system;
    _serverListSort =
        _serverListSortFor(values[AppPreferences._serverListSortKey]) ??
        ServerListSort.defaultOrder;
    _serverListLayout =
        _serverListLayoutFor(values[AppPreferences._serverListLayoutKey]) ??
        ServerListLayout.grid;
    _showServerUserNames =
        values[AppPreferences._showServerUserNamesKey] == 'true';
    _showServerLastOpened =
        values[AppPreferences._showServerLastOpenedKey] != 'false';
    _showPrivateServers =
        values[AppPreferences._showPrivateServersKey] != 'false';
    _showServerStatistics =
        values[AppPreferences._showServerStatisticsKey] != 'false';
    _showResourceSearch =
        values[AppPreferences._showResourceSearchKey] != 'false';
    _hideResourceFolderFilter =
        values[AppPreferences._hideResourceFolderFilterKey] != 'false';
    _paletteStyle =
        _paletteStyleFor(values[AppPreferences._paletteStyleKey]) ??
        AppPaletteStyle.tonalSpot;
    _colorSpec =
        _colorSpecFor(values[AppPreferences._colorSpecKey]) ??
        AppColorSpec.spec2021;
    _danmakuEnabled = values[AppPreferences._danmakuEnabledKey] != 'false';
    _danmakuFontSize = _danmakuFontSizeFor(
      values[AppPreferences._danmakuFontSizeKey],
    );
    _danmakuArea = _danmakuAreaFor(values[AppPreferences._danmakuAreaKey]);
    final verticalPosition = double.tryParse(
      values[AppPreferences._danmakuVerticalPositionKey] ?? '',
    );
    _danmakuVerticalPosition =
        verticalPosition != null &&
            verticalPosition.isFinite &&
            verticalPosition >= 0 &&
            verticalPosition <= .2
        ? verticalPosition
        : 0;
    _danmakuDuration = _danmakuDurationFor(
      values[AppPreferences._danmakuDurationKey],
    );
    _danmakuShowTop = values[AppPreferences._danmakuShowTopKey] != 'false';
    _danmakuShowBottom =
        values[AppPreferences._danmakuShowBottomKey] != 'false';
    _danmakuShowScroll =
        values[AppPreferences._danmakuShowScrollKey] != 'false';
    _danmakuMaxRows = AppPreferences._danmakuMaxRowsFor(
      values[AppPreferences._danmakuMaxRowsKey],
    );
    _danmakuScrollMaxRows = AppPreferences._danmakuMaxRowsFor(
      values[AppPreferences._danmakuScrollMaxRowsKey] ??
          values[AppPreferences._danmakuMaxRowsKey],
    );
    _danmakuTopMaxRows = AppPreferences._danmakuMaxRowsFor(
      values[AppPreferences._danmakuTopMaxRowsKey] ??
          values[AppPreferences._danmakuMaxRowsKey],
    );
    _danmakuBottomMaxRows = AppPreferences._danmakuMaxRowsFor(
      values[AppPreferences._danmakuBottomMaxRowsKey] ??
          values[AppPreferences._danmakuMaxRowsKey],
    );
    _danmakuHeatmapEnabled =
        values[AppPreferences._danmakuHeatmapEnabledKey] == 'true';
    _danmakuConvertToSimplified =
        values[AppPreferences._danmakuConvertToSimplifiedKey] == 'true';
    _danmakuMatchPolicy = AppPreferences._danmakuMatchPolicyFor(
      values[AppPreferences._danmakuMatchPolicyKey],
    );
    _danmuApiEndpoints = _danmuApiEndpointsFor(values[AppPreferences._danmuApiEndpointsKey]);
    _defaultOrientation =
        _playerDefaultOrientationFor(
          values[AppPreferences._defaultOrientationKey],
        ) ??
        PlayerDefaultOrientation.sensorLandscape;
    _centerDoubleTapEnabled =
        values[AppPreferences._centerDoubleTapEnabledKey] != 'false';
    _sideDoubleTapSeekEnabled =
        values[AppPreferences._sideDoubleTapSeekEnabledKey] != 'false';
    _horizontalSeekGestureEnabled =
        values[AppPreferences._horizontalSeekGestureEnabledKey] != 'false';
    _brightnessGestureEnabled =
        values[AppPreferences._brightnessGestureEnabledKey] != 'false';
    _volumeGestureEnabled =
        values[AppPreferences._volumeGestureEnabledKey] != 'false';
    _decoderPreference =
        _decoderPreferenceFor(values[AppPreferences._decoderPreferenceKey]) ??
        DecoderPreference.automatic;
    _mpvDecoderPreference =
        _decoderPreferenceFor(
          values[AppPreferences._mpvDecoderPreferenceKey],
        ) ??
        _decoderPreference;
    _exoVideoDecoderPreference =
        _decoderPreferenceFor(
          values[AppPreferences._exoVideoDecoderPreferenceKey],
        ) ??
        _decoderPreference;
    _exoAudioDecoderPreference =
        _decoderPreferenceFor(
          values[AppPreferences._exoAudioDecoderPreferenceKey],
        ) ??
        _decoderPreference;
    _exoLibassEnabled = values[AppPreferences._exoLibassEnabledKey] != 'false';
    _bufferTimeLimit =
        _bufferTimeLimitFor(values[AppPreferences._bufferTimeLimitKey]) ??
        BufferTimeLimit.seconds60;
    _bufferByteLimit =
        _bufferByteLimitFor(values[AppPreferences._bufferByteLimitKey]) ??
        BufferByteLimit.mib64;
    _mpvBufferTimeLimit =
        _bufferTimeLimitFor(values[AppPreferences._mpvBufferTimeLimitKey]) ??
        _bufferTimeLimit;
    _mpvBufferByteLimit =
        _bufferByteLimitFor(values[AppPreferences._mpvBufferByteLimitKey]) ??
        _bufferByteLimit;
    _exoBufferTimeLimit =
        _bufferTimeLimitFor(values[AppPreferences._exoBufferTimeLimitKey]) ??
        _bufferTimeLimit;
    _exoBufferByteLimit =
        _bufferByteLimitFor(values[AppPreferences._exoBufferByteLimitKey]) ??
        _bufferByteLimit;
    _audioOutputMode =
        _audioOutputModeFor(values[AppPreferences._audioOutputModeKey]) ??
        AudioOutputMode.automatic;
    _musicReplayGainMode =
        AppPreferences._enumFor(
          values[AppPreferences._musicReplayGainModeKey],
          MusicReplayGainMode.values,
        ) ??
        MusicReplayGainMode.off;
    final soundJson = values[AppPreferences._musicSoundPreferencesKey];
    _musicSoundPreferences = soundJson == null
        ? const MusicSoundPreferences()
        : MusicSoundPreferences.fromJson(jsonDecode(soundJson)) ??
              const MusicSoundPreferences();
    _musicCacheEnabled = values[AppPreferences._musicCacheEnabledKey] == 'true';
    _musicCacheSize =
        AppPreferences._enumFor(
          values[AppPreferences._musicCacheSizeKey],
          MusicCacheSize.values,
        ) ??
        MusicCacheSize.mb512;
    _danmakuOpacity = AppPreferences._danmakuOpacityFor(
      values[AppPreferences._danmakuOpacityKey],
    );
    _danmakuBold = values[AppPreferences._danmakuBoldKey] == 'true';
    _danmakuStrokeWidth =
        AppPreferences._danmakuStrokeWidthValues.contains(
          double.tryParse(values[AppPreferences._danmakuStrokeWidthKey] ?? ''),
        )
        ? double.parse(values[AppPreferences._danmakuStrokeWidthKey]!)
        : 1.5;
    _danmakuShadow =
        AppPreferences._danmakuShadowValues.contains(
          double.tryParse(values[AppPreferences._danmakuShadowKey] ?? ''),
        )
        ? double.parse(values[AppPreferences._danmakuShadowKey]!)
        : 0;
    _danmakuOnBlackBars =
        values[AppPreferences._danmakuOnBlackBarsKey] != 'false';
    _danmakuLineHeight =
        AppPreferences._validDanmakuLineHeight(
          double.tryParse(values[AppPreferences._danmakuLineHeightKey] ?? ''),
        )
        ? double.parse(values[AppPreferences._danmakuLineHeightKey]!)
        : 1.6;
    _danmakuAvoidOverlap =
        values[AppPreferences._danmakuAvoidOverlapKey] != 'false';
    _danmakuMergeDuplicates =
        values[AppPreferences._danmakuMergeDuplicatesKey] == 'true';
    _danmakuTimeOffsetMilliseconds = AppPreferences._danmakuTimeOffsetFor(
      values[AppPreferences._danmakuTimeOffsetKey],
    );
    _mediaDisplayPreferences = _mediaDisplayPreferencesFor(
      values[AppPreferences._mediaDisplayPreferencesKey],
    );
    _savedMediaDisplayPreferences = _mediaDisplayPreferences;
    _danmakuMatchMemories = _danmakuMatchMemoriesFor(
      values[AppPreferences._danmakuMatchMemoriesKey],
    );
    final seasonState = _danmakuSeasonStateFor(
      values[AppPreferences._danmakuSeasonOffsetsKey],
    );
    _danmakuSeasonOffsets = seasonState.rules;
    _danmakuSeasonCacheRevision = seasonState.revision;
    _playbackVersionPreference = _playbackVersionPreferenceFor(
      values[AppPreferences._playbackVersionPreferenceKey],
    );
    _livePlaybackPreference = AppPreferences._livePlaybackPreferenceFor(
      values[AppPreferences._livePlaybackPreferenceKey],
    );
    _subtitleDelayMilliseconds = _subtitleDelayFor(
      values[AppPreferences._subtitleDelayKey],
    );
    _updateChannel = UpdateChannel.values.firstWhere(
      (channel) => channel.name == values[AppPreferences._updateChannelKey],
      orElse: () => UpdateChannel.stable,
    );
    _checkForUpdatesOnStartup =
        values[AppPreferences._checkForUpdatesOnStartupKey] == 'true';
    _ignoreInvalidCertificates =
        values[_ignoreInvalidCertificatesKey] == 'true';
    _autoHideBottomNavigation =
        values[AppPreferences._autoHideBottomNavigationKey] != 'false';
    _showFeaturedCarousel =
        values[AppPreferences._showFeaturedCarouselKey] != 'false';
    _carouselExclusionRules =
        values[AppPreferences._carouselExclusionRulesKey] ?? '';
    _autoOpenLastLibraryOnStartup =
        values[AppPreferences._autoOpenLastLibraryOnStartupKey] == 'true';
    _cupertinoLandscapeMenuBottom =
        values[AppPreferences._cupertinoLandscapeMenuBottomKey] == 'true';
    _hasCupertinoGlassStylePreference =
        values[AppPreferences._cupertinoGlassStyleKey] != null;
    _cupertinoGlassStyle =
        CupertinoGlassStyle.values
            .where(
              (style) =>
                  style.name == values[AppPreferences._cupertinoGlassStyleKey],
            )
            .firstOrNull ??
        CupertinoGlassStyle.liquid;
    _cupertinoGlassIntensity =
        CupertinoGlassIntensity.values
            .where(
              (intensity) =>
                  intensity.name ==
                  values[AppPreferences._cupertinoGlassIntensityKey],
            )
            .firstOrNull ??
        CupertinoGlassIntensity.standard;
    _cupertinoDetailTransition =
        CupertinoDetailTransition.values
            .where(
              (style) =>
                  style.name ==
                  values[AppPreferences._cupertinoDetailTransitionKey],
            )
            .firstOrNull ??
        CupertinoDetailTransition.standard;
    _cupertinoBottomBarBehavior =
        CupertinoBottomBarBehavior.values
            .where(
              (style) =>
                  style.name ==
                  values[AppPreferences._cupertinoBottomBarBehaviorKey],
            )
            .firstOrNull ??
        CupertinoBottomBarBehavior.collapse;
    _cupertinoBackgroundStyle =
        CupertinoBackgroundStyle.values
            .where(
              (style) =>
                  style.name ==
                  values[AppPreferences._cupertinoBackgroundStyleKey],
            )
            .firstOrNull ??
        CupertinoBackgroundStyle.defaultColor;
    _cupertinoFontPath = values[AppPreferences._cupertinoFontPathKey] ?? '';
    _cupertinoFontName = values[AppPreferences._cupertinoFontNameKey] ?? '';
    _cupertinoLauncherIcon =
        values[AppPreferences._cupertinoLauncherIconKey] ?? 'default';
    _impellerEnabled = values[AppPreferences._impellerEnabledKey] != 'false';
    _mediaHttp2Enabled = values[AppPreferences._mediaHttp2EnabledKey] == 'true';
    _playbackSelectionPreferences = _playbackSelectionPreferencesFor(
      values[AppPreferences._playbackSelectionPreferencesKey],
    );
    _tmdbUserToken = values[AppPreferences._tmdbUserTokenKey] ?? '';
    _tmdbApiBaseUrl =
        values[AppPreferences._tmdbApiBaseUrlKey] ??
        'https://api.themoviedb.org';
    _tmdbImageBaseUrl =
        values[AppPreferences._tmdbImageBaseUrlKey] ??
        'https://image.tmdb.org/t/p';
    _tmdbLanguage = values[AppPreferences._tmdbLanguageKey] ?? '';
    _aiSubtitleApiBaseUrl =
        values[AppPreferences._aiSubtitleApiBaseUrlKey] ??
        'https://api.deepseek.com/v1';
    _aiSubtitleApiKey = values[AppPreferences._aiSubtitleApiKeyKey] ?? '';
    _aiSubtitleModel =
        values[AppPreferences._aiSubtitleModelKey] ?? 'deepseek-chat';
    _aiSubtitleTargetLanguage =
        values[AppPreferences._aiSubtitleTargetLanguageKey] ?? '简体中文';
    _aiSubtitleBilingual =
        values[AppPreferences._aiSubtitleBilingualKey] != 'false';
    final restoredBatchSize = int.tryParse(
      values[AppPreferences._aiSubtitleBatchSizeKey] ?? '',
    );
    _aiSubtitleBatchSize =
        restoredBatchSize != null &&
            const {10, 20, 30, 40}.contains(restoredBatchSize)
        ? restoredBatchSize
        : 20;
    _aiSubtitleCustomPrompt =
        values[AppPreferences._aiSubtitleCustomPromptKey] ?? '';
    final usedTokens = int.tryParse(
      values[AppPreferences._aiSubtitleUsedTokensKey] ?? '',
    );
    _aiSubtitleUsedTokens = usedTokens != null && usedTokens >= 0
        ? usedTokens
        : 0;
    _skipAiSubtitleCostWarning =
        values[AppPreferences._skipAiSubtitleCostWarningKey] == 'true';
    _aiSpeechApiBaseUrl = values[AppPreferences._aiSpeechApiBaseUrlKey] ?? '';
    _aiSpeechApiKey = values[AppPreferences._aiSpeechApiKeyKey] ?? '';
    _aiSpeechModel = values[AppPreferences._aiSpeechModelKey] ?? '';
    _aiSpeechLanguage = values[AppPreferences._aiSpeechLanguageKey] ?? '';
    _aiSpeechTranslateAfterRecognition =
        values[AppPreferences._aiSpeechTranslateAfterRecognitionKey] == 'true';
    _subtitleColor = _subtitleColorFor(
      values[AppPreferences._subtitleColorKey],
    );
    _subtitleOpacity = _subtitleOpacityFor(
      values[AppPreferences._subtitleOpacityKey],
    );
    _subtitleOutlineSize = _subtitleOutlineSizeFor(
      values[AppPreferences._subtitleOutlineSizeKey],
    );
    _subtitleShadowOffset = _subtitleShadowOffsetFor(
      values[AppPreferences._subtitleShadowOffsetKey],
    );
    _subtitleFontPath = values[AppPreferences._subtitleFontPathKey];
    _subtitleFontFamily = values[AppPreferences._subtitleFontFamilyKey];
    _subtitleFontFileName = values[AppPreferences._subtitleFontFileNameKey];
    _danmakuFilterRules = AppPreferences._danmakuFilterRulesFor(
      values[AppPreferences._danmakuFilterRulesKey],
    );
    _serverFolders = _serverFoldersFor(
      values[AppPreferences._serverFoldersKey],
    );
    _showPosterRatings =
        values[AppPreferences._showPosterRatingsKey] != 'false';
    _showSeriesEpisodeCounts =
        values[AppPreferences._showSeriesEpisodeCountsKey] != 'false';
    _cupertinoHomePages = _cupertinoHomePagesFor(
      values[AppPreferences._cupertinoHomePagesKey],
    );
    _cupertinoSourceHomePages = _cupertinoSourceHomePagesFor(
      values[AppPreferences._cupertinoSourceHomePagesKey],
    );
    _cupertinoHomePageSelection = _cupertinoHomePageSelectionFor(
      values[AppPreferences._cupertinoHomePageSelectionKey],
    );
    await Future.wait([trakt.load(), simkl.load()]);
    _reportRestoreFailures(failedKeys);
    notifyListeners();
  }

  void _reportRestoreFailures(List<String> failedKeys) {
    if (failedKeys.isEmpty) return;
    _hasRestoreFailure = true;
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.app,
      event: 'preferences_restore_degraded',
      fields: {
        'failed_count': failedKeys.length,
        'first_key': failedKeys.first,
      },
    );
  }
}
