import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show setEquals, defaultTargetPlatform, TargetPlatform;
import '../../app/device_capabilities.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config/cove_app_config.dart';
import '../trakt/trakt_service.dart';
import '../simkl/simkl_service.dart';
import '../diagnostics/runtime_diagnostic_log.dart';
import '../network/cove_http_client.dart';
import '../domain/ai_subtitle_policy.dart';
import '../domain/danmaku_api_endpoint.dart';
import '../domain/danmaku_models.dart';
import '../domain/player_setting_models.dart';
import '../domain/anime4k_policy.dart';
import '../domain/mpv_custom_configuration.dart';
import '../domain/cupertino_home_configuration.dart';
import 'app_preferences_models.dart';
import 'cove_secure_storage.dart';

export '../domain/anime4k_policy.dart' show Anime4kMode;
export '../domain/cupertino_home_configuration.dart';
export 'app_preferences_models.dart';

part 'app_preferences_restore.dart';
part 'app_preferences_backup.dart';
part 'app_preferences_backup_validation.dart';
part 'app_preferences_backup_keys.dart';
part 'app_preferences_validation.dart';
part 'app_preferences_serialization.dart';
part 'app_preferences_network_security.dart';
part 'app_preferences_proxy.dart';
part 'app_preferences_cupertino_general.dart';

class AppPreferences extends ChangeNotifier {
  AppPreferences({FlutterSecureStorage? storage, CoveAppConfig? config})
    : _storage = storage ?? coveSecureStorage,
      _config = config ?? const CoveAppConfig();

  final CoveAppConfig _config;
  bool get hasBuiltInDandan => _config.hasDandanPlayCredentials &&
      _config.dandanPlayBaseUrl == 'https://api.dandanplay.net';

  String _tmdbUserToken = '';
  String _tmdbApiBaseUrl = 'https://api.themoviedb.org';
  String _tmdbImageBaseUrl = 'https://image.tmdb.org/t/p';
  String _tmdbLanguage = '';
  String _aiSubtitleApiBaseUrl = 'https://api.deepseek.com/v1';
  String _aiSubtitleApiKey = '';
  String _aiSubtitleModel = 'deepseek-chat';
  String _aiSubtitleTargetLanguage = '简体中文';
  bool _aiSubtitleBilingual = true;
  int _aiSubtitleBatchSize = 20;
  String _aiSubtitleCustomPrompt = '';
  int _aiSubtitleUsedTokens = 0;
  bool _skipAiSubtitleCostWarning = false;
  Future<void> _aiSubtitleUsageWrite = Future.value();
  String _aiSpeechApiBaseUrl = '';
  String _aiSpeechApiKey = '';
  String _aiSpeechModel = '';
  String _aiSpeechLanguage = '';
  bool _aiSpeechTranslateAfterRecognition = false;
  late final TraktService trakt = TraktService(_config);
  late final SimklService simkl = SimklService(_config);


  static const _themeModeKey = 'theme_mode';
  static const _materialDynamicColorEnabledKey =
      'material_dynamic_color_enabled';
  static const _paletteStyleKey = 'miuix_palette_style';
  static const _colorSpecKey = 'color_spec';
  static const _appLocaleKey = 'app_locale';
  static const _accentColorKey = 'accent_color';
  static const _accentColorsKey = 'accent_colors';
  static const _navigationModeKey = 'navigation_mode';
  static const _bottomNavigationStyleKey = 'bottom_navigation_style';
  static const _autoHideBottomNavigationKey = 'auto_hide_bottom_navigation';
  static const _motionPreferenceKey = 'motion_preference';
  static const _pageTransitionKey = 'page_transition';
  static const _amoledDarkModeKey = 'amoled_dark_mode';
  static const _fontScaleKey = 'font_scale';
  static const _posterSizeKey = 'poster_size';
  static const _listDensityKey = 'list_density';
  static const _imageQualityKey = 'image_quality';
  static const _imageCacheLimitKey = 'image_cache_limit';
  static const _imageCacheExpiryKey = 'image_cache_expiry';
  static const _mediaDataCacheEnabledKey = 'media_data_cache_enabled';
  static const _mediaDataCacheExpiryKey = 'media_data_cache_expiry';
  static const _showDetailArtworkKey = 'show_detail_artwork';
  static const _searchHistoryEnabledKey = 'search_history_enabled';
  static const _aggregateMaxRowsKey = 'aggregate_max_rows';
  static const _showSearchTechnicalTagsKey = 'show_search_technical_tags';
  static const _networkProxyRoutesKey = 'network_proxy_routes';
  static const _tmdbUserTokenKey = 'tmdb_user_read_access_token';
  static const _tmdbApiBaseUrlKey = 'tmdb_api_base_url';
  static const _tmdbImageBaseUrlKey = 'tmdb_image_base_url';
  static const _tmdbLanguageKey = 'tmdb_language';
  static const _aiSubtitleApiBaseUrlKey = 'ai_subtitle_api_base_url';
  static const _aiSubtitleApiKeyKey = 'ai_subtitle_api_key';
  static const _aiSubtitleModelKey = 'ai_subtitle_model';
  static const _aiSubtitleTargetLanguageKey = 'ai_subtitle_target_language';
  static const _aiSubtitleBilingualKey = 'ai_subtitle_bilingual';
  static const _aiSubtitleBatchSizeKey = 'ai_subtitle_batch_size';
  static const _aiSubtitleCustomPromptKey = 'ai_subtitle_custom_prompt';
  static const _aiSubtitleUsedTokensKey = 'ai_subtitle_used_tokens';
  static const _skipAiSubtitleCostWarningKey = 'ai_subtitle_skip_cost_warning';
  static const _aiSpeechApiBaseUrlKey = 'ai_speech_api_base_url';
  static const _aiSpeechApiKeyKey = 'ai_speech_api_key';
  static const _aiSpeechModelKey = 'ai_speech_model';
  static const _aiSpeechLanguageKey = 'ai_speech_language';
  static const _aiSpeechTranslateAfterRecognitionKey =
      'ai_speech_translate_after_recognition';
  static const _offlineDownloadNetworkPolicyKey =
      'offline_download_network_policy';
  static const _offlineDownloadStorageReserveKey =
      'offline_download_storage_reserve';
  static const _playerEngineKey = 'player_engine';
  static const _playbackVersionPreferenceKey = 'playback_version_preference';
  static const _livePlaybackPreferenceKey = 'live_playback_preference';
  static const _autoPlayNextKey = 'auto_play_next';
  static const _rememberVideoSourceKey = 'remember_video_source';
  static const _rememberVideoQualityKey = 'remember_video_quality';
  static const _rememberAudioTrackKey = 'remember_audio_track';
  static const _rememberSubtitleTrackKey = 'remember_subtitle_track';
  static const _calendarPastDaysKey = 'calendar_past_days';
  static const _calendarFutureDaysKey = 'calendar_future_days';
  static const _calendarHiddenShowsKey = 'calendar_hidden_shows';
  static const _calendarHideWatchedKey = 'calendar_hide_watched';
  static const _calendarBangumiEnabledKey = 'calendar_bangumi_enabled';
  static const _calendarPublicTraktUsernameKey =
      'calendar_public_trakt_username';
  static const _calendarServerSourcesKey = 'calendar_server_sources';
  static const _backgroundPlaybackBehaviorKey = 'background_playback_behavior';
  static const _autoPictureInPictureKey = 'auto_picture_in_picture';
  static const _mediaSessionEnabledKey = 'media_session_enabled';
  static const _exoPreloadNextEpisodeKey = 'exo_preload_next_episode';
  static const _exoStreamingCacheSizeKey = 'exo_streaming_cache_size';
  static const _exoClearCacheAfterPlaybackKey =
      'exo_clear_cache_after_playback';
  static const _introSkipPolicyKey = 'intro_skip_policy';
  static const _outroSkipPolicyKey = 'outro_skip_policy';
  static const _defaultSpeedKey = 'default_speed';
  static const _longPressSpeedEnabledKey = 'long_press_speed_enabled';
  static const _longPressSpeedKey = 'long_press_speed';
  static const _defaultResizeModeKey = 'default_resize_mode';
  static const _seekStepSecondsKey = 'seek_step_seconds';
  static const _seekModeKey = 'seek_mode';
  static const _controlOverlayDurationSecondsKey =
      'control_overlay_duration_seconds';
  static const _playerUiPreferencesKey = 'player_ui_preferences';
  static const _anime4kModeKey = 'anime4k_mode';
  static const _mpvCustomConfigurationKey = 'mpv_custom_configuration';
  static const _mpvGpuNextEnabledKey = 'mpv_gpu_next_enabled';
  static const _mpvFastDecodeEnabledKey = 'mpv_fast_decode_enabled';
  static const _mpvDolbyVisionFixEnabledKey = 'mpv_dolby_vision_fix_enabled';
  static const _mpvStretchImageSubtitlesEnabledKey =
      'mpv_stretch_image_subtitles_enabled';
  static const _audioLanguageKey = 'audio_language';
  static const _subtitleLanguageKey = 'subtitle_language';
  static const _subtitleChineseConversionKey = 'subtitle_chinese_conversion';
  static const _secondarySubtitleLanguageKey = 'secondary_subtitle_language';
  static const _secondarySubtitlePositionKey = 'secondary_subtitle_position';
  static const _primaryAssOverrideKey = 'primary_ass_override';
  static const _secondaryAssOverrideKey = 'secondary_ass_override';
  static const _subtitleScaleKey = 'subtitle_scale';
  static const _secondarySubtitleScaleKey = 'secondary_subtitle_scale';
  static const _subtitleBottomPaddingKey = 'subtitle_bottom_padding';
  static const _subtitleTopPaddingKey = 'subtitle_top_padding';
  static const _subtitleBackgroundColorKey = 'subtitle_background_color';
  static const _subtitleBackgroundOpacityKey = 'subtitle_background_opacity';
  static const _subtitleDelayKey = 'subtitle_delay_milliseconds';
  static const _subtitleColorKey = 'subtitle_color';
  static const _subtitleOpacityKey = 'subtitle_opacity';
  static const _subtitleOutlineSizeKey = 'subtitle_outline_size';
  static const _subtitleShadowOffsetKey = 'subtitle_shadow_offset';
  static const _subtitleFontPathKey = 'subtitle_font_path';
  static const _subtitleFontFamilyKey = 'subtitle_font_family';
  static const _subtitleFontFileNameKey = 'subtitle_font_file_name';
  static const _wifiMaxBitrateMbpsKey = 'wifi_max_bitrate_mbps';
  static const _mobileMaxBitrateMbpsKey = 'mobile_max_bitrate_mbps';
  static const _bufferPresetKey = 'buffer_preset';
  static const _mpvBufferPresetKey = 'mpv_buffer_preset';
  static const _exoBufferPresetKey = 'exo_buffer_preset';
  static const _exoStartupBufferSecondsKey = 'exo_startup_buffer_seconds';
  static const _exoHlsPrefetchEnabledKey = 'exo_hls_prefetch_enabled';
  static const _defaultOrientationKey = 'player_default_orientation';
  static const _centerDoubleTapEnabledKey = 'center_double_tap_enabled';
  static const _sideDoubleTapSeekEnabledKey = 'side_double_tap_seek_enabled';
  static const _horizontalSeekGestureEnabledKey =
      'horizontal_seek_gesture_enabled';
  static const _brightnessGestureEnabledKey = 'brightness_gesture_enabled';
  static const _volumeGestureEnabledKey = 'volume_gesture_enabled';
  static const _danmakuEnabledKey = 'danmaku_enabled';
  static const _danmakuFontSizeKey = 'danmaku_font_size';
  static const _danmakuAreaKey = 'danmaku_area';
  static const _danmakuVerticalPositionKey = 'danmaku_vertical_position';
  static const _danmakuDurationKey = 'danmaku_duration';
  static const _danmakuShowTopKey = 'danmaku_show_top';
  static const _danmakuShowBottomKey = 'danmaku_show_bottom';
  static const _danmakuShowScrollKey = 'danmaku_show_scroll';
  static const _danmakuMaxRowsKey = 'danmaku_max_rows';
  static const _danmakuScrollMaxRowsKey = 'danmaku_scroll_max_rows';
  static const _danmakuTopMaxRowsKey = 'danmaku_top_max_rows';
  static const _danmakuBottomMaxRowsKey = 'danmaku_bottom_max_rows';
  static const _danmakuHeatmapEnabledKey = 'danmaku_heatmap_enabled';
  static const _danmakuConvertToSimplifiedKey = 'danmaku_convert_to_simplified';
  static const _danmakuMatchPolicyKey = 'danmaku_match_policy';
  static const _danmuApiEndpointsKey = 'danmu_api_endpoints';
  static const _decoderPreferenceKey = 'decoder_preference';
  static const _bufferTimeLimitKey = 'buffer_time_limit';
  static const _bufferByteLimitKey = 'buffer_byte_limit';
  static const _mpvDecoderPreferenceKey = 'mpv_decoder_preference';
  static const _exoVideoDecoderPreferenceKey = 'exo_video_decoder_preference';
  static const _exoAudioDecoderPreferenceKey = 'exo_audio_decoder_preference';
  static const _mpvBufferTimeLimitKey = 'mpv_buffer_time_limit';
  static const _mpvBufferByteLimitKey = 'mpv_buffer_byte_limit';
  static const _exoBufferTimeLimitKey = 'exo_buffer_time_limit';
  static const _exoBufferByteLimitKey = 'exo_buffer_byte_limit';
  static const _audioOutputModeKey = 'audio_output_mode';
  static const _musicReplayGainModeKey = 'music_replay_gain_mode';
  static const _musicSoundPreferencesKey = 'music_sound_preferences';
  static const _musicCacheEnabledKey = 'music_cache_enabled';
  static const _musicCacheSizeKey = 'music_cache_size';
  static const _exoLibassEnabledKey = 'exo_libass_enabled';
  static const _danmakuOpacityKey = 'danmaku_opacity';
  static const _danmakuBoldKey = 'danmaku_bold';
  static const _danmakuStrokeWidthKey = 'danmaku_stroke_width';
  static const _danmakuShadowKey = 'danmaku_shadow';
  static const _danmakuOnBlackBarsKey = 'danmaku_on_black_bars';
  static const _danmakuLineHeightKey = 'danmaku_line_height';
  static const _danmakuAvoidOverlapKey = 'danmaku_avoid_overlap';
  static const _danmakuMergeDuplicatesKey = 'danmaku_merge_duplicates';
  static const _danmakuFilterRulesKey = 'danmaku_filter_rules';
  static const _danmakuTimeOffsetKey = 'danmaku_time_offset';
  static const _mediaDisplayPreferencesKey = 'media_display_preferences';
  static const _danmakuMatchMemoriesKey = 'danmaku_match_memories';
  static const _danmakuSeasonOffsetsKey = 'danmaku_season_offsets';
  static const _playbackSelectionPreferencesKey =
      'playback_selection_preferences';
  static const _serverListSortKey = 'server_list_sort';
  static const _serverListLayoutKey = 'server_list_layout';
  static const _showServerUserNamesKey = 'show_server_user_names';
  static const _showServerLastOpenedKey = 'show_server_last_opened';
  static const _showPrivateServersKey = 'show_private_servers';
  static const _showServerStatisticsKey = 'show_server_statistics';
  static const _showResourceSearchKey = 'show_resource_search';
  static const _hideResourceFolderFilterKey = 'hide_resource_folder_filter';
  static const _serverFoldersKey = 'server_folders';
  static const _updateChannelKey = 'update_channel';
  static const _checkForUpdatesOnStartupKey = 'check_for_updates_on_startup';
  static const _showFeaturedCarouselKey = 'show_featured_carousel';
  static const _carouselExclusionRulesKey = 'carousel_exclusion_rules';
  static const _showPosterRatingsKey = 'show_poster_ratings';
  static const _showSeriesEpisodeCountsKey = 'show_series_episode_counts';
  static const _autoOpenLastLibraryOnStartupKey =
      'auto_open_last_library_on_startup';
  static const _cupertinoLandscapeMenuBottomKey =
      'cupertino_landscape_menu_bottom';
  static const _cupertinoGlassStyleKey = 'cupertino_glass_style';
  static const _cupertinoGlassIntensityKey = 'cupertino_glass_intensity';
  static const _cupertinoDetailTransitionKey = 'cupertino_detail_transition';
  static const _cupertinoBottomBarBehaviorKey = 'cupertino_bottom_bar_behavior';
  static const _cupertinoBackgroundStyleKey = 'cupertino_background_style';
  static const _cupertinoFontPathKey = 'cupertino_font_path';
  static const _cupertinoFontNameKey = 'cupertino_font_name';
  static const _cupertinoLauncherIconKey = 'cupertino_launcher_icon';
  static const _impellerEnabledKey = 'impeller_enabled';
  static const _mediaHttp2EnabledKey = 'media_http2_enabled';
  static const _cupertinoHomePagesKey = 'cupertino_home_pages';
  static const _cupertinoSourceHomePagesKey = 'cupertino_source_home_pages';
  static const _cupertinoHomePageSelectionKey = 'cupertino_home_page_selection';
  static const _localConfigurationVersion = 7;

