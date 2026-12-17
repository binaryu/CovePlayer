import '../domain/danmaku_models.dart';
import '../domain/player_setting_models.dart';
import '../domain/anime4k_policy.dart';
import '../domain/video_audio_processing.dart';

enum PlayerEnginePreference { automatic, exoPlayer, mpv, mdk }

enum CalendarServerSource { continueWatching, recentHistory, favorites }

enum AppVisualStyle { material3, cupertino }

enum CupertinoGlassStyle { none, frosted, liquid }

enum UpdateChannel { stable, daily, preview }

enum CupertinoGlassIntensity { standard, extreme }

enum CupertinoDetailTransition { standard, cardExpand }

enum CupertinoBottomBarBehavior { alwaysVisible, collapse, hide }

enum CupertinoBackgroundStyle { defaultColor, artwork, dynamicColor }

/// Stable serialized names for seed-based color generation.
///
/// These values intentionally mirror Flutter's public dynamic scheme variants
/// without storing framework enum names directly in CovePlayer backups.
enum AppPaletteStyle {
  tonalSpot,
  fidelity,
  monochrome,
  neutral,
  vibrant,
  expressive,
  content,
  rainbow,
  fruitSalad,
}

/// Color-generation behavior exposed by the Material theme engine. Flutter
/// does not expose a spec-version switch, so the 2025 option
/// is implemented as a higher-contrast compatibility profile.
enum AppColorSpec { spec2021, spec2025 }

/// The application UI language. This is deliberately independent from media
/// audio and subtitle language preferences.
enum AppLocalePreference { system, chinese, english }

enum AppNavigationMode { automatic, bottomBar, sideRail }

/// The visual treatment used when the current layout resolves to a bottom bar.
///
/// This intentionally stays separate from [AppNavigationMode], which decides
/// whether the app uses a bottom bar or a side rail at all.
enum AppBottomNavigationStyle { standard, floating }

/// Controls app-owned motion while still respecting the platform reduce-motion
/// preference.
enum AppMotionPreference { system, standard, reduced }

/// Visual treatment for ordinary page pushes. This remains separate from
/// [AppMotionPreference], which controls motion intensity and accessibility.
enum AppPageTransition {
  system,
  fade,
  fadeUpwards,
  slideRight,
  slideLeft,
  slideUp,
  slideDown,
  slideRightFade,
  slideLeftFade,
  zoom,
  size,
  cupertino,
  none,
  circularReveal,
}

enum AppFontScale { small, standard, large, extraLarge }

enum PosterSize { small, standard, large }

enum ListDensity { compact, standard, comfortable }

enum ServerListSort { defaultOrder, lastOpened }

enum ServerListLayout { grid, list }

enum ImageQuality { dataSaver, standard, high }

enum CacheExpiry {
  days7(Duration(days: 7)),
  days30(Duration(days: 30)),
  days90(Duration(days: 90)),
  never(null);

  const CacheExpiry(this.duration);

  final Duration? duration;
}

/// Controls whether background offline downloads may use metered networks.
///
/// This is intentionally separate from streaming bitrate preferences: a
/// download can wait for Wi-Fi while foreground playback still follows its
/// own mobile-data bitrate cap.
enum OfflineDownloadNetworkPolicy { wifiOnly, anyNetwork }

/// Space that must remain free after a new offline download is admitted.
enum OfflineDownloadStorageReserve {
  mb128(128 * 1024 * 1024),
  mb256(256 * 1024 * 1024),
  mb512(512 * 1024 * 1024),
  gb1(1024 * 1024 * 1024),
  gb2(2 * 1024 * 1024 * 1024),
  gb5(5 * 1024 * 1024 * 1024),
  unlimited(0);

  const OfflineDownloadStorageReserve(this.bytes);

  final int bytes;
}

/// Finite byte caps for the dedicated poster and backdrop cache.
enum ImageCacheLimit {
  mb128(128 * 1024 * 1024),
  mb256(256 * 1024 * 1024),
  mb512(512 * 1024 * 1024),
  gb1(1024 * 1024 * 1024);

  const ImageCacheLimit(this.maximumBytes);

  final int maximumBytes;
}

enum BufferPreset { dataSaver, balanced, lessStalls }

enum BackgroundPlaybackBehavior { pause, continuePlayback }

enum PlayerChapterDisplayMode { full, markersOnly, hidden }

enum DanmakuHeatmapStyle { area, line, bars }

enum DanmakuRenderer { canvas, surfaceView }

enum SpeedCarryMode { currentItem, queue, always }

enum MpvHdrToneMapping { automatic, bt2390, spline, hable }

