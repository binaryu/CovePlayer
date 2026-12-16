part of 'app_preferences.dart';

extension AppPreferencesValidation on AppPreferences {
  void _validateEnum<T extends Enum>(
    Map<String, dynamic> value,
    String key,
    Iterable<T> options,
  ) {
    final raw = value[key];
    if (raw == null) return;
    if (raw is! String || !options.any((option) => option.name == raw)) {
      _invalidBackupValue(key);
    }
  }

  void _validateAccentColor(Map<String, dynamic> value) {
    if (!value.containsKey('accentColor')) return;
    final raw = value['accentColor'];
    if (raw != null && (raw is! int || !AppPreferences._isAccentArgb(raw))) {
      _invalidBackupValue('accentColor');
    }
  }

  void _validateAccentColors(Map<String, dynamic> value) {
    if (!value.containsKey('accentColors')) return;
    if (AppPreferences._accentColorsFromBackup(value['accentColors']) == null) {
      _invalidBackupValue('accentColors');
    }
  }

  void _validateAnime4kMode(Map<String, dynamic> value) {
    final raw = value['anime4kMode'];
    if (raw == null) return;
    if (raw is! String || _anime4kModeFor(raw) == null) {
      _invalidBackupValue('anime4kMode');
    }
  }

  void _validateBool(Map<String, dynamic> value, String key) {
    final raw = value[key];
    if (raw != null && raw is! bool) _invalidBackupValue(key);
  }

  void _validateString(Map<String, dynamic> value, String key) {
    final raw = value[key];
    if (raw != null && raw is! String) _invalidBackupValue(key);
  }

  void _validateInt(Map<String, dynamic> value, String key) {
    final raw = value[key];
    if (raw != null && raw is! int) _invalidBackupValue(key);
  }

  void _validateAllowedInt(
    Map<String, dynamic> value,
    String key,
    Set<int> allowedValues,
  ) {
    final raw = value[key];
    if (raw == null) return;
    if (raw is! int || !allowedValues.contains(raw)) {
      _invalidBackupValue(key);
    }
  }

  void _validateAllowedDouble(
    Map<String, dynamic> value,
    String key,
    Set<double> allowedValues,
  ) {
    final raw = value[key];
    if (raw == null) return;
    if (raw is! num || !allowedValues.contains(raw.toDouble())) {
      _invalidBackupValue(key);
    }
  }

  void _validateDoubleRange(
    Map<String, dynamic> value,
    String key,
    double minimum,
    double maximum,
  ) {
    final raw = value[key];
    if (raw == null) return;
    final number = raw is num ? raw.toDouble() : double.nan;
    if (!number.isFinite || number < minimum || number > maximum) {
      _invalidBackupValue(key);
    }
  }

  void _validateIntRange(
    Map<String, dynamic> value,
    String key,
    int minimum,
    int maximum,
  ) {
    final raw = value[key];
    if (raw == null) return;
    if (raw is! int || raw < minimum || raw > maximum) {
      _invalidBackupValue(key);
    }
  }

  Never _invalidBackupValue(String key) =>
      throw FormatException('不支持的备份偏好值：$key');

  double _defaultSpeedFor(double? value) =>
      AppPreferences._defaultSpeedValues.contains(value) ? value! : 1;

  double _longPressSpeedFor(double? value) =>
      AppPreferences._longPressSpeedValues.contains(value) ? value! : 2;

  int _controlOverlayDurationSecondsFor(String? value) {
    final seconds = int.tryParse(value ?? '');
    return AppPreferences._controlOverlayDurationSecondsValues.contains(seconds)
        ? seconds!
        : 4;
  }

  int _maxBitrateMbpsFor(String? value, {required int fallback}) {
    final bitrate = int.tryParse(value ?? '');
    return AppPreferences._maxBitrateMbpsValues.contains(bitrate)
        ? bitrate!
        : fallback;
  }

  double _subtitleScaleFor(String? value) {
    final scale = double.tryParse(value ?? '');
    return AppPreferences._isSubtitleScale(scale) ? scale! : 1;
  }

  double _subtitleBottomPaddingFor(String? value) {
    final padding = double.tryParse(value ?? '');
    return AppPreferences._isSubtitleBottomPadding(padding) ? padding! : .08;
  }