  /// Preferences that may cross devices through WebDAV incremental sync.
  ///
  /// This is intentionally independent from [_localConfigurationKeys]. New
  /// backup fields stay local until their privacy and cross-device semantics
  /// are reviewed and they are explicitly added here.
  static const syncPreferenceKeys = <String>{
    'themeMode',
    'materialDynamicColorEnabled',
    'miuixMonetEnabled',
    'miuixPaletteStyle',
    'colorSpec',
    'miuixBlurEnabled',
    'miuixLiquidGlassEnabled',
    'appLocale',
    'accentColor',
    'accentColors',
    'navigationMode',
    'bottomNavigationStyle',
    'autoHideBottomNavigation',
    'showFeaturedCarousel',
    'carouselExclusionRules',
    'showPosterRatings',
    'showSeriesEpisodeCounts',
    'autoOpenLastLibraryOnStartup',
    'cupertinoHomePages',
    'cupertinoSourceHomePages',
    'cupertinoHomePageSelection',
    'motionPreference',
    'pageTransition',
    'amoledDarkMode',
    'fontScale',
    'posterSize',
    'listDensity',
    'imageQuality',
    'imageCacheLimit',
    'imageCacheExpiry',
    'mediaDataCacheEnabled',
    'mediaDataCacheExpiry',
    'showDetailArtwork',
    'searchHistoryEnabled',
    'aggregateMaxRows',
    'showSearchTechnicalTags',
    'offlineDownloadNetworkPolicy',
    'offlineDownloadStorageReserve',
    'playerEngine',
    'playbackVersionPreference',
    'livePlaybackPreference',
    'autoPlayNext',
    'rememberVideoSource',
    'rememberVideoQuality',
    'rememberAudioTrack',
    'rememberSubtitleTrack',
    'calendarPastDays',
    'calendarFutureDays',
    'calendarBangumiEnabled',
    'introSkipPolicy',
    'outroSkipPolicy',
    'backgroundPlaybackBehavior',
    'autoPictureInPicture',
    'mediaSessionEnabled',
    'exoPreloadNextEpisode',
    'exoStreamingCacheSize',
    'exoClearCacheAfterPlayback',
    'defaultSpeed',
    'longPressSpeedEnabled',
    'longPressSpeed',
    'defaultResizeMode',
    'seekStepSeconds',
    'seekMode',
    'controlOverlayDurationSeconds',
    'playerUiPreferences',
    'anime4kMode',
    'mpvGpuNextEnabled',
    'mpvFastDecodeEnabled',
    'mpvDolbyVisionFixEnabled',
    'mpvStretchImageSubtitlesEnabled',
    'audioLanguage',
    'subtitleLanguage',
    'secondarySubtitleLanguage',
    'secondarySubtitlePosition',
    'primaryAssOverride',
    'secondaryAssOverride',
    'subtitleScale',
    'secondarySubtitleScale',
    'subtitleBottomPadding',
    'subtitleTopPadding',
    'subtitleBackgroundColor',
    'subtitleBackgroundOpacity',
    'subtitleDelayMilliseconds',
    'subtitleColor',
    'subtitleOpacity',
    'subtitleOutlineSize',
    'subtitleShadowOffset',
    'wifiMaxBitrateMbps',
    'mobileMaxBitrateMbps',
    'bufferPreset',
    'defaultOrientation',
    'centerDoubleTapEnabled',
    'sideDoubleTapSeekEnabled',
    'horizontalSeekGestureEnabled',
    'brightnessGestureEnabled',
    'volumeGestureEnabled',
    'serverListSort',
    'serverListLayout',
    'showServerUserNames',
    'showServerLastOpened',
    'showPrivateServers',
    'showServerStatistics',
    'showResourceSearch',
    'hideResourceFolderFilter',
    'checkForUpdatesOnStartup',
    'danmakuEnabled',
    'danmakuFontSize',
    'danmakuArea',
    'danmakuVerticalPosition',
    'danmakuDuration',
    'danmakuShowTop',
    'danmakuShowBottom',
    'danmakuShowScroll',
    'danmakuMaxRows',
    'danmakuScrollMaxRows',
    'danmakuTopMaxRows',
    'danmakuBottomMaxRows',
    'danmakuHeatmapEnabled',
    'danmakuConvertToSimplified',
    'danmakuMatchPolicy',
    'decoderPreference',
    'bufferTimeLimit',
    'bufferByteLimit',
    'audioOutputMode',
    'musicReplayGainMode',
    'danmakuOpacity',
    'danmakuBold',
    'danmakuStrokeWidth',
    'danmakuShadow',
    'danmakuOnBlackBars',
    'exoStartupBufferSeconds',
    'exoHlsPrefetchEnabled',
    'danmakuLineHeight',
    'danmakuAvoidOverlap',
    'danmakuMergeDuplicates',
    'danmakuFilterRules',
    'danmakuTimeOffsetMilliseconds',
  };

  /// A setting palette is rendered as one group of interactive swatches. Keep
  /// it bounded so imported or persisted configuration cannot create an
  /// unmanageable settings surface.
  static const maxAccentColors = 32;
  static const maxDanmuApiEndpoints = 8;
  static const maxMediaDisplayPreferences = 512;
  static const maxDanmakuMatchMemories = 512;
  static const maxDanmakuSeasonOffsets = 256;
  static const maxPlaybackSelectionPreferences = 1024;
  static const maxDanmakuFilterRules = 64;
  static final _defaultSpeedValues = {0.5, 0.75, 1.0, 1.25, 1.5, 2.0};
  static final _longPressSpeedValues = {1.5, 2.0, 3.0, 4.0, 6.0, 8.0};
  static const _controlOverlayDurationSecondsValues = {3, 4, 5, 8};
  static const _maxBitrateMbpsValues = {2, 5, 8, 12, 20, 40, 80, 120};
  static const _subtitleScaleMinimum = .5;
  static const _subtitleScaleMaximum = 2.0;
  static const _subtitleBottomPaddingMinimum = 0.0;
  static const _subtitleBottomPaddingMaximum = 1.0;
  static const _subtitleDelayMinimum = -10000;
  static const _subtitleDelayMaximum = 10000;
  static const _subtitleOpacityMinimum = .2;
  static const _subtitleOpacityMaximum = 1.0;
  static const _subtitleOutlineMinimum = 0.0;
  static const _subtitleOutlineMaximum = 8.0;
  static const _subtitleShadowMinimum = 0.0;
  static const _subtitleShadowMaximum = 8.0;
  static bool _validDanmakuFontSize(num? value) =>
      value != null && value.isFinite && value >= 10 && value <= 48;
  static final _danmakuAreaValues = {.25, .5, .66, .82, 1.0};
  static bool _validDanmakuDuration(num? value) =>
      value != null && value.isFinite && value >= 4 && value <= 16;
  static bool _validDanmakuOpacity(num? value) =>
      value != null && value.isFinite && value >= 0 && value <= 1;
  static final _danmakuStrokeWidthValues = {0.0, 1.0, 1.5, 2.0, 3.0};
  static final _danmakuShadowValues = {0.0, 1.0, 2.0, 3.0, 4.0};
  static const _exoStartupBufferSecondsValues = {0, 2, 5, 10, 15};
  static bool _validDanmakuLineHeight(num? value) =>
      value != null && value.isFinite && value >= 1 && value <= 2.5;
  static bool _validDanmakuMaxRows(int? value) =>
      value != null && value >= 0 && value <= 20;
  static const _danmakuTimeOffsetMinimum = -10000;
  static const _danmakuTimeOffsetMaximum = 10000;
  static const _aggregateMaxRowsValues = {0, 1, 2, 3, 5};

  final FlutterSecureStorage _storage;
  var _changeRevision = 0;
  var _hasRestoredFromStorage = false;
  var _hasRestoreFailure = false;
  Future<void> _restoreOperationQueue = Future<void>.value();
  Future<void> _playbackSelectionWriteQueue = Future<void>.value();
  final Map<String, Timer> _debounceTimers = {};
  final Map<String, String> _debounceValues = {};
  final Map<String, List<Completer<void>>> _debounceWaiters = {};
  final Map<String, Future<void>> _debounceWriteTails = {};
  final Map<String, Object> _savedDanmakuValues = {};
  static const _highFrequencyWriteDelay = Duration(milliseconds: 250);

  ThemeMode _themeMode = ThemeMode.system;
  bool _materialDynamicColorEnabled = true;
  AppPaletteStyle _paletteStyle = AppPaletteStyle.tonalSpot;
  AppColorSpec _colorSpec = AppColorSpec.spec2021;
  AppLocalePreference _appLocalePreference = AppLocalePreference.system;
  static const defaultAccentColors = <int>[
    0xFFF44336,
    0xFFE91E63,
    0xFF9C27B0,
    0xFF673AB7,
    0xFF3F51B5,
    0xFF2196F3,
    0xFF00BCD4,
    0xFF009688,
    0xFF4FAF50,
    0xFFFFEB3B,
    0xFFFFC107,
    0xFFFF9800,
    0xFF795548,
    0xFF607D8F,
    0xFFFF9CA8,
  ];