enum PlayerTool {
  pip('画中画'), danmaku('弹幕'), rotate('转屏'),
  speed('倍速'), next('下一集'), tracks('音轨与字幕'),
  sources('画质'), engine('内核'), info('播放信息'), timer('定时关闭'),
  skip('片头片尾'), queue('选集');

  const PlayerTool(this.label);
  final String label;
}

class PlayerUiPreferences {
  static const defaultTop = [PlayerTool.pip, PlayerTool.danmaku, PlayerTool.rotate];
  static const defaultBottom = [PlayerTool.speed, PlayerTool.next, PlayerTool.tracks, PlayerTool.queue];

  const PlayerUiPreferences({
    this.topTools = defaultTop,
    this.bottomTools = defaultBottom,
    this.toolLabels = false,
    this.autoEngine = true,
    this.autoVersion = true,
    this.autoRoute = false,
    this.playerBadges = true,
    this.resourceBadges = true,
    this.swipeEpisodes = false,
    this.prefetchEpisode = false,
    this.showCenterPlayButton = true,
    this.showSeekButtons = true,
    this.rewindSeconds = 10,
    this.forwardSeconds = 10,
    this.longPressSwipeSpeedEnabled = true,
    this.leftLongPressSlowEnabled = false,
    this.leftLongPressSlowSpeed = .5,
    this.showClock = true,
    this.showNetworkSpeed = true,
    this.showBattery = true,
    this.ignoreSafeArea = false,
    this.showSeekThumbnail = true,
    this.chapterDisplayMode = PlayerChapterDisplayMode.full,
    this.forceHighestRefreshRate = false,
    this.hdrSubtitleBrightnessEnabled = false,
    this.hdrSubtitlePeakNits = 400,
    this.mpvHdrToneMapping = MpvHdrToneMapping.automatic,
    this.mpvHdrTargetPeakNits = 0,
    this.videoAudioMode = VideoAudioMode.original,
    this.danmakuHeatmapStyle = DanmakuHeatmapStyle.area,
    this.danmakuRenderer = DanmakuRenderer.canvas,
    this.rememberDanmakuSources = true,
    this.speedCarryMode = SpeedCarryMode.queue,
    this.lastManualSpeed,
  });

  final List<PlayerTool> topTools;
  final List<PlayerTool> bottomTools;
  final bool toolLabels;
  final bool autoEngine;
  final bool autoVersion;
  final bool autoRoute;
  final bool playerBadges;
  final bool resourceBadges;
  final bool swipeEpisodes;
  final bool prefetchEpisode;
  final bool showCenterPlayButton;
  final bool showSeekButtons;
  final int rewindSeconds;
  final int forwardSeconds;
  final bool longPressSwipeSpeedEnabled;
  final bool leftLongPressSlowEnabled;
  final double leftLongPressSlowSpeed;
  final bool showClock;
  final bool showNetworkSpeed;
  final bool showBattery;
  final bool ignoreSafeArea;
  final bool showSeekThumbnail;
  final PlayerChapterDisplayMode chapterDisplayMode;
  final bool forceHighestRefreshRate;
  final bool hdrSubtitleBrightnessEnabled;
  final int hdrSubtitlePeakNits;
  final MpvHdrToneMapping mpvHdrToneMapping;
  final int mpvHdrTargetPeakNits;
  final VideoAudioMode videoAudioMode;
  final DanmakuHeatmapStyle danmakuHeatmapStyle;
  final DanmakuRenderer danmakuRenderer;
  final bool rememberDanmakuSources;
  final SpeedCarryMode speedCarryMode;
  final double? lastManualSpeed;