  int _subtitleDelayFor(String? value) {
    final delay = int.tryParse(value ?? '');
    return AppPreferences._isSubtitleDelay(delay) ? delay! : 0;
  }

  int _subtitleColorFor(String? value) {
    final color = int.tryParse(value ?? '');
    return AppPreferences._isSubtitleColor(color) ? color! : 0xFFFFFFFF;
  }

  double _subtitleOpacityFor(String? value) {
    final opacity = double.tryParse(value ?? '');
    return AppPreferences._isSubtitleOpacity(opacity) ? opacity! : 1.0;
  }

  double _subtitleOutlineSizeFor(String? value) {
    final size = double.tryParse(value ?? '');
    return AppPreferences._isSubtitleOutlineSize(size) ? size! : 2.5;
  }

  double _subtitleShadowOffsetFor(String? value) {
    final offset = double.tryParse(value ?? '');
    return AppPreferences._isSubtitleShadowOffset(offset) ? offset! : 1.0;
  }

  double _danmakuFontSizeFor(String? value) {
    final size = double.tryParse(value ?? '');
    return AppPreferences._validDanmakuFontSize(size) ? size! : 18;
  }

  double _danmakuAreaFor(String? value) {
    final area = double.tryParse(value ?? '');
    return AppPreferences._danmakuAreaValues.contains(area) ? area! : .82;
  }

  double _danmakuDurationFor(String? value) {
    final duration = double.tryParse(value ?? '');
    return AppPreferences._validDanmakuDuration(duration) ? duration! : 8;
  }

  List<DanmuApiEndpoint> _danmuApiEndpointsFor(String? value) {
    if (value == null || value.isEmpty) return const [];
    try {
      final decoded = jsonDecode(value);
      return _danmuApiEndpointsFromBackup(decoded) ?? const [];
    } on FormatException {
      return const [];
    }
  }

  List<DanmuApiEndpoint> _withConfiguredDanmuApi(
    List<DanmuApiEndpoint> endpoints,
  ) {
    if (!_config.hasDandanPlayCredentials) return endpoints;
    final configured = DanmuApiEndpoint.tryParse(
      name: '弹弹Play',
      baseUrl: _config.dandanPlayBaseUrl,
      appId: _config.dandanPlayAppId,
      appSecret: _config.dandanPlayAppSecret,
    );
    if (configured == null) return endpoints;
    final filtered = endpoints
        .where((endpoint) => endpoint.baseUrl != configured.baseUrl)
        .toList();
    if (filtered.length >= AppPreferences.maxDanmuApiEndpoints) {
      return endpoints;
    }
    return List<DanmuApiEndpoint>.unmodifiable([configured, ...filtered]);
  }

  List<DanmuApiEndpoint>? _danmuApiEndpointsFromBackup(Object? value) {
    if (value is! List || value.length > AppPreferences.maxDanmuApiEndpoints) {
      return null;
    }
    final endpoints = <DanmuApiEndpoint>[];
    final urls = <String>{};
    for (final item in value) {
      final endpoint = DanmuApiEndpoint.fromJson(item);
      if (endpoint == null || !urls.add(endpoint.baseUrl)) return null;
      endpoints.add(endpoint);
    }
    return List<DanmuApiEndpoint>.unmodifiable(endpoints);
  }