  int? _accentColor;
  List<int> _accentColors = List<int>.of(defaultAccentColors);
  AppNavigationMode _navigationMode = AppNavigationMode.automatic;
  AppBottomNavigationStyle _bottomNavigationStyle =
      AppBottomNavigationStyle.floating;
  bool _autoHideBottomNavigation = true;
  bool _showFeaturedCarousel = true;
  String _carouselExclusionRules = '';
  bool _showPosterRatings = true;
  bool _showSeriesEpisodeCounts = true;
  AppMotionPreference _motionPreference = AppMotionPreference.standard;
  AppPageTransition _pageTransition = AppPageTransition.system;
  bool _amoledDarkMode = false;
  AppFontScale _fontScale = AppFontScale.standard;
  PosterSize _posterSize = PosterSize.standard;
  ListDensity _listDensity = ListDensity.standard;
  ImageQuality _imageQuality = ImageQuality.standard;
  ImageCacheLimit _imageCacheLimit = ImageCacheLimit.mb512;
  CacheExpiry _imageCacheExpiry = CacheExpiry.days30;
  bool _mediaDataCacheEnabled = true;
  CacheExpiry _mediaDataCacheExpiry = CacheExpiry.days30;
  bool _showDetailArtwork = true;
  bool _searchHistoryEnabled = true;
  int _aggregateMaxRows = 0;
  bool _showSearchTechnicalTags = false;
  OfflineDownloadNetworkPolicy _offlineDownloadNetworkPolicy =
      OfflineDownloadNetworkPolicy.wifiOnly;
  OfflineDownloadStorageReserve _offlineDownloadStorageReserve =
      OfflineDownloadStorageReserve.mb512;
  PlayerEnginePreference _playerEngine = PlayerEnginePreference.automatic;
  PlaybackVersionPreference _playbackVersionPreference =
      PlaybackVersionPreference.automatic;
  LivePlaybackPreference _livePlaybackPreference =
      LivePlaybackPreference.automatic;
  bool _autoPlayNext = true;
  bool _rememberVideoSource = true;
  bool _rememberVideoQuality = false;
  bool _rememberAudioTrack = true;
  bool _rememberSubtitleTrack = true;
  int _calendarPastDays = 14;
  int _calendarFutureDays = 60;
  Map<int, String> _calendarHiddenShows = {};
  bool _calendarHideWatched = false;
  bool _calendarBangumiEnabled = false;
  String _calendarPublicTraktUsername = '';
  Set<CalendarServerSource> _calendarServerSources = const {};
  BackgroundPlaybackBehavior _backgroundPlaybackBehavior =
      BackgroundPlaybackBehavior.pause;
  bool _autoPictureInPicture = false;
  bool _mediaSessionEnabled = true;
  bool _exoPreloadNextEpisode = false;
  StreamingCacheSize _exoStreamingCacheSize = StreamingCacheSize.off;
  bool _exoClearCacheAfterPlayback = false;
  SegmentSkipPolicy _introSkipPolicy = SegmentSkipPolicy.showButton;
  SegmentSkipPolicy _outroSkipPolicy = SegmentSkipPolicy.showButton;
  double _defaultSpeed = 1;
  bool _longPressSpeedEnabled = true;
  double _longPressSpeed = 2;
  String _defaultResizeMode = 'fit';
  int _seekStepSeconds = 10;
  SeekMode _seekMode = SeekMode.precise;
  int _controlOverlayDurationSeconds = 4;
  PlayerUiPreferences _playerUiPreferences = const PlayerUiPreferences();
  PlayerUiPreferences _savedPlayerUiPreferences = const PlayerUiPreferences();
  Future<void> _playerUiWriteTail = Future<void>.value();
  Anime4kMode _anime4kMode = Anime4kMode.off;
  String _mpvCustomConfiguration = '';
  bool _mpvGpuNextEnabled = false;
  bool _mpvFastDecodeEnabled = false;
  bool _mpvDolbyVisionFixEnabled = true;
  bool _mpvStretchImageSubtitlesEnabled = false;
  TrackLanguagePreference _audioLanguage = TrackLanguagePreference.system;
  TrackLanguagePreference _subtitleLanguage = TrackLanguagePreference.system;
  SubtitleChineseConversionPreference _subtitleChineseConversion =
      SubtitleChineseConversionPreference.off;
  SubtitleChineseConversionPreference _savedSubtitleChineseConversion =
      SubtitleChineseConversionPreference.off;
  Future<void> _subtitleChineseConversionWriteQueue = Future<void>.value();
  TrackLanguagePreference _secondarySubtitleLanguage =
      TrackLanguagePreference.system;
  int _secondarySubtitlePosition = 0;
  SubtitleAssOverride _primaryAssOverride = SubtitleAssOverride.no;
  SubtitleAssOverride _secondaryAssOverride = SubtitleAssOverride.strip;
  double _subtitleScale = 1;
  double _secondarySubtitleScale = 1;
  double _subtitleBottomPadding = .08;
  double _subtitleTopPadding = .05;
  int _subtitleBackgroundColor = 0xFF000000;
  double _subtitleBackgroundOpacity = 0;
  int _subtitleDelayMilliseconds = 0;
  int _subtitleColor = 0xFFFFFFFF;
  double _subtitleOpacity = 1.0;
  double _subtitleOutlineSize = 2.5;
  double _subtitleShadowOffset = 1.0;
  String? _subtitleFontPath;
  String? _subtitleFontFamily;
  String? _subtitleFontFileName;
  int _wifiMaxBitrateMbps = 120;
  int _mobileMaxBitrateMbps = 120;
  BufferPreset _bufferPreset = BufferPreset.balanced;
  BufferPreset _mpvBufferPreset = BufferPreset.balanced;
  BufferPreset _exoBufferPreset = BufferPreset.balanced;
  int _exoStartupBufferSeconds = 0;
  bool _exoHlsPrefetchEnabled = false;
  PlayerDefaultOrientation _defaultOrientation =
      PlayerDefaultOrientation.sensorLandscape;
  bool _centerDoubleTapEnabled = true;
  bool _sideDoubleTapSeekEnabled = true;
  bool _horizontalSeekGestureEnabled = true;
  bool _brightnessGestureEnabled = true;
  bool _volumeGestureEnabled = true;
  bool _danmakuEnabled = true;
  double _danmakuFontSize = 18;
  double _danmakuArea = .82;
  double _danmakuVerticalPosition = 0;
  double _danmakuDuration = 8;
  bool _danmakuShowTop = true;
  bool _danmakuShowBottom = true;
  bool _danmakuShowScroll = true;
  int _danmakuMaxRows = 0;
  int _danmakuScrollMaxRows = 0;
  int _danmakuTopMaxRows = 0;
  int _danmakuBottomMaxRows = 0;
  bool _danmakuHeatmapEnabled = false;
  bool _danmakuConvertToSimplified = false;
  DanmakuMatchPolicy _danmakuMatchPolicy = DanmakuMatchPolicy.automatic;
  List<DanmuApiEndpoint> _danmuApiEndpoints = const [];
  DecoderPreference _decoderPreference = DecoderPreference.automatic;
  DecoderPreference _mpvDecoderPreference = DecoderPreference.automatic;
  DecoderPreference _exoVideoDecoderPreference = DecoderPreference.automatic;
  DecoderPreference _exoAudioDecoderPreference = DecoderPreference.automatic;
  bool _exoLibassEnabled = true;
  BufferTimeLimit _bufferTimeLimit = BufferTimeLimit.seconds60;
  BufferByteLimit _bufferByteLimit = BufferByteLimit.mib64;
  BufferTimeLimit _mpvBufferTimeLimit = BufferTimeLimit.seconds60;
  BufferByteLimit _mpvBufferByteLimit = BufferByteLimit.mib64;
  BufferTimeLimit _exoBufferTimeLimit = BufferTimeLimit.seconds60;
  BufferByteLimit _exoBufferByteLimit = BufferByteLimit.mib64;
  AudioOutputMode _audioOutputMode = AudioOutputMode.automatic;
  MusicReplayGainMode _musicReplayGainMode = MusicReplayGainMode.off;
  MusicSoundPreferences _musicSoundPreferences = const MusicSoundPreferences();
  bool _musicCacheEnabled = false;
  MusicCacheSize _musicCacheSize = MusicCacheSize.mb512;
  double _danmakuOpacity = .96;
  bool _danmakuBold = false;
  double _danmakuStrokeWidth = 1.5;
  double _danmakuShadow = 0;
  bool _danmakuOnBlackBars = true;
  double _danmakuLineHeight = 1.6;
  bool _danmakuAvoidOverlap = true;
  bool _danmakuMergeDuplicates = false;
  List<DanmakuFilterRule> _danmakuFilterRules = const [];
  int _danmakuTimeOffsetMilliseconds = 0;
  Map<String, MediaDisplayPreference> _mediaDisplayPreferences = const {};
  Map<String, MediaDisplayPreference>? _savedMediaDisplayPreferences;
  Future<void> _mediaDisplayPreferencesWrite = Future.value();
  Map<String, DanmakuMatchMemory> _danmakuMatchMemories = const {};
  Future<void> _danmakuMatchWriteQueue = Future<void>.value();
  List<DanmakuSeasonOffset> _danmakuSeasonOffsets = const [];
  int _danmakuSeasonCacheRevision = 0;
  Future<void> _danmakuSeasonOffsetWriteQueue = Future<void>.value();
  Map<String, PlaybackSelectionPreference> _playbackSelectionPreferences =
      const {};
  ServerListSort _serverListSort = ServerListSort.defaultOrder;
  ServerListLayout _serverListLayout = ServerListLayout.grid;
  bool _showServerUserNames = false;
  bool _showServerLastOpened = true;
  bool _showPrivateServers = true;
  bool _showServerStatistics = true;
  bool _showResourceSearch = true;
  bool _hideResourceFolderFilter = true;
  var _serverFolders = <String, String>{};
  UpdateChannel _updateChannel = UpdateChannel.stable;
  bool _checkForUpdatesOnStartup = false;
  bool _ignoreInvalidCertificates = false;
  Map<CoveNetworkService, CoveProxyRoute> _networkProxyRoutes = const {};
  bool _autoOpenLastLibraryOnStartup = false;
  bool _cupertinoLandscapeMenuBottom = false;
  CupertinoGlassStyle _cupertinoGlassStyle = CupertinoGlassStyle.liquid;
  CupertinoGlassIntensity _cupertinoGlassIntensity =
      CupertinoGlassIntensity.standard;
  bool _hasCupertinoGlassStylePreference = false;
  CupertinoDetailTransition _cupertinoDetailTransition =
      CupertinoDetailTransition.standard;
  CupertinoBottomBarBehavior _cupertinoBottomBarBehavior =
      CupertinoBottomBarBehavior.collapse;
  CupertinoBackgroundStyle _cupertinoBackgroundStyle =
      CupertinoBackgroundStyle.defaultColor;
  String _cupertinoFontPath = '';
  String _cupertinoFontName = '';
  String _cupertinoLauncherIcon = 'default';
  bool _impellerEnabled = true;
  bool _mediaHttp2Enabled = false;
  List<CupertinoHomePageConfiguration> _cupertinoHomePages = const [];
  Map<String, CupertinoHomePageConfiguration> _cupertinoSourceHomePages =
      const {};
  CupertinoHomePageSelection? _cupertinoHomePageSelection;
  ThemeMode get themeMode => _themeMode;
  AppVisualStyle get visualStyle => !DeviceCapabilities.isTelevision &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)
      ? AppVisualStyle.cupertino
      : AppVisualStyle.material3;
  bool get materialDynamicColorEnabled => _materialDynamicColorEnabled;
  AppPaletteStyle get paletteStyle => _paletteStyle;
  AppColorSpec get colorSpec => _colorSpec;
  AppLocalePreference get appLocalePreference => _appLocalePreference;

  /// A null locale leaves selection to the platform.
  Locale? get appLocale => switch (_appLocalePreference) {
    AppLocalePreference.system => null,
    AppLocalePreference.chinese => const Locale('zh'),
    AppLocalePreference.english => const Locale('en'),
  };

  /// A null value follows the platform dynamic color on Material 3.
  Color? get accentColor => _accentColor == null ? null : Color(_accentColor!);

  List<Color> get accentColors =>
      List<Color>.unmodifiable(_accentColors.map(Color.new));
  AppNavigationMode get navigationMode => _navigationMode;
  AppBottomNavigationStyle get bottomNavigationStyle => _bottomNavigationStyle;
  bool get autoHideBottomNavigation => _autoHideBottomNavigation;
  bool get showFeaturedCarousel => _showFeaturedCarousel;
  String get carouselExclusionRules => _carouselExclusionRules;
  bool get showPosterRatings => _showPosterRatings;
  bool get showSeriesEpisodeCounts => _showSeriesEpisodeCounts;
  bool get hasRestoreFailure => _hasRestoreFailure;
  AppMotionPreference get motionPreference => _motionPreference;
  AppPageTransition get pageTransition => _pageTransition;
  bool get amoledDarkMode => _amoledDarkMode;
  AppFontScale get fontScale => _fontScale;
  PosterSize get posterSize => _posterSize;
  ListDensity get listDensity => _listDensity;
  ImageQuality get imageQuality => _imageQuality;
  ImageCacheLimit get imageCacheLimit => _imageCacheLimit;
  CacheExpiry get imageCacheExpiry => _imageCacheExpiry;
  bool get mediaDataCacheEnabled => _mediaDataCacheEnabled;
  CacheExpiry get mediaDataCacheExpiry => _mediaDataCacheExpiry;
  bool get showDetailArtwork => _showDetailArtwork;
  bool get searchHistoryEnabled => _searchHistoryEnabled;
  int get aggregateMaxRows => _aggregateMaxRows;
  bool get showSearchTechnicalTags => _showSearchTechnicalTags;
  OfflineDownloadNetworkPolicy get offlineDownloadNetworkPolicy =>
      _offlineDownloadNetworkPolicy;
  OfflineDownloadStorageReserve get offlineDownloadStorageReserve =>
      _offlineDownloadStorageReserve;
  PlayerEnginePreference get playerEngine => _playerEngine;
  PlaybackVersionPreference get playbackVersionPreference =>
      _playbackVersionPreference;
  LivePlaybackPreference get livePlaybackPreference => _livePlaybackPreference;
  bool get autoPlayNext => _autoPlayNext;
  bool get rememberVideoSource => _rememberVideoSource;
  bool get rememberVideoQuality => _rememberVideoQuality;
  bool get rememberAudioTrack => _rememberAudioTrack;
  bool get rememberSubtitleTrack => _rememberSubtitleTrack;
  int get calendarPastDays => _calendarPastDays;
  int get calendarFutureDays => _calendarFutureDays;
  Map<int, String> get calendarHiddenShows =>
      Map.unmodifiable(_calendarHiddenShows);
  bool get calendarHideWatched => _calendarHideWatched;
  bool get calendarBangumiEnabled => _calendarBangumiEnabled;
  String get calendarPublicTraktUsername => _calendarPublicTraktUsername;
  Set<CalendarServerSource> get calendarServerSources =>
      Set.unmodifiable(_calendarServerSources);
  BackgroundPlaybackBehavior get backgroundPlaybackBehavior =>
      _backgroundPlaybackBehavior;
  bool get autoPictureInPicture => _autoPictureInPicture;
  bool get mediaSessionEnabled => _mediaSessionEnabled;
  bool get exoPreloadNextEpisode => _exoPreloadNextEpisode;
  StreamingCacheSize get exoStreamingCacheSize => _exoStreamingCacheSize;
  bool get exoClearCacheAfterPlayback => _exoClearCacheAfterPlayback;
  SegmentSkipPolicy get introSkipPolicy => _introSkipPolicy;
  SegmentSkipPolicy get outroSkipPolicy => _outroSkipPolicy;
  double get defaultSpeed => _defaultSpeed;
  bool get longPressSpeedEnabled => _longPressSpeedEnabled;
  double get longPressSpeed => _longPressSpeed;
  String get defaultResizeMode => _defaultResizeMode;
  int get seekStepSeconds => _seekStepSeconds;
  SeekMode get seekMode => _seekMode;
  int get controlOverlayDurationSeconds => _controlOverlayDurationSeconds;
  PlayerUiPreferences get playerUiPreferences => _playerUiPreferences;
  Anime4kMode get anime4kMode => _anime4kMode;
  String get mpvCustomConfiguration => _mpvCustomConfiguration;
  bool get mpvGpuNextEnabled => _mpvGpuNextEnabled;
  bool get mpvFastDecodeEnabled => _mpvFastDecodeEnabled;
  bool get mpvDolbyVisionFixEnabled => _mpvDolbyVisionFixEnabled;
  bool get mpvStretchImageSubtitlesEnabled => _mpvStretchImageSubtitlesEnabled;
  TrackLanguagePreference get audioLanguage => _audioLanguage;
  TrackLanguagePreference get subtitleLanguage => _subtitleLanguage;
  SubtitleChineseConversionPreference get subtitleChineseConversion =>
      _subtitleChineseConversion;
  TrackLanguagePreference get secondarySubtitleLanguage =>
      _secondarySubtitleLanguage;
  int get secondarySubtitlePosition => _secondarySubtitlePosition;
  SubtitleAssOverride get primaryAssOverride => _primaryAssOverride;
  SubtitleAssOverride get secondaryAssOverride => _secondaryAssOverride;
  double get subtitleScale => _subtitleScale;
  double get secondarySubtitleScale => _secondarySubtitleScale;
  double get subtitleBottomPadding => _subtitleBottomPadding;
  double get subtitleTopPadding => _subtitleTopPadding;
  int get subtitleBackgroundColor => _subtitleBackgroundColor;
  double get subtitleBackgroundOpacity => _subtitleBackgroundOpacity;
  int get subtitleDelayMilliseconds => _subtitleDelayMilliseconds;
  int get subtitleColor => _subtitleColor;
  double get subtitleOpacity => _subtitleOpacity;
  double get subtitleOutlineSize => _subtitleOutlineSize;
  double get subtitleShadowOffset => _subtitleShadowOffset;
  String? get subtitleFontPath => _subtitleFontPath;
  String? get subtitleFontFamily => _subtitleFontFamily;
  String? get subtitleFontFileName => _subtitleFontFileName;
  int get wifiMaxBitrateMbps => _wifiMaxBitrateMbps;
  int get mobileMaxBitrateMbps => _mobileMaxBitrateMbps;
  BufferPreset get bufferPreset => _bufferPreset;
  BufferPreset get mpvBufferPreset => _mpvBufferPreset;
  BufferPreset get exoBufferPreset => _exoBufferPreset;
  int get exoStartupBufferSeconds => _exoStartupBufferSeconds;
  bool get exoHlsPrefetchEnabled => _exoHlsPrefetchEnabled;
  PlayerDefaultOrientation get defaultOrientation => _defaultOrientation;
  bool get centerDoubleTapEnabled => _centerDoubleTapEnabled;
  bool get sideDoubleTapSeekEnabled => _sideDoubleTapSeekEnabled;
  bool get horizontalSeekGestureEnabled => _horizontalSeekGestureEnabled;
  bool get brightnessGestureEnabled => _brightnessGestureEnabled;
  bool get volumeGestureEnabled => _volumeGestureEnabled;
  bool get danmakuEnabled => _danmakuEnabled;
  double get danmakuFontSize => _danmakuFontSize;
  double get danmakuArea => _danmakuArea;
  double get danmakuVerticalPosition => _danmakuVerticalPosition;
  double get danmakuDuration => _danmakuDuration;
  bool get danmakuShowTop => _danmakuShowTop;
  bool get danmakuShowBottom => _danmakuShowBottom;
  bool get danmakuShowScroll => _danmakuShowScroll;
  int get danmakuMaxRows => _danmakuMaxRows;
  int get danmakuScrollMaxRows => _danmakuScrollMaxRows;
  int get danmakuTopMaxRows => _danmakuTopMaxRows;
  int get danmakuBottomMaxRows => _danmakuBottomMaxRows;
  bool get danmakuHeatmapEnabled => _danmakuHeatmapEnabled;
  bool get danmakuConvertToSimplified => _danmakuConvertToSimplified;
  DanmakuMatchPolicy get danmakuMatchPolicy => _danmakuMatchPolicy;
  List<DanmuApiEndpoint> get danmuApiEndpoints => _withConfiguredDanmuApi(customDanmuApiEndpoints);
  List<DanmuApiEndpoint> get customDanmuApiEndpoints =>
      List<DanmuApiEndpoint>.unmodifiable(_danmuApiEndpoints);
  DecoderPreference get decoderPreference => _decoderPreference;
  DecoderPreference get mpvDecoderPreference => _mpvDecoderPreference;
  DecoderPreference get exoVideoDecoderPreference => _exoVideoDecoderPreference;
  DecoderPreference get exoAudioDecoderPreference => _exoAudioDecoderPreference;
  BufferTimeLimit get bufferTimeLimit => _bufferTimeLimit;
  BufferByteLimit get bufferByteLimit => _bufferByteLimit;
  BufferTimeLimit get mpvBufferTimeLimit => _mpvBufferTimeLimit;
  BufferByteLimit get mpvBufferByteLimit => _mpvBufferByteLimit;
  BufferTimeLimit get exoBufferTimeLimit => _exoBufferTimeLimit;
  BufferByteLimit get exoBufferByteLimit => _exoBufferByteLimit;
  AudioOutputMode get audioOutputMode => _audioOutputMode;
  MusicReplayGainMode get musicReplayGainMode => _musicReplayGainMode;
  MusicSoundPreferences get musicSoundPreferences => _musicSoundPreferences;
  bool get musicCacheEnabled => _musicCacheEnabled;
  MusicCacheSize get musicCacheSize => _musicCacheSize;
  bool get exoLibassEnabled => _exoLibassEnabled;
  double get danmakuOpacity => _danmakuOpacity;
  bool get danmakuBold => _danmakuBold;
  double get danmakuStrokeWidth => _danmakuStrokeWidth;
  double get danmakuShadow => _danmakuShadow;
  bool get danmakuOnBlackBars => _danmakuOnBlackBars;
  double get danmakuLineHeight => _danmakuLineHeight;
  bool get danmakuAvoidOverlap => _danmakuAvoidOverlap;
  bool get danmakuMergeDuplicates => _danmakuMergeDuplicates;
  List<DanmakuFilterRule> get danmakuFilterRules =>
      List<DanmakuFilterRule>.unmodifiable(_danmakuFilterRules);
  int get danmakuTimeOffsetMilliseconds => _danmakuTimeOffsetMilliseconds;
  ServerListSort get serverListSort => _serverListSort;
  ServerListLayout get serverListLayout => _serverListLayout;
  bool get showServerUserNames => _showServerUserNames;
  bool get showServerLastOpened => _showServerLastOpened;
  bool get showPrivateServers => _showPrivateServers;
  bool get showServerStatistics => _showServerStatistics;
  bool get showResourceSearch => _showResourceSearch;
  bool get hideResourceFolderFilter => _hideResourceFolderFilter;
  Map<String, String> get serverFolders => Map.unmodifiable(_serverFolders);
  String? serverFolder(String serverId) => _serverFolders[serverId.trim()];
  List<String> get serverFolderNames =>
      _serverFolders.values
          .where((folder) => folder.trim().isNotEmpty)
          .toSet()
          .toList()
        ..sort();
  UpdateChannel get updateChannel => _updateChannel;
  bool get checkForUpdatesOnStartup => _checkForUpdatesOnStartup;
  bool get autoOpenLastLibraryOnStartup => _autoOpenLastLibraryOnStartup;
  List<CupertinoHomePageConfiguration> get cupertinoHomePages =>
      List.unmodifiable(_cupertinoHomePages);
  Map<String, CupertinoHomePageConfiguration> get cupertinoSourceHomePages =>
      Map.unmodifiable(_cupertinoSourceHomePages);
  CupertinoHomePageSelection? get cupertinoHomePageSelection =>
      _cupertinoHomePageSelection;
  String get tmdbReadAccessToken =>
      _tmdbUserToken.isNotEmpty ? _tmdbUserToken : hasBuiltInTmdb ? _config.tmdbReadAccessToken : '';
  bool get hasBuiltInTmdb => _tmdbApiBaseUrl == 'https://api.themoviedb.org' && _config.tmdbReadAccessToken.isNotEmpty;
  bool get hasTmdbUserToken => _tmdbUserToken.isNotEmpty;
  String get tmdbApiBaseUrl => _tmdbApiBaseUrl;
  String get tmdbImageBaseUrl => _tmdbImageBaseUrl;
  String get tmdbLanguage => _tmdbLanguage;
  String get aiSubtitleApiBaseUrl => _aiSubtitleApiBaseUrl;
  String get aiSubtitleApiKey => _aiSubtitleApiKey;
  bool get hasAiSubtitleApiKey => _aiSubtitleApiKey.isNotEmpty;
  bool get isAiSubtitleConfigured {
    final uri = Uri.tryParse(_aiSubtitleApiBaseUrl);
    return AiSubtitleEndpointPolicy.isValidApiBaseUrl(uri) &&
        _aiSubtitleModel.trim().isNotEmpty &&
        (_aiSubtitleApiKey.trim().isNotEmpty ||
            !AiSubtitleEndpointPolicy.requiresApiKey(uri!));
  }
  bool get skipAiSubtitleCostWarning => _skipAiSubtitleCostWarning;
  String get aiSubtitleModel => _aiSubtitleModel;
  String get aiSubtitleTargetLanguage => _aiSubtitleTargetLanguage;
  bool get aiSubtitleBilingual => _aiSubtitleBilingual;
  int get aiSubtitleBatchSize => _aiSubtitleBatchSize;
  String get aiSubtitleCustomPrompt => _aiSubtitleCustomPrompt;
  int get aiSubtitleUsedTokens => _aiSubtitleUsedTokens;
  String get aiSpeechApiBaseUrl => _aiSpeechApiBaseUrl;
  String get aiSpeechApiKey => _aiSpeechApiKey;
  bool get hasAiSpeechApiKey => _aiSpeechApiKey.isNotEmpty;
  String get aiSpeechModel => _aiSpeechModel;
  String get aiSpeechLanguage => _aiSpeechLanguage;
  bool get aiSpeechTranslateAfterRecognition =>
      _aiSpeechTranslateAfterRecognition;

  Map<String, Object?> exportAiSubtitleBackupJson() => {
    'translationUrl': _aiSubtitleApiBaseUrl,
    'translationKey': _aiSubtitleApiKey,
    'translationModel': _aiSubtitleModel,
    'targetLanguage': _aiSubtitleTargetLanguage,
    'bilingual': _aiSubtitleBilingual,
    'batchSize': _aiSubtitleBatchSize,
    'customPrompt': _aiSubtitleCustomPrompt,
    'speechUrl': _aiSpeechApiBaseUrl,
    'speechKey': _aiSpeechApiKey,
    'speechModel': _aiSpeechModel,
    'speechLanguage': _aiSpeechLanguage,
    'translateAfterRecognition': _aiSpeechTranslateAfterRecognition,
  };

  void validateAiSubtitleBackupJson(Map<String, dynamic> value) {
    if (value.length != 12 ||
        value.keys.toSet().difference(const {
          'translationUrl',
          'translationKey',
          'translationModel',
          'targetLanguage',
          'bilingual',
          'batchSize',
          'customPrompt',
          'speechUrl',
          'speechKey',
          'speechModel',
          'speechLanguage',
          'translateAfterRecognition',
        }).isNotEmpty ||
        value['translationUrl'] is! String ||
        value['translationKey'] is! String ||
        value['translationModel'] is! String ||
        value['targetLanguage'] is! String ||
        value['bilingual'] is! bool ||
        value['batchSize'] is! int ||
        value['customPrompt'] is! String ||
        value['speechUrl'] is! String ||
        value['speechKey'] is! String ||
        value['speechModel'] is! String ||
        value['speechLanguage'] is! String ||
        value['translateAfterRecognition'] is! bool) {
      throw const FormatException('AI 字幕备份格式无效');
    }
    bool validUrl(String raw) {
      final uri = Uri.tryParse(raw);
      return AiSubtitleEndpointPolicy.isValidApiBaseUrl(uri) &&
          raw.length <= 512;
    }

    final speechUrl = value['speechUrl'] as String;
    final speechModel = value['speechModel'] as String;
    if (!validUrl(value['translationUrl'] as String) ||
        (value['translationModel'] as String).trim().isEmpty ||
        (value['translationModel'] as String).length > 128 ||
        (value['translationKey'] as String).length > 2048 ||
        !const {
          '简体中文',
          '繁體中文',
          'English',
          '日本語',
        }.contains(value['targetLanguage']) ||
        !const {10, 20, 30, 40}.contains(value['batchSize']) ||
        (value['customPrompt'] as String).length > 2000 ||
        (speechUrl.isEmpty != speechModel.isEmpty) ||
        (speechUrl.isNotEmpty && !validUrl(speechUrl)) ||
        speechModel.length > 128 ||
        (value['speechKey'] as String).length > 2048 ||
        !const {'', 'zh', 'en', 'ja', 'ko'}.contains(value['speechLanguage'])) {
      throw const FormatException('AI 字幕备份格式无效');
    }
  }

  Future<void> restoreAiSubtitleBackupJson(Map<String, dynamic> value) async {
    validateAiSubtitleBackupJson(value);
    await setAiSubtitleTranslationService(
      apiBaseUrl: value['translationUrl'] as String,
      model: value['translationModel'] as String,
      apiKey: value['translationKey'] as String,
    );
    await setAiSubtitlePresentation(
      targetLanguage: value['targetLanguage'] as String,
      bilingual: value['bilingual'] as bool,
      customPrompt: value['customPrompt'] as String,
    );
    await setAiSubtitleBatchSize(value['batchSize'] as int);
    final speechUrl = value['speechUrl'] as String;
    if (speechUrl.isEmpty) {
      await Future.wait([
        _storage.delete(key: _aiSpeechApiBaseUrlKey),
        _storage.delete(key: _aiSpeechApiKeyKey),
        _storage.delete(key: _aiSpeechModelKey),
      ]);
      _aiSpeechApiBaseUrl = '';
      _aiSpeechApiKey = '';
      _aiSpeechModel = '';
      notifyListeners();
    } else {
      await setAiSpeechService(
        apiBaseUrl: speechUrl,
        model: value['speechModel'] as String,
        apiKey: value['speechKey'] as String,
      );
    }
    await setAiSpeechLanguage(value['speechLanguage'] as String);
    await setAiSpeechTranslateAfterRecognition(
      value['translateAfterRecognition'] as bool,
    );
  }

  Future<void> setAiSpeechService({
    required String apiBaseUrl,
    required String model,
    String? apiKey,
  }) async {
    final uri = Uri.tryParse(apiBaseUrl.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.toString().length > 512 ||
        model.trim().isEmpty ||
        model.trim().length > 128 ||
        (apiKey?.length ?? 0) > 2048) {
      throw const FormatException('语音识别服务参数无效');
    }
    final normalizedUrl = uri.toString().replaceFirst(RegExp(r'/+$'), '');
    await _storage.write(key: _aiSpeechApiBaseUrlKey, value: normalizedUrl);
    await _storage.write(key: _aiSpeechModelKey, value: model.trim());
    if (apiKey != null) {
      if (apiKey.trim().isEmpty) {
        await _storage.delete(key: _aiSpeechApiKeyKey);
      } else {
        await _storage.write(key: _aiSpeechApiKeyKey, value: apiKey.trim());
      }
      _aiSpeechApiKey = apiKey.trim();
    }
    _aiSpeechApiBaseUrl = normalizedUrl;
    _aiSpeechModel = model.trim();
    notifyListeners();
  }

  Future<void> setAiSpeechLanguage(String language) async {
    if (!const {'', 'zh', 'en', 'ja', 'ko'}.contains(language)) {
      throw const FormatException('不支持的影片语言');
    }
    await _storage.write(key: _aiSpeechLanguageKey, value: language);
    _aiSpeechLanguage = language;
    notifyListeners();
  }

  Future<void> setAiSpeechTranslateAfterRecognition(bool value) async {
    await _storage.write(
      key: _aiSpeechTranslateAfterRecognitionKey,
      value: '$value',
    );
    _aiSpeechTranslateAfterRecognition = value;
    notifyListeners();
  }

  Future<void> setSkipAiSubtitleCostWarning(bool value) async {
    await _storage.write(
      key: _skipAiSubtitleCostWarningKey,
      value: '$value',
    );
    _skipAiSubtitleCostWarning = value;
    notifyListeners();
  }

  Future<void> setAiSubtitleTranslationService({
    required String apiBaseUrl,
    required String model,
    String? apiKey,
  }) async {
    final uri = Uri.tryParse(apiBaseUrl.trim());
    if (!AiSubtitleEndpointPolicy.isValidApiBaseUrl(uri)) {
      throw const FormatException('请输入有效的 HTTPS 或本地 HTTP API 地址');
    }
    final normalizedUrl = uri!.toString().replaceFirst(RegExp(r'/+$'), '');
    final normalizedModel = model.trim();
    if (normalizedModel.isEmpty ||
        normalizedModel.length > 128 ||
        normalizedUrl.length > 512 ||
        (apiKey?.length ?? 0) > 2048) {
      throw const FormatException('AI 翻译服务参数无效');
    }
    await _storage.write(key: _aiSubtitleApiBaseUrlKey, value: normalizedUrl);
    await _storage.write(key: _aiSubtitleModelKey, value: normalizedModel);
    if (apiKey != null) {
      if (apiKey.trim().isEmpty) {
        await _storage.delete(key: _aiSubtitleApiKeyKey);
      } else {
        await _storage.write(key: _aiSubtitleApiKeyKey, value: apiKey.trim());
      }
      _aiSubtitleApiKey = apiKey.trim();
    }
    _aiSubtitleApiBaseUrl = normalizedUrl;
    _aiSubtitleModel = normalizedModel;
    notifyListeners();
  }

  Future<void> setAiSubtitlePresentation({
    required String targetLanguage,
    required bool bilingual,
    required String customPrompt,
  }) async {
    if (!const {'简体中文', '繁體中文', 'English', '日本語'}.contains(targetLanguage) ||
        customPrompt.length > 2000) {
      throw const FormatException('AI 字幕显示参数无效');
    }
    await _storage.write(
      key: _aiSubtitleTargetLanguageKey,
      value: targetLanguage,
    );
    await _storage.write(key: _aiSubtitleBilingualKey, value: '$bilingual');
    await _storage.write(key: _aiSubtitleCustomPromptKey, value: customPrompt);
    _aiSubtitleTargetLanguage = targetLanguage;
    _aiSubtitleBilingual = bilingual;
    _aiSubtitleCustomPrompt = customPrompt;
    notifyListeners();
  }

  Future<void> setAiSubtitleBatchSize(int value) async {
    if (!const {10, 20, 30, 40}.contains(value)) {
      throw const FormatException('不支持的翻译批量大小');
    }
    await _storage.write(key: _aiSubtitleBatchSizeKey, value: '$value');
    _aiSubtitleBatchSize = value;
    notifyListeners();
  }

  Future<void> addAiSubtitleUsage(int tokens) {
    if (tokens <= 0) return Future.value();
    final write = _aiSubtitleUsageWrite.then((_) async {
      final next = _aiSubtitleUsedTokens + tokens;
      await _storage.write(key: _aiSubtitleUsedTokensKey, value: '$next');
      _aiSubtitleUsedTokens = next;
      notifyListeners();
    });
    _aiSubtitleUsageWrite = write.catchError((Object _) {});
    return write;
  }

  Future<void> resetAiSubtitleUsage() {
    final write = _aiSubtitleUsageWrite.then((_) async {
      await _storage.write(key: _aiSubtitleUsedTokensKey, value: '0');
      _aiSubtitleUsedTokens = 0;
      notifyListeners();
    });
    _aiSubtitleUsageWrite = write.catchError((Object _) {});
    return write;
  }

  Future<void> setTmdbUserToken(String token) async {
    final value = token.trim();
    if (value.length > 1024) throw const FormatException('TMDB 密钥过长');
    if (_tmdbUserToken == value) return;
    if (value.isEmpty) {
      await _storage.delete(key: _tmdbUserTokenKey);
    } else {
      await _storage.write(key: _tmdbUserTokenKey, value: value);
    }
    _tmdbUserToken = value;
    notifyListeners();
  }

  Future<void> setTmdbApiBaseUrl(String value) async {
    final normalized = _validTmdbBaseUrl(
      value,
      defaultValue: 'https://api.themoviedb.org',
    );
    if (_tmdbApiBaseUrl == normalized) return;
    await _storage.write(key: _tmdbApiBaseUrlKey, value: normalized);
    _tmdbApiBaseUrl = normalized;
    notifyListeners();
  }

  Future<void> setTmdbImageBaseUrl(String value) async {
    final normalized = _validTmdbBaseUrl(
      value,
      defaultValue: 'https://image.tmdb.org/t/p',
    );
    if (_tmdbImageBaseUrl == normalized) return;
    await _storage.write(key: _tmdbImageBaseUrlKey, value: normalized);
    _tmdbImageBaseUrl = normalized;
    notifyListeners();
  }

  Future<void> setTmdbLanguage(String value) async {
    if (!const {'', 'zh-CN', 'en-US', 'ja-JP'}.contains(value)) {
      throw const FormatException('不支持的 TMDB 资料语言');
    }
    if (_tmdbLanguage == value) return;
    await _storage.write(key: _tmdbLanguageKey, value: value);
    _tmdbLanguage = value;
    notifyListeners();
  }

  static String _validTmdbBaseUrl(
    String value, {
    required String defaultValue,
  }) {
    final normalized = value.trim().replaceFirst(RegExp(r'/+$'), '');
    if (normalized.isEmpty) return defaultValue;
    final uri = Uri.tryParse(normalized);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const FormatException('请输入有效的 HTTPS 地址');
    }
    return normalized;
  }

  bool get hasRestoredFromStorage => _hasRestoredFromStorage;

  PlaybackPreferences playbackPreferences() => PlaybackPreferences(
    autoPlayNext: _autoPlayNext,
    backgroundPlaybackBehavior: _backgroundPlaybackBehavior,
    mediaSessionEnabled: _mediaSessionEnabled,
    exoPreloadNextEpisode: _exoPreloadNextEpisode,
    exoStreamingCacheSize: _exoStreamingCacheSize,
    exoClearCacheAfterPlayback: _exoClearCacheAfterPlayback,
    introSkipPolicy: _introSkipPolicy,
    outroSkipPolicy: _outroSkipPolicy,
    defaultSpeed: _defaultSpeed,
    longPressSpeedEnabled: _longPressSpeedEnabled,
    longPressSpeed: _longPressSpeed,
    defaultResizeMode: _defaultResizeMode,
    seekStepSeconds: _seekStepSeconds,
    seekMode: _seekMode,
    controlOverlayDurationSeconds: _controlOverlayDurationSeconds,
    anime4kMode: _anime4kMode,
    mpvCustomConfiguration: _mpvCustomConfiguration,
    mpvGpuNextEnabled: _mpvGpuNextEnabled,
    mpvFastDecodeEnabled: _mpvFastDecodeEnabled,
    mpvDolbyVisionFixEnabled: _mpvDolbyVisionFixEnabled,
    mpvStretchImageSubtitlesEnabled: _mpvStretchImageSubtitlesEnabled,
    audioLanguage: _audioLanguage,
    subtitleLanguage: _subtitleLanguage,
    subtitleChineseConversion: _subtitleChineseConversion,
    secondarySubtitleLanguage: _secondarySubtitleLanguage,
    secondarySubtitlePosition: _secondarySubtitlePosition,
    primaryAssOverride: _primaryAssOverride,
    secondaryAssOverride: _secondaryAssOverride,
    subtitleScale: _subtitleScale,
    secondarySubtitleScale: _secondarySubtitleScale,
    subtitleBottomPadding: _subtitleBottomPadding,
    subtitleTopPadding: _subtitleTopPadding,
    subtitleBackgroundColor: _subtitleBackgroundColor,
    subtitleBackgroundOpacity: _subtitleBackgroundOpacity,
    subtitleDelayMilliseconds: _subtitleDelayMilliseconds,
    subtitleColor: _subtitleColor,
    subtitleOpacity: _subtitleOpacity,
    subtitleOutlineSize: _subtitleOutlineSize,
    subtitleShadowOffset: _subtitleShadowOffset,
    subtitleFontPath: _subtitleFontPath,
    subtitleFontFamily: _subtitleFontFamily,
    wifiMaxBitrateMbps: _wifiMaxBitrateMbps,
    mobileMaxBitrateMbps: _mobileMaxBitrateMbps,
    mpvBufferPreset: _mpvBufferPreset,
    exoBufferPreset: _exoBufferPreset,
    exoStartupBufferSeconds: _exoStartupBufferSeconds,
    exoHlsPrefetchEnabled: _exoHlsPrefetchEnabled,
    defaultOrientation: _defaultOrientation,
    centerDoubleTapEnabled: _centerDoubleTapEnabled,
    sideDoubleTapSeekEnabled: _sideDoubleTapSeekEnabled,
    horizontalSeekGestureEnabled: _horizontalSeekGestureEnabled,
    brightnessGestureEnabled: _brightnessGestureEnabled,
    volumeGestureEnabled: _volumeGestureEnabled,
    danmakuEnabled: _danmakuEnabled,
    danmakuFontSize: _danmakuFontSize,
    danmakuArea: _danmakuArea,
    danmakuVerticalPosition: _danmakuVerticalPosition,
    danmakuDuration: _danmakuDuration,
    danmakuShowTop: _danmakuShowTop,
    danmakuShowBottom: _danmakuShowBottom,
    danmakuShowScroll: _danmakuShowScroll,
    danmakuMaxRows: _danmakuMaxRows,
    danmakuScrollMaxRows: _danmakuScrollMaxRows,
    danmakuTopMaxRows: _danmakuTopMaxRows,
    danmakuBottomMaxRows: _danmakuBottomMaxRows,
    danmakuHeatmapEnabled: _danmakuHeatmapEnabled,
    danmakuConvertToSimplified: _danmakuConvertToSimplified,
    danmakuMatchPolicy: _danmakuMatchPolicy,
    mpvDecoderPreference: _mpvDecoderPreference,
    exoVideoDecoderPreference: _exoVideoDecoderPreference,
    exoAudioDecoderPreference: _exoAudioDecoderPreference,
    mpvBufferTimeLimit: _mpvBufferTimeLimit,
    mpvBufferByteLimit: _mpvBufferByteLimit,
    exoBufferTimeLimit: _exoBufferTimeLimit,
    exoBufferByteLimit: _exoBufferByteLimit,
    audioOutputMode: _audioOutputMode,
    danmakuOpacity: _danmakuOpacity,
    danmakuBold: _danmakuBold,
    danmakuStrokeWidth: _danmakuStrokeWidth,
    danmakuShadow: _danmakuShadow,
    danmakuOnBlackBars: _danmakuOnBlackBars,
    danmakuLineHeight: _danmakuLineHeight,
    danmakuAvoidOverlap: _danmakuAvoidOverlap,
    danmakuMergeDuplicates: _danmakuMergeDuplicates,
    danmakuFilterRules: _danmakuFilterRules,
    danmakuTimeOffsetMilliseconds: _danmakuTimeOffsetMilliseconds,
    playbackVersionPreference: _playbackVersionPreference,
    livePlaybackPreference: _livePlaybackPreference,
    exoLibassEnabled: _exoLibassEnabled,
  );

  MediaDisplayPreference mediaDisplayPreference(
    String serverId,
    String mediaId,
  ) =>
      _mediaDisplayPreferences[_mediaKey(serverId, mediaId)] ??
      const MediaDisplayPreference();

  DanmakuMatchMemory? danmakuMatchMemory(String serverId, String mediaId) =>
      _danmakuMatchMemories[_mediaKey(serverId, mediaId)];

  List<DanmakuMatchMemory> danmakuMatchMemoriesForServer(String serverId) {
    final normalized = serverId.trim();
    if (normalized.isEmpty) return const [];
    return _danmakuMatchMemories.entries
        .where((entry) => _keyServerId(entry.key) == normalized)
        .map((entry) => entry.value)
        .toList(growable: false);
  }

  int get danmakuSeasonCacheRevision => _danmakuSeasonCacheRevision;

  void _advanceDanmakuSeasonCacheRevision() {
    final now = DateTime.now().microsecondsSinceEpoch;
    _danmakuSeasonCacheRevision = now > _danmakuSeasonCacheRevision
        ? now
        : _danmakuSeasonCacheRevision + 1;
  }

  List<DanmakuSeasonOffset> danmakuSeasonOffsets({
    required String serverId,
    required String userId,
    required String seriesId,
    required String seasonId,
    String? endpointUrl,
  }) => _danmakuSeasonOffsets
      .where((rule) =>
          rule.serverId == serverId &&
          rule.userId == userId &&
          rule.seriesId == seriesId &&
          rule.seasonId == seasonId &&
          (endpointUrl == null || rule.endpointUrl == endpointUrl))
      .toList(growable: false);

  /// Resolves account defaults first, then series and item overrides.
  PlaybackSelectionPreference playbackSelection(
    String serverId,
    String userId,
    String mediaId, {
    String? seriesId,
  }) {
    final account =
        _playbackSelectionPreferences[_playbackSelectionKey(
          serverId,
          userId,
          PlaybackSelectionScope.account,
        )];
    final series =
        _playbackSelectionPreferences[_playbackSelectionKey(
          serverId,
          userId,
          PlaybackSelectionScope.series,
          seriesId,
        )];
    final item =
        _playbackSelectionPreferences[_playbackSelectionKey(
          serverId,
          userId,
          PlaybackSelectionScope.item,
          mediaId,
        )];
    return (item ?? const PlaybackSelectionPreference())
        .mergeOver(
          (series ?? const PlaybackSelectionPreference()).mergeOver(
            account ?? const PlaybackSelectionPreference(),
          ),
        )
        .onlyEnabled(
          source: _rememberVideoSource,
          quality: _rememberVideoQuality,
          audio: _rememberAudioTrack,
          subtitle: _rememberSubtitleTrack,
        );
  }

  Future<void> restore() {
    final revisionAtStart = _changeRevision;
    return _serializeRestoreOperation(() => _restoreImpl(revisionAtStart))
        .whenComplete(() {
          _savedDanmakuValues.clear();
          _hasRestoredFromStorage = true;
        });
  }

  @override
  void notifyListeners() {
    _changeRevision++;
    super.notifyListeners();
  }

  /// Coalesces slider-like preference writes while keeping each setter's
  /// returned future complete after the latest value reaches secure storage.
  Future<void> _writeDebounced(String key, String value) {
    final waiter = Completer<void>();
    _debounceValues[key] = value;
    _debounceWaiters.putIfAbsent(key, () => []).add(waiter);
    _debounceTimers[key]?.cancel();
    _debounceTimers[key] = Timer(
      _highFrequencyWriteDelay,
      () => unawaited(_flushDebounced(key)),
    );
    return waiter.future;
  }

  Future<void> _flushDebounced(String key) async {
    _debounceTimers.remove(key);
    final value = _debounceValues.remove(key);
    final waiters = _debounceWaiters.remove(key) ?? const [];
    if (value == null) {
      for (final waiter in waiters) {
        if (!waiter.isCompleted) waiter.complete();
      }
      return;
    }
    try {
      final previous = _debounceWriteTails[key] ?? Future<void>.value();
      final write = previous.then(
        (_) => _storage.write(key: key, value: value),
      );
      _debounceWriteTails[key] = write.catchError((Object _) {});
      await write;
      for (final waiter in waiters) {
        if (!waiter.isCompleted) waiter.complete();
      }
    } on Object catch (error, stackTrace) {
      for (final waiter in waiters) {
        if (!waiter.isCompleted) waiter.completeError(error, stackTrace);
      }
    }
  }

  Future<void> _setDanmakuDisplayValue<T extends Object>(
    String key,
    T value,
    T Function() read,
    void Function(T) apply,
  ) async {
    final previous = read();
    if (previous == value) return;
    _savedDanmakuValues.putIfAbsent(key, () => previous);
    apply(value);
    notifyListeners();
    try {
      await _writeDebounced(key, value.toString());
      _savedDanmakuValues[key] = value;
    } on Object {
      if (read() == value) {
        apply((_savedDanmakuValues[key] ?? previous) as T);
        notifyListeners();
      }
      rethrow;
    }
  }

  @override
  void dispose() {
    trakt.dispose();
    simkl.dispose();
    for (final timer in _debounceTimers.values) {
      timer.cancel();
    }
    _debounceTimers.clear();
    _debounceValues.clear();
    for (final waiters in _debounceWaiters.values) {
      for (final waiter in waiters) {
        if (!waiter.isCompleted) waiter.complete();
      }
    }
    _debounceWaiters.clear();
    super.dispose();
  }

  Future<void> setThemeMode(ThemeMode value) async {
    if (_themeMode == value) return;
    _themeMode = value;
    notifyListeners();
    await _storage.write(key: _themeModeKey, value: value.name);
  }

  Future<void> setMaterialDynamicColorEnabled(bool value) async {
    if (_materialDynamicColorEnabled == value) return;
    _materialDynamicColorEnabled = value;
    notifyListeners();
    await _storage.write(key: _materialDynamicColorEnabledKey, value: '$value');
  }

  Future<void> setAppPaletteStyle(AppPaletteStyle value) async {
    await setPaletteStyle(value);
  }

  Future<void> setPaletteStyle(AppPaletteStyle value) async {
    if (_paletteStyle == value) return;
    _paletteStyle = value;
    notifyListeners();
    await _storage.write(key: _paletteStyleKey, value: value.name);
  }

  Future<void> setColorSpec(AppColorSpec value) async {
    if (_colorSpec == value) return;
    _colorSpec = value;
    notifyListeners();
    await _storage.write(key: _colorSpecKey, value: value.name);
  }

  Future<void> setAppLocalePreference(AppLocalePreference value) async {
    if (_appLocalePreference == value) return;
    _appLocalePreference = value;
    notifyListeners();
    await _storage.write(key: _appLocaleKey, value: value.name);
  }

  Future<void> setAccentColor(Color? value) async {
    final nextColor = value == null ? null : _opaqueArgb(value);
    if (_accentColor == nextColor) return;
    final nextColors = List<int>.of(_accentColors);
    if (nextColor != null && !nextColors.contains(nextColor)) {
      if (nextColors.length >= maxAccentColors) return;
      nextColors.add(nextColor);
    }
    _accentColor = nextColor;
    _accentColors = nextColors;
    notifyListeners();
    await _writeAccentPreferences();
  }

  Future<void> addAccentColor(Color value) async {
    final nextColor = _opaqueArgb(value);
    if (_accentColors.contains(nextColor)) {
      await setAccentColor(Color(nextColor));
      return;
    }
    if (_accentColors.length >= maxAccentColors) return;
    _accentColors = [..._accentColors, nextColor];
    _accentColor = nextColor;
    notifyListeners();
    await _writeAccentPreferences();
  }

  Future<void> removeAccentColor(Color value) async {
    final target = _opaqueArgb(value);
    if (!_accentColors.contains(target)) return;
    _accentColors = _accentColors.where((color) => color != target).toList();
    if (_accentColor == target) _accentColor = null;
    notifyListeners();
    await _writeAccentPreferences();
  }

  Future<void> resetAccentColors() async {
    final defaults = List<int>.of(defaultAccentColors);
    if (_accentColor == null && _sameColors(_accentColors, defaults)) return;
    _accentColor = null;
    _accentColors = defaults;
    notifyListeners();
    await _writeAccentPreferences();
  }

  Future<void> setNavigationMode(AppNavigationMode value) async {
    if (_navigationMode == value) return;
    _navigationMode = value;
    notifyListeners();
    await _storage.write(key: _navigationModeKey, value: value.name);
  }

  Future<void> setBottomNavigationStyle(AppBottomNavigationStyle value) async {
    if (_bottomNavigationStyle == value) return;
    _bottomNavigationStyle = value;
    notifyListeners();
    await _storage.write(key: _bottomNavigationStyleKey, value: value.name);
  }

  Future<void> setAutoHideBottomNavigation(bool value) async {
    if (_autoHideBottomNavigation == value) return;
    _autoHideBottomNavigation = value;
    notifyListeners();
    await _storage.write(
      key: _autoHideBottomNavigationKey,
      value: value.toString(),
    );
  }

  Future<void> setShowFeaturedCarousel(bool value) async {
    if (_showFeaturedCarousel == value) return;
    _showFeaturedCarousel = value;
    notifyListeners();
    await _storage.write(
      key: _showFeaturedCarouselKey,
      value: value.toString(),
    );
  }

  Future<void> setShowPosterRatings(bool value) async {
    if (_showPosterRatings == value) return;
    _showPosterRatings = value;
    notifyListeners();
    await _storage.write(key: _showPosterRatingsKey, value: value.toString());
  }

  Future<void> setShowSeriesEpisodeCounts(bool value) async {
    if (_showSeriesEpisodeCounts == value) return;
    _showSeriesEpisodeCounts = value;
    notifyListeners();
    await _storage.write(
      key: _showSeriesEpisodeCountsKey,
      value: value.toString(),
    );
  }

  Future<void> setAutoOpenLastLibraryOnStartup(bool value) async {
    if (_autoOpenLastLibraryOnStartup == value) return;
    _autoOpenLastLibraryOnStartup = value;
    notifyListeners();
    await _storage.write(
      key: _autoOpenLastLibraryOnStartupKey,
      value: value.toString(),
    );
  }

  Future<void> setCupertinoHomePages(
    List<CupertinoHomePageConfiguration> value,
  ) async {
    final normalized = CupertinoHomePageConfiguration.listFromJson(
      value.map((entry) => entry.toJson()).toList(),
    );
    if (normalized == null) {
      throw const FormatException('Invalid Cupertino home pages.');
    }
    final previous = _cupertinoHomePages;
    _cupertinoHomePages = normalized;
    notifyListeners();
    try {
      await _storage.write(
        key: _cupertinoHomePagesKey,
        value: jsonEncode(normalized.map((entry) => entry.toJson()).toList()),
      );
    } on Object {
      _cupertinoHomePages = previous;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> setCupertinoSourceHomePage(
    String serverId,
    CupertinoHomePageConfiguration? page,
  ) async {
    final normalizedServerId = serverId.trim();
    if (normalizedServerId.isEmpty || normalizedServerId.length > 128) {
      throw const FormatException('Invalid Cupertino source page server.');
    }
    final next = Map<String, CupertinoHomePageConfiguration>.of(
      _cupertinoSourceHomePages,
    );
    if (page == null) {
      next.remove(normalizedServerId);
    } else {
      next[normalizedServerId] = page;
    }
    final normalized = CupertinoHomePageConfiguration.sourceMapFromJson({
      for (final entry in next.entries) entry.key: entry.value.toJson(),
    });
    if (normalized == null) {
      throw const FormatException('Invalid Cupertino source home pages.');
    }
    final previous = _cupertinoSourceHomePages;
    _cupertinoSourceHomePages = normalized;
    notifyListeners();
    try {
      await _storage.write(
        key: _cupertinoSourceHomePagesKey,
        value: jsonEncode({
          for (final entry in normalized.entries)
            entry.key: entry.value.toJson(),
        }),
      );
    } on Object {
      _cupertinoSourceHomePages = previous;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> setCupertinoHomePageSelection(
    CupertinoHomePageSelection? value,
  ) async {
    final normalized = value == null
        ? null
        : CupertinoHomePageSelection.fromJson(value.toJson());
    if (value != null && normalized == null) {
      throw const FormatException('Invalid Cupertino home page selection.');
    }
    final previous = _cupertinoHomePageSelection;
    _cupertinoHomePageSelection = normalized;
    notifyListeners();
    try {
      if (normalized == null) {
        await _storage.delete(key: _cupertinoHomePageSelectionKey);
      } else {
        await _storage.write(
          key: _cupertinoHomePageSelectionKey,
          value: jsonEncode(normalized.toJson()),
        );
      }
    } on Object {
      _cupertinoHomePageSelection = previous;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> setMotionPreference(AppMotionPreference value) async {
    if (_motionPreference == value) return;
    _motionPreference = value;
    notifyListeners();
    await _storage.write(key: _motionPreferenceKey, value: value.name);
  }

  Future<void> setPageTransition(AppPageTransition value) async {
    if (_pageTransition == value) return;
    _pageTransition = value;
    notifyListeners();
    await _storage.write(key: _pageTransitionKey, value: value.name);
  }

  Future<void> setAmoledDarkMode(bool value) async {
    if (_amoledDarkMode == value) return;
    _amoledDarkMode = value;
    notifyListeners();
    await _storage.write(key: _amoledDarkModeKey, value: value.toString());
  }

  Future<void> setFontScale(AppFontScale value) async {
    if (_fontScale == value) return;
    _fontScale = value;
    notifyListeners();
    await _storage.write(key: _fontScaleKey, value: value.name);
  }

  Future<void> setPosterSize(PosterSize value) async {
    if (_posterSize == value) return;
    _posterSize = value;
    notifyListeners();
    await _storage.write(key: _posterSizeKey, value: value.name);
  }

  Future<void> setListDensity(ListDensity value) async {
    if (_listDensity == value) return;
    _listDensity = value;
    notifyListeners();
    await _storage.write(key: _listDensityKey, value: value.name);
  }

  Future<void> setImageQuality(ImageQuality value) async {
    if (_imageQuality == value) return;
    _imageQuality = value;
    notifyListeners();
    await _storage.write(key: _imageQualityKey, value: value.name);
  }

  Future<void> setImageCacheLimit(ImageCacheLimit value) async {
    if (_imageCacheLimit == value) return;
    _imageCacheLimit = value;
    notifyListeners();
    await _storage.write(key: _imageCacheLimitKey, value: value.name);
  }

  Future<void> setImageCacheExpiry(CacheExpiry value) async {
    if (_imageCacheExpiry == value) return;
    _imageCacheExpiry = value;
    notifyListeners();
    await _storage.write(key: _imageCacheExpiryKey, value: value.name);
  }

  Future<void> setMediaDataCacheEnabled(bool value) async {
    if (_mediaDataCacheEnabled == value) return;
    _mediaDataCacheEnabled = value;
    notifyListeners();
    await _storage.write(
      key: _mediaDataCacheEnabledKey,
      value: value.toString(),
    );
  }

  Future<void> setMediaDataCacheExpiry(CacheExpiry value) async {
    if (_mediaDataCacheExpiry == value) return;
    _mediaDataCacheExpiry = value;
    notifyListeners();
    await _storage.write(key: _mediaDataCacheExpiryKey, value: value.name);
  }

  Future<void> setShowDetailArtwork(bool value) async {
    if (_showDetailArtwork == value) return;
    _showDetailArtwork = value;
    notifyListeners();
    await _storage.write(key: _showDetailArtworkKey, value: value.toString());
  }

  Future<void> setSearchHistoryEnabled(bool value) async {
    if (_searchHistoryEnabled == value) return;
    _searchHistoryEnabled = value;
    notifyListeners();
    await _storage.write(
      key: _searchHistoryEnabledKey,
      value: value.toString(),
    );
  }

  Future<void> setAggregateMaxRows(int value) async {
    if (!_aggregateMaxRowsValues.contains(value)) {
      throw ArgumentError.value(value, 'value');
    }
    if (_aggregateMaxRows == value) return;
    _aggregateMaxRows = value;
    notifyListeners();
    await _storage.write(key: _aggregateMaxRowsKey, value: value.toString());
  }

  Future<void> setShowSearchTechnicalTags(bool value) async {
    if (_showSearchTechnicalTags == value) return;
    _showSearchTechnicalTags = value;
    notifyListeners();
    await _storage.write(
      key: _showSearchTechnicalTagsKey,
      value: value.toString(),
    );
  }

  Future<void> setOfflineDownloadNetworkPolicy(
    OfflineDownloadNetworkPolicy value,
  ) async {
    if (_offlineDownloadNetworkPolicy == value) return;
    _offlineDownloadNetworkPolicy = value;
    notifyListeners();
    await _storage.write(
      key: _offlineDownloadNetworkPolicyKey,
      value: value.name,
    );
  }

  Future<void> setOfflineDownloadStorageReserve(
    OfflineDownloadStorageReserve value,
  ) async {
    if (_offlineDownloadStorageReserve == value) return;
    _offlineDownloadStorageReserve = value;
    notifyListeners();
    await _storage.write(
      key: _offlineDownloadStorageReserveKey,
      value: value.name,
    );
  }

  Future<void> setPlayerEngine(PlayerEnginePreference value) async {
    if (_playerEngine == value) return;
    _playerEngine = value;
    notifyListeners();
    await _storage.write(key: _playerEngineKey, value: value.name);
  }

  Future<void> setPlaybackVersionPreference(
    PlaybackVersionPreference value,
  ) async {
    if (_playbackVersionPreference == value) return;
    _playbackVersionPreference = value;
    notifyListeners();
    await _storage.write(key: _playbackVersionPreferenceKey, value: value.name);
  }

  Future<void> setLivePlaybackPreference(LivePlaybackPreference value) async {
    if (_livePlaybackPreference == value) return;
    _livePlaybackPreference = value;
    notifyListeners();
    await _storage.write(key: _livePlaybackPreferenceKey, value: value.name);
  }

  Future<void> setAutoPlayNext(bool value) async {
    if (_autoPlayNext == value) return;
    _autoPlayNext = value;
    notifyListeners();
    await _storage.write(key: _autoPlayNextKey, value: value.toString());
  }

  Future<void> setRememberVideoSource(bool value) async {
    if (_rememberVideoSource == value) return;
    _rememberVideoSource = value;
    notifyListeners();
    await _storage.write(key: _rememberVideoSourceKey, value: '$value');
  }

  Future<void> setRememberVideoQuality(bool value) async {
    if (_rememberVideoQuality == value) return;
    _rememberVideoQuality = value;
    notifyListeners();
    await _storage.write(key: _rememberVideoQualityKey, value: '$value');
  }

  Future<void> setRememberAudioTrack(bool value) async {
    if (_rememberAudioTrack == value) return;
    _rememberAudioTrack = value;
    notifyListeners();
    await _storage.write(key: _rememberAudioTrackKey, value: '$value');
  }

  Future<void> setRememberSubtitleTrack(bool value) async {
    if (_rememberSubtitleTrack == value) return;
    _rememberSubtitleTrack = value;
    notifyListeners();
    await _storage.write(key: _rememberSubtitleTrackKey, value: '$value');
  }

  Future<void> setCalendarPastDays(int value) async {
    if (value < 0 || value > 90 || _calendarPastDays == value) return;
    _calendarPastDays = value;
    notifyListeners();
    await _storage.write(key: _calendarPastDaysKey, value: '$value');
  }

  Future<void> setCalendarFutureDays(int value) async {
    if (value < 7 || value > 90 || _calendarFutureDays == value) return;
    _calendarFutureDays = value;
    notifyListeners();
    await _storage.write(key: _calendarFutureDaysKey, value: '$value');
  }

  Future<void> hideCalendarShow(int traktId, String title) async {
    if (traktId <= 0 || title.trim().isEmpty) return;
    final updated = {..._calendarHiddenShows, traktId: title.trim()};
    await _storage.write(
      key: _calendarHiddenShowsKey,
      value: jsonEncode(updated.map((id, name) => MapEntry('$id', name))),
    );
    _calendarHiddenShows = updated;
    notifyListeners();
  }

  Future<void> setCalendarHideWatched(bool value) async {
    if (_calendarHideWatched == value) return;
    await _storage.write(key: _calendarHideWatchedKey, value: '$value');
    _calendarHideWatched = value;
    notifyListeners();
  }

  Future<void> setCarouselExclusionRules(String value) async {
    final rules = value.trim();
    if (rules.length > 1024) throw const FormatException('轮播排除规则过长');
    if (_carouselExclusionRules == rules) return;
    await _storage.write(key: _carouselExclusionRulesKey, value: rules);
    _carouselExclusionRules = rules;
    notifyListeners();
  }

  Future<void> setCalendarBangumiEnabled(bool value) async {
    if (_calendarBangumiEnabled == value) return;
    await _storage.write(key: _calendarBangumiEnabledKey, value: '$value');
    _calendarBangumiEnabled = value;
    notifyListeners();
  }

  Future<void> setCalendarPublicTraktUsername(String value) async {
    final username = value.trim();
    if (username.length > 64 || username.contains('/')) {
      throw const FormatException('Trakt 用户名无效');
    }
    if (_calendarPublicTraktUsername == username) return;
    await _storage.write(key: _calendarPublicTraktUsernameKey, value: username);
    _calendarPublicTraktUsername = username;
    notifyListeners();
  }

  Future<void> setCalendarServerSources(Set<CalendarServerSource> value) async {
    if (setEquals(_calendarServerSources, value)) return;
    await _storage.write(
      key: _calendarServerSourcesKey,
      value: jsonEncode(value.map((source) => source.name).toList()),
    );
    _calendarServerSources = Set.unmodifiable(value);
    notifyListeners();
  }

  Future<void> showCalendarShow(int traktId) async {
    if (!_calendarHiddenShows.containsKey(traktId)) return;
    final updated = {..._calendarHiddenShows}..remove(traktId);
    await _storage.write(
      key: _calendarHiddenShowsKey,
      value: jsonEncode(updated.map((id, name) => MapEntry('$id', name))),
    );
    _calendarHiddenShows = updated;
    notifyListeners();
  }

  Future<void> setBackgroundPlaybackBehavior(
    BackgroundPlaybackBehavior value,
  ) async {
    if (_backgroundPlaybackBehavior == value) return;
    _backgroundPlaybackBehavior = value;
    notifyListeners();
    await _storage.write(
      key: _backgroundPlaybackBehaviorKey,
      value: value.name,
    );
  }

  Future<void> setAutoPictureInPicture(bool value) async {
    if (_autoPictureInPicture == value) return;
    _autoPictureInPicture = value;
    notifyListeners();
    await _storage.write(key: _autoPictureInPictureKey, value: '$value');
  }

  Future<void> setMediaSessionEnabled(bool value) async {
    if (_mediaSessionEnabled == value) return;
    _mediaSessionEnabled = value;
    notifyListeners();
    await _storage.write(key: _mediaSessionEnabledKey, value: '$value');
  }

  Future<void> setExoPreloadNextEpisode(bool value) async {
    if (_exoPreloadNextEpisode == value) return;
    _exoPreloadNextEpisode = value;
    notifyListeners();
    await _storage.write(key: _exoPreloadNextEpisodeKey, value: '$value');
  }

  Future<void> setExoStreamingCacheSize(StreamingCacheSize value) async {
    if (_exoStreamingCacheSize == value) return;
    _exoStreamingCacheSize = value;
    notifyListeners();
    await _storage.write(key: _exoStreamingCacheSizeKey, value: value.name);
  }

  Future<void> setExoClearCacheAfterPlayback(bool value) async {
    if (_exoClearCacheAfterPlayback == value) return;
    _exoClearCacheAfterPlayback = value;
    notifyListeners();
    await _storage.write(key: _exoClearCacheAfterPlaybackKey, value: '$value');
  }

  Future<void> setIntroSkipPolicy(SegmentSkipPolicy value) async {
    if (_introSkipPolicy == value) return;
    _introSkipPolicy = value;
    notifyListeners();
    await _storage.write(key: _introSkipPolicyKey, value: value.name);
  }

  Future<({int? introStartMs, int? introEndMs, int? outroStartMs})>
  manualSkipMarkers(
    String serverId,
    String itemId,
  ) async {
    final raw = await _storage.read(
      key: 'manual_skip_markers_v1_${serverId}_$itemId',
    );
    if (raw == null) {
      return (introStartMs: null, introEndMs: null, outroStartMs: null);
    }
    final data = jsonDecode(raw) as Map<String, dynamic>;
    return (
      introStartMs: data['introStartMs'] as int?,
      introEndMs: data['introEndMs'] as int?,
      outroStartMs: data['outroStartMs'] as int?,
    );
  }

  Future<void> setManualSkipMarker(
    String serverId,
    String itemId, {
    int? introStartMs,
    int? introEndMs,
    int? outroStartMs,
  }) async {
    final current = await manualSkipMarkers(serverId, itemId);
    await _storage.write(
      key: 'manual_skip_markers_v1_${serverId}_$itemId',
      value: jsonEncode({
        'introStartMs': introStartMs ?? current.introStartMs,
        'introEndMs': introEndMs ?? current.introEndMs,
        'outroStartMs': outroStartMs ?? current.outroStartMs,
      }),
    );
  }

  Future<void> clearManualSkipMarker(
    String serverId,
    String itemId, {
    required bool intro,
  }) async {
    final current = await manualSkipMarkers(serverId, itemId);
    await _storage.write(
      key: 'manual_skip_markers_v1_${serverId}_$itemId',
      value: jsonEncode({
        'introStartMs': intro ? null : current.introStartMs,
        'introEndMs': intro ? null : current.introEndMs,
        'outroStartMs': intro ? current.outroStartMs : null,
      }),
    );
  }

  Future<void> setOutroSkipPolicy(SegmentSkipPolicy value) async {
    if (_outroSkipPolicy == value) return;
    _outroSkipPolicy = value;
    notifyListeners();
    await _storage.write(key: _outroSkipPolicyKey, value: value.name);
  }

  Future<void> setDefaultOrientation(PlayerDefaultOrientation value) async {
    if (_defaultOrientation == value) return;
    _defaultOrientation = value;
    notifyListeners();
    await _storage.write(key: _defaultOrientationKey, value: value.name);
  }

  Future<void> setCenterDoubleTapEnabled(bool value) async {
    if (_centerDoubleTapEnabled == value) return;
    _centerDoubleTapEnabled = value;
    notifyListeners();
    await _storage.write(
      key: _centerDoubleTapEnabledKey,
      value: value.toString(),
    );
  }

  Future<void> setSideDoubleTapSeekEnabled(bool value) async {
    if (_sideDoubleTapSeekEnabled == value) return;
    _sideDoubleTapSeekEnabled = value;
    notifyListeners();
    await _storage.write(
      key: _sideDoubleTapSeekEnabledKey,
      value: value.toString(),
    );
  }

  Future<void> setHorizontalSeekGestureEnabled(bool value) async {
    if (_horizontalSeekGestureEnabled == value) return;
    _horizontalSeekGestureEnabled = value;
    notifyListeners();
    await _storage.write(
      key: _horizontalSeekGestureEnabledKey,
      value: value.toString(),
    );
  }

  Future<void> setBrightnessGestureEnabled(bool value) async {
    if (_brightnessGestureEnabled == value) return;
    _brightnessGestureEnabled = value;
    notifyListeners();
    await _storage.write(
      key: _brightnessGestureEnabledKey,
      value: value.toString(),
    );
  }

  Future<void> setVolumeGestureEnabled(bool value) async {
    if (_volumeGestureEnabled == value) return;
    _volumeGestureEnabled = value;
    notifyListeners();
    await _storage.write(
      key: _volumeGestureEnabledKey,
      value: value.toString(),
    );
  }

  Future<void> setDefaultSpeed(double value) async {
    if (!_defaultSpeedValues.contains(value) || _defaultSpeed == value) return;
    _defaultSpeed = value;
    notifyListeners();
    await _writeDebounced(_defaultSpeedKey, value.toString());
  }

  Future<void> setDefaultResizeMode(String value) async {
    if (_defaultResizeMode == value) return;
    _defaultResizeMode = value;
    notifyListeners();
    await _storage.write(key: _defaultResizeModeKey, value: value);
  }

  Future<void> setLongPressSpeedEnabled(bool value) async {
    if (_longPressSpeedEnabled == value) return;
    _longPressSpeedEnabled = value;
    notifyListeners();
    await _storage.write(
      key: _longPressSpeedEnabledKey,
      value: value.toString(),
    );
  }

  Future<void> setLongPressSpeed(double value) async {
    if (!_longPressSpeedValues.contains(value) || _longPressSpeed == value) {
      return;
    }
    _longPressSpeed = value;
    notifyListeners();
    await _writeDebounced(_longPressSpeedKey, value.toString());
  }

  Future<void> setSeekMode(SeekMode value) async {
    if (_seekMode == value) return;
    _seekMode = value;
    notifyListeners();
    await _storage.write(key: _seekModeKey, value: value.name);
  }

  Future<void> setSeekStepSeconds(int value) async {
    if (_seekStepSeconds == value) return;
    _seekStepSeconds = value;
    notifyListeners();
    await _writeDebounced(_seekStepSecondsKey, value.toString());
  }

  Future<void> setControlOverlayDurationSeconds(int value) async {
    if (!_controlOverlayDurationSecondsValues.contains(value) ||
        _controlOverlayDurationSeconds == value) {
      return;
    }
    _controlOverlayDurationSeconds = value;
    notifyListeners();
    await _writeDebounced(_controlOverlayDurationSecondsKey, value.toString());
  }

  Future<void> setPlayerUiPreferences(PlayerUiPreferences value) async {
    if (value.rewindSeconds < 1 ||
        value.rewindSeconds > 60 ||
        value.forwardSeconds < 1 ||
        value.forwardSeconds > 60) {
      return;
    }
    _playerUiPreferences = value;
    notifyListeners();
    final write = _playerUiWriteTail.then((_) async {
      await _storage.write(
        key: _playerUiPreferencesKey,
        value: jsonEncode(value.toJson()),
      );
      _savedPlayerUiPreferences = value;
    });
    _playerUiWriteTail = write.catchError((Object _) {});
    try {
      await write;
    } on Object {
      if (identical(_playerUiPreferences, value)) {
        _playerUiPreferences = _savedPlayerUiPreferences;
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<void> setAnime4kMode(Anime4kMode value) async {
    if (_anime4kMode == value) return;
    _anime4kMode = value;
    notifyListeners();
    await _storage.write(key: _anime4kModeKey, value: value.name);
  }

  Future<void> setMpvCustomConfiguration(String value) async {
    if (value.length > 256 * 1024) {
      throw const FormatException('mpv.conf 不能超过 256 KB');
    }
    final normalized = value.replaceAll('\r\n', '\n');
    for (final entry in normalized.split('\n').indexed) {
      final line = entry.$2.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final separator = line.indexOf('=');
      if (separator <= 0) {
        throw FormatException(
          'mpv.conf 第 ${entry.$1 + 1} 行需要 name=value',
        );
      }
    }
    MpvCustomConfiguration.parse(normalized);
    if (_mpvCustomConfiguration == normalized) return;
    final previous = _mpvCustomConfiguration;
    _mpvCustomConfiguration = normalized;
    notifyListeners();
    try {
      await _storage.write(key: _mpvCustomConfigurationKey, value: normalized);
    } on Object {
      if (_mpvCustomConfiguration == normalized) {
        _mpvCustomConfiguration = previous;
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<void> setMpvGpuNextEnabled(bool value) => _setMpvBooleanPreference(
    value,
    current: _mpvGpuNextEnabled,
    key: _mpvGpuNextEnabledKey,
    update: (next) => _mpvGpuNextEnabled = next,
  );

  Future<void> setMpvFastDecodeEnabled(bool value) => _setMpvBooleanPreference(
    value,
    current: _mpvFastDecodeEnabled,
    key: _mpvFastDecodeEnabledKey,
    update: (next) => _mpvFastDecodeEnabled = next,
  );

  Future<void> setMpvDolbyVisionFixEnabled(bool value) =>
      _setMpvBooleanPreference(
        value,
        current: _mpvDolbyVisionFixEnabled,
        key: _mpvDolbyVisionFixEnabledKey,
        update: (next) => _mpvDolbyVisionFixEnabled = next,
      );

  Future<void> setMpvStretchImageSubtitlesEnabled(bool value) =>
      _setMpvBooleanPreference(
        value,
        current: _mpvStretchImageSubtitlesEnabled,
        key: _mpvStretchImageSubtitlesEnabledKey,
        update: (next) => _mpvStretchImageSubtitlesEnabled = next,
      );

  Future<void> _setMpvBooleanPreference(
    bool value, {
    required bool current,
    required String key,
    required ValueChanged<bool> update,
  }) async {
    if (current == value) return;
    update(value);
    notifyListeners();
    await _storage.write(key: key, value: value.toString());
  }

  Future<void> setAudioLanguage(TrackLanguagePreference value) async {
    if (_audioLanguage == value) return;
    _audioLanguage = value;
    notifyListeners();
    await _storage.write(key: _audioLanguageKey, value: value.name);
  }

  Future<void> setSubtitleLanguage(TrackLanguagePreference value) async {
    if (_subtitleLanguage == value) return;
    _subtitleLanguage = value;
    notifyListeners();
    await _storage.write(key: _subtitleLanguageKey, value: value.name);
  }

  Future<void> setSubtitleChineseConversion(
    SubtitleChineseConversionPreference value,
  ) async {
    if (_subtitleChineseConversion == value) return;
    _subtitleChineseConversion = value;
    notifyListeners();
    final ready = _subtitleChineseConversionWriteQueue.then<void>(
      (_) {}, onError: (Object _, StackTrace _) {},
    );
    final operation = ready.then((_) =>
        _storage.write(key: _subtitleChineseConversionKey, value: value.name));
    _subtitleChineseConversionWriteQueue = operation;
    try {
      await operation;
      _savedSubtitleChineseConversion = value;
    } on Object {
      if (_subtitleChineseConversion == value) {
        _subtitleChineseConversion = _savedSubtitleChineseConversion;
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<void> setSecondarySubtitleLanguage(
    TrackLanguagePreference value,
  ) async {
    if (_secondarySubtitleLanguage == value) return;
    _secondarySubtitleLanguage = value;
    notifyListeners();
    await _storage.write(key: _secondarySubtitleLanguageKey, value: value.name);
  }

  Future<void> setSecondarySubtitlePosition(int value) async {
    if (value < 0 || value > 150 || _secondarySubtitlePosition == value) return;
    _secondarySubtitlePosition = value;
    notifyListeners();
    await _storage.write(key: _secondarySubtitlePositionKey, value: '$value');
  }

  Future<void> setPrimaryAssOverride(SubtitleAssOverride value) async {
    if (_primaryAssOverride == value) return;
    _primaryAssOverride = value;
    notifyListeners();
    await _storage.write(key: _primaryAssOverrideKey, value: value.name);
  }

  Future<void> setSecondaryAssOverride(SubtitleAssOverride value) async {
    if (_secondaryAssOverride == value) return;
    _secondaryAssOverride = value;
    notifyListeners();
    await _storage.write(key: _secondaryAssOverrideKey, value: value.name);
  }

  Future<void> setSubtitleScale(double value) async {
    if (!_isSubtitleScale(value) || _subtitleScale == value) return;
    _subtitleScale = value;
    notifyListeners();
    await _writeDebounced(_subtitleScaleKey, value.toString());
  }

  Future<void> setSecondarySubtitleScale(double value) async {
    if (!_isSubtitleScale(value) || _secondarySubtitleScale == value) return;
    _secondarySubtitleScale = value;
    notifyListeners();
    await _writeDebounced(_secondarySubtitleScaleKey, value.toString());
  }

  Future<void> setSubtitleBottomPadding(double value) async {
    if (!_isSubtitleBottomPadding(value) || _subtitleBottomPadding == value) {
      return;
    }
    _subtitleBottomPadding = value;
    notifyListeners();
    await _writeDebounced(_subtitleBottomPaddingKey, value.toString());
  }

  Future<void> setSubtitleTopPadding(double value) async {
    if (value < 0 || value > .3 || _subtitleTopPadding == value) return;
    _subtitleTopPadding = value;
    notifyListeners();
    await _writeDebounced(_subtitleTopPaddingKey, '$value');
  }

  Future<void> setSubtitleBackgroundColor(int value) async {
    if (!_isSubtitleColor(value) || _subtitleBackgroundColor == value) return;
    _subtitleBackgroundColor = value;
    notifyListeners();
    await _storage.write(key: _subtitleBackgroundColorKey, value: '$value');
  }

  Future<void> setSubtitleBackgroundOpacity(double value) async {
    if (value < 0 || value > 1 || _subtitleBackgroundOpacity == value) return;
    _subtitleBackgroundOpacity = value;
    notifyListeners();
    await _writeDebounced(_subtitleBackgroundOpacityKey, '$value');
  }

  Future<void> setSubtitleDelayMilliseconds(int value) async {
    if (!_isSubtitleDelay(value) || _subtitleDelayMilliseconds == value) return;
    _subtitleDelayMilliseconds = value;
    notifyListeners();
    await _writeDebounced(_subtitleDelayKey, value.toString());
  }

  Future<void> setSubtitleColor(int value) async {
    if (!_isSubtitleColor(value) || _subtitleColor == value) return;
    _subtitleColor = value;
    notifyListeners();
    await _storage.write(key: _subtitleColorKey, value: value.toString());
  }

  Future<void> setSubtitleOpacity(double value) async {
    if (!_isSubtitleOpacity(value) || _subtitleOpacity == value) return;
    _subtitleOpacity = value;
    notifyListeners();
    await _writeDebounced(_subtitleOpacityKey, value.toString());
  }

  Future<void> setSubtitleOutlineSize(double value) async {
    if (!_isSubtitleOutlineSize(value) || _subtitleOutlineSize == value) {
      return;
    }
    _subtitleOutlineSize = value;
    notifyListeners();
    await _writeDebounced(_subtitleOutlineSizeKey, value.toString());
  }

  Future<void> setSubtitleShadowOffset(double value) async {
    if (!_isSubtitleShadowOffset(value) || _subtitleShadowOffset == value) {
      return;
    }
    _subtitleShadowOffset = value;
    notifyListeners();
    await _writeDebounced(_subtitleShadowOffsetKey, value.toString());
  }

  Future<void> setSubtitleFont({
    required String path,
    required String family,
    required String fileName,
  }) async {
    if (_subtitleFontPath == path &&
        _subtitleFontFamily == family &&
        _subtitleFontFileName == fileName) {
      return;
    }
    _subtitleFontPath = path;
    _subtitleFontFamily = family;
    _subtitleFontFileName = fileName;
    notifyListeners();
    await Future.wait([
      _storage.write(key: _subtitleFontPathKey, value: path),
      _storage.write(key: _subtitleFontFamilyKey, value: family),
      _storage.write(key: _subtitleFontFileNameKey, value: fileName),
    ]);
  }

  Future<void> clearSubtitleFont() async {
    if (_subtitleFontPath == null &&
        _subtitleFontFamily == null &&
        _subtitleFontFileName == null) {
      return;
    }
    _subtitleFontPath = null;
    _subtitleFontFamily = null;
    _subtitleFontFileName = null;
    notifyListeners();
    await Future.wait([
      _storage.delete(key: _subtitleFontPathKey),
      _storage.delete(key: _subtitleFontFamilyKey),
      _storage.delete(key: _subtitleFontFileNameKey),
    ]);
  }

  Future<void> resetSubtitleStyle() async {
    if (_subtitleScale == 1 &&
        _secondarySubtitleScale == 1 &&
        _subtitleBottomPadding == .08 &&
        _subtitleTopPadding == .05 &&
        _subtitleBackgroundColor == 0xFF000000 &&
        _subtitleBackgroundOpacity == 0 &&
        _subtitleColor == 0xFFFFFFFF &&
        _subtitleOpacity == 1.0 &&
        _subtitleOutlineSize == 2.5 &&
        _subtitleShadowOffset == 1.0) {
      return;
    }
    _subtitleScale = 1;
    _secondarySubtitleScale = 1;
    _subtitleBottomPadding = .08;
    _subtitleTopPadding = .05;
    _subtitleBackgroundColor = 0xFF000000;
    _subtitleBackgroundOpacity = 0;
    _subtitleColor = 0xFFFFFFFF;
    _subtitleOpacity = 1.0;
    _subtitleOutlineSize = 2.5;
    _subtitleShadowOffset = 1.0;
    _changeRevision++;
    await Future.wait([
      _storage.write(key: _subtitleScaleKey, value: '1.0'),
      _storage.write(key: _secondarySubtitleScaleKey, value: '1.0'),
      _storage.write(key: _subtitleBottomPaddingKey, value: '0.08'),
      _storage.write(key: _subtitleTopPaddingKey, value: '0.05'),
      _storage.write(key: _subtitleBackgroundColorKey, value: '4278190080'),
      _storage.write(key: _subtitleBackgroundOpacityKey, value: '0.0'),
      _storage.write(key: _subtitleColorKey, value: '4294967295'),
      _storage.write(key: _subtitleOpacityKey, value: '1.0'),
      _storage.write(key: _subtitleOutlineSizeKey, value: '2.5'),
      _storage.write(key: _subtitleShadowOffsetKey, value: '1.0'),
    ]);
    notifyListeners();
  }

  Future<void> setWifiMaxBitrateMbps(int value) async {
    if (!_maxBitrateMbpsValues.contains(value) ||
        _wifiMaxBitrateMbps == value) {
      return;
    }
    _wifiMaxBitrateMbps = value;
    notifyListeners();
    await _writeDebounced(_wifiMaxBitrateMbpsKey, value.toString());
  }

  Future<void> setMobileMaxBitrateMbps(int value) async {
    if (!_maxBitrateMbpsValues.contains(value) ||
        _mobileMaxBitrateMbps == value) {
      return;
    }
    _mobileMaxBitrateMbps = value;
    notifyListeners();
    await _writeDebounced(_mobileMaxBitrateMbpsKey, value.toString());
  }

  Future<void> setBufferPreset(BufferPreset value) async {
    if (_bufferPreset == value) return;
    _bufferPreset = value;
    notifyListeners();
    await _storage.write(key: _bufferPresetKey, value: value.name);
  }

  Future<void> setDecoderPreference(DecoderPreference value) async {
    if (_decoderPreference == value) return;
    _decoderPreference = value;
    notifyListeners();
    await _storage.write(key: _decoderPreferenceKey, value: value.name);
  }

  Future<void> setMpvDecoderPreference(DecoderPreference value) async {
    if (_mpvDecoderPreference == value) return;
    _mpvDecoderPreference = value;
    notifyListeners();
    await _storage.write(key: _mpvDecoderPreferenceKey, value: value.name);
  }

  Future<void> setExoVideoDecoderPreference(DecoderPreference value) async {
    if (_exoVideoDecoderPreference == value) return;
    _exoVideoDecoderPreference = value;
    notifyListeners();
    await _storage.write(key: _exoVideoDecoderPreferenceKey, value: value.name);
  }

  Future<void> setExoAudioDecoderPreference(DecoderPreference value) async {
    if (_exoAudioDecoderPreference == value) return;
    _exoAudioDecoderPreference = value;
    notifyListeners();
    await _storage.write(key: _exoAudioDecoderPreferenceKey, value: value.name);
  }

  Future<void> setMpvBufferPreset(BufferPreset value) async {
    if (_mpvBufferPreset == value) return;
    _mpvBufferPreset = value;
    notifyListeners();
    await _storage.write(key: _mpvBufferPresetKey, value: value.name);
  }

  Future<void> setExoBufferPreset(BufferPreset value) async {
    if (_exoBufferPreset == value) return;
    _exoBufferPreset = value;
    notifyListeners();
    await _storage.write(key: _exoBufferPresetKey, value: value.name);
  }

  Future<void> setExoStartupBufferSeconds(int value) async {
    if (!_exoStartupBufferSecondsValues.contains(value) ||
        _exoStartupBufferSeconds == value) {
      return;
    }
    _exoStartupBufferSeconds = value;
    notifyListeners();
    await _storage.write(key: _exoStartupBufferSecondsKey, value: '$value');
  }

  Future<void> setExoHlsPrefetchEnabled(bool value) async {
    if (_exoHlsPrefetchEnabled == value) return;
    _exoHlsPrefetchEnabled = value;
    notifyListeners();
    await _storage.write(key: _exoHlsPrefetchEnabledKey, value: '$value');
  }

  Future<void> setExoLibassEnabled(bool value) async {
    if (_exoLibassEnabled == value) return;
    _exoLibassEnabled = value;
    notifyListeners();
    await _storage.write(key: _exoLibassEnabledKey, value: value.toString());
  }

  Future<void> setBufferTimeLimit(BufferTimeLimit value) async {
    if (_bufferTimeLimit == value) return;
    _bufferTimeLimit = value;
    notifyListeners();
    await _storage.write(key: _bufferTimeLimitKey, value: value.name);
  }

  Future<void> setBufferByteLimit(BufferByteLimit value) async {
    if (_bufferByteLimit == value) return;
    _bufferByteLimit = value;
    notifyListeners();
    await _storage.write(key: _bufferByteLimitKey, value: value.name);
  }

  Future<void> setMpvBufferTimeLimit(BufferTimeLimit value) async {
    if (_mpvBufferTimeLimit == value) return;
    _mpvBufferTimeLimit = value;
    notifyListeners();
    await _storage.write(key: _mpvBufferTimeLimitKey, value: value.name);
  }

  Future<void> setMpvBufferByteLimit(BufferByteLimit value) async {
    if (_mpvBufferByteLimit == value) return;
    _mpvBufferByteLimit = value;
    notifyListeners();
    await _storage.write(key: _mpvBufferByteLimitKey, value: value.name);
  }

  Future<void> setExoBufferTimeLimit(BufferTimeLimit value) async {
    if (_exoBufferTimeLimit == value) return;
    _exoBufferTimeLimit = value;
    notifyListeners();
    await _storage.write(key: _exoBufferTimeLimitKey, value: value.name);
  }

  Future<void> setExoBufferByteLimit(BufferByteLimit value) async {
    if (_exoBufferByteLimit == value) return;
    _exoBufferByteLimit = value;
    notifyListeners();
    await _storage.write(key: _exoBufferByteLimitKey, value: value.name);
  }

  Future<void> setAudioOutputMode(AudioOutputMode value) async {
    if (_audioOutputMode == value) return;
    _audioOutputMode = value;
    notifyListeners();
    await _storage.write(key: _audioOutputModeKey, value: value.name);
  }

  Future<void> setMusicReplayGainMode(MusicReplayGainMode value) async {
    if (_musicReplayGainMode == value) return;
    await _storage.write(key: _musicReplayGainModeKey, value: value.name);
    _musicReplayGainMode = value;
    notifyListeners();
  }

  Future<void> setMusicSoundPreferences(MusicSoundPreferences value) async {
    await _storage.write(
      key: _musicSoundPreferencesKey,
      value: jsonEncode(value.toJson()),
    );
    _musicSoundPreferences = value;
    notifyListeners();
  }

  Future<void> setMusicCacheEnabled(bool value) async {
    if (_musicCacheEnabled == value) return;
    await _storage.write(key: _musicCacheEnabledKey, value: '$value');
    _musicCacheEnabled = value;
    notifyListeners();
  }

  Future<void> setMusicCacheSize(MusicCacheSize value) async {
    if (_musicCacheSize == value) return;
    await _storage.write(key: _musicCacheSizeKey, value: value.name);
    _musicCacheSize = value;
    notifyListeners();
  }

  Future<void> setDanmakuEnabled(bool value) async {
    if (_danmakuEnabled == value) return;
    _danmakuEnabled = value;
    notifyListeners();
    await _storage.write(key: _danmakuEnabledKey, value: value.toString());
  }

  Future<void> setDanmakuFontSize(double value) async {
    if (!_validDanmakuFontSize(value) || _danmakuFontSize == value) {
      return;
    }
    await _setDanmakuDisplayValue(
      _danmakuFontSizeKey,
      value,
      () => _danmakuFontSize,
      (next) => _danmakuFontSize = next,
    );
  }

  Future<void> setDanmakuArea(double value) async {
    if (!_danmakuAreaValues.contains(value) || _danmakuArea == value) return;
    await _setDanmakuDisplayValue(
      _danmakuAreaKey,
      value,
      () => _danmakuArea,
      (next) => _danmakuArea = next,
    );
  }

  Future<void> setDanmakuVerticalPosition(double value) async {
    if (!value.isFinite ||
        value < 0 ||
        value > .2 ||
        _danmakuVerticalPosition == value) {
      return;
    }
    await _setDanmakuDisplayValue(
      _danmakuVerticalPositionKey,
      value,
      () => _danmakuVerticalPosition,
      (next) => _danmakuVerticalPosition = next,
    );
  }

  Future<void> setDanmakuDuration(double value) async {
    if (!_validDanmakuDuration(value) || _danmakuDuration == value) {
      return;
    }
    await _setDanmakuDisplayValue(
      _danmakuDurationKey,
      value,
      () => _danmakuDuration,
      (next) => _danmakuDuration = next,
    );
  }

  Future<void> setDanmakuShowTop(bool value) async {
    if (_danmakuShowTop == value) return;
    await _setDanmakuDisplayValue(
      _danmakuShowTopKey,
      value,
      () => _danmakuShowTop,
      (next) => _danmakuShowTop = next,
    );
  }

  Future<void> setDanmakuShowBottom(bool value) async {
    if (_danmakuShowBottom == value) return;
    await _setDanmakuDisplayValue(
      _danmakuShowBottomKey,
      value,
      () => _danmakuShowBottom,
      (next) => _danmakuShowBottom = next,
    );
  }

  Future<void> setDanmakuShowScroll(bool value) async {
    if (_danmakuShowScroll == value) return;
    await _setDanmakuDisplayValue(
      _danmakuShowScrollKey,
      value,
      () => _danmakuShowScroll,
      (next) => _danmakuShowScroll = next,
    );
  }

  Future<void> setDanmakuMaxRows(int value) async {
    if (!_validDanmakuMaxRows(value) || _danmakuMaxRows == value) {
      return;
    }
    _danmakuMaxRows = value;
    notifyListeners();
    await _writeDebounced(_danmakuMaxRowsKey, value.toString());
  }

  Future<void> setDanmakuScrollMaxRows(int value) async {
    if (!_validDanmakuMaxRows(value) || _danmakuScrollMaxRows == value) {
      return;
    }
    await _setDanmakuDisplayValue(
      _danmakuScrollMaxRowsKey,
      value,
      () => _danmakuScrollMaxRows,
      (next) => _danmakuScrollMaxRows = next,
    );
  }

  Future<void> setDanmakuTopMaxRows(int value) async {
    if (!_validDanmakuMaxRows(value) || _danmakuTopMaxRows == value) {
      return;
    }
    _danmakuTopMaxRows = value;
    notifyListeners();
    await _writeDebounced(_danmakuTopMaxRowsKey, value.toString());
  }

  Future<void> setDanmakuBottomMaxRows(int value) async {
    if (!_validDanmakuMaxRows(value) || _danmakuBottomMaxRows == value) {
      return;
    }
    _danmakuBottomMaxRows = value;
    notifyListeners();
    await _writeDebounced(_danmakuBottomMaxRowsKey, value.toString());
  }

  Future<void> setDanmakuHeatmapEnabled(bool value) async {
    if (_danmakuHeatmapEnabled == value) return;
    await _setDanmakuDisplayValue(
      _danmakuHeatmapEnabledKey,
      value,
      () => _danmakuHeatmapEnabled,
      (next) => _danmakuHeatmapEnabled = next,
    );
  }

  Future<void> setDanmakuConvertToSimplified(bool value) async {
    if (_danmakuConvertToSimplified == value) return;
    await _setDanmakuDisplayValue(
      _danmakuConvertToSimplifiedKey,
      value,
      () => _danmakuConvertToSimplified,
      (next) => _danmakuConvertToSimplified = next,
    );
  }

  Future<void> setDanmakuMatchPolicy(DanmakuMatchPolicy value) async {
    if (_danmakuMatchPolicy == value) return;
    _danmakuMatchPolicy = value;
    notifyListeners();
    await _storage.write(key: _danmakuMatchPolicyKey, value: value.name);
  }

  Future<void> setDanmakuOpacity(double value) async {
    if (!_validDanmakuOpacity(value) || _danmakuOpacity == value) {
      return;
    }
    await _setDanmakuDisplayValue(
      _danmakuOpacityKey,
      value,
      () => _danmakuOpacity,
      (next) => _danmakuOpacity = next,
    );
  }

  Future<void> setDanmakuBold(bool value) async {
    if (_danmakuBold == value) return;
    await _setDanmakuDisplayValue(
      _danmakuBoldKey,
      value,
      () => _danmakuBold,
      (next) => _danmakuBold = next,
    );
  }

  Future<void> setDanmakuStrokeWidth(double value) async {
    if (!_danmakuStrokeWidthValues.contains(value) ||
        _danmakuStrokeWidth == value) {
      return;
    }
    _danmakuStrokeWidth = value;
    notifyListeners();
    await _storage.write(key: _danmakuStrokeWidthKey, value: '$value');
  }

  Future<void> setDanmakuShadow(double value) async {
    if (!_danmakuShadowValues.contains(value) || _danmakuShadow == value) {
      return;
    }
    _danmakuShadow = value;
    notifyListeners();
    await _storage.write(key: _danmakuShadowKey, value: '$value');
  }

  Future<void> setDanmakuOnBlackBars(bool value) async {
    if (_danmakuOnBlackBars == value) return;
    _danmakuOnBlackBars = value;
    notifyListeners();
    await _storage.write(key: _danmakuOnBlackBarsKey, value: '$value');
  }

  Future<void> setDanmakuLineHeight(double value) async {
    if (!_validDanmakuLineHeight(value) || _danmakuLineHeight == value) {
      return;
    }
    await _setDanmakuDisplayValue(
      _danmakuLineHeightKey,
      value,
      () => _danmakuLineHeight,
      (next) => _danmakuLineHeight = next,
    );
  }

  Future<void> setDanmakuAvoidOverlap(bool value) async {
    if (_danmakuAvoidOverlap == value) return;
    _danmakuAvoidOverlap = value;
    notifyListeners();
    await _storage.write(key: _danmakuAvoidOverlapKey, value: '$value');
  }

  Future<void> setDanmakuMergeDuplicates(bool value) async {
    if (_danmakuMergeDuplicates == value) return;
    await _setDanmakuDisplayValue(
      _danmakuMergeDuplicatesKey,
      value,
      () => _danmakuMergeDuplicates,
      (next) => _danmakuMergeDuplicates = next,
    );
  }

  Future<void> setDanmakuFilterRules(Iterable<DanmakuFilterRule> values) async {
    final normalized = _normalizeDanmakuFilterRules(values);
    if (_sameFilterRules(_danmakuFilterRules, normalized)) return;
    await _writeDebounced(
      _danmakuFilterRulesKey,
      jsonEncode(normalized.map((rule) => rule.toJson()).toList()),
    );
    _danmakuFilterRules = normalized;
    notifyListeners();
  }

  Future<void> setDanmakuTimeOffsetMilliseconds(int value) async {
    if (value < _danmakuTimeOffsetMinimum ||
        value > _danmakuTimeOffsetMaximum ||
        _danmakuTimeOffsetMilliseconds == value) {
      return;
    }
    await _setDanmakuDisplayValue(
      _danmakuTimeOffsetKey,
      value,
      () => _danmakuTimeOffsetMilliseconds,
      (next) => _danmakuTimeOffsetMilliseconds = next,
    );
  }

  Future<void> setMediaDisplayPreference(
    String serverId,
    String mediaId,
    MediaDisplayPreference value,
  ) async {
    final key = _mediaKey(serverId, mediaId);
    if (key.isEmpty) return;
    final current = _mediaDisplayPreferences[key];
    if (value.isEmpty ? current == null : current == value) return;
    _savedMediaDisplayPreferences ??= _mediaDisplayPreferences;
    final next = Map<String, MediaDisplayPreference>.of(
      _mediaDisplayPreferences,
    );
    if (value.isEmpty) {
      next.remove(key);
    } else {
      next[key] = value;
    }
    _mediaDisplayPreferences = _boundedMediaPreferences(next);
    notifyListeners();
    await _writeMediaDisplayPreferences();
  }

  Future<void> resetMediaDisplayPreference(String serverId, String mediaId) =>
      setMediaDisplayPreference(
        serverId,
        mediaId,
        const MediaDisplayPreference(),
      );

  Future<void> resetAllMediaDisplayPreferences() async {
    if (_mediaDisplayPreferences.isEmpty) return;
    final next = <String, MediaDisplayPreference>{};
    for (final entry in _mediaDisplayPreferences.entries) {
      final preference = entry.value.copyWith(
        clearResizeMode: true,
        clearBrightness: true,
        clearVideoZoom: true,
      );
      if (!preference.isEmpty) next[entry.key] = preference;
    }
    if (next.length == _mediaDisplayPreferences.length &&
        next.entries.every((entry) =>
            _mediaDisplayPreferences[entry.key] == entry.value)) {
      return;
    }
    _savedMediaDisplayPreferences ??= _mediaDisplayPreferences;
    _mediaDisplayPreferences = next;
    notifyListeners();
    await _writeMediaDisplayPreferences();
  }

  Future<void> removeServerMediaPreferences(String serverId) async {
    final normalized = serverId.trim();
    if (normalized.isEmpty) return;
    final nextDisplay = <String, MediaDisplayPreference>{};
    for (final entry in _mediaDisplayPreferences.entries) {
      if (_keyServerId(entry.key) != normalized) {
        nextDisplay[entry.key] = entry.value;
      }
    }
    final nextMatches = <String, DanmakuMatchMemory>{};
    for (final entry in _danmakuMatchMemories.entries) {
      if (_keyServerId(entry.key) != normalized) {
        nextMatches[entry.key] = entry.value;
      }
    }
    final nextSeasonOffsets = _danmakuSeasonOffsets
        .where((rule) => rule.serverId != normalized)
        .toList(growable: false);
    final nextPlaybackSelections = <String, PlaybackSelectionPreference>{};
    for (final entry in _playbackSelectionPreferences.entries) {
      if (_playbackSelectionServerId(entry.key) != normalized) {
        nextPlaybackSelections[entry.key] = entry.value;
      }
    }
    if (nextDisplay.length == _mediaDisplayPreferences.length &&
        nextMatches.length == _danmakuMatchMemories.length &&
        nextSeasonOffsets.length == _danmakuSeasonOffsets.length &&
        nextPlaybackSelections.length == _playbackSelectionPreferences.length) {
      return;
    }
    _savedMediaDisplayPreferences ??= _mediaDisplayPreferences;
    _mediaDisplayPreferences = nextDisplay;
    _danmakuMatchMemories = nextMatches;
    if (nextSeasonOffsets.length != _danmakuSeasonOffsets.length) {
      _danmakuSeasonOffsets = List.unmodifiable(nextSeasonOffsets);
      _advanceDanmakuSeasonCacheRevision();
    }
    _playbackSelectionPreferences = nextPlaybackSelections;
    notifyListeners();
    await Future.wait([
      _writeMediaDisplayPreferences(),
      _writeDanmakuMatchMemories(),
      _writeDanmakuSeasonOffsets(),
      _writePlaybackSelectionPreferences(),
    ]);
  }

  Future<void> setDanmakuMatchMemory(
    String serverId,
    String mediaId,
    DanmakuMatchMemory value,
  ) async {
    final key = _mediaKey(serverId, mediaId);
    if (key.isEmpty) return;
    if (_danmakuMatchMemories[key] == value) return;
    final next = Map<String, DanmakuMatchMemory>.of(_danmakuMatchMemories)
      ..[key] = value;
    _danmakuMatchMemories = _boundedDanmakuMatchMemories(next);
    notifyListeners();
    await _writeDanmakuMatchMemories();
  }

  Future<int> invalidateDanmakuMatchCache() async {
    _advanceDanmakuSeasonCacheRevision();
    final revision = _danmakuSeasonCacheRevision;
    notifyListeners();
    await _writeDanmakuSeasonOffsets();
    return revision;
  }

  Future<int> setDanmakuSeasonOffset(DanmakuSeasonOffset value) async {
    if (_danmakuSeasonOffsetsFromBackup([value.toJson()]) == null) {
      throw ArgumentError('Invalid confirmed danmaku season offset.');
    }
    final next = _danmakuSeasonOffsets.where((rule) =>
        rule.serverId != value.serverId || rule.userId != value.userId ||
        rule.seriesId != value.seriesId || rule.seasonId != value.seasonId ||
        rule.endpointUrl != value.endpointUrl).toList();
    if (next.length >= maxDanmakuSeasonOffsets) {
      throw StateError('弹幕季级记忆已满，请先清除不需要的规则');
    }
    next.add(value);
    final previous = _danmakuSeasonOffsets;
    final snapshot = List<DanmakuSeasonOffset>.unmodifiable(next);
    _danmakuSeasonOffsets = snapshot;
    _advanceDanmakuSeasonCacheRevision();
    final revision = _danmakuSeasonCacheRevision;
    notifyListeners();
    try {
      await _writeDanmakuSeasonOffsets();
    } on Object {
      if (identical(_danmakuSeasonOffsets, snapshot)) {
        _danmakuSeasonOffsets = previous;
        notifyListeners();
      }
      rethrow;
    }
    return revision;
  }

  Future<int> clearDanmakuSeasonOffsets({
    required String serverId,
    required String userId,
    required String seriesId,
    required String seasonId,
    String? endpointUrl,
  }) async {
    final next = _danmakuSeasonOffsets.where((rule) =>
        rule.serverId != serverId || rule.userId != userId ||
        rule.seriesId != seriesId || rule.seasonId != seasonId ||
        (endpointUrl != null && rule.endpointUrl != endpointUrl)).toList();
    final removed = _danmakuSeasonOffsets.length - next.length;
    if (removed == 0) return 0;
    final previous = _danmakuSeasonOffsets;
    final snapshot = List<DanmakuSeasonOffset>.unmodifiable(next);
    _danmakuSeasonOffsets = snapshot;
    _advanceDanmakuSeasonCacheRevision();
    notifyListeners();
    try {
      await _writeDanmakuSeasonOffsets();
    } on Object {
      if (identical(_danmakuSeasonOffsets, snapshot)) {
        _danmakuSeasonOffsets = previous;
        notifyListeners();
      }
      rethrow;
    }
    return removed;
  }

  /// Replaces the record at one explicit scope. Callers should provide a
  /// partial preference when only one choice changed.
  Future<void> setPlaybackSelection(
    String serverId,
    String userId,
    PlaybackSelectionScope scope,
    PlaybackSelectionPreference value, {
    String? scopeId,
  }) async {
    final key = _playbackSelectionKey(serverId, userId, scope, scopeId);
    if (key.isEmpty) return;
    final next = Map<String, PlaybackSelectionPreference>.of(
      _playbackSelectionPreferences,
    );
    if (value.isEmpty) {
      next.remove(key);
    } else {
      next[key] = value;
    }
    _playbackSelectionPreferences = _boundedPlaybackSelectionPreferences(next);
    notifyListeners();
    await _writePlaybackSelectionPreferences();
  }

  /// Adds the explicitly supplied fields without discarding choices already
  /// stored at the same scope.
  Future<void> updatePlaybackSelection(
    String serverId,
    String userId,
    PlaybackSelectionScope scope,
    PlaybackSelectionPreference value, {
    String? scopeId,
  }) {
    final key = _playbackSelectionKey(serverId, userId, scope, scopeId);
    if (key.isEmpty) return Future<void>.value();
    final enabledValue = value.onlyEnabled(
      source: _rememberVideoSource,
      quality: _rememberVideoQuality,
      audio: _rememberAudioTrack,
      subtitle: _rememberSubtitleTrack,
    );
    if (enabledValue.isEmpty) return Future<void>.value();
    final current = _playbackSelectionPreferences[key];
    return setPlaybackSelection(
      serverId,
      userId,
      scope,
      enabledValue.mergeOver(current ?? const PlaybackSelectionPreference()),
      scopeId: scopeId,
    );
  }

  /// Persists [preference] for [itemId] and—only when [seriesId] is present—
  /// for its enclosing series/folder scope, without polluting account defaults.
  Future<void> rememberScopedPlaybackSelection({
    required String serverId,
    required String userId,
    required String itemId,
    String? seriesId,
    required PlaybackSelectionPreference preference,
  }) async {
    if (preference.isEmpty ||
        serverId.trim().isEmpty ||
        userId.trim().isEmpty) {
      return;
    }
    await updatePlaybackSelection(
      serverId,
      userId,
      PlaybackSelectionScope.item,
      preference,
      scopeId: itemId,
    );
    final normalizedSeriesId = seriesId?.trim();
    if (normalizedSeriesId != null && normalizedSeriesId.isNotEmpty) {
      await updatePlaybackSelection(
        serverId,
        userId,
        PlaybackSelectionScope.series,
        preference,
        scopeId: normalizedSeriesId,
      );
    }
  }

  Future<void> setDanmuApiEndpoints(List<DanmuApiEndpoint> value) async {
    if (value.length > maxDanmuApiEndpoints) {
      throw ArgumentError.value(value, 'value', 'Too many danmu_api endpoints');
    }
    final normalized = <DanmuApiEndpoint>[];
    final urls = <String>{};
    for (final endpoint in value) {
      final parsed = DanmuApiEndpoint.tryParse(
        name: endpoint.name,
        baseUrl: endpoint.baseUrl,
        enabled: endpoint.enabled,
        appId: endpoint.appId,
        appSecret: endpoint.appSecret,
      );
      if (parsed == null || !urls.add(parsed.baseUrl)) {
        throw ArgumentError.value(value, 'value', 'Invalid danmu_api endpoint');
      }
      normalized.add(parsed);
    }
    if (_sameDanmuApiEndpoints(_danmuApiEndpoints, normalized)) return;
    _danmuApiEndpoints = List<DanmuApiEndpoint>.unmodifiable(normalized);
    notifyListeners();
    await _storage.write(
      key: _danmuApiEndpointsKey,
      value: jsonEncode(
        normalized.map((endpoint) => endpoint.toJson()).toList(),
      ),
    );
  }

  Future<void> setServerListSort(ServerListSort value) async {
    if (_serverListSort == value) return;
    _serverListSort = value;
    notifyListeners();
    await _storage.write(key: _serverListSortKey, value: value.name);
  }

  Future<void> setServerListLayout(ServerListLayout value) async {
    if (_serverListLayout == value) return;
    _serverListLayout = value;
    notifyListeners();
    await _storage.write(key: _serverListLayoutKey, value: value.name);
  }

  Future<void> setShowServerUserNames(bool value) async {
    if (_showServerUserNames == value) return;
    _showServerUserNames = value;
    notifyListeners();
    await _storage.write(key: _showServerUserNamesKey, value: '$value');
  }

  Future<void> setShowServerLastOpened(bool value) async {
    if (_showServerLastOpened == value) return;
    _showServerLastOpened = value;
    notifyListeners();
    await _storage.write(key: _showServerLastOpenedKey, value: '$value');
  }

  Future<void> setShowPrivateServers(bool value) async {
    if (_showPrivateServers == value) return;
    _showPrivateServers = value;
    notifyListeners();
    await _storage.write(key: _showPrivateServersKey, value: '$value');
  }

  Future<void> setShowServerStatistics(bool value) async {
    if (_showServerStatistics == value) return;
    _showServerStatistics = value;
    notifyListeners();
    await _storage.write(key: _showServerStatisticsKey, value: '$value');
  }

  Future<void> setShowResourceSearch(bool value) async {
    if (_showResourceSearch == value) return;
    _showResourceSearch = value;
    notifyListeners();
    await _storage.write(key: _showResourceSearchKey, value: '$value');
  }

  Future<void> setHideResourceFolderFilter(bool value) async {
    if (_hideResourceFolderFilter == value) return;
    _hideResourceFolderFilter = value;
    notifyListeners();
    await _storage.write(key: _hideResourceFolderFilterKey, value: '$value');
  }

  Future<void> setServerFolder(String serverId, String? folder) async {
    final normalizedServerId = serverId.trim();
    if (normalizedServerId.isEmpty) return;
    final normalized = folder?.trim() ?? '';
    if (normalized.isEmpty) {
      if (_serverFolders.remove(normalizedServerId) == null) return;
    } else if (_serverFolders[normalizedServerId] == normalized) {
      return;
    } else {
      _serverFolders[normalizedServerId] = normalized;
    }
    notifyListeners();
    await _writeDebounced(_serverFoldersKey, jsonEncode(_serverFolders));
  }

  Future<void> setUpdateChannel(UpdateChannel value) async {
    if (_updateChannel == value) return;
    await _storage.write(key: _updateChannelKey, value: value.name);
    _updateChannel = value;
    notifyListeners();
  }

  Future<void> setCheckForUpdatesOnStartup(bool value) async {
    if (_checkForUpdatesOnStartup == value) return;
    _checkForUpdatesOnStartup = value;
    notifyListeners();
    await _storage.write(key: _checkForUpdatesOnStartupKey, value: '$value');
  }

  Future<T> _serializeRestoreOperation<T>(Future<T> Function() operation) {
    final result = _restoreOperationQueue.then<T>((_) => operation());
    _restoreOperationQueue = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  Future<void> _writeAccentPreferences() async {
    await Future.wait([
      _storage.write(
        key: _accentColorKey,
        value: _accentColor?.toString() ?? 'system',
      ),
      _storage.write(key: _accentColorsKey, value: jsonEncode(_accentColors)),
    ]);
  }

  static bool _isSubtitleScale(double? value) =>
      value != null &&
      value.isFinite &&
      value >= _subtitleScaleMinimum &&
      value <= _subtitleScaleMaximum;

  static bool _isSubtitleBottomPadding(double? value) =>
      value != null &&
      value.isFinite &&
      value >= _subtitleBottomPaddingMinimum &&
      value <= _subtitleBottomPaddingMaximum;

  static bool _isSubtitleDelay(int? value) =>
      value != null &&
      value >= _subtitleDelayMinimum &&
      value <= _subtitleDelayMaximum;

  static bool _isSubtitleColor(int? value) =>
      value != null && value >= 0 && value <= 0xFFFFFFFF;

  static bool _isSubtitleOpacity(double? value) =>
      value != null &&
      value.isFinite &&
      value >= _subtitleOpacityMinimum &&
      value <= _subtitleOpacityMaximum;

  static bool _isSubtitleOutlineSize(double? value) =>
      value != null &&
      value.isFinite &&
      value >= _subtitleOutlineMinimum &&
      value <= _subtitleOutlineMaximum;

  static bool _isSubtitleShadowOffset(double? value) =>
      value != null &&
      value.isFinite &&
      value >= _subtitleShadowMinimum &&
      value <= _subtitleShadowMaximum;

  static T? _enumFor<T extends Enum>(String? name, Iterable<T> values) {
    if (name == null) return null;
    for (final value in values) {
      if (value.name == name) return value;
    }
    return null;
  }

  static int _opaqueArgb(Color value) => value.toARGB32() | 0xFF000000;

  static bool _isAccentArgb(int value) =>
      value >= 0xFF000000 && value <= 0xFFFFFFFF;

  static int? _accentColorFor(String? value) {
    if (value == null || value == 'system') return null;
    final parsed = int.tryParse(value);
    return parsed != null && _isAccentArgb(parsed) ? parsed : null;
  }

  static List<int>? _accentColorsFor(String? value) {
    if (value == null) return null;
    try {
      return _accentColorsFromBackup(jsonDecode(value));
    } on FormatException {
      return null;
    }
  }

  static List<int>? _accentColorsFromBackup(Object? value) {
    if (value is! List || value.length > maxAccentColors) return null;
    final colors = <int>[];
    final seen = <int>{};
    for (final raw in value) {
      if (raw is! int || !_isAccentArgb(raw) || !seen.add(raw)) {
        return null;
      }
      colors.add(raw);
    }
    return colors;
  }

  static bool _sameColors(List<int> left, List<int> right) {
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      if (left[index] != right[index]) return false;
    }
    return true;
  }

  static String _mediaKey(String serverId, String mediaId) {
    final server = serverId.trim();
    final media = mediaId.trim();
    if (server.isEmpty ||
        media.isEmpty ||
        server.contains('\u0000') ||
        media.contains('\u0000')) {
      return '';
    }
    return '$server\u0000$media';
  }

  static String _keyServerId(String key) {
    final split = key.indexOf('\u0000');
    return split < 0 ? '' : key.substring(0, split);
  }

  static String _playbackSelectionKey(
    String serverId,
    String userId,
    PlaybackSelectionScope scope, [
    String? scopeId,
  ]) {
    final server = serverId.trim();
    final user = userId.trim();
    final id = scopeId?.trim() ?? '';
    final needsId = scope != PlaybackSelectionScope.account;
    if (server.isEmpty ||
        user.isEmpty ||
        (needsId && id.isEmpty) ||
        server.contains('\u0000') ||
        user.contains('\u0000') ||
        id.contains('\u0000')) {
      return '';
    }
    return '$server\u0000$user\u0000${scope.name}\u0000$id';
  }

  static String _playbackSelectionServerId(String key) {
    final split = key.indexOf('\u0000');
    return split < 0 ? '' : key.substring(0, split);
  }

  static Map<String, Object?> _playbackSelectionBackupEntry(
    String key,
    PlaybackSelectionPreference value,
  ) {
    final parts = key.split('\u0000');
    return {
      'serverId': parts.length == 4 ? parts[0] : '',
      'userId': parts.length == 4 ? parts[1] : '',
      'scope': parts.length == 4 ? parts[2] : '',
      'scopeId': parts.length == 4 && parts[3].isNotEmpty ? parts[3] : null,
      'selection': value.toJson(),
    };
  }

  static List<DanmakuFilterRule> _normalizeDanmakuFilterRules(
    Iterable<DanmakuFilterRule> values,
  ) {
    final seen = <String>{};
    final result = <DanmakuFilterRule>[];
    for (final rule in values) {
      final pattern = rule.pattern.trim();
      if (pattern.isEmpty || pattern.length > 80) continue;
      final normalized = DanmakuFilterRule(pattern: pattern, type: rule.type);
      if (!normalized.isValid) continue;
      final key = '${normalized.type.name}\u0000${pattern.toLowerCase()}';
      if (!seen.add(key)) continue;
      result.add(normalized);
      if (result.length == maxDanmakuFilterRules) break;
    }
    return List<DanmakuFilterRule>.unmodifiable(result);
  }

  static bool _sameFilterRules(
    List<DanmakuFilterRule> left,
    List<DanmakuFilterRule> right,
  ) {
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      if (left[index].type != right[index].type ||
          left[index].pattern != right[index].pattern) {
        return false;
      }
    }
    return true;
  }

  static double _danmakuOpacityFor(String? value) {
    final parsed = double.tryParse(value ?? '');
    return _validDanmakuOpacity(parsed) ? parsed! : .96;
  }

  static int _danmakuTimeOffsetFor(String? value) {
    final parsed = int.tryParse(value ?? '');
    return _validDanmakuTimeOffset(parsed);
  }

  static int _validDanmakuTimeOffset(Object? value) {
    if (value is int &&
        value >= _danmakuTimeOffsetMinimum &&
        value <= _danmakuTimeOffsetMaximum) {
      return value;
    }
    return 0;
  }

  static int _danmakuMaxRowsFor(String? value) {
    final parsed = int.tryParse(value ?? '');
    return _validDanmakuMaxRows(parsed) ? parsed! : 0;
  }

  static DanmakuMatchPolicy _danmakuMatchPolicyFor(String? value) {
    for (final policy in DanmakuMatchPolicy.values) {
      if (policy.name == value) return policy;
    }
    return DanmakuMatchPolicy.automatic;
  }

  static LivePlaybackPreference _livePlaybackPreferenceFor(String? value) {
    for (final preference in LivePlaybackPreference.values) {
      if (preference.name == value) return preference;
    }
    return LivePlaybackPreference.automatic;
  }

  static List<DanmakuFilterRule> _danmakuFilterRulesFor(String? value) {
    if (value == null) return const [];
    try {
      final decoded = jsonDecode(value);
      if (decoded is! List) return const [];
      return _normalizeDanmakuFilterRules(
        decoded.map(DanmakuFilterRule.fromJson).whereType<DanmakuFilterRule>(),
      );
    } on FormatException {
      return const [];
    }
  }

  static List<DanmakuFilterRule>? _danmakuFilterRulesFromBackup(Object? value) {
    if (value is! List || value.length > maxDanmakuFilterRules) return null;
    final rules = <DanmakuFilterRule>[];
    for (final entry in value) {
      final rule = DanmakuFilterRule.fromJson(entry);
      if (rule == null) return null;
      rules.add(rule);
    }
    final normalized = _normalizeDanmakuFilterRules(rules);
    return normalized.length == value.length ? normalized : null;
  }
}