  PlayerUiPreferences copyWith({
    List<PlayerTool>? topTools,
    List<PlayerTool>? bottomTools,
    bool? toolLabels,
    bool? autoEngine,
    bool? autoVersion,
    bool? autoRoute,
    bool? playerBadges,
    bool? resourceBadges,
    bool? swipeEpisodes,
    bool? prefetchEpisode,
    bool? showCenterPlayButton,
    bool? showSeekButtons,
    int? rewindSeconds,
    int? forwardSeconds,
    bool? longPressSwipeSpeedEnabled,
    bool? leftLongPressSlowEnabled,
    double? leftLongPressSlowSpeed,
    bool? showClock,
    bool? showNetworkSpeed,
    bool? showBattery,
    bool? ignoreSafeArea,
    bool? showSeekThumbnail,
    PlayerChapterDisplayMode? chapterDisplayMode,
    bool? forceHighestRefreshRate,
    bool? hdrSubtitleBrightnessEnabled,
    int? hdrSubtitlePeakNits,
    MpvHdrToneMapping? mpvHdrToneMapping,
    int? mpvHdrTargetPeakNits,
    VideoAudioMode? videoAudioMode,
    DanmakuHeatmapStyle? danmakuHeatmapStyle,
    DanmakuRenderer? danmakuRenderer,
    bool? rememberDanmakuSources,
    SpeedCarryMode? speedCarryMode,
    double? lastManualSpeed,
  }) => PlayerUiPreferences(
    topTools: topTools ?? this.topTools,
    bottomTools: bottomTools ?? this.bottomTools,
    toolLabels: toolLabels ?? this.toolLabels,
    autoEngine: autoEngine ?? this.autoEngine,
    autoVersion: autoVersion ?? this.autoVersion,
    autoRoute: autoRoute ?? this.autoRoute,
    playerBadges: playerBadges ?? this.playerBadges,
    resourceBadges: resourceBadges ?? this.resourceBadges,
    swipeEpisodes: swipeEpisodes ?? this.swipeEpisodes,
    prefetchEpisode: prefetchEpisode ?? this.prefetchEpisode,
    showCenterPlayButton: showCenterPlayButton ?? this.showCenterPlayButton,
    showSeekButtons: showSeekButtons ?? this.showSeekButtons,
    rewindSeconds: rewindSeconds ?? this.rewindSeconds,
    forwardSeconds: forwardSeconds ?? this.forwardSeconds,
    longPressSwipeSpeedEnabled:
        longPressSwipeSpeedEnabled ?? this.longPressSwipeSpeedEnabled,
    leftLongPressSlowEnabled:
        leftLongPressSlowEnabled ?? this.leftLongPressSlowEnabled,
    leftLongPressSlowSpeed:
        leftLongPressSlowSpeed ?? this.leftLongPressSlowSpeed,
    showClock: showClock ?? this.showClock,
    showNetworkSpeed: showNetworkSpeed ?? this.showNetworkSpeed,
    showBattery: showBattery ?? this.showBattery,
    ignoreSafeArea: ignoreSafeArea ?? this.ignoreSafeArea,
    showSeekThumbnail: showSeekThumbnail ?? this.showSeekThumbnail,
    chapterDisplayMode: chapterDisplayMode ?? this.chapterDisplayMode,
    forceHighestRefreshRate:
        forceHighestRefreshRate ?? this.forceHighestRefreshRate,
    hdrSubtitleBrightnessEnabled:
        hdrSubtitleBrightnessEnabled ?? this.hdrSubtitleBrightnessEnabled,
    hdrSubtitlePeakNits: hdrSubtitlePeakNits ?? this.hdrSubtitlePeakNits,
    mpvHdrToneMapping: mpvHdrToneMapping ?? this.mpvHdrToneMapping,
    mpvHdrTargetPeakNits: mpvHdrTargetPeakNits ?? this.mpvHdrTargetPeakNits,
    videoAudioMode: videoAudioMode ?? this.videoAudioMode,
    danmakuHeatmapStyle: danmakuHeatmapStyle ?? this.danmakuHeatmapStyle,
    danmakuRenderer: danmakuRenderer ?? this.danmakuRenderer,
    rememberDanmakuSources:
        rememberDanmakuSources ?? this.rememberDanmakuSources,
    speedCarryMode: speedCarryMode ?? this.speedCarryMode,
    lastManualSpeed: lastManualSpeed ?? this.lastManualSpeed,
  );

  Map<String, Object?> toJson() => {
    'topTools': topTools.map((tool) => tool.name).toList(),
    'bottomTools': bottomTools.map((tool) => tool.name).toList(),
    'toolLabels': toolLabels,
    'autoEngine': autoEngine,
    'autoVersion': autoVersion,
    'autoRoute': autoRoute,
    'playerBadges': playerBadges,
    'resourceBadges': resourceBadges,
    'swipeEpisodes': swipeEpisodes,
    'prefetchEpisode': prefetchEpisode,
    'showCenterPlayButton': showCenterPlayButton,
    'showSeekButtons': showSeekButtons,
    'rewindSeconds': rewindSeconds,
    'forwardSeconds': forwardSeconds,
    'longPressSwipeSpeedEnabled': longPressSwipeSpeedEnabled,
    'leftLongPressSlowEnabled': leftLongPressSlowEnabled,
    'leftLongPressSlowSpeed': leftLongPressSlowSpeed,
    'showClock': showClock,
    'showNetworkSpeed': showNetworkSpeed,
    'showBattery': showBattery,
    'ignoreSafeArea': ignoreSafeArea,
    'showSeekThumbnail': showSeekThumbnail,
    'chapterDisplayMode': chapterDisplayMode.name,
    'forceHighestRefreshRate': forceHighestRefreshRate,
    'hdrSubtitleBrightnessEnabled': hdrSubtitleBrightnessEnabled,
    'hdrSubtitlePeakNits': hdrSubtitlePeakNits,
    'mpvHdrToneMapping': mpvHdrToneMapping.name,
    'mpvHdrTargetPeakNits': mpvHdrTargetPeakNits,
    'videoAudioMode': videoAudioMode.name,
    'danmakuHeatmapStyle': danmakuHeatmapStyle.name,
    'danmakuRenderer': danmakuRenderer.name,
    'rememberDanmakuSources': rememberDanmakuSources,
    'speedCarryMode': speedCarryMode.name,
    'lastManualSpeed': lastManualSpeed,
  };