  bool _sameDanmuApiEndpoints(
    List<DanmuApiEndpoint> left,
    List<DanmuApiEndpoint> right,
  ) {
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      final first = left[index];
      final second = right[index];
      if (first.name != second.name ||
          first.baseUrl != second.baseUrl ||
          first.enabled != second.enabled) {
        return false;
      }
    }
    return true;
  }

  ThemeMode? _themeModeFor(String? name) =>
      AppPreferences._enumFor(name, ThemeMode.values);


  AppPaletteStyle? _paletteStyleFor(String? name) =>
      AppPreferences._enumFor(name, AppPaletteStyle.values);

  AppColorSpec? _colorSpecFor(String? name) =>
      AppPreferences._enumFor(name, AppColorSpec.values);

  AppLocalePreference? _appLocaleFor(String? name) =>
      AppPreferences._enumFor(name, AppLocalePreference.values);

  OfflineDownloadNetworkPolicy? _offlineDownloadNetworkPolicyFor(
    String? name,
  ) => AppPreferences._enumFor(name, OfflineDownloadNetworkPolicy.values);

  OfflineDownloadStorageReserve? _offlineDownloadStorageReserveFor(
    String? name,
  ) => AppPreferences._enumFor(name, OfflineDownloadStorageReserve.values);

  AppNavigationMode? _navigationModeFor(String? name) =>
      AppPreferences._enumFor(name, AppNavigationMode.values);

  ServerListSort? _serverListSortFor(String? name) =>
      AppPreferences._enumFor(name, ServerListSort.values);

  ServerListLayout? _serverListLayoutFor(String? name) =>
      AppPreferences._enumFor(name, ServerListLayout.values);

  AppBottomNavigationStyle? _bottomNavigationStyleFor(String? name) =>
      AppPreferences._enumFor(name, AppBottomNavigationStyle.values);

  AppMotionPreference? _motionPreferenceFor(String? name) =>
      AppPreferences._enumFor(name, AppMotionPreference.values);

  AppPageTransition? _pageTransitionFor(String? name) =>
      AppPreferences._enumFor(name, AppPageTransition.values);

  AppFontScale? _fontScaleFor(String? name) =>
      AppPreferences._enumFor(name, AppFontScale.values);

  PosterSize? _posterSizeFor(String? name) =>
      AppPreferences._enumFor(name, PosterSize.values);

  ListDensity? _listDensityFor(String? name) =>
      AppPreferences._enumFor(name, ListDensity.values);

  ImageQuality? _imageQualityFor(String? name) =>
      AppPreferences._enumFor(name, ImageQuality.values);

  ImageCacheLimit? _imageCacheLimitFor(String? name) =>
      AppPreferences._enumFor(name, ImageCacheLimit.values);

  CacheExpiry? _cacheExpiryFor(String? name) =>
      AppPreferences._enumFor(name, CacheExpiry.values);

  int _aggregateMaxRowsFor(String? value) {
    final parsed = int.tryParse(value ?? '');
    return AppPreferences._aggregateMaxRowsValues.contains(parsed)
        ? parsed!
        : 0;
  }

  Anime4kMode? _anime4kModeFor(String? name) =>
      anime4kModeFromPersistedValue(name);

  BufferPreset? _bufferPresetFor(String? name) =>
      AppPreferences._enumFor(name, BufferPreset.values);

  BackgroundPlaybackBehavior? _backgroundPlaybackBehaviorFor(String? name) =>
      AppPreferences._enumFor(name, BackgroundPlaybackBehavior.values);

  StreamingCacheSize? _streamingCacheSizeFor(String? name) =>
      AppPreferences._enumFor(name, StreamingCacheSize.values);

  DecoderPreference? _decoderPreferenceFor(String? name) =>
      AppPreferences._enumFor(name, DecoderPreference.values);

  BufferTimeLimit? _bufferTimeLimitFor(String? name) =>
      AppPreferences._enumFor(name, BufferTimeLimit.values);

  BufferByteLimit? _bufferByteLimitFor(String? name) =>
      AppPreferences._enumFor(name, BufferByteLimit.values);

  AudioOutputMode? _audioOutputModeFor(String? name) =>
      AppPreferences._enumFor(name, AudioOutputMode.values);

  SegmentSkipPolicy? _segmentSkipPolicyFor(String? name) =>
      AppPreferences._enumFor(name, SegmentSkipPolicy.values);

  PlayerDefaultOrientation? _playerDefaultOrientationFor(String? name) =>
      AppPreferences._enumFor(name, PlayerDefaultOrientation.values);

  SeekMode? _seekModeFor(String? name) =>
      AppPreferences._enumFor(name, SeekMode.values);

  TrackLanguagePreference? _trackLanguageFor(String? name) =>
      AppPreferences._enumFor(name, TrackLanguagePreference.values);

  PlayerEnginePreference? _engineFor(String? name) =>
      AppPreferences._enumFor(name, PlayerEnginePreference.values);

  PlaybackVersionPreference _playbackVersionPreferenceFor(String? name) =>
      AppPreferences._enumFor(name, PlaybackVersionPreference.values) ??
      PlaybackVersionPreference.automatic;
}