  static PlayerUiPreferences? fromJson(Object? value) {
    if (value is! Map) return null;
    final rewind = value['rewindSeconds'];
    final forward = value['forwardSeconds'];
    if (rewind is! int ||
        forward is! int ||
        rewind < 1 ||
        rewind > 60 ||
        forward < 1 ||
        forward > 60) {
      return null;
    }
    bool readBool(String key, bool fallback) =>
        value[key] is bool ? value[key] as bool : fallback;
    final used = <PlayerTool>{};
    List<PlayerTool> tools(String key, List<PlayerTool> defaults) {
      final names = value[key];
      if (names is! List) return defaults.where(used.add).toList();
      return [
        for (final name in names)
          for (final tool in PlayerTool.values)
            if (tool.name == name && used.add(tool)) tool,
      ];
    }
    return PlayerUiPreferences(
      topTools: tools('topTools', defaultTop),
      bottomTools: tools('bottomTools', defaultBottom),
      toolLabels: readBool('toolLabels', false),
      autoEngine: readBool('autoEngine', true),
      autoVersion: readBool('autoVersion', true),
      autoRoute: readBool('autoRoute', false),
      playerBadges: readBool('playerBadges', true),
      resourceBadges: readBool('resourceBadges', true),
      swipeEpisodes: readBool('swipeEpisodes', false),
      prefetchEpisode: readBool('prefetchEpisode', false),
      showCenterPlayButton: readBool('showCenterPlayButton', true),
      showSeekButtons: readBool('showSeekButtons', true),
      rewindSeconds: rewind,
      forwardSeconds: forward,
      longPressSwipeSpeedEnabled: readBool('longPressSwipeSpeedEnabled', true),
      leftLongPressSlowEnabled: readBool('leftLongPressSlowEnabled', false),
      leftLongPressSlowSpeed: switch (value['leftLongPressSlowSpeed']) {
        final num speed when speed == .5 || speed == .75 => speed.toDouble(),
        _ => .5,
      },
      showClock: readBool('showClock', true),
      showNetworkSpeed: readBool('showNetworkSpeed', true),
      showBattery: readBool('showBattery', true),
      ignoreSafeArea: readBool('ignoreSafeArea', false),
      showSeekThumbnail: readBool('showSeekThumbnail', true),
      chapterDisplayMode:
          PlayerChapterDisplayMode.values
              .where((mode) => mode.name == value['chapterDisplayMode'])
              .firstOrNull ??
          PlayerChapterDisplayMode.full,
      forceHighestRefreshRate: readBool('forceHighestRefreshRate', false),
      hdrSubtitleBrightnessEnabled: readBool(
        'hdrSubtitleBrightnessEnabled',
        false,
      ),
      hdrSubtitlePeakNits: switch (value['hdrSubtitlePeakNits']) {
        final int nits when const {203, 300, 400, 600, 1000}.contains(nits) =>
          nits,
        _ => 400,
      },
      mpvHdrToneMapping:
          MpvHdrToneMapping.values
              .where((mode) => mode.name == value['mpvHdrToneMapping'])
              .firstOrNull ??
          MpvHdrToneMapping.automatic,
      mpvHdrTargetPeakNits: switch (value['mpvHdrTargetPeakNits']) {
        final int nits
            when const {0, 203, 300, 400, 600, 1000}.contains(nits) =>
          nits,
        _ => 0,
      },
      videoAudioMode: VideoAudioMode.values
          .where((mode) => mode.name == value['videoAudioMode'])
          .firstOrNull ?? VideoAudioMode.original,
      danmakuHeatmapStyle:
          DanmakuHeatmapStyle.values
              .where((style) => style.name == value['danmakuHeatmapStyle'])
              .firstOrNull ??
          DanmakuHeatmapStyle.area,
      danmakuRenderer:
          DanmakuRenderer.values
              .where((renderer) => renderer.name == value['danmakuRenderer'])
              .firstOrNull ??
          DanmakuRenderer.canvas,
      rememberDanmakuSources: readBool('rememberDanmakuSources', true),
      speedCarryMode:
          SpeedCarryMode.values
              .where((mode) => mode.name == value['speedCarryMode'])
              .firstOrNull ??
          SpeedCarryMode.queue,
      lastManualSpeed: switch (value['lastManualSpeed']) {
        final num speed when speed >= .25 && speed <= 8 => speed.toDouble(),
        _ => null,
      },
    );
  }
}

/// Maximum size of the cache used for ordinary ExoPlayer streaming.
///
/// This cache is intentionally separate from offline downloads. Disabling it
/// keeps the pre-existing network-only playback behavior.
enum StreamingCacheSize {
  off(0),
  mb256(256 * 1024 * 1024),
  mb512(512 * 1024 * 1024),
  gb1(1024 * 1024 * 1024),
  gb2(2 * 1024 * 1024 * 1024);

  const StreamingCacheSize(this.bytes);

  final int bytes;
}

/// Decoder choice is a request to the active backend, not a claim that a
/// particular codec is available. The player diagnostics report the decoder
/// that was actually initialized.
enum DecoderPreference {
  automatic,
  preferHardware,
  hardwareCopy,
  preferSoftware,
}

enum BufferTimeLimit {
  seconds15(15),
  seconds30(30),
  seconds60(60),
  seconds90(90);

  const BufferTimeLimit(this.seconds);
  final int seconds;
}

enum BufferByteLimit {
  mib16(16 * 1024 * 1024),
  mib32(32 * 1024 * 1024),
  mib64(64 * 1024 * 1024),
  mib128(128 * 1024 * 1024);

  const BufferByteLimit(this.bytes);
  final int bytes;
}

enum AudioOutputMode { automatic, stereo }

enum MusicReplayGainMode { off, track, album }

enum MusicChannelMode { stereo, left, right }

enum MusicCacheSize {
  mb256(256 * 1024 * 1024),
  mb512(512 * 1024 * 1024),
  gb1(1024 * 1024 * 1024),
  gb2(2 * 1024 * 1024 * 1024);

  const MusicCacheSize(this.bytes);
  final int bytes;
}

class MusicSoundPreferences {
  const MusicSoundPreferences({
    this.equalizerEnabled = false,
    this.bandGains = const [0, 0, 0, 0, 0],
    this.bassBoost = 0,
    this.spatialAudioEnabled = false,
    this.channelMode = MusicChannelMode.stereo,
    this.balance = 0,
    this.preampDb = 0,
    this.skipSilence = false,
  });

  final bool equalizerEnabled;
  final List<int> bandGains;
  final int bassBoost;
  final bool spatialAudioEnabled;
  final MusicChannelMode channelMode;
  final int balance;
  final int preampDb;
  final bool skipSilence;

  @override
  bool operator ==(Object other) =>
      other is MusicSoundPreferences &&
      other.equalizerEnabled == equalizerEnabled &&
      other.bassBoost == bassBoost &&
      other.spatialAudioEnabled == spatialAudioEnabled &&
      other.channelMode == channelMode &&
      other.balance == balance &&
      other.preampDb == preampDb &&
      other.skipSilence == skipSilence &&
      other.bandGains.length == bandGains.length &&
      List.generate(
        bandGains.length,
        (index) => index,
      ).every((index) => other.bandGains[index] == bandGains[index]);

  @override
  int get hashCode => Object.hash(
    equalizerEnabled,
    bassBoost,
    spatialAudioEnabled,
    channelMode,
    balance,
    preampDb,
    skipSilence,
    Object.hashAll(bandGains),
  );

  MusicSoundPreferences copyWith({
    bool? equalizerEnabled,
    List<int>? bandGains,
    int? bassBoost,
    bool? spatialAudioEnabled,
    MusicChannelMode? channelMode,
    int? balance,
    int? preampDb,
    bool? skipSilence,
  }) => MusicSoundPreferences(
    equalizerEnabled: equalizerEnabled ?? this.equalizerEnabled,
    bandGains: bandGains ?? this.bandGains,
    bassBoost: bassBoost ?? this.bassBoost,
    spatialAudioEnabled: spatialAudioEnabled ?? this.spatialAudioEnabled,
    channelMode: channelMode ?? this.channelMode,
    balance: balance ?? this.balance,
    preampDb: preampDb ?? this.preampDb,
    skipSilence: skipSilence ?? this.skipSilence,
  );

  Map<String, Object> toJson() => {
    'equalizerEnabled': equalizerEnabled,
    'bandGains': bandGains,
    'bassBoost': bassBoost,
    'spatialAudioEnabled': spatialAudioEnabled,
    'channelMode': channelMode.name,
    'balance': balance,
    'preampDb': preampDb,
    'skipSilence': skipSilence,
  };

  static MusicSoundPreferences? fromJson(Object? value) {
    if (value is! Map) return null;
    final enabled = value['equalizerEnabled'];
    final gains = value['bandGains'];
    final bass = value['bassBoost'];
    final spatial = value['spatialAudioEnabled'];
    final mode = value['channelMode'];
    final balance = value['balance'];
    final preampDb = value['preampDb'];
    final skipSilence = value['skipSilence'];
    if (enabled is! bool ||
        gains is! List ||
        gains.length != 5 ||
        gains.any((gain) => gain is! int || gain < -12 || gain > 12) ||
        bass is! int ||
        bass < 0 ||
        bass > 1000 ||
        (spatial != null && spatial is! bool) ||
        (mode != null &&
            (mode is! String ||
                !MusicChannelMode.values.any((entry) => entry.name == mode))) ||
        (balance != null &&
            (balance is! int || balance < -100 || balance > 100)) ||
        (preampDb != null &&
            (preampDb is! int || preampDb < -12 || preampDb > 12)) ||
        (skipSilence != null && skipSilence is! bool)) {
      return null;
    }
    return MusicSoundPreferences(
      equalizerEnabled: enabled,
      bandGains: List<int>.unmodifiable(gains.cast<int>()),
      bassBoost: bass,
      spatialAudioEnabled: spatial as bool? ?? false,
      channelMode: MusicChannelMode.values.firstWhere(
        (entry) => entry.name == mode,
        orElse: () => MusicChannelMode.stereo,
      ),
      balance: balance as int? ?? 0,
      preampDb: preampDb as int? ?? 0,
      skipSilence: skipSilence as bool? ?? false,
    );
  }
}

enum SeekMode { precise, fast }

enum TrackLanguagePreference { system, chinese, english, japanese, korean }

enum SubtitleChineseConversionPreference { off, simplified, traditional }

enum SubtitleAssOverride { no, yes, scale, force, strip }

bool matchesTrackLanguage(
  TrackLanguagePreference preference, {
  required String label,
  String? language,
}) {
  final value = '$language $label'.toLowerCase();
  final codes = switch (preference) {
    TrackLanguagePreference.chinese => [
      'zh',
      'chi',
      'zho',
      '中文',
      '国语',
      '普通话',
      '粤语',
    ],
    TrackLanguagePreference.english => ['en', 'eng', 'english', '英语'],
    TrackLanguagePreference.japanese => ['ja', 'jpn', 'japanese', '日语'],
    TrackLanguagePreference.korean => ['ko', 'kor', 'korean', '韩语'],
    TrackLanguagePreference.system => const <String>[],
  };
  return codes.any((code) {
    if (code.length > 3) return value.contains(code);
    return RegExp('(^|[^a-z])${RegExp.escape(code)}([^a-z]|\$)')
        .hasMatch(value);
  });
}

enum SegmentSkipPolicy { off, showButton, automatic }

enum PlayerDefaultOrientation {
  landscape,
  sensorLandscape,
  portrait,
  sensorPortrait,
  sensor,
  video,
}

enum DanmakuMatchPolicy { automatic, ask, manualOnly }

class PlaybackPreferences {
  const PlaybackPreferences({
    required this.autoPlayNext,
    required this.introSkipPolicy,
    required this.outroSkipPolicy,
    required this.defaultSpeed,
    required this.longPressSpeedEnabled,
    required this.longPressSpeed,
    required this.defaultResizeMode,
    required this.seekStepSeconds,
    required this.seekMode,
    required this.controlOverlayDurationSeconds,
    required this.anime4kMode,
    this.mpvCustomConfiguration = '',
    this.mpvGpuNextEnabled = false,
    this.mpvFastDecodeEnabled = false,
    this.mpvDolbyVisionFixEnabled = true,
    this.mpvStretchImageSubtitlesEnabled = false,
    required this.audioLanguage,
    required this.subtitleLanguage,
    this.subtitleChineseConversion = SubtitleChineseConversionPreference.off,
    required this.subtitleScale,
    this.secondarySubtitleScale = 1,
    this.secondarySubtitleLanguage = TrackLanguagePreference.system,
    this.secondarySubtitlePosition = 0,
    this.primaryAssOverride = SubtitleAssOverride.no,
    this.secondaryAssOverride = SubtitleAssOverride.strip,
    required this.subtitleBottomPadding,
    this.subtitleTopPadding = .05,
    this.subtitleBackgroundColor = 0xFF000000,
    this.subtitleBackgroundOpacity = 0,
    this.subtitleDelayMilliseconds = 0,
    this.subtitleColor = 0xFFFFFFFF,
    this.subtitleOpacity = 1.0,
    this.subtitleOutlineSize = 2.5,
    this.subtitleShadowOffset = 1.0,
    this.subtitleFontPath,
    this.subtitleFontFamily,
    required this.wifiMaxBitrateMbps,
    required this.mobileMaxBitrateMbps,
    BufferPreset? bufferPreset,
    BufferPreset? mpvBufferPreset,
    BufferPreset? exoBufferPreset,
    this.exoStartupBufferSeconds = 0,
    this.exoHlsPrefetchEnabled = false,
    required this.defaultOrientation,
    required this.centerDoubleTapEnabled,
    required this.sideDoubleTapSeekEnabled,
    required this.horizontalSeekGestureEnabled,
    required this.brightnessGestureEnabled,
    required this.volumeGestureEnabled,
    this.danmakuEnabled = true,
    this.danmakuFontSize = 18,
    this.danmakuArea = .82,
    this.danmakuVerticalPosition = 0,
    this.danmakuDuration = 8,
    this.danmakuShowTop = true,
    this.danmakuShowBottom = true,
    this.danmakuShowScroll = true,
    this.danmakuMaxRows = 0,
    this.danmakuScrollMaxRows = 0,
    this.danmakuTopMaxRows = 0,
    this.danmakuBottomMaxRows = 0,
    this.danmakuHeatmapEnabled = false,
    this.danmakuConvertToSimplified = false,
    this.danmakuMatchPolicy = DanmakuMatchPolicy.automatic,
    DecoderPreference? decoderPreference,
    DecoderPreference? mpvDecoderPreference,
    DecoderPreference? exoVideoDecoderPreference,
    DecoderPreference? exoAudioDecoderPreference,
    BufferTimeLimit? bufferTimeLimit,
    BufferByteLimit? bufferByteLimit,
    BufferTimeLimit? mpvBufferTimeLimit,
    BufferByteLimit? mpvBufferByteLimit,
    BufferTimeLimit? exoBufferTimeLimit,
    BufferByteLimit? exoBufferByteLimit,
    this.audioOutputMode = AudioOutputMode.automatic,
    this.danmakuOpacity = .96,
    this.danmakuBold = false,
    this.danmakuStrokeWidth = 1.5,
    this.danmakuShadow = 0,
    this.danmakuOnBlackBars = true,
    this.danmakuLineHeight = 1.6,
    this.danmakuAvoidOverlap = true,
    this.danmakuMergeDuplicates = false,
    this.danmakuFilterRules = const [],
    this.danmakuTimeOffsetMilliseconds = 0,
    this.playbackVersionPreference = PlaybackVersionPreference.automatic,
    this.livePlaybackPreference = LivePlaybackPreference.automatic,
    this.exoLibassEnabled = true,
    this.backgroundPlaybackBehavior = BackgroundPlaybackBehavior.pause,
    this.mediaSessionEnabled = true,
    this.exoPreloadNextEpisode = false,
    this.exoStreamingCacheSize = StreamingCacheSize.off,
    this.exoClearCacheAfterPlayback = false,
  }) : mpvBufferPreset =
           mpvBufferPreset ?? bufferPreset ?? BufferPreset.balanced,
       exoBufferPreset =
           exoBufferPreset ?? bufferPreset ?? BufferPreset.balanced,
       mpvDecoderPreference =
           mpvDecoderPreference ??
           decoderPreference ??
           DecoderPreference.automatic,
       exoVideoDecoderPreference =
           exoVideoDecoderPreference ??
           decoderPreference ??
           DecoderPreference.automatic,
       exoAudioDecoderPreference =
           exoAudioDecoderPreference ??
           decoderPreference ??
           DecoderPreference.automatic,
       mpvBufferTimeLimit =
           mpvBufferTimeLimit ?? bufferTimeLimit ?? BufferTimeLimit.seconds60,
       mpvBufferByteLimit =
           mpvBufferByteLimit ?? bufferByteLimit ?? BufferByteLimit.mib64,
       exoBufferTimeLimit =
           exoBufferTimeLimit ?? bufferTimeLimit ?? BufferTimeLimit.seconds60,
       exoBufferByteLimit =
           exoBufferByteLimit ?? bufferByteLimit ?? BufferByteLimit.mib64;

  final bool autoPlayNext;
  final SegmentSkipPolicy introSkipPolicy;
  final SegmentSkipPolicy outroSkipPolicy;
  final double defaultSpeed;
  final bool longPressSpeedEnabled;
  final double longPressSpeed;
  final String defaultResizeMode;
  final int seekStepSeconds;
  final SeekMode seekMode;
  final int controlOverlayDurationSeconds;
  final Anime4kMode anime4kMode;
  final String mpvCustomConfiguration;
  final bool mpvGpuNextEnabled;
  final bool mpvFastDecodeEnabled;
  final bool mpvDolbyVisionFixEnabled;
  final bool mpvStretchImageSubtitlesEnabled;
  final TrackLanguagePreference audioLanguage;
  final TrackLanguagePreference subtitleLanguage;
  final SubtitleChineseConversionPreference subtitleChineseConversion;
  final double subtitleScale;
  final double secondarySubtitleScale;
  final TrackLanguagePreference secondarySubtitleLanguage;
  final int secondarySubtitlePosition;
  final SubtitleAssOverride primaryAssOverride;
  final SubtitleAssOverride secondaryAssOverride;
  final double subtitleBottomPadding;
  final double subtitleTopPadding;
  final int subtitleBackgroundColor;
  final double subtitleBackgroundOpacity;
  final int subtitleDelayMilliseconds;
  final int subtitleColor;
  final double subtitleOpacity;
  final double subtitleOutlineSize;
  final double subtitleShadowOffset;
  final String? subtitleFontPath;
  final String? subtitleFontFamily;
  final int wifiMaxBitrateMbps;
  final int mobileMaxBitrateMbps;
  final BufferPreset mpvBufferPreset;
  final BufferPreset exoBufferPreset;
  final int exoStartupBufferSeconds;
  final bool exoHlsPrefetchEnabled;
  BufferPreset get bufferPreset => exoBufferPreset;
  final PlayerDefaultOrientation defaultOrientation;
  final bool centerDoubleTapEnabled;
  final bool sideDoubleTapSeekEnabled;
  final bool horizontalSeekGestureEnabled;
  final bool brightnessGestureEnabled;
  final bool volumeGestureEnabled;
  final bool danmakuEnabled;
  final double danmakuFontSize;
  final double danmakuArea;
  final double danmakuVerticalPosition;
  final double danmakuDuration;
  final bool danmakuShowTop;
  final bool danmakuShowBottom;
  final bool danmakuShowScroll;
  final int danmakuMaxRows;
  final int danmakuScrollMaxRows;
  final int danmakuTopMaxRows;
  final int danmakuBottomMaxRows;
  final bool danmakuHeatmapEnabled;
  final bool danmakuConvertToSimplified;
  final DanmakuMatchPolicy danmakuMatchPolicy;
  final DecoderPreference mpvDecoderPreference;
  final DecoderPreference exoVideoDecoderPreference;
  final DecoderPreference exoAudioDecoderPreference;
  DecoderPreference get decoderPreference => exoVideoDecoderPreference;
  final BufferTimeLimit mpvBufferTimeLimit;
  final BufferByteLimit mpvBufferByteLimit;
  final BufferTimeLimit exoBufferTimeLimit;
  final BufferByteLimit exoBufferByteLimit;
  BufferTimeLimit get bufferTimeLimit => exoBufferTimeLimit;
  BufferByteLimit get bufferByteLimit => exoBufferByteLimit;
  final AudioOutputMode audioOutputMode;
  final double danmakuOpacity;
  final bool danmakuBold;
  final double danmakuStrokeWidth;
  final double danmakuShadow;
  final bool danmakuOnBlackBars;
  final double danmakuLineHeight;
  final bool danmakuAvoidOverlap;
  final bool danmakuMergeDuplicates;
  final List<DanmakuFilterRule> danmakuFilterRules;
  final int danmakuTimeOffsetMilliseconds;
  final PlaybackVersionPreference playbackVersionPreference;
  final LivePlaybackPreference livePlaybackPreference;
  final bool exoLibassEnabled;
  final BackgroundPlaybackBehavior backgroundPlaybackBehavior;
  final bool mediaSessionEnabled;
  final bool exoPreloadNextEpisode;
  final StreamingCacheSize exoStreamingCacheSize;
  final bool exoClearCacheAfterPlayback;
}
