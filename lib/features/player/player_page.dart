import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/foundation.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_selector/file_selector.dart';
import 'package:http/http.dart' as http;

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_interactive.dart';
import '../../app/cove_localizations.dart';
import '../../app/app_version.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_fluent.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_motion.dart';
import '../../app/cove_settings.dart';
import '../../app/cove_tv_focus.dart';
import '../../app/device_layout.dart';
import '../../app/display_layout.dart';
import '../../app/platform_interactions.dart';
import '../../app/windows_window_controls.dart';
import '../../core/diagnostics/crash_report.dart';
import '../../core/diagnostics/crash_reporter.dart';
import '../../core/diagnostics/runtime_diagnostic_log.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../../core/network/cove_http_client.dart';
import '../../core/platform/safe_stream_cancel.dart';
import '../../core/storage/app_preferences.dart';
import 'player_toolbar_editor.dart';
import '../../features/library/media_item.dart';
import '../../features/library/assrt_subtitle_service.dart';
import '../../features/library/media_image_request.dart';
import '../../features/library/media_server_repository.dart';
import '../../features/library/media_source.dart';
import '../../features/library/local_subtitle_text_cache.dart';
import '../../features/library/playback_media_source.dart';
import '../../features/library/remote_subtitle.dart';
import '../../features/player/device_profile.dart';
import '../../features/player/danmaku/cove_danmaku_overlay.dart';
import '../../features/player/danmaku/surface_danmaku_overlay.dart';
import '../../features/player/danmaku/danmaku_cache.dart';
import '../../features/player/danmaku/danmu_api.dart';
import '../../features/player/danmaku/danmaku_file_importer.dart';
import '../../features/player/danmaku/danmaku_filter_rules_editor.dart';
import '../../features/player/danmaku/danmaku_models.dart';
import '../../features/player/danmaku/danmaku_parser.dart';
import '../../features/player/danmaku/danmaku_render_policy.dart';
import '../../features/player/danmaku/danmaku_settings_page.dart';
import '../../features/player/danmaku/http_danmaku_provider.dart';
import '../../features/player/danmaku/local_danmaku_probe.dart';
import '../../features/player/danmaku_episode_matcher.dart';
import '../../features/player/external_playback_policy.dart';
import '../../features/player/playback_diagnostic.dart';
import '../../features/player/playback_completion_policy.dart';
import '../../features/player/playback_inspector.dart';
import '../../features/player/emby_bif_thumbnails.dart';
import '../../features/player/jellyfin_trickplay.dart';
import '../../features/player/local_seek_thumbnail.dart';
import '../../features/player/player_setting_models.dart';
import '../../features/player/seek_step_picker.dart';
import '../../features/player/player_timeline.dart';
import '../../features/player/playback_run_guard.dart';
import '../../features/player/playback_runtime_selection.dart';
import '../../features/player/playback_session_reporter.dart';
import '../../features/player/offline_download.dart';
import 'offline_playback_progress.dart';
import '../../features/player/server_playback_history_resume.dart';
import '../../features/player/playback_target.dart';
import '../../features/player/player_orientation_controller.dart';
import '../../features/player/player_device_status.dart';
import '../../features/player/player_shortcuts.dart';
import '../../features/player/sleep_timer.dart';
import '../../features/player/windows_player_window.dart';
import '../../features/player/windows_external_mpv_session.dart';
import '../../features/remote/lan_remote_bridge.dart';
import '../../features/remote/lan_remote_models.dart';
import '../../features/servers/server.dart';
import '../../features/servers/session_controller.dart';
import '../../features/servers/server_icon_cache.dart';
import '../../ui/color.dart';
import '../../ui/cove_cupertino_switch.dart';
import '../../ui/shape.dart';
import '../../ui/typography.dart';
import '../../player/media3_video.dart';
import '../../player/platform_channel_contract.dart';
import '../../player/subtitle_layout_policy.dart';
import '../../player/subtitle_playback_policy.dart';
import '../../player/subtitle_font_store.dart';
import '../../player/mpv_network_policy.dart';
import '../../player/mpv_native_options_result.dart';
import '../../player/mpv_core_capabilities.dart';
import '../../player/mpv_video.dart';
import '../../player/anime4k_apply_failure.dart';
import '../../core/domain/anime4k_policy.dart';
import '../../core/domain/video_audio_processing.dart';
import '../../player/player_engine.dart';
import '../../player/playback_video_state.dart';
import '../../player/mdk_video.dart';
import '../../player/linux_mpris_service.dart';
import '../../player/native_video_controller.dart';
import '../../player/native_playback_bridge.dart';
import 'trakt_playback_reporter.dart';
import 'simkl_playback_reporter.dart';
import 'simkl_playback_resume.dart';
import 'ai_subtitle_translator.dart';
import 'subtitle_chinese_conversion.dart';
import 'ai_subtitle_source_stub.dart'
    if (dart.library.io) 'ai_subtitle_source_io.dart';
import 'automatic_subtitle_cache_stub.dart'
    if (dart.library.io) 'automatic_subtitle_cache_io.dart';
import 'automatic_subtitle_conversion_stub.dart'
    if (dart.library.io) 'automatic_subtitle_conversion_io.dart';
import 'ai_speech_recognizer_stub.dart'
    if (dart.library.io) 'ai_speech_recognizer_io.dart';
import 'secondary_subtitle_loader_stub.dart'
    if (dart.library.io) 'secondary_subtitle_loader_io.dart';
import 'secondary_subtitle_content.dart';
part 'player_page_controls.dart';
part 'player_page_control_danmaku.dart';
part 'player_page_control_subtitles.dart';
part 'player_page_control_selection.dart';
part 'player_page_control_options.dart';
part 'player_page_control_support.dart';
part 'player_page_control_surfaces.dart';
part 'player_page_control_support_models.dart';
part 'player_page_other_sources.dart';
part 'player_page_secondary_subtitles.dart';
part 'player_page_panels.dart';
part 'player_page_timeline_markers.dart';
part 'player_page_events.dart';
part 'player_page_windows_drawer.dart';
part 'player_page_playback_actions.dart';
part 'player_page_view.dart';
part 'player_page_interactions.dart';
part 'player_page_danmaku_actions.dart';
part 'player_page_subtitle_actions.dart';
part 'player_page_subtitle_search.dart';
part 'player_page_pip_actions.dart';
part 'player_page_cast_actions.dart';
part 'player_page_session_reporting.dart';
part 'player_page_windows_actions.dart';

const _localPlaybackServer = Server(
  id: 'local-media',
  kind: ServerKind.jellyfin,
  url: 'http://localhost',
  token: '',
  userId: 'local',
  userName: 'Local',
  deviceId: 'local',
  serverName: '本地媒体',
);

const _subtitleFileTypeGroup = XTypeGroup(
  label: 'Subtitle',
  extensions: <String>[
    'srt',
    'vtt',
    'ass',
    'ssa',
    'smi',
    'sami',
    'sub',
    'sup',
    'idx',
  ],
  mimeTypes: <String>[
    'application/x-subrip',
    'text/plain',
    'text/vtt',
    'text/x-ssa',
  ],
  uniformTypeIdentifiers: <String>['public.text', 'public.subtitle'],
  webWildCards: <String>[
    '.srt',
    '.vtt',
    '.ass',
    '.ssa',
    '.smi',
    '.sami',
    '.sub',
    '.sup',
    '.idx',
  ],
);

const _vobSubDataFileTypeGroup = XTypeGroup(
  label: 'VobSub data',
  extensions: <String>['sub'],
);

const _explicitDanmakuTrackId = 'explicit';
const _sourceDanmakuTrackId = 'source-provider';
const _apiDanmakuTrackId = 'api-provider';
const _embyDanmakuTrackPrefix = 'emby-plugin:';

DanmakuComment _offsetDanmakuComment(DanmakuComment comment, int milliseconds) {
  if (milliseconds == 0) return comment;
  return DanmakuComment(
    start: comment.start + Duration(milliseconds: milliseconds),
    text: comment.text,
    type: comment.type,
    duration: comment.duration,
    color: comment.color,
    fontSize: comment.fontSize,
    count: comment.count,
    gradient: comment.gradient,
    extra: comment.extra,
  );
}

MediaItem _localMediaItem(MediaResource resource) => MediaItem(
  id: resource.ref.resourceId,
  name: resource.title,
  type: resource.kind == MediaResourceKind.audio ? 'Audio' : 'Video',
  isFolder: false,
  runtimeTicks: resource.duration?.inMicroseconds == null
      ? null
      : resource.duration!.inMicroseconds * 10,
  resumeTicks: resource.userState.resumePosition.inMicroseconds * 10,
  isFavorite: resource.userState.isFavorite,
  isPlayed: resource.userState.isPlayed,
);

String? localDirectorySelectionScope(MediaResource resource, Uri sourceUrl) {
  final rawPath =
      sourceUrl.path.isNotEmpty ? sourceUrl.path : resource.ref.resourceId;
  final normalized = rawPath.replaceAll('\\', '/');
  final slash = normalized.lastIndexOf('/');
  if (slash <= 0) return null;
  return normalized.substring(0, slash);
}

PlayerSource _localPlayerSource(
  MediaResource resource,
  MediaPlayback playback,
  List<DanmakuComment> danmakuComments,
) => PlayerSource(
  url: playback.uri,
  title: resource.title,
  mediaHeaders: playback.headers,
  danmakuProvider:
      probeSiblingLocalDanmakuProvider(playback.uri) ??
      (playback.danmakuUri != null
          ? HttpDanmakuProvider(
              playback.danmakuUri!,
              headers: playback.danmakuHeaders,
            )
          : null),
  externalSubtitles: playback.externalSubtitles
      .map(
        (subtitle) => PlayerSubtitle(
          url: subtitle.uri,
          label: subtitle.label,
          codec: subtitle.codec,
          companionUrl: subtitle.companionUri,
          selectedByDefault: subtitle.selectedByDefault,
          cues: subtitle.cues,
        ),
      )
      .toList(growable: false),
  externalAudioTracks: deduplicatePlayerAudioTracks(
    playback.externalAudioTracks.map(
      (track) => PlayerAudioTrack(
        url: track.uri,
        label: track.label,
        codec: track.codec,
        language: track.language,
        selectedByDefault: track.selectedByDefault,
      ),
    ),
  ),
  externalAudioFailures: [
    for (final entry in playback.externalAudioFailures.indexed)
      PlayerAudioTrackFailure(
        label: entry.$2.label,
        codec: entry.$2.codec,
        language: entry.$2.language,
        message: entry.$2.message,
        sourceKey: 'source:${entry.$1}',
      ),
  ],
  danmakuComments: danmakuComments,
);

List<PlayerSubtitle> _externalSubtitlesForTarget(
  PlaybackTarget target, {
  int? primarySubtitleStreamIndex,
  int? secondarySubtitleStreamIndex,
  int? burnedSubtitleStreamIndex,
  bool subtitlesDisabled = false,
}) {
  final effectivePrimarySubtitleStreamIndex = subtitlesDisabled
      ? null
      : primarySubtitleStreamIndex ??
            target.subtitleStreams
                .where((stream) => stream.isDefault)
                .map((stream) => stream.index)
                .firstOrNull;
  final selectedPrimary = effectivePrimarySubtitleStreamIndex == null
      ? null
      : target.subtitleStreams
            .where(
              (stream) =>
                  stream.index == effectivePrimarySubtitleStreamIndex &&
                  _supportsNativeSidecarSubtitle(
                    target.subtitleDeliveryUrls[stream.index]?.codec,
                    url: target.subtitleDeliveryUrls[stream.index]?.url,
                  ),
            )
            .map((stream) => target.subtitleDeliveryUrls[stream.index])
            .firstOrNull;
  final selectedSecondary = secondarySubtitleStreamIndex == null
      ? null
      : target.subtitleStreams
            .where(
              (stream) =>
                  stream.index == secondarySubtitleStreamIndex &&
                  _supportsNativeSidecarSubtitle(
                    target.subtitleDeliveryUrls[stream.index]?.codec,
                    url: target.subtitleDeliveryUrls[stream.index]?.url,
                  ),
            )
            .map((stream) => target.subtitleDeliveryUrls[stream.index])
            .firstOrNull;
  final subtitles = <String, PlayerSubtitle>{};
  for (final subtitle in [?selectedPrimary, ?selectedSecondary]) {
    if (subtitle.streamIndex == burnedSubtitleStreamIndex) continue;
    subtitles[subtitle.url.toString()] = PlayerSubtitle(
      url: subtitle.url,
      label: subtitle.label,
      codec: subtitle.codec,
      selectedByDefault:
          !subtitlesDisabled &&
          subtitle.streamIndex == effectivePrimarySubtitleStreamIndex,
      cues: const [],
    );
  }
  return subtitles.values.toList(growable: false);
}

bool _supportsNativeSidecarSubtitle(String? codec, {Uri? url}) {
  final declaredCodec = codec?.trim().toLowerCase();
  final value = declaredCodec == null || declaredCodec.isEmpty
      ? url?.pathSegments.lastOrNull?.split('.').last.toLowerCase()
      : declaredCodec;
  return isTextSubtitleCodec(value) ||
      const {'pgs', 'sup', 'pgssub', 'hdmv_pgs_subtitle'}.contains(value);
}

bool _supportsIndependentSecondarySubtitle(String? codec, {Uri? url}) {
  final declaredCodec = codec?.trim().toLowerCase();
  final value = declaredCodec == null || declaredCodec.isEmpty
      ? url?.pathSegments.lastOrNull?.split('.').last.toLowerCase()
      : declaredCodec;
  return _supportsNativeSidecarSubtitle(codec, url: url) ||
      const {'sub', 'microdvd', 'idx', 'vobsub'}.contains(value) ||
      (url?.pathSegments.isNotEmpty == true &&
          url!.pathSegments.last.toLowerCase().endsWith('.idx'));
}

List<PlayerSubtitle> _mergePlayerSubtitles(
  Iterable<PlayerSubtitle> first,
  Iterable<PlayerSubtitle> second,
) {
  final values = <String, PlayerSubtitle>{};
  for (final subtitle in first.followedBy(second)) {
    values.putIfAbsent(subtitle.url.toString(), () => subtitle);
  }
  return values.values.toList(growable: false);
}

PlaybackTarget _localPlaybackTarget(
  MediaResource resource,
  MediaPlayback playback,
) => PlaybackTarget(
  itemId: resource.ref.resourceId,
  mediaSourceId: resource.ref.sourceId,
  playSessionId: 'local-${resource.ref.hashCode}',
  playMethod: 'DirectPlay',
  source: playback.uri,
  mediaHeaders: playback.headers,
  externalSubtitles: const [],
  mediaDuration: resource.duration,
  resumePosition: playback.resumePosition,
);

class PlayerPage extends StatefulWidget {
  const PlayerPage({
    super.key,
    required this.source,
    required this.server,
    this.sessionController,
    required this.target,
    required this.engine,
    this.requestedEngine,
    this.initialEngineReason,
    required this.preferences,
    required this.playbackPreferences,
    this.initialMaxStreamingBitrateMbps,
    this.queue = const [],
    this.queueIndex = 0,
    this.initialAudioStreamIndex,
    this.initialSubtitleStreamIndex,
    this.subtitleInitiallyDisabled = false,
    this.mediaSourceLocked = false,
    this.mediaItem,
    this.simklPlayback,
    this.danmuApiEndpoints = const [],
    this.initialDanmakuEnabled,
    this.localSession,
    this.explicitLocalQueue = false,
    this.onLocalPlaybackResult,
  });

  factory PlayerPage.local({
    Key? key,
    required LocalPlaybackSession session,
    required AppPreferences preferences,
    PlayerEnginePreference? engine,
    bool explicitQueue = false,
    ValueChanged<LocalPlaybackResult>? onResult,
    List<DanmakuComment> danmakuComments = const [],
    bool? initialDanmakuEnabled,
  }) {
    final current = _localMediaItem(session.resource);
    return PlayerPage(
      key: key,
      source: _localPlayerSource(
        session.resource,
        session.playback,
        danmakuComments,
      ),
      server: _localPlaybackServer,
      target: _localPlaybackTarget(session.resource, session.playback),
      engine: engine ?? preferences.playerEngine,
      preferences: preferences,
      playbackPreferences: preferences.playbackPreferences(),
      queue: session.queue.items.map(_localMediaItem).toList(growable: false),
      queueIndex: session.queue.currentIndex,
      mediaItem: current,
      initialDanmakuEnabled: initialDanmakuEnabled,
      localSession: session,
      explicitLocalQueue: explicitQueue,
      onLocalPlaybackResult: onResult,
    );
  }

  final PlayerSource source;
  final Server server;
  final SessionController? sessionController;
  final PlaybackTarget target;
  final PlayerEnginePreference engine;
  final PlayerEnginePreference? requestedEngine;
  final String? initialEngineReason;
  final AppPreferences preferences;
  final PlaybackPreferences playbackPreferences;
  final int? initialMaxStreamingBitrateMbps;
  final List<MediaItem> queue;
  final int queueIndex;
  final int? initialAudioStreamIndex;
  final int? initialSubtitleStreamIndex;
  final bool subtitleInitiallyDisabled;
  final bool mediaSourceLocked;
  final MediaItem? mediaItem;
  final SimklPlaybackSelection? simklPlayback;
  final List<DanmuApiEndpoint> danmuApiEndpoints;
  final bool? initialDanmakuEnabled;
  final LocalPlaybackSession? localSession;
  final bool explicitLocalQueue;
  final ValueChanged<LocalPlaybackResult>? onLocalPlaybackResult;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

typedef LocalPlaybackResult = ({
  MediaResourceRef? resource,
  Duration? position,
  Duration? duration,
  bool completed,
  String status,
});

enum _CompletionBehavior { stop, next, repeatOne, repeatAll }

enum _VerticalGesture { brightness, volume }

enum _SinglePointerGesture { seek, vertical }

class _PlayerPageState extends State<PlayerPage> with WidgetsBindingObserver {
  static int _nextMedia3OwnerId = 0;

  final int _media3OwnerId = _nextMedia3OwnerId++;
  final _repository = MediaServerRepository();
  final MpvVideoController _mpvController = MpvVideoController();
  MdkVideoController? _mdkController;
  late final NativePlaybackBridge _nativeBridge = NativePlaybackBridge(
    onCommand: (command, arguments) =>
        command == 'stop' ? _leavePlayer() : _control(command, arguments),
    onPip: (enabled) {
      if (!mounted || !_usesMdk) return;
      setState(() {
        _isInPictureInPicture = enabled;
        if (!enabled && _restoreControlsAfterPip) _showControls = true;
      });
    },
  );
  final JellyfinTrickplayLoader _trickplayLoader = JellyfinTrickplayLoader();
  final LocalSeekThumbnail _localSeekThumbnail = LocalSeekThumbnail();
  int? _localThumbnailGeneration;
  final EmbyBifThumbnailLoader _embyBifLoader = EmbyBifThumbnailLoader();
  StreamSubscription<Map<dynamic, dynamic>>? _events;
  Future<void>? _eventsCancellation;
  PlaybackSessionReporter? _nativeReporter;
  ({int run, Future<void> future})? _pendingNativeCompletion;
  final Set<Future<void>> _pendingNativeStops = {};
  final Set<Future<void>> _pendingReplacementStops = {};
  late PlayerEnginePreference _engine;
  late PlaybackRuntime _runtime;
  Timer? _hideControlsTimer;
  Timer? _deviceStatusTimer;
  Timer? _localProgressCheckpoint;
  Timer? _nextEpisodeTimer;
  Timer? _primaryMediaStartupTimer;
  Timer? _lanRemoteStateTimer;
  final Object _lanRemoteOwner = Object();
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Duration _bufferedPosition = Duration.zero;
  bool _canSeek = false;
  bool _playing = true;
  final Set<String> _traktCompletedItems = {};
  late final TraktPlaybackReporter _traktPlaybackReporter;
  late final SimklPlaybackReporter _simklPlaybackReporter;
  SimklPlaybackSelection? _simklPlayback;
  bool _showControls = true;
  bool _restoreControlsAfterPip = false;
  bool _showPlaybackStatistics = false;
  Timer? _playbackStatisticsTimer;
  final ValueNotifier<int> _playbackStatisticsRefresh = ValueNotifier(0);
  final ValueNotifier<int> _trackPanelRevision = ValueNotifier(0);
  bool _controlsLocked = false;
  bool _controlsHaveFocus = false;
  int _openControlPanels = 0;
  int _openSidePanels = 0;
  bool _buffering = true;
  bool _orientationLocked = false;
  bool _windowsFullscreen = false;
  bool _dimSecondaryDisplays = false;
  LinuxMprisService? _linuxMpris;
  bool? _lastTaskbarVisible;
  bool? _lastTaskbarPlaying;
  bool? _lastTaskbarHasPrevious;
  bool? _lastTaskbarHasNext;
  bool _dynamicBlackBarCropEnabled = false;
  Timer? _rightArrowHoldTimer;
  bool _keyboardTempSpeedActive = false;
  WindowsPlayerWindowMode _windowsPlayerWindowMode =
      WindowsPlayerWindowMode.main;
  bool _windowsPlayerWindowAlwaysOnTop = false;
  final PlayerOrientationController _orientationController =
      PlayerOrientationController();
  late _CompletionBehavior _completionBehavior;
  late bool _lastAutoPlayNext;
  double _speed = 1;
  double _lastAppliedManualSpeed = 1;
  int _speedChangeGeneration = 0;
  int _speedRequestGeneration = 0;
  Future<void> _speedDispatchTail = Future<void>.value();
  int _audioDelayChangeGeneration = 0;
  Future<void> _audioDelayChange = Future<void>.value();
  double _volume = 100;
  double _lastAudibleVolume = 100;
  double _longPressSpeedValue = 1;
  double _longPressSpeedStart = 1;
  bool _longPressSpeedActive = false;
  bool _showLongPressSpeedHint = false;
  String _resizeMode = 'fit';
  int _resizeModeChangeGeneration = 0;
  double _videoZoom = 1;
  double? _pinchZoomStart;
  bool _pinchZoomActive = false;
  late String _lastPreferredResizeMode;
  late MusicSoundPreferences _lastMusicSoundPreferences;
  int _musicCacheRequestedRun = -1;
  late bool _lastMusicCacheEnabled;
  late double _lastPreferredDefaultSpeed;
  late TrackLanguagePreference _lastPreferredAudioLanguage;
  late TrackLanguagePreference _lastPreferredSubtitleLanguage;
  late TrackLanguagePreference _lastPreferredSecondarySubtitleLanguage;
  late SubtitleChineseConversionPreference _lastSubtitleChineseConversion;
  int _automaticPrimarySubtitleGeneration = 0;
  int _automaticSecondarySubtitleGeneration = 0;
  Completer<void>? _automaticPrimarySubtitleAbort;
  Completer<void>? _automaticSecondarySubtitleAbort;
  Object _automaticSubtitleCacheOwner = Object();
  int _automaticSubtitleCacheRun = -1;
  final Map<String, _AutomaticSubtitleBinding> _automaticSubtitleBindings = {};
  final Set<String> _automaticSubtitleAttempts = {};
  final Set<String> _automaticSubtitleCommitting = {};
  _Track? _automaticSubtitleOriginalPrimary;
  _Track? _automaticSubtitleOriginalSecondary;
  _AutomaticSubtitleBinding? _automaticPrimaryPendingSelection;
  bool _automaticPrimaryRestoring = false;
  List<_Track> _audioTracks = const [];
  final Set<String> _failedVideoCodecs = {};
  final Set<String> _failedAudioCodecs = {};
  List<PlayerAudioTrackFailure> _externalAudioFailures = const [];
  List<_Track> _subtitleTracks = const [];
  MpvCoreCapabilities _mpvCoreCapabilities =
      const MpvCoreCapabilities.unknown();
  Anime4kPlan? _mpvAnime4kPlan;
  List<DanmakuTrack> _danmakuTracks = const [];
  List<DanmakuTrack>? _activeDanmakuTrackSource;
  List<DanmakuComment> _activeDanmakuCommentsCache = const [];
  List<DanmakuComment>? _danmakuHeatmapSource;
  Duration? _danmakuHeatmapDuration;
  List<double> _danmakuHeatmapCache = const [];
  var _sessionDanmakuEnabled = false;
  var _loadingDanmakuFromApi = false;
  var _loadingEmbyDanmaku = false;
  var _embyDanmakuLoadGeneration = 0;
  Completer<void>? _embyDanmakuAbort;
  var _danmakuLoadState = _DanmakuLoadState.idle;
  String? _danmakuLoadError;
  var _danmakuLoadGeneration = 0;
  var _subtitleOperationInProgress = false;
  var _subtitleOperationGeneration = 0;
  final _aiSubtitleTranslator = AiSubtitleTranslator();
  final _aiSubtitleSource = AiSubtitleSource();
  final _aiSpeechRecognizer = AiSpeechRecognizer();
  _AiTranslationSession? _aiTranslationSession;
  Completer<void>? _wholeSubtitleAbort;
  bool Function()? _wholeSubtitleStillCurrent;
  bool _flutterSubtitleFontLoaded = false;
  String? _lastFlutterSubtitleFontPath;
  bool _aiUsageWarningShown = false;
  double? _seekPreview;
  String? _seekGestureLabel;
  double? _gestureSeekStart;
  bool _gestureStartedInSystemEdge = false;
  final Set<int> _playerTouchPointers = {};
  bool _gestureHadMultiplePointers = false;
  bool _gestureCancelled = false;
  Offset _singlePointerMovement = Offset.zero;
  Offset _singlePointerStart = Offset.zero;
  double? _seekSliderStart;
  double _gestureSeekDelta = 0;
  Timer? _thumbnailTimer;
  int _thumbnailGeneration = 0;
  late bool _lastShowSeekThumbnail;
  Uint8List? _seekThumbnail;
  int? _seekThumbnailPositionMs;
  int? _seekOverridePositionMs;
  DateTime? _seekOverrideUntil;
  int _seekGeneration = 0;
  final FocusNode _remoteFocusNode = FocusNode();
  PointerDeviceKind? _lastPlayerPointerKind;
  late PlayerSource _source;
  final List<MediaPlayback> _ownedPlaybackPlans = [];
  final PlayerTimelineCache _timelineCache = PlayerTimelineCache();
  late PlaybackTarget _target;
  late Server _activeServer;
  String? _playbackRouteUrl;
  int _playbackMetadataGeneration = 0;
  MediaItem? _currentItem;
  String? _manualMarkerItemId;
  int _manualMarkerGeneration = 0;
  Duration? _manualIntroStart;
  Duration? _manualIntroEnd;
  Duration? _manualIntroDraftStart;
  Duration? _manualOutroStart;
  MediaItem? _programDetailItem;
  late int _queueIndex;
  late List<MediaItem> _queue;
  var _switchingItem = false;
  var _completedDuringItemSwitch = false;
  var _localPlaybackCompleted = false;
  Future<void> _localProgressWrite = Future<void>.value();
  _PreviousPlaybackSource? _previousPlaybackSource;
  var _isLeaving = false;
  final _playbackFeedbackMessengerKey = GlobalKey<ScaffoldMessengerState>();
  CoveFeedbackHandle? _playbackErrorFeedback;
  ({String message, CoveFeedbackAction action})? _playbackRetry;
  var _windowsSideDrawerOpen = false;
  var _windowsSideDrawerTab = 0;
  var _windowsSideDrawerHoldingPanel = false;
  Timer? _windowsOsdTimer;
  String? _windowsOsdMessage;
  var _windowsOsdSeverity = CoveFeedbackSeverity.info;
  CoveFeedbackAction? _windowsOsdAction;
  Future<void>? _leaveTask;
  late final AsyncCallback _windowsOpenMediaExit = _leavePlayer;
  var _showedEngineFallback = false;
  PlaybackRunToken? _refreshingRun;
  var _refreshedCurrentStream = false;
  var _remoteDirectFallbackAttempted = false;
  var _switchingEngine = false;
  StreamSubscription<dynamic>? _castEventChanges;
  int _castRequestSerial = 0;
  String? _activeCastRequestId;
  int? _activeCastPlaybackRun;
  bool _castBusy = false;
  bool _castTranscodeRetryAttempted = false;
  bool _activeCastForceTranscode = false;
  final PlaybackRunGuard _playbackRuns = PlaybackRunGuard();
  int? _terminalPlaybackRun;
  int? _networkFailurePlaybackRun;
  var _nativePrimaryMediaOpened = false;
  int? _mpvTlsRetryRun;
  var _media3PrimaryMediaOpened = false;
  String? _nextPreloadSession;
  int? _nextPreloadAttemptId;
  Completer<void>? _nextPreloadAbort;
  int _nextPreloadGeneration = 0;
  bool _nextPreloadResolving = false;
  late bool _lastNextPreloadAvailable;
  var _primaryFirstFrameRendered = false;
  final Stopwatch _media3StartupElapsed = Stopwatch();
  Duration _media3StartupDeadline = Duration.zero;
  var _startupTimeoutRetryUsed = false;
  var _automaticPrematureEndRecoveryAttempts = 0;
  Duration? _prematureEndRecoveryBaseline;
  final Set<String> _attemptedMediaSourceIds = {};
  bool _triedAlternateRoute = false;
  bool _episodeSwipe = false;
  var _isInPictureInPicture = false;
  var _appliedAudioLanguage = false;
  var _appliedSubtitleLanguage = false;
  var _appliedSecondarySubtitleLanguage = false;
  var _appliedInitialAudioSelection = false;
  var _appliedInitialSubtitleSelection = false;
  var _subtitleChoiceRun = 0;
  var _audioChoiceRun = 0;
  PlaybackSourceFingerprint? _preferredSourceFingerprint;
  PlaybackSelectionPreference? _localSavedSelection;
  late bool _mediaSourceLocked;
  int? _preferredAudioStreamIndex;
  int? _preferredSubtitleStreamIndex;
  int? _preferredSecondarySubtitleStreamIndex;
  bool _secondarySubtitleSelectionDisabled = false;
  List<MediaSubtitleCue> _nonMpvSecondaryCues = const [];
  Duration _nonMpvSecondaryLongestCue = Duration.zero;
  List<SecondarySubtitleImageFrame> _nonMpvSecondaryImages = const [];
  String _embeddedSecondaryText = '';
  List<SecondarySubtitleImage> _embeddedSecondaryImages = const [];
  int? _embeddedSecondaryId;
  StreamSubscription<dynamic>? _embeddedSecondaryEvents;
  DateTime? _lastEmbeddedSecondarySync;
  _Track? _nonMpvSecondaryTrack;
  int _nonMpvSecondarySelectionGeneration = 0;
  int? _sessionMaxStreamingBitrateMbps;
  PlaybackSubtitleMode _subtitleMode = PlaybackSubtitleMode.automatic;
  late bool _subtitleSelectionDisabled;
  final Set<String> _skippedSegmentIds = {};
  int? _nextEpisodeSeconds;
  _VerticalGesture? _verticalGesture;
  _SinglePointerGesture? _singlePointerGesture;
  var _verticalGestureGeneration = 0;
  double? _verticalGestureStart;
  double _verticalGestureDelta = 0;
  double? _systemLevel;
  double? _pendingMediaBrightness;
  Timer? _systemLevelTimer;
  Timer? _remoteSeekRepeatTimer;
  LogicalKeyboardKey? _remoteSeekRepeatKey;
  var _remoteSeekRepeatDelta = 0;
  var _remoteSeekRepeatInFlight = false;
  bool _remoteSeekPreviewActive = false;
  final PlaybackSessionDiagnostics _sessionDiagnostics =
      PlaybackSessionDiagnostics();
  late PlaybackInspectorSnapshot _inspectorSnapshot;
  var _inspectorHasStarted = false;
  var _appVersion = CoveAppVersion.fallback;
  late final SleepTimerController _sleepTimer;
  PlayerDeviceStatus _deviceStatus = const PlayerDeviceStatus();
  late final Widget _playbackStatisticsOverlay = IgnorePointer(
    child: RepaintBoundary(
      child: ValueListenableBuilder<int>(
        valueListenable: _playbackStatisticsRefresh,
        builder: (context, revision, child) => _PlaybackStatisticsOverlay(
          snapshot: _inspectorSnapshot,
          clock: _clock,
          deviceStatus: _deviceStatus,
          playbackSpeed: _speed,
        ),
      ),
    ),
  );

  bool get _isLocalPlayback => widget.localSession != null;
  bool get _isServerPlayback => !_isLocalPlayback && !_source.offlineOnly;

  bool get _supportsSecondarySubtitle => _usesMpv
      ? _mpvCoreCapabilities.supports(MpvCoreCapability.secondarySubtitle)
      : _isAndroid;

  bool get _supportsSecondarySubtitleScale => _usesMpv
      ? _mpvCoreCapabilities.supports(
              MpvCoreCapability.secondarySubtitleScale,
            ) ||
            _mpvCoreCapabilities.supports(MpvCoreCapability.secondarySubtitle)
      : _isAndroid;

  bool get _canUseTouchGestures =>
      !_isLeaving && !_controlsLocked && !_isInPictureInPicture;

  bool get _isTouchGestureInput =>
      !_isWindows || _lastPlayerPointerKind == PointerDeviceKind.touch;

  void _onPlayerPointerDown(PointerDownEvent event) {
    _lastPlayerPointerKind = event.kind;
    if (event.kind == PointerDeviceKind.touch) {
      if (_playerTouchPointers.isEmpty) {
        _gestureHadMultiplePointers = false;
        _gestureCancelled = false;
        _gestureStartedInSystemEdge = _isInSystemGestureEdge(
          event.localPosition,
        );
      }
      _playerTouchPointers.add(event.pointer);
      if (_playerTouchPointers.length > 1) _gestureHadMultiplePointers = true;
    }
    if (!_isWindows ||
        _isLeaving ||
        _controlsLocked ||
        !_canSeek ||
        event.kind != PointerDeviceKind.mouse) {
      return;
    }
    final button = smallestButton(event.buttons);
    if (button == kBackMouseButton) {
      unawaited(
        _seekBy(-widget.preferences.playerUiPreferences.rewindSeconds * 1000),
      );
    } else if (button == kForwardMouseButton) {
      unawaited(
        _seekBy(widget.preferences.playerUiPreferences.forwardSeconds * 1000),
      );
    }
  }

  void _onPlayerPointerUp(PointerUpEvent event) {
    _playerTouchPointers.remove(event.pointer);
  }

  void _onPlayerPointerCancel(PointerCancelEvent event) {
    if (_playerTouchPointers.remove(event.pointer)) _gestureCancelled = true;
  }

  bool get _usesMpv => _engine == PlayerEnginePreference.mpv;
  bool get _usesMdk => _engine == PlayerEnginePreference.mdk;
  bool get _usesNativeVideo => _usesMpv || _usesMdk;
  String get _engineLabel => _runtime == PlaybackRuntime.webBrowser
      ? 'Web'
      : _usesMdk
      ? 'MDK'
      : _usesMpv
      ? 'MPV'
      : 'Media3';

  String get _requestedEngineLabel => switch (widget.requestedEngine ?? widget.engine) {
    PlayerEnginePreference.automatic => 'automatic',
    PlayerEnginePreference.exoPlayer => 'Media3',
    PlayerEnginePreference.mpv => 'MPV',
    PlayerEnginePreference.mdk => 'MDK',
  };

  String? get _decoderRequest => _usesMdk || _runtime == PlaybackRuntime.webBrowser
      ? null
      : _usesMpv
      ? (_preferences.mpvDolbyVisionFixEnabled &&
                _target.videoHdrFormat == 'Dolby Vision'
            ? 'software (DV)' : _preferences.mpvDecoderPreference.name)
      : _preferences.exoVideoDecoderPreference.name;
  NativeVideoController get _nativeController =>
      _usesMdk ? (_mdkController ??= MdkVideoController()) : _mpvController;

  bool get _supportsInSessionEngineSwitch =>
      (_isWindows && _runtime != PlaybackRuntime.webBrowser) ||
      (_isAndroid && !_isLocalPlayback && !_source.offlineOnly);

  bool get _canRecoverMedia3WithMpv =>
      _supportsInSessionEngineSwitch ||
      (_isAndroid &&
          _isLocalPlayback &&
          _runtime == PlaybackRuntime.androidMedia3);

  void _updatePlayerState(VoidCallback update) {
    final audio = _audioTracks;
    final currentItem = _currentItem;
    final target = _target;
    final externalSubtitles = _source.externalSubtitles;
    final subtitles = _subtitleTracks;
    final secondary = _nonMpvSecondaryTrack;
    final danmaku = _danmakuTracks;
    final danmakuEnabled = _sessionDanmakuEnabled;
    final danmakuState = _danmakuLoadState;
    final danmakuError = _danmakuLoadError;
    final loadingEmbyDanmaku = _loadingEmbyDanmaku;
    final subtitleOperation = _subtitleOperationInProgress;
    final aiTranslation = _aiTranslationSession?.active == true;
    setState(update);
    if (!identical(audio, _audioTracks) ||
        !identical(currentItem, _currentItem) ||
        !identical(target, _target) ||
        !identical(externalSubtitles, _source.externalSubtitles) ||
        !identical(subtitles, _subtitleTracks) ||
        !identical(secondary, _nonMpvSecondaryTrack) ||
        !identical(danmaku, _danmakuTracks) ||
        danmakuEnabled != _sessionDanmakuEnabled ||
        danmakuState != _danmakuLoadState ||
        danmakuError != _danmakuLoadError ||
        loadingEmbyDanmaku != _loadingEmbyDanmaku ||
        subtitleOperation != _subtitleOperationInProgress ||
        aiTranslation != (_aiTranslationSession?.active == true)) {
      _trackPanelRevision.value++;
    }
    if (subtitleOperation && !_subtitleOperationInProgress) {
      scheduleMicrotask(() {
        if (mounted && !_isLeaving) _observeAutomaticSubtitleTracks();
      });
    }
    _syncLinuxMpris();
  }

  PlaybackPreferences get _preferences =>
      widget.preferences.playbackPreferences();

  MediaDisplayPreference get _mediaDisplayPreference => widget.preferences
      .mediaDisplayPreference(_activeServer.id, _target.itemId);

  double get _subtitleScale =>
      _mediaDisplayPreference.subtitleScale ?? _preferences.subtitleScale;
  double get _secondarySubtitleScale =>
      _mediaDisplayPreference.secondarySubtitleScale ??
      _preferences.secondarySubtitleScale;
  int get _secondarySubtitlePosition =>
      _mediaDisplayPreference.secondarySubtitlePosition ??
      _preferences.secondarySubtitlePosition;
  bool get _secondarySubtitleBold =>
      _mediaDisplayPreference.secondarySubtitleBold ?? false;
  int get _secondarySubtitleColor =>
      _mediaDisplayPreference.secondarySubtitleColor ??
      _preferences.subtitleColor;
  double get _subtitleBottomPadding =>
      _mediaDisplayPreference.subtitleBottomPadding ??
      _preferences.subtitleBottomPadding;
  bool get _subtitleBold => _mediaDisplayPreference.subtitleBold ?? false;

  Set<String> get _rememberedDisabledDanmakuTracks =>
      widget.preferences.playerUiPreferences.rememberDanmakuSources
      ? _mediaDisplayPreference.disabledDanmakuTrackIds
      : const {};

  int get _audioDelayMilliseconds =>
      _mediaDisplayPreference.audioDelayMilliseconds ?? 0;

  int get _subtitleDelayMilliseconds =>
      _mediaDisplayPreference.subtitleDelayMilliseconds ??
      _preferences.subtitleDelayMilliseconds;

  int get _secondarySubtitleDelayMilliseconds =>
      _mediaDisplayPreference.secondarySubtitleDelayMilliseconds ??
      _preferences.subtitleDelayMilliseconds;

  int _savedDanmakuTrackOffset(String trackId) =>
      _mediaDisplayPreference.danmakuTrackOffsets[trackId] ?? 0;

  List<DanmakuComment> get _activeDanmakuComments {
    if (identical(_activeDanmakuTrackSource, _danmakuTracks)) {
      return _activeDanmakuCommentsCache;
    }
    _activeDanmakuTrackSource = _danmakuTracks;
    return _activeDanmakuCommentsCache = List<DanmakuComment>.unmodifiable([
      for (final track in _danmakuTracks)
        if (track.enabled)
          ...track.comments.map(
            (comment) =>
                _offsetDanmakuComment(comment, track.timeOffsetMilliseconds),
          ),
    ]);
  }

  List<double> get _danmakuHeatmap {
    if (!widget.preferences.danmakuHeatmapEnabled ||
        _duration <= Duration.zero) {
      return const [];
    }
    final comments = _activeDanmakuComments;
    if (identical(_danmakuHeatmapSource, comments) &&
        _danmakuHeatmapDuration == _duration) {
      return _danmakuHeatmapCache;
    }
    const bucketCount = 120;
    final counts = List<int>.filled(bucketCount, 0);
    for (final comment in comments) {
      if (comment.start < Duration.zero || comment.start > _duration) continue;
      final index = math.min(
        bucketCount - 1,
        comment.start.inMilliseconds * bucketCount ~/ _duration.inMilliseconds,
      );
      counts[index]++;
    }
    final smoothed = List<double>.generate(bucketCount, (index) {
      var total = counts[index];
      var samples = 1;
      if (index > 0) {
        total += counts[index - 1];
        samples++;
      }
      if (index + 1 < bucketCount) {
        total += counts[index + 1];
        samples++;
      }
      return total / samples;
    });
    final maximum = smoothed.fold<double>(0, math.max);
    _danmakuHeatmapSource = comments;
    _danmakuHeatmapDuration = _duration;
    return _danmakuHeatmapCache = maximum <= 0
        ? const []
        : List<double>.unmodifiable(smoothed.map((value) => value / maximum));
  }

  int get _danmakuCommentCount =>
      _danmakuTracks.fold(0, (total, track) => total + track.commentCount);

  bool get _hasDanmaku => _danmakuTracks.any((track) => track.commentCount > 0);

  PlayerCapabilities get _playerCapabilities => _usesNativeVideo
      ? _nativeController.capabilities
      : Media3Video.capabilities;

  PlayerCommandExecutor get _playerCommands =>
      _usesNativeVideo ? _nativeController : Media3Video.commands;

  List<PlayerTimelineChapter> get _timelineChapters =>
      widget.preferences.playerUiPreferences.chapterDisplayMode ==
          PlayerChapterDisplayMode.hidden
      ? const []
      : normalizePlayerChapters(_target.chapters, duration: _duration);

  List<PlayerTimelineEntry> get _timelineEntries {
    final preferences = _preferences;
    final preferenceSignature = Object.hash(
      preferences.danmakuTimeOffsetMilliseconds,
      preferences.danmakuMergeDuplicates,
      Object.hashAll(
        preferences.danmakuFilterRules.map(
          (rule) => Object.hash(rule.type, rule.pattern),
        ),
      ),
    );
    return _timelineCache.resolve(
      sourceIdentity: _source,
      tracksIdentity: _danmakuTracks,
      duration: _duration,
      preferencesSignature: preferenceSignature,
      build: () => buildPlayerTimelineEntries(
        subtitles: _source.externalSubtitles,
        danmaku: DanmakuRenderPolicy.apply(
          _activeDanmakuComments,
          timeOffsetMilliseconds: preferences.danmakuTimeOffsetMilliseconds,
          mergeDuplicates: preferences.danmakuMergeDuplicates,
          convertToSimplified: preferences.danmakuConvertToSimplified,
          filterRules: preferences.danmakuFilterRules,
        ),
        duration: _duration,
      ),
    );
  }

  List<DanmakuTrack> _tracksForSource(PlayerSource source) {
    final saved = widget.preferences.mediaDisplayPreference(
      _activeServer.id,
      _target.itemId,
    );
    final savedOffsets = saved.danmakuTrackOffsets;
    final disabledTracks =
        widget.preferences.playerUiPreferences.rememberDanmakuSources
        ? saved.disabledDanmakuTrackIds
        : const <String>{};
    final tracks = <DanmakuTrack>[];
    final ids = <String>{};
    for (final track in source.danmakuTracks) {
      if (track.id.trim().isEmpty || !ids.add(track.id)) continue;
      tracks.add(
        track.copyWith(
          enabled: track.enabled && !disabledTracks.contains(track.id),
          timeOffsetMilliseconds: savedOffsets[track.id] ?? 0,
        ),
      );
    }
    if (source.danmakuComments.isNotEmpty &&
        !tracks.any((track) => track.source == DanmakuSource.explicit)) {
      tracks.add(
        DanmakuTrack(
          id: _explicitDanmakuTrackId,
          label: '已提供弹幕',
          source: DanmakuSource.explicit,
          comments: source.danmakuComments,
          removable: false,
          enabled: !disabledTracks.contains(_explicitDanmakuTrackId),
          timeOffsetMilliseconds: savedOffsets[_explicitDanmakuTrackId] ?? 0,
        ),
      );
    }
    return List<DanmakuTrack>.unmodifiable(tracks);
  }

  List<DanmakuTrack> _replaceDanmakuTrack(DanmakuTrack next) {
    final tracks = [..._danmakuTracks];
    final index = tracks.indexWhere((track) => track.id == next.id);
    if (index < 0) {
      tracks.add(next);
    } else {
      tracks[index] = next;
    }
    return List<DanmakuTrack>.unmodifiable(tracks);
  }

  String _uniqueDanmakuTrackId(String base) {
    var id = base;
    var suffix = 2;
    while (_danmakuTracks.any((track) => track.id == id)) {
      id = '$base-$suffix';
      suffix++;
    }
    return id;
  }

  bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;

  bool get _isWindows => isDesktopShell;

  bool get _refreshingStream {
    final run = _refreshingRun;
    return run != null && _playbackRuns.isCurrent(run);
  }

  bool get _acceptsPlaybackEvents => _terminalPlaybackRun != _playbackRuns.run;

  bool get _primaryMediaOpened =>
      _usesNativeVideo ? _nativePrimaryMediaOpened : _media3PrimaryMediaOpened;

  bool get _canFallbackRemoteDirectSource =>
      _target.isRemoteDirectSource &&
      !_remoteDirectFallbackAttempted &&
      (!_primaryMediaOpened || _isEmyaRedirectSource(_target.source));

  bool _fallbackRemoteDirectSource({String? failureCategory}) {
    if (!_canFallbackRemoteDirectSource) return false;
    if (failureCategory != null &&
        !const {
          'network',
          'server_busy',
          'server_unavailable',
          'stream_expired',
          'stream_ended',
          'unknown',
        }.contains(failureCategory)) {
      return false;
    }
    _remoteDirectFallbackAttempted = true;
    unawaited(
      _refreshPlaybackTarget(
        forceServerFallback: true,
        retryReason: 'STRM 直连失败，切换到服务器播放',
      ),
    );
    return true;
  }

  bool get _isCurrentQueueItemAudio =>
      _queueIndex >= 0 &&
      _queueIndex < _queue.length &&
      _queue[_queueIndex].isAudio;

  Server _serverForTarget(PlaybackTarget target) {
    final reportUrl = target.reportServerUrl.trim();
    return reportUrl.isEmpty
        ? _activeServer
        : _activeServer.copyWith(url: reportUrl);
  }

  Uri? _artworkForTarget(PlaybackTarget target, MediaItem? item) {
    if (item == null) return _source.artworkUri;
    final request = MediaImageRequest.primary(
      _serverForTarget(target),
      item,
      role: MediaImageRole.detailHero,
      quality: ImageQuality.standard,
    );
    return request.uri;
  }

  _ProgramDetailArtwork? _programDetailArtwork() {
    final currentItem = _currentItem;
    final item =
        _programDetailItem ??
        (currentItem?.seriesId?.trim().isNotEmpty == true ? null : currentItem);
    if (item == null) return null;
    final server = _serverForTarget(_target);
    if (item.logoImageTag?.trim().isNotEmpty == true) {
      return _ProgramDetailArtwork(
        request: MediaImageRequest.logo(
          server,
          item,
          quality: ImageQuality.standard,
        ),
        isLogo: true,
      );
    }
    if (item.primaryImageTag?.trim().isNotEmpty == true) {
      return _ProgramDetailArtwork(
        request: MediaImageRequest.primary(
          server,
          item,
          role: MediaImageRole.episode,
          quality: ImageQuality.standard,
        ),
        isLogo: false,
      );
    }
    return null;
  }

  Future<void> _loadProgramDetailItem(MediaItem? item) async {
    final seriesId = item?.seriesId?.trim();
    if (item == null || seriesId == null || seriesId.isEmpty) return;
    final server = _serverForTarget(_target);
    try {
      final ancestors = await _repository.ancestors(server, item.id);
      final series = ancestors
          .where((ancestor) => ancestor.id == seriesId || ancestor.isSeries)
          .firstOrNull;
      if (!mounted ||
          _currentItem?.id != item.id ||
          _activeServer.id != server.id ||
          series == null) {
        return;
      }
      setState(() => _programDetailItem = series);
    } on Object {
      // The program-detail action remains available when ancestor enrichment
      // is unavailable on an older server route.
    }
  }

  Future<void> _refreshDeviceStatus() async {
    final value = await PlayerDeviceStatusReader.read();
    if (!mounted) return;
    setState(() => _deviceStatus = value);
  }

  void _startDeviceStatusUpdates() {
    _deviceStatusTimer?.cancel();
    if (_isLeaving || _isInPictureInPicture) return;
    unawaited(_refreshDeviceStatus());
    _deviceStatusTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(_refreshDeviceStatus()),
    );
  }

  void _stopDeviceStatusUpdates() {
    _deviceStatusTimer?.cancel();
    _deviceStatusTimer = null;
  }

  bool _ownsPlaybackReplacement(PlaybackRunToken token) =>
      mounted && !_isLeaving && _playbackRuns.isCurrent(token);

  String get _media3SessionId =>
      '$_media3OwnerId:${_target.itemId}:${_target.playSessionId}:${_playbackRuns.run}';

  String _media3CacheScope(
    Server server,
    String itemId,
    String mediaSourceId,
  ) => jsonEncode([
    'cove',
    server.id,
    if (server.userId.trim().isEmpty) 'device' else 'user',
    server.userId.trim().isEmpty ? server.deviceId : server.userId,
    itemId,
    mediaSourceId,
  ]);

  bool _shouldIgnoreSeekEvent(int positionMs) {
    final target = _seekOverridePositionMs;
    final until = _seekOverrideUntil;
    if (target == null || until == null) return false;
    if ((positionMs - target).abs() <= 1200) {
      _seekOverridePositionMs = null;
      _seekOverrideUntil = null;
      return false;
    }
    if (DateTime.now().isBefore(until)) return true;
    _seekOverridePositionMs = null;
    _seekOverrideUntil = null;
    return false;
  }

  @override
  void initState() {
    super.initState();
    _traktPlaybackReporter = TraktPlaybackReporter(
      trakt: widget.preferences.trakt,
      resolveShowIds: _resolveTraktShowIds,
    );
    _simklPlaybackReporter = SimklPlaybackReporter(widget.preferences.simkl);
    _simklPlayback = widget.simklPlayback;
    WidgetsBinding.instance.addObserver(this);
    _lastNextPreloadAvailable = _nextPreloadAvailable;
    _lastShowSeekThumbnail =
        widget.preferences.playerUiPreferences.showSeekThumbnail;
    widget.preferences.addListener(_onPreferencesChanged);
    _lastFlutterSubtitleFontPath = widget.preferences.subtitleFontPath;
    _sleepTimer = SleepTimerController(onElapsed: _onSleepTimerElapsed);
    _sleepTimer.addListener(_onSleepTimerChanged);
    _source = widget.source;
    _activeServer = widget.server;
    _queue = widget.queue;
    _externalAudioFailures = _source.externalAudioFailures;
    _target = widget.target;
    if (_target.mediaSourceId.isNotEmpty) {
      _attemptedMediaSourceIds.add(_target.mediaSourceId);
    }
    _sessionMaxStreamingBitrateMbps = widget.initialMaxStreamingBitrateMbps;
    final localPlayback = widget.localSession?.playback;
    if (localPlayback != null) _ownedPlaybackPlans.add(localPlayback);
    _loadPlaybackMetadata(_target);
    _startDeviceStatusUpdates();
    _currentItem =
        widget.mediaItem ??
        _queue.where((item) => item.id == widget.target.itemId).firstOrNull;
    unawaited(_loadManualMarkers());
    final savedSelection = _currentItem == null
        ? const PlaybackSelectionPreference()
        : _isLocalPlayback
        ? widget.preferences.playbackSelection(
            'local:${widget.localSession!.source.descriptor.id}',
            'local',
            _currentItem!.id,
            seriesId: localDirectorySelectionScope(
              widget.localSession!.resource,
              _source.url,
            ),
          )
        : widget.preferences.playbackSelection(
            _activeServer.id,
            _activeServer.userId,
            _currentItem!.id,
            seriesId: _currentItem!.seriesId,
          );
    _localSavedSelection = _isLocalPlayback ? savedSelection : null;
    _sessionMaxStreamingBitrateMbps ??=
        savedSelection.maxStreamingBitrateMbps == 0
        ? null
        : savedSelection.maxStreamingBitrateMbps;
    _preferredSourceFingerprint = savedSelection.sourceDefault == true
        ? null
        : savedSelection.source;
    _mediaSourceLocked =
        widget.mediaSourceLocked ||
        (savedSelection.sourceDefault != true && savedSelection.source != null);
    _preferredAudioStreamIndex =
        widget.initialAudioStreamIndex ??
        (savedSelection.audioDefault == true
            ? null
            : _streamIndexForFingerprint(
                    _target.audioStreams,
                    savedSelection.audio,
                  ) ??
                  _defaultStreamIndex(_target.audioStreams));
    _preferredSubtitleStreamIndex =
        widget.initialSubtitleStreamIndex ??
        (widget.subtitleInitiallyDisabled
            ? null
            : savedSelection.primarySubtitleDefault == true
            ? null
            : _streamIndexForFingerprint(
                    _target.subtitleStreams,
                    savedSelection.primarySubtitle,
                  ) ??
                  _defaultStreamIndex(_target.subtitleStreams));
    _preferredSecondarySubtitleStreamIndex =
        savedSelection.secondarySubtitleDisabled == true
        ? null
        : _streamIndexForFingerprint(
            _target.subtitleStreams,
            savedSelection.secondarySubtitle,
          );
    _secondarySubtitleSelectionDisabled =
        savedSelection.secondarySubtitleDisabled == true;
    _subtitleSelectionDisabled =
        widget.subtitleInitiallyDisabled ||
        (widget.initialSubtitleStreamIndex == null &&
            savedSelection.subtitlesDisabled == true);
    _duration = _knownPlaybackDuration();
    unawaited(_loadProgramDetailItem(_currentItem));
    _danmakuTracks = _tracksForSource(_source);
    _danmakuLoadState = _danmakuCommentCount == 0
        ? _DanmakuLoadState.idle
        : _DanmakuLoadState.loaded;
    _sessionDanmakuEnabled =
        widget.initialDanmakuEnabled ?? _preferences.danmakuEnabled;
    unawaited(_loadDanmakuForCurrentItem());
    _runtime = resolveCurrentPlaybackRuntime(widget.engine).runtime;
    _engine = switch (_runtime) {
      PlaybackRuntime.androidMedia3 => PlayerEnginePreference.exoPlayer,
      PlaybackRuntime.androidMdk ||
      PlaybackRuntime.windowsMdk ||
      PlaybackRuntime.linuxMdk => PlayerEnginePreference.mdk,
      _ => PlayerEnginePreference.mpv,
    };
    CrashReporter.instance.setPlaybackContext(
      engine: _engineLabel,
      playMethod: _target.playMethod,
    );
    _beginInspectorSession();
    PlaybackSupportBundle.attach(
      this,
      () => _sessionDiagnostics.buildBundle(
        _inspectorSnapshot,
        appVersion: _appVersion,
        publish: false,
        currentSession: true,
      ),
    );
    unawaited(_loadAppVersion());
    _queueIndex = widget.queueIndex;
    _lastAutoPlayNext = widget.explicitLocalQueue || _preferences.autoPlayNext;
    _completionBehavior = _lastAutoPlayNext
        ? _CompletionBehavior.next
        : _CompletionBehavior.stop;
    _lastPreferredDefaultSpeed = _preferences.defaultSpeed;
    _lastMusicSoundPreferences = widget.preferences.musicSoundPreferences;
    _lastMusicCacheEnabled = widget.preferences.musicCacheEnabled;
    final ui = widget.preferences.playerUiPreferences;
    _speed = ui.speedCarryMode == SpeedCarryMode.always
        ? ui.lastManualSpeed ?? _preferences.defaultSpeed
        : _preferences.defaultSpeed;
    _lastAppliedManualSpeed = _speed;
    final displayPreference = widget.preferences.mediaDisplayPreference(
      _activeServer.id,
      _target.itemId,
    );
    _resizeMode =
        displayPreference.resizeMode ?? _preferences.defaultResizeMode;
    _videoZoom = displayPreference.videoZoom ?? 1;
    _lastPreferredResizeMode = _preferences.defaultResizeMode;
    _lastPreferredAudioLanguage = _preferences.audioLanguage;
    _lastPreferredSubtitleLanguage = _preferences.subtitleLanguage;
    _lastSubtitleChineseConversion = _preferences.subtitleChineseConversion;
    _lastPreferredSecondarySubtitleLanguage =
        _preferences.secondarySubtitleLanguage;
    if (_isWindows) {
      CoveWindowsWindowControls.initialize();
      CoveWindowsWindowControls.fullscreenState.addListener(
        _onWindowsFullscreenChanged,
      );
      CoveWindowsWindowControls.playerWindowMode.addListener(
        _onWindowsPlayerWindowChanged,
      );
      CoveWindowsWindowControls.playerWindowAlwaysOnTop.addListener(
        _onWindowsPlayerWindowChanged,
      );
      CoveWindowsWindowControls.registerPlayerWindowCloseRequested(
        _onWindowsPlayerWindowCloseRequested,
      );
      CoveWindowsWindowControls.registerSystemMediaCommand(
        _onWindowsSystemMediaCommand,
      );
      CoveWindowsWindowControls.registerPlayerOpenMediaExit(
        _windowsOpenMediaExit,
      );
      _syncWindowsTaskbarPlaybackState(force: true);
      _startLinuxMpris();
    }
    if (_isAndroid) {
      unawaited(_setKeepScreenOn(true));
      unawaited(
        _setAutoPictureInPicture(widget.preferences.autoPictureInPicture),
      );
      unawaited(_orientationController.enter());
      unawaited(
        _orientationController.setDefaultOrientation(
          _preferences.defaultOrientation,
          videoWidth: _target.videoWidth,
          videoHeight: _target.videoHeight,
        ),
      );
    }
    if (isWindowsOnly) unawaited(_setWindowsFullscreen(true));
    if (_source.offlineOnly) {
      OfflinePlaybackProgress.shared.begin(_activeServer, _target.itemId);
    }
    if (_isLocalPlayback || _source.offlineOnly) {
      _startLocalProgressCheckpoint();
    }
    if (_usesNativeVideo) {
      if (_isServerPlayback) _nativeReporter = _createNativeReporter(_target);
    } else {
      unawaited(_listenToMedia3Events());
      if (_isAndroid) {
        Media3Video.control.invokeMethod<void>('requestNotifications');
      }
      _control('setSpeed', {'speed': _speed});
      _control('setResizeMode', {'mode': _resizeMode});
      _control('setSeekMode', {'mode': _preferences.seekMode.name});
      final storedBrightness = displayPreference.brightness;
      if (_isAndroid && storedBrightness != null) {
        unawaited(
          _control('setBrightness', {'value': storedBrightness}).then((_) {
            if (mounted) setState(() => _systemLevel = storedBrightness);
          }),
        );
      }
      _loadDuration();
    }
    _armPrimaryMediaStartupTimeout();
    LanRemoteBridge.shared.attach(_lanRemoteOwner, _handleLanRemoteCommand);
    _publishLanRemoteState();
    _lanRemoteStateTimer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => _publishLanRemoteState(),
    );
    _scheduleControlHide();
  }

  void _armPrimaryMediaStartupTimeout({Duration? retryDelay}) {
    if (!_isServerPlayback || _isLeaving) {
      _primaryMediaStartupTimer?.cancel();
      _primaryMediaStartupTimer = null;
      return;
    }
    if (retryDelay == null) {
      _media3StartupElapsed
        ..reset()
        ..start();
    }
    final run = _playbackRuns.run;
    final baseTimeout = _usesNativeVideo
        ? MpvNetworkPolicy.initialReadTimeout + const Duration(seconds: 5)
        : const Duration(seconds: 15);
    final requestedTimeout = baseTimeout + (retryDelay ?? Duration.zero);
    final elapsed = _media3StartupElapsed.elapsed;
    final requestedDeadline = elapsed + requestedTimeout;
    final deadline =
        !_usesNativeVideo && requestedDeadline > const Duration(seconds: 120)
        ? const Duration(seconds: 120)
        : requestedDeadline;
    if (retryDelay != null &&
        _primaryMediaStartupTimer?.isActive == true &&
        deadline <= _media3StartupDeadline) {
      return;
    }
    _primaryMediaStartupTimer?.cancel();
    _media3StartupDeadline = deadline;
    final timeout = deadline > elapsed ? deadline - elapsed : Duration.zero;
    _primaryMediaStartupTimer = Timer(timeout, () {
      if (!mounted || _isLeaving || run != _playbackRuns.run) return;
      if (_primaryFirstFrameRendered ||
          _refreshingStream ||
          _switchingItem ||
          _switchingEngine) {
        return;
      }
      _recordPlaybackDiagnostic(
        '播放启动超时，播放器未收到首帧。',
        category: 'first_frame_timeout',
        failureStage: 'first-frame',
      );
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'playback_first_frame_timeout',
        fields: {
          'engine': _engineLabel,
          'play_method': _target.playMethod,
          'media_opened': _primaryMediaOpened,
          'action': !_startupTimeoutRetryUsed
              ? (!_usesNativeVideo && _supportsInSessionEngineSwitch && widget.preferences.playerUiPreferences.autoEngine
                    ? 'switch_to_mpv'
                    : 'renegotiate')
              : 'other_source_or_error',
        },
      );
      if (!_startupTimeoutRetryUsed) {
        _startupTimeoutRetryUsed = true;
        if (!_usesNativeVideo && _supportsInSessionEngineSwitch && widget.preferences.playerUiPreferences.autoEngine) {
          unawaited(_switchToMpv(reason: 'first_frame_timeout'));
        } else {
          unawaited(
            _refreshPlaybackTarget(
              retryReason: '播放启动超时，未收到首帧',
              forceTranscode: !_usesNativeVideo,
            ),
          );
        }
      } else {
        if (!_tryNextMediaSourceFallback('播放启动超时')) {
          if (_previousPlaybackSource != null) {
            final replacement = _playbackRuns.beginReplacement();
            unawaited(() async {
              if (await _finishFailedPlaybackReplacement(
                replacement,
                _position,
              )) {
                _showPlaybackError(
                  '播放启动超时，播放器未收到首帧。',
                  category: 'first_frame_timeout',
                );
                _revealControls();
              }
            }());
          } else {
            _showPlaybackError(
              '播放启动超时，播放器未收到首帧。',
              category: 'first_frame_timeout',
            );
          }
        }
      }
    });
  }

  void _extendMedia3StartupTimeout(int delayMs) {
    if (_usesNativeVideo || !_isServerPlayback || _primaryFirstFrameRendered) {
      return;
    }
    _armPrimaryMediaStartupTimeout(
      retryDelay: Duration(milliseconds: delayMs.clamp(0, 30000)),
    );
  }

  void _markPrimaryFirstFrameRendered() {
    if (_primaryFirstFrameRendered) return;
    _primaryFirstFrameRendered = true;
    if (widget.preferences.playerUiPreferences.prefetchEpisode &&
        _isServerPlayback && !_target.isLive && _hasNext && _queueIndex >= 0) {
      final next = _queue[_queueIndex + 1];
      if (next.type.toLowerCase() == 'episode' && next.seriesId != null &&
          next.seriesId == _queue[_queueIndex].seriesId) {
        _repository.prefetchChapters(_activeServer, next.id);
      }
    }
    if (_playbackRetry != null && mounted) {
      setState(_dismissPlaybackErrorFeedback);
    }
    _inspectorSnapshot = _inspectorSnapshot.copyWith(
      engineStage: _usesMpv ? 'video_size_available' : 'first_frame',
    );
    _media3StartupElapsed.stop();
    if (_previousPlaybackSource != null && mounted) {
      setState(() => _previousPlaybackSource = null);
    }
    _primaryMediaStartupTimer?.cancel();
    _primaryMediaStartupTimer = null;
  }

  bool _tryNextMediaSourceFallback(String reason, {bool allowRoute = true}) {
    if (!_isServerPlayback ||
        _primaryFirstFrameRendered ||
        _refreshingStream ||
        _switchingItem ||
        _switchingEngine) {
      return false;
    }
    final policy = widget.preferences.playerUiPreferences;
    if (allowRoute && policy.autoRoute && _canSelectPlaybackRoute &&
        _playbackRouteUrl == null && !_triedAlternateRoute) {
      final routes = _repository.playbackRouteUrls(_activeServer);
      final current = routes.where((url) => _target.reportServerUrl == url ||
          _target.reportServerUrl == '$url/emby').firstOrNull ?? _activeServer.url;
      final alternative = routes.where((url) => url != current).firstOrNull;
      if (alternative != null) {
        _triedAlternateRoute = true;
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.warning,
          category: RuntimeDiagnosticCategory.playback,
          event: 'playback_route_fallback',
          fields: {'routes': routes.length},
        );
        unawaited(_refreshPlaybackTarget(
          routeUrl: alternative,
          retryReason: '$reason，正在尝试备用线路',
        ));
        return true;
      }
    }
    if (_mediaSourceLocked || !policy.autoVersion) return false;
    if (_target.mediaSourceId.isNotEmpty) {
      _attemptedMediaSourceIds.add(_target.mediaSourceId);
    }
    final nextId = _target.mediaSourceCandidateIds
        .where((id) => id.isNotEmpty && !_attemptedMediaSourceIds.contains(id))
        .firstOrNull;
    if (nextId == null) return false;
    _attemptedMediaSourceIds.add(nextId);
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'playback_media_source_fallback',
      fields: {'reason': reason},
    );
    unawaited(
      _refreshPlaybackTarget(
        mediaSourceIdOverride: nextId,
        retryReason: '$reason，正在尝试其他版本',
      ),
    );
    return true;
  }

  void _publishLanRemoteState() {
    LanRemoteBridge.shared.update(
      _lanRemoteOwner,
      LanRemotePlaybackState(
        available: !_isLeaving && _acceptsPlaybackEvents,
        title: _currentItem?.title ?? _source.title,
        subtitle: _currentItem?.seriesName ?? _source.subtitle,
        position: _position,
        duration: _duration,
        playing: _playing,
        canSeek: _canSeek && _duration > Duration.zero,
        canSetVolume: _isWindows && _playerCapabilities.supportsVolume,
        volume: _volume,
        canGoPrevious: _hasPrevious,
        canGoNext: _hasNext,
      ),
    );
  }

  Future<void> _handleLanRemoteCommand(LanRemoteCommand command) async {
    if (_isLeaving || !_acceptsPlaybackEvents) {
      throw StateError('当前播放器不可用');
    }
    switch (command.type) {
      case LanRemoteCommandType.togglePlayback:
        await _control(_playing ? 'pause' : 'play');
        _revealControls();
      case LanRemoteCommandType.play:
        if (!_playing) await _control('play');
        _revealControls();
      case LanRemoteCommandType.pause:
        if (_playing) await _control('pause');
        _revealControls();
      case LanRemoteCommandType.seekBy:
        if (!_canSeek) throw StateError('当前媒体不支持定位');
        await _seekBy(command.value!.round(), propagateFailure: true);
      case LanRemoteCommandType.seekTo:
        if (!_canSeek || _duration <= Duration.zero) {
          throw StateError('当前媒体不支持定位');
        }
        final maximum = _duration.inMilliseconds.toDouble();
        await _commitSeek(
          command.value!.clamp(0, maximum).toDouble(),
          propagateFailure: true,
        );
        _revealControls();
      case LanRemoteCommandType.setVolume:
        if (!_isWindows || !_playerCapabilities.supportsVolume) {
          throw StateError('当前播放器不支持应用内音量控制');
        }
        final volume = command.value!.clamp(0, 100).toDouble();
        await _control('setVolume', {'volume': volume});
        if (mounted) {
          setState(() {
            _volume = volume;
            if (volume > 0) _lastAudibleVolume = volume;
          });
        }
        _revealControls();
      case LanRemoteCommandType.previous:
        if (!_hasPrevious) throw StateError('已经是播放队列第一项');
        await _playPrevious();
      case LanRemoteCommandType.next:
        if (!_hasNext) throw StateError('已经是播放队列最后一项');
        await _playNext();
      case LanRemoteCommandType.navigateUp ||
          LanRemoteCommandType.navigateDown ||
          LanRemoteCommandType.navigateLeft ||
          LanRemoteCommandType.navigateRight ||
          LanRemoteCommandType.activate ||
          LanRemoteCommandType.back:
        throw StateError('导航命令应由全局遥控处理');
    }
    _publishLanRemoteState();
  }

  Future<void> _loadAppVersion() async {
    final version = await CoveAppVersion.load();
    if (mounted) setState(() => _appVersion = version);
  }

  void _loadPlaybackMetadata(PlaybackTarget target) {
    final generation = ++_playbackMetadataGeneration;
    if (!_isServerPlayback) return;
    final server = _serverForTarget(target);
    unawaited(() async {
      try {
        final metadata = await _repository.playbackMetadata(
          server,
          target.itemId,
          mediaSourceId: target.mediaSourceId,
          duration: _segmentInferenceDuration(target),
        );
        if (!mounted ||
            _isLeaving ||
            generation != _playbackMetadataGeneration ||
            !identical(_target, target)) {
          return;
        }
        final resolvedTrickplay = target.trickplay == null
            ? TrickplayInfo.fromJson(
                metadata.trickplayJson,
                mediaSourceId: target.mediaSourceId,
              )
            : null;
        if (metadata.mediaSegments.isEmpty &&
            metadata.chapters.isEmpty &&
            resolvedTrickplay == null) {
          return;
        }
        final mediaSegments = metadata.mediaSegments.isNotEmpty
            ? metadata.mediaSegments
            : target.mediaSegments.isNotEmpty
            ? target.mediaSegments
            : inferMediaSegmentsFromChapters(
                metadata.chapters,
                duration: _segmentInferenceDuration(target),
              );
        setState(() {
          _target = _target.copyWith(
            mediaSegments: mediaSegments,
            chapters: metadata.chapters,
            trickplay: resolvedTrickplay ?? _target.trickplay,
          );
        });
        _autoSkipSegmentAtPosition();
      } on Object {
        // Optional playback metadata must never surface as a playback error.
      }
    }());
  }

  bool _canLoadServerSeekThumbnail(PlaybackTarget target) =>
      _isServerPlayback &&
      (target.trickplay != null ||
          _serverForTarget(target).kind == ServerKind.emby);

  bool _canLoadLocalSeekThumbnail(PlaybackTarget target) {
    if (!_isLocalPlayback || _source.offlineOnly) return false;
    final scheme = target.source.scheme;
    if (scheme == 'file') return _isAndroid || (_isWindows && _usesMpv);
    if (scheme == 'content') return _isAndroid;
    return (_isAndroid || _isWindows) &&
        _usesMpv &&
        widget.localSession?.source.descriptor.kind == MediaSourceKind.remote &&
        (scheme == 'http' || scheme == 'https');
  }

  Future<Uint8List?> _loadSeekThumbnailForTarget(
    PlaybackTarget target,
    Duration position, {
    bool Function()? isCurrent,
  }) async {
    if (!widget.preferences.playerUiPreferences.showSeekThumbnail ||
        _source.offlineOnly) {
      return null;
    }
    if (_canLoadLocalSeekThumbnail(target) && isCurrent != null) {
      final latest = _duration - const Duration(milliseconds: 250);
      return _localSeekThumbnail.load(
        target.source,
        latest.isNegative ? Duration.zero : position > latest ? latest : position,
        headers: _source.requestHeaders,
        ignoreInvalidCertificates: widget.preferences.ignoreInvalidCertificates,
        isCurrent: isCurrent,
      );
    }
    if (_isServerPlayback && target.trickplay != null) {
      return _trickplayLoader.load(
        server: _serverForTarget(target),
        target: target,
        position: position,
      );
    }
    if (_isServerPlayback && _serverForTarget(target).kind == ServerKind.emby) {
      return _embyBifLoader.load(
        server: _serverForTarget(target),
        target: target,
        position: position,
      );
    }
    if (!_usesNativeVideo) {
      return Media3Video.control.invokeMethod<Uint8List>('thumbnail', {
        'positionMs': position.inMilliseconds,
      });
    }
    return null;
  }

  Future<void> _setKeepScreenOn(bool enabled) async {
    if (!_isAndroid) return;
    try {
      await Media3Video.control.invokeMethod<void>('setKeepScreenOn', {
        'enabled': enabled,
      });
    } on Object {
      // Older platform builds may not expose this optional player command.
    }
  }

  Future<void> _setAutoPictureInPicture(bool enabled) async {
    if (!_isAndroid) return;
    await Media3Video.control.invokeMethod<void>('setAutoPictureInPicture', {
      'enabled': enabled,
    });
  }

  void _onPreferencesChanged() {
    if (!mounted) return;
    if (_wholeSubtitleStillCurrent?.call() == false) {
      _cancelWholeSubtitleTranslation();
    }
    final preferences = _preferences;
    final showSeekThumbnail =
        widget.preferences.playerUiPreferences.showSeekThumbnail;
    if (_lastShowSeekThumbnail != showSeekThumbnail) {
      _lastShowSeekThumbnail = showSeekThumbnail;
      _cancelSeekThumbnail();
      _seekThumbnail = null;
      _seekThumbnailPositionMs = null;
    }
    final preloadAvailable = _nextPreloadAvailable;
    if (_lastNextPreloadAvailable != preloadAvailable) {
      _lastNextPreloadAvailable = preloadAvailable;
      _cancelNextPreload();
      if (preloadAvailable && _media3PrimaryMediaOpened && !_usesNativeVideo) {
        unawaited(_preloadNextEpisode());
      }
    }
    final sound = widget.preferences.musicSoundPreferences;
    if (_isAndroid &&
        !_usesNativeVideo &&
        _isCurrentQueueItemAudio &&
        _lastMusicSoundPreferences != sound) {
      unawaited(_applyMusicSoundPreferences());
    }
    _lastMusicSoundPreferences = sound;
    if (_isAndroid &&
        !_lastMusicCacheEnabled &&
        widget.preferences.musicCacheEnabled) {
      _musicCacheRequestedRun = -1;
    }
    _lastMusicCacheEnabled = widget.preferences.musicCacheEnabled;
    final aiSession = _aiTranslationSession;
    if (aiSession != null && !aiSession.matches(widget.preferences)) {
      _stopAiTranslation(restoreTrack: aiSession.active);
    }
    if (_lastFlutterSubtitleFontPath != preferences.subtitleFontPath) {
      _lastFlutterSubtitleFontPath = preferences.subtitleFontPath;
      if (_nonMpvSecondaryTrack != null || aiSession?.active == true) {
        unawaited(_loadFlutterSubtitleFont());
      }
    }
    if (_isAndroid) {
      unawaited(
        _setAutoPictureInPicture(widget.preferences.autoPictureInPicture),
      );
    }
    final autoPlayNext = widget.explicitLocalQueue || preferences.autoPlayNext;
    if (_lastAutoPlayNext != autoPlayNext) {
      _lastAutoPlayNext = autoPlayNext;
      _completionBehavior = _lastAutoPlayNext
          ? _CompletionBehavior.next
          : _CompletionBehavior.stop;
    }
    if (!_longPressSpeedActive &&
        _lastPreferredDefaultSpeed != preferences.defaultSpeed) {
      _lastPreferredDefaultSpeed = preferences.defaultSpeed;
      _speed = preferences.defaultSpeed;
      _lastAppliedManualSpeed = _speed;
      unawaited(_dispatchSpeed(_speed));
    }
    if (_lastPreferredResizeMode != preferences.defaultResizeMode) {
      _lastPreferredResizeMode = preferences.defaultResizeMode;
      if (_mediaDisplayPreference.resizeMode == null) {
        _resizeMode = preferences.defaultResizeMode;
        unawaited(_control('setResizeMode', {'mode': _resizeMode}));
      }
    }
    if (_lastPreferredAudioLanguage != preferences.audioLanguage) {
      _lastPreferredAudioLanguage = preferences.audioLanguage;
      _appliedAudioLanguage = false;
      _applyLanguagePreferences();
    }
    if (_lastSubtitleChineseConversion != preferences.subtitleChineseConversion) {
      _lastSubtitleChineseConversion = preferences.subtitleChineseConversion;
      _onAutomaticSubtitlePreferenceChanged();
    }
    if (_lastPreferredSubtitleLanguage != preferences.subtitleLanguage) {
      _lastPreferredSubtitleLanguage = preferences.subtitleLanguage;
      _appliedSubtitleLanguage = false;
      _applyLanguagePreferences();
    }
    if (_lastPreferredSecondarySubtitleLanguage !=
        preferences.secondarySubtitleLanguage) {
      _lastPreferredSecondarySubtitleLanguage =
          preferences.secondarySubtitleLanguage;
      _appliedSecondarySubtitleLanguage = false;
      _applyPreferredSecondarySubtitle(forcePreference: true);
    }
    unawaited(_control('setSeekMode', {'mode': preferences.seekMode.name}));
    if (_usesNativeVideo) {
      if (!_usesMdk || _mdkController?.textureId.value != null) {
        unawaited(
          _nativeController.setSubtitleStyle(
            scale: _subtitleScale,
            secondaryScale: _secondarySubtitleScale,
            secondaryPosition: _secondarySubtitlePosition,
            primaryAssOverride: preferences.primaryAssOverride,
            secondaryAssOverride: preferences.secondaryAssOverride,
            bottomPadding: _subtitleBottomPadding,
            bold: _subtitleBold,
            topPadding: preferences.subtitleTopPadding,
            backgroundColor: preferences.subtitleBackgroundColor,
            backgroundOpacity: preferences.subtitleBackgroundOpacity,
            delayMilliseconds: _subtitleDelayMilliseconds,
            color: preferences.subtitleColor,
            opacity: preferences.subtitleOpacity,
            outlineSize: preferences.subtitleOutlineSize,
            shadowOffset: preferences.subtitleShadowOffset,
            fontPath: preferences.subtitleFontPath,
            fontFamily: preferences.subtitleFontFamily,
          ),
        );
      }
    } else {
      unawaited(
        _control('setSubtitleStyle', {
          'scale': _subtitleScale,
          'bottomPadding': _subtitleBottomPadding,
          'bold': _subtitleBold,
          'topPadding': preferences.subtitleTopPadding,
          'backgroundColor': preferences.subtitleBackgroundColor,
          'backgroundOpacity': preferences.subtitleBackgroundOpacity,
          'delayMilliseconds': _subtitleDelayMilliseconds,
          'color': preferences.subtitleColor,
          'opacity': preferences.subtitleOpacity,
          'outlineSize': preferences.subtitleOutlineSize,
          'shadowOffset': preferences.subtitleShadowOffset,
          'fontPath': preferences.subtitleFontPath,
        }),
      );
    }
    if (_isAndroid) {
      unawaited(
        _orientationController.setDefaultOrientation(
          preferences.defaultOrientation,
          videoWidth: _target.videoWidth,
          videoHeight: _target.videoHeight,
        ),
      );
    }
    setState(() {});
  }

  Future<void> _applyMusicSoundPreferences() async {
    if (_engine != PlayerEnginePreference.exoPlayer ||
        !_isCurrentQueueItemAudio) {
      return;
    }
    final sound = widget.preferences.musicSoundPreferences;
    try {
      final applied = await Media3Video.control.invokeMethod<bool>(
        'setMusicSound',
        {
          'enabled': sound.equalizerEnabled,
          'bandGains': sound.bandGains,
          'bassBoost': sound.bassBoost,
          'spatialAudio': sound.spatialAudioEnabled,
          'channelMode': sound.channelMode.name,
          'balance': sound.balance,
          'preampDb': sound.preampDb,
          'skipSilence': sound.skipSilence,
        },
      );
      if (applied == false && mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('当前设备不支持此音效'),
          severity: CoveFeedbackSeverity.warning,
        );
      }
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('音效设置失败'),
          severity: CoveFeedbackSeverity.warning,
        );
      }
    }
  }

  void _maybeCacheMusic() {
    if (!_isAndroid ||
        _engine != PlayerEnginePreference.exoPlayer ||
        !widget.preferences.musicCacheEnabled ||
        !_isCurrentQueueItemAudio ||
        widget.localSession != null ||
        _source.offlineOnly ||
        _musicCacheRequestedRun == _playbackRuns.run) {
      return;
    }
    _musicCacheRequestedRun = _playbackRuns.run;
    unawaited(_cacheCurrentSong(_playbackRuns.run));
  }

  Future<void> _cacheCurrentSong(int playbackRun) async {
    try {
      await OfflineDownloads.configureMusicCache(
        enabled: widget.preferences.musicCacheEnabled,
        size: widget.preferences.musicCacheSize,
      );
      final item = _currentItem;
      if (item == null || !item.isAudio || item.canDownload == false) return;
      final server = _serverForTarget(_target);
      final target = await _repository.downloadTarget(
        server,
        item.id,
        itemCanDownload: item.canDownload,
      );
      if (!mounted || playbackRun != _playbackRuns.run) return;
      final size = target.contentLength;
      if (size == null || size <= 0) {
        throw const FormatException('Music file size unavailable.');
      }
      await OfflineDownloads.enqueueMusic(
        id: OfflineDownloads.musicCacheIdFor(server.id, item.id),
        source: target.source,
        headers: target.headers,
        title: item.title,
        expectedBytes: size,
      );
    } on Object {
      if (mounted && playbackRun == _playbackRuns.run) {
        showCoveFeedback(
          context,
          context.l10n.text('此歌曲无法保存到音乐缓存'),
          severity: CoveFeedbackSeverity.warning,
        );
      }
    }
  }

  void _onSleepTimerChanged() {
    if (mounted) setState(() {});
  }

  void _onSleepTimerElapsed() {
    unawaited(_pauseForSleepTimer());
  }

  Future<void> _pauseForSleepTimer() async {
    if (_isLeaving) return;
    try {
      await _control('pause');
    } on Object {
      return;
    }
    if (!mounted) return;
    setState(() {
      _playing = false;
      _inspectorSnapshot = _inspectorSnapshot.copyWith(isPlaying: false);
    });
    _sessionDiagnostics.recordEvent(PlaybackSessionEventKind.paused);
    _revealControls();
    showCoveFeedback(context, context.l10n.text('睡眠定时结束，已暂停播放'));
  }

  Future<void> _loadDuration() async {
    final duration = await Media3Video.control.invokeMethod<int>('duration');
    if (mounted && duration != null) {
      final value = Duration(milliseconds: duration);
      if (value <= Duration.zero && _duration > Duration.zero) return;
      setState(() {
        _duration = value;
        _inspectorSnapshot = _inspectorSnapshot.copyWith(duration: value);
      });
      _autoSkipSegmentAtPosition();
    }
  }

  Duration _metadataDuration(MediaItem? item) {
    final ticks = item?.runtimeTicks;
    if (ticks == null || ticks <= 0) return Duration.zero;
    return Duration(microseconds: ticks ~/ 10);
  }

  Duration _knownPlaybackDuration({PlaybackTarget? target}) {
    final negotiatedDuration = (target ?? _target).mediaDuration;
    if (negotiatedDuration != null && negotiatedDuration > Duration.zero) {
      return negotiatedDuration;
    }
    return _metadataDuration(_currentItem);
  }

  Duration _nativeDisplayDuration(Duration reportedDuration) {
    final knownDuration = _knownPlaybackDuration();
    if (knownDuration > Duration.zero) return knownDuration;
    return reportedDuration > Duration.zero ? reportedDuration : _duration;
  }

  void _beginInspectorSession() {
    _resetAutomaticSubtitleSession();
    final resolution = resolveCurrentPlaybackRuntime(widget.engine);
    final reason = _inspectorHasStarted
        ? _inspectorSnapshot.engineReason
        : widget.initialEngineReason ??
            (resolution.fallbackApplied ? 'platform_fallback' : null);
    _inspectorHasStarted = true;
    _inspectorSnapshot =
        PlaybackInspectorSnapshot.initial(
          engine: _engineLabel,
          playMethod: _target.playMethod,
        ).copyWith(
          requestedEngine: _requestedEngineLabel,
          engineReason: reason,
          engineStage: 'preparing',
          decoderRequest: _decoderRequest,
          videoBitrate: _inspectorUsesSourceVideoMetadata
              ? _target.videoBitrate
              : null,
          videoHdrFormat: _inspectorUsesSourceVideoMetadata
              ? _target.videoHdrFormat
              : null,
          networkRoute: _networkRoute,
          transcodingReasons: _target.transcodingReasons,
        );
    _sessionDiagnostics.begin();
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'playback_started',
      fields: {
        'engine': _engineLabel,
        'play_method': _target.playMethod,
        'network_route': _networkRoute,
      },
    );
  }

  void _resetInspectorSnapshot({bool clearDiagnostics = false}) {
    _resetAutomaticSubtitleSession();
    _inspectorSnapshot =
        PlaybackInspectorSnapshot.initial(
          engine: _engineLabel,
          playMethod: _target.playMethod,
        ).copyWith(
          requestedEngine: _requestedEngineLabel,
          engineReason: _inspectorSnapshot.engineReason,
          engineStage: 'preparing',
          decoderRequest: _decoderRequest,
          videoBitrate: _inspectorUsesSourceVideoMetadata
              ? _target.videoBitrate
              : null,
          videoHdrFormat: _inspectorUsesSourceVideoMetadata
              ? _target.videoHdrFormat
              : null,
          networkRoute: _networkRoute,
          transcodingReasons: _target.transcodingReasons,
        );
    if (clearDiagnostics) {
      _sessionDiagnostics.begin();
    }
  }

  String? _technicalEventValue(Object? value) =>
      value is String ? sanitizePlaybackTechnicalValue(value) : null;

  int? _eventInt(Object? value) => value is num ? value.toInt() : null;

  double? _eventDouble(Object? value) => value is num ? value.toDouble() : null;

  bool get _inspectorUsesSourceVideoMetadata =>
      _usesNativeVideo &&
      (_target.playMethod == 'DirectPlay' ||
          _target.playMethod == 'DirectStream');

  String get _networkRoute => _target.isRemoteDirectSource
      ? 'remote-direct'
      : switch (_target.playMethod) {
          'Transcode' => 'server-transcode',
          _ => 'server-direct',
        };

  void _recordRuntimeState({
    required bool isPlaying,
    required bool isBuffering,
  }) {
    _sessionDiagnostics.recordEvent(
      isBuffering
          ? PlaybackSessionEventKind.buffering
          : isPlaying
          ? PlaybackSessionEventKind.playing
          : PlaybackSessionEventKind.paused,
    );
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'playback_state',
      fields: {
        'engine': _engineLabel,
        'playing': isPlaying,
        'buffering': isBuffering,
      },
    );
  }

  void _recordMedia3State(String state) {
    switch (state) {
      case 'ready':
        _sessionDiagnostics.recordEvent(PlaybackSessionEventKind.ready);
        CrashReporter.instance.recordBreadcrumb(
          CrashBreadcrumbKind.playerReady,
        );
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.info,
          category: RuntimeDiagnosticCategory.playback,
          event: 'playback_ready',
          fields: {'engine': 'Media3'},
        );
      case 'buffering':
      case 'idle':
        _sessionDiagnostics.recordEvent(PlaybackSessionEventKind.buffering);
        CrashReporter.instance.recordBreadcrumb(
          CrashBreadcrumbKind.playerBuffering,
        );
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.info,
          category: RuntimeDiagnosticCategory.playback,
          event: 'playback_buffering',
          fields: {'engine': 'Media3'},
        );
      case 'completed':
        _sessionDiagnostics.recordEvent(PlaybackSessionEventKind.stopped);
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.info,
          category: RuntimeDiagnosticCategory.playback,
          event: 'playback_completed',
          fields: {'engine': 'Media3'},
        );
    }
  }

  Future<void> _listenToMedia3Events() async {
    final pendingCancellation = _eventsCancellation;
    if (pendingCancellation != null) await pendingCancellation;
    if (!mounted || _isLeaving || _usesNativeVideo || _events != null) return;
    _events = Media3Video.events
        .receiveBroadcastStream()
        .cast<Map<dynamic, dynamic>>()
        .listen(_handleEvent);
  }

  Future<void> _cancelMedia3Events() {
    final pendingCancellation = _eventsCancellation;
    if (pendingCancellation != null) return pendingCancellation;

    // Clear the subscription synchronously so page disposal and an in-flight
    // engine switch cannot both start a platform stream cancellation.
    final subscription = _events;
    _events = null;
    if (subscription == null) return Future<void>.value();

    late final Future<void> cancellation;
    cancellation = () async {
      try {
        await cancelPlatformStream(subscription);
      } finally {
        if (identical(_eventsCancellation, cancellation)) {
          _eventsCancellation = null;
        }
      }
    }();
    _eventsCancellation = cancellation;
    return cancellation;
  }

  void _onPlaybackVideoSnapshot(
    int playbackRun,
    PlaybackVideoSnapshot snapshot,
  ) {
    if (playbackRun != _playbackRuns.run || !_acceptsPlaybackEvents) return;
    if (_usesMdk) unawaited(_nativeBridge.update(snapshot));
    final hasMediaReadyEvidence =
        snapshot.mediaReady ||
        snapshot.duration > Duration.zero ||
        (snapshot.videoWidth ?? 0) > 0 && (snapshot.videoHeight ?? 0) > 0 ||
        snapshot.videoCodec?.isNotEmpty == true ||
        snapshot.audioCodec?.isNotEmpty == true;
    if (hasMediaReadyEvidence) {
      _nativePrimaryMediaOpened = true;
    }
    if (hasMediaReadyEvidence) {
      _networkFailurePlaybackRun = null;
    }
    final displayDuration = _nativeDisplayDuration(snapshot.duration);
    final reportSnapshot = _nativeReportingSnapshot(snapshot: snapshot);
    final reporter = _nativeReporter;
    if (reporter != null) {
      reporter.updateSnapshot(reportSnapshot);
      if (snapshot.duration > Duration.zero) {
        unawaited(reporter.onReady(reportSnapshot));
      }
      unawaited(reporter.onPlaybackStateChanged(reportSnapshot));
    }
    if (!mounted) return;
    final volume = snapshot.volume.clamp(0.0, 100.0).toDouble();
    if (_seekPreview != null) {
      if (_volume != volume) {
        setState(() {
          _volume = volume;
          if (volume > 0) _lastAudibleVolume = volume;
        });
      }
      return;
    }
    final bufferedPosition = snapshot.bufferedPosition < snapshot.position
        ? snapshot.position
        : snapshot.bufferedPosition;
    final bufferingChanged = _buffering != snapshot.buffering;
    setState(() {
      _position = snapshot.position;
      _duration = displayDuration;
      _bufferedPosition = bufferedPosition;
      _canSeek = displayDuration > Duration.zero;
      _playing = snapshot.playing;
      _buffering = snapshot.buffering;
      _volume = volume;
      if (volume > 0) _lastAudibleVolume = volume;
      _inspectorSnapshot = PlaybackInspectorSnapshot(
        engine: _engineLabel,
        playMethod: _target.playMethod,
        position: snapshot.position,
        duration: displayDuration,
        bufferedPosition: bufferedPosition,
        isPlaying: snapshot.playing,
        isBuffering: snapshot.buffering,
        canSeek: displayDuration > Duration.zero,
        videoCodec: sanitizePlaybackTechnicalValue(snapshot.videoCodec),
        audioCodec: sanitizePlaybackTechnicalValue(snapshot.audioCodec),
        videoWidth: snapshot.videoWidth,
        videoHeight: snapshot.videoHeight,
        videoBitrate: _inspectorUsesSourceVideoMetadata
            ? _target.videoBitrate
            : null,
        videoHdrFormat: _inspectorUsesSourceVideoMetadata
            ? _target.videoHdrFormat
            : null,
        networkRoute: _networkRoute,
        transcodingReasons: _target.transcodingReasons,
        requestedEngine: _inspectorSnapshot.requestedEngine,
        engineReason: _inspectorSnapshot.engineReason,
        engineStage: _inspectorSnapshot.engineStage,
        decoderRequest: _inspectorSnapshot.decoderRequest,
        preloadStatus: _inspectorSnapshot.preloadStatus,
        preloadReason: _inspectorSnapshot.preloadReason,
        preloadBytes: _inspectorSnapshot.preloadBytes,
        preloadRangeReused: _inspectorSnapshot.preloadRangeReused,
        videoFrameRate: snapshot.videoFrameRate,
        videoDecoder: sanitizePlaybackTechnicalValue(snapshot.videoDecoder),
        audioDecoder: sanitizePlaybackTechnicalValue(snapshot.audioDecoder),
        audioSampleRate: snapshot.audioSampleRate,
        audioChannels: snapshot.audioChannels,
        sampledAt: DateTime.now(),
      );
    });
    _syncEmbeddedSecondarySubtitle(force: bufferingChanged);
    _syncWindowsTaskbarPlaybackState();
    _recordRuntimeState(
      isPlaying: snapshot.playing,
      isBuffering: snapshot.buffering,
    );
    _recordPrematureEndRecoveryProgress(snapshot.position);
    _autoSkipSegmentAtPosition();
    _updateAiTranslation(snapshot.position);
    _updateTraktPlayback();
    _maybeRecordTraktProgress();
  }

  void _onNativeFirstFrame(int playbackRun) {
    if (playbackRun != _playbackRuns.run || !_acceptsPlaybackEvents) return;
    _markPrimaryFirstFrameRendered();
    _maybeCacheMusic();
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: _usesMdk
          ? 'native_first_frame_rendered'
          : 'mpv_video_size_available',
      fields: {'engine': _engineLabel},
    );
  }

  void _onPlaybackVideoTracks(int playbackRun, PlaybackVideoTracks tracks) {
    if (playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents ||
        !mounted) {
      return;
    }
    setState(() {
      _audioTracks = tracks.audio
          .map(
            (track) => _Track(
              id: track.id,
              streamIndex: track.streamIndex,
              label: track.label,
              language: track.language,
              selected: track.selected,
            ),
          )
          .toList();
      _subtitleTracks = tracks.subtitles
          .map(
            (track) => _Track(
              id: track.id,
              streamIndex: track.streamIndex,
              label: track.label,
              language: track.language,
              selected: track.selected,
              secondarySelected: _usesMpv
                  ? track.id == tracks.secondarySubtitleId ||
                      (_mpvController.externalSubtitleUriForId(track.id) != null &&
                       _mpvController.externalSubtitleUriForId(track.id) ==
                           _mpvController.externalSubtitleUriForId(tracks.secondarySubtitleId))
                  : _nonMpvSecondaryTrack != null &&
                        track.id == _nonMpvSecondaryTrack!.id &&
                        track.streamIndex ==
                            _nonMpvSecondaryTrack!.streamIndex &&
                        track.label == _nonMpvSecondaryTrack!.label,
            ),
          )
          .toList();
    });
    _trackPanelRevision.value++;
    _nativeReporter?.updateSnapshot(_nativeReportingSnapshot());
    _applyLanguagePreferences();
    _observeAutomaticSubtitleTracks();
  }

  void _onMpvCustomConfigurationRejected(int playbackRun, String reason) {
    if (playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents ||
        !mounted) {
      return;
    }
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_custom_configuration_rejected',
      fields: {'rejected_line_count': reason.split('\n').length},
    );
    showCoveFeedback(
      context,
      context.l10n.format('自定义 mpv 配置有 {count} 行未应用', {
        'count': '${reason.split('\n').length}',
      }),
      severity: CoveFeedbackSeverity.warning,
    );
  }

  Future<void> _applyRuntimeAnime4kPlan(Anime4kPlan plan) async {
    if (!_usesMpv || !_acceptsPlaybackEvents || !mounted) {
      throw StateError('当前播放内核不可使用 Anime4K');
    }
    final playbackRun = _playbackRuns.run;
    late final Anime4kPlan appliedPlan;
    try {
      appliedPlan = await _mpvController.applyAnime4kMode(plan.requestedMode);
    } catch (error) {
      final cleanupSucceeded =
          error is Anime4kApplyFailure && error.cleanupSucceeded;
      RuntimeDiagnosticLog.instance.record(
        level: cleanupSucceeded
            ? RuntimeDiagnosticLevel.warning
            : RuntimeDiagnosticLevel.error,
        category: RuntimeDiagnosticCategory.playback,
        event: 'mpv_anime4k_runtime_apply_failed',
        fields: {
          'requested': plan.requestedMode.name,
          'cleanup_succeeded': cleanupSucceeded,
          'error_type': error.runtimeType.toString(),
        },
      );
      if (mounted && playbackRun == _playbackRuns.run) {
        setState(
          () => _mpvAnime4kPlan = cleanupSucceeded
              ? Anime4kPolicy.resolve(Anime4kMode.off)
              : null,
        );
      }
      rethrow;
    }
    if (playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents ||
        !mounted) {
      return;
    }
    _onMpvAnime4kPlan(playbackRun, appliedPlan);
  }

  void _showRuntimeAnime4kFailure() {
    if (!mounted) return;
    final message = _mpvAnime4kPlan == null
        ? 'Anime4K 清理状态不确定，请重启当前媒体恢复'
        : 'Anime4K 会话设置失败，已关闭着色器';
    showCoveFeedback(
      context,
      context.l10n.text(message),
      severity: CoveFeedbackSeverity.error,
    );
  }

  void _onMpvAnime4kPlan(int playbackRun, Anime4kPlan plan) {
    if (playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents ||
        !mounted) {
      return;
    }
    setState(
      () => _mpvAnime4kPlan =
          plan.fallbackReason == Anime4kFallbackReason.nativeApplicationFailed
          ? null
          : plan,
    );
    RuntimeDiagnosticLog.instance.record(
      level: plan.isFallback
          ? RuntimeDiagnosticLevel.warning
          : RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_anime4k_application',
      fields: {
        'requested': plan.requestedMode.name,
        'configured':
            plan.fallbackReason == Anime4kFallbackReason.nativeApplicationFailed
            ? null
            : plan.effectiveMode.name,
        'confirmation': plan.isEnabled ? 'commands_accepted' : null,
        'fallback': plan.fallbackReason?.name,
      },
    );
    if (plan.isFallback) {
      showCoveFeedback(
        context,
        context.l10n.text('Anime4K 设置未能应用，请检查播放诊断'),
        severity: CoveFeedbackSeverity.warning,
      );
    }
  }

  void _onMpvCoreCapabilities(
    int playbackRun,
    MpvCoreCapabilities capabilities,
  ) {
    if (playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents ||
        !mounted) {
      return;
    }
    _mpvCoreCapabilities = capabilities;
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_core_capabilities',
      fields: capabilities.toDiagnosticFields(),
    );
    if (capabilities.supports(MpvCoreCapability.secondarySubtitle)) {
      _applyPreferredSecondarySubtitle();
    }
    if (mounted) setState(() {});
  }

  void _onMpvExternalAudioFailure(
    int playbackRun,
    PlayerAudioTrackFailure failure,
  ) {
    if (playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents ||
        !mounted) {
      return;
    }
    final failureKey = playerAudioTrackFailureIdentity(failure);
    if (_externalAudioFailures.any(
      (current) => playerAudioTrackFailureIdentity(current) == failureKey,
    )) {
      return;
    }
    setState(() {
      _externalAudioFailures = [..._externalAudioFailures, failure];
    });
  }

  void _onNativeCompleted(int playbackRun) {
    if (playbackRun != _playbackRuns.run || !_acceptsPlaybackEvents) return;
    if (_pendingNativeCompletion?.run == playbackRun) return;
    if (_previousPlaybackSource != null && !_primaryFirstFrameRendered) {
      final replacement = _playbackRuns.beginReplacement();
      unawaited(
        _finishNativeError(
          playbackRun,
          replacement,
          '媒体在显示首帧前结束',
          MpvNetworkPolicy.prematureStreamEnd(playMethod: _target.playMethod),
        ),
      );
      return;
    }
    final completion = _finishNativeCompletion(playbackRun);
    _pendingNativeCompletion = (run: playbackRun, future: completion);
    unawaited(
      completion.whenComplete(() {
        if (identical(_pendingNativeCompletion?.future, completion)) {
          _pendingNativeCompletion = null;
        }
      }),
    );
  }

  Future<void> _finishNativeCompletion(int playbackRun) async {
    _sessionDiagnostics.recordEvent(PlaybackSessionEventKind.stopped);
    await _ignoreReportError(_reportStopped(_position));
    if (playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents ||
        !mounted) {
      return;
    }
    _onCompleted();
  }

  void _onPlaybackUnexpectedEnd(int playbackRun, PlaybackUnexpectedEnd end) {
    if (playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents ||
        !mounted) {
      return;
    }
    if (_refreshingStream || _switchingItem || _switchingEngine) return;

    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'playback_premature_end',
      fields: {
        'engine': _engineLabel,
        'play_method': _target.playMethod,
        'position_ms': end.position.inMilliseconds,
        'duration_ms': end.duration.inMilliseconds,
        'remaining_ms': end.remaining.inMilliseconds,
      },
    );
    if (_tryAutomaticPrematureEndRecovery(end.position)) return;
    final replacement = _playbackRuns.beginReplacement();
    final failure = MpvNetworkPolicy.prematureStreamEnd(
      playMethod: _target.playMethod,
    );
    unawaited(
      _finishNativeError(
        playbackRun,
        replacement,
        '$_engineLabel 媒体流在播放完成前结束',
        failure,
      ),
    );
  }

  bool _tryAutomaticPrematureEndRecovery(Duration position) {
    if (_automaticPrematureEndRecoveryAttempts >= 2) return false;
    final reason = '$_engineLabel 媒体流提前结束';
    var started = false;
    if (_isServerPlayback && _fallbackRemoteDirectSource()) {
      started = true;
    } else if (_isServerPlayback && !_refreshedCurrentStream) {
      unawaited(_refreshPlaybackTarget(retryReason: reason));
      started = true;
    } else if (_tryNextMediaSourceFallback(reason)) {
      started = true;
    }
    if (!started) return false;
    _automaticPrematureEndRecoveryAttempts += 1;
    _prematureEndRecoveryBaseline = position;
    return true;
  }

  void _recordPrematureEndRecoveryProgress(Duration position) {
    final baseline = _prematureEndRecoveryBaseline;
    if (baseline == null || position - baseline < const Duration(seconds: 30)) {
      return;
    }
    _automaticPrematureEndRecoveryAttempts = 0;
    _prematureEndRecoveryBaseline = null;
    _refreshedCurrentStream = false;
  }

  void _onNativeError(int playbackRun, String error) {
    if (playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents ||
        !mounted) {
      return;
    }
    if (_refreshingStream || _switchingItem || _switchingEngine) return;
    final failure = MpvNetworkPolicy.classifyOpenFailure(
      error,
      playMethod: _target.playMethod,
    );
    if (_nativePrimaryMediaOpened && failure.category == 'subtitle') {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'native_subtitle_load_failed',
        fields: {
          'engine': _engineLabel,
          'stage': failure.stage,
          'error': PlaybackDiagnostic.redact(
            error,
            sensitiveValues: _diagnosticSensitiveValues,
          ),
        },
      );
      return;
    }
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'native_source_open_failed',
      fields: {
        'engine': _engineLabel,
        'play_method': _target.playMethod,
        'category': failure.category,
        'has_media_headers': _source.requestHeaders.isNotEmpty,
        'media_header_count': _source.requestHeaders.length,
        'emya_redirect_source': _isEmyaRedirectSource(_source.url),
        'error': PlaybackDiagnostic.redact(
          error,
          sensitiveValues: _diagnosticSensitiveValues,
        ),
      },
    );
    if (_isAndroid &&
        _usesMpv &&
        _mpvTlsRetryRun != playbackRun &&
        _isServerPlayback &&
        !_nativePrimaryMediaOpened &&
        failure.stage == 'tls-peer-alert' &&
        _source.url.scheme == 'https' &&
        !_target.isLive &&
        _target.sourceMimeType == null &&
        const {'DirectPlay', 'DirectStream'}.contains(_target.playMethod)) {
      _updatePlayerState(() => _mpvTlsRetryRun = playbackRun);
      _armPrimaryMediaStartupTimeout();
      return;
    }
    if (_fallbackRemoteDirectSource(failureCategory: failure.category)) return;
    if (failure.category == 'stream_expired' && !_refreshedCurrentStream) {
      unawaited(_refreshPlaybackTarget());
      return;
    }
    if (_isServerPlayback &&
        !_nativePrimaryMediaOpened &&
        !_refreshedCurrentStream &&
        MpvNetworkPolicy.shouldRenegotiateBeforeReady(failure)) {
      unawaited(
        _refreshPlaybackTarget(
          retryReason: '$_engineLabel 未能打开当前媒体源',
          showRetryFeedback: false,
        ),
      );
      return;
    }
    if (failure.category != 'security' &&
        _tryNextMediaSourceFallback('$_engineLabel 未能打开当前媒体源',
          allowRoute: failure.category == 'network' || failure.category == 'stream_expired')) {
      return;
    }
    final replacement = _playbackRuns.beginReplacement();
    unawaited(_finishNativeError(playbackRun, replacement, error, failure));
  }

  bool _isEmyaRedirectSource(Uri source) {
    final segments = source.pathSegments;
    return segments.length >= 3 &&
        segments[segments.length - 3].toLowerCase() == 'videos' &&
        segments.last.toLowerCase() == 'original.strm';
  }

  Future<void> _finishNativeError(
    int playbackRun,
    PlaybackRunToken replacement,
    String error,
    MpvOpenFailure failure,
  ) async {
    if (!await _finishFailedPlaybackReplacement(replacement, _position)) {
      return;
    }
    if (playbackRun != _playbackRuns.run || !mounted) return;
    _networkFailurePlaybackRun = failure.category == 'network'
        ? _playbackRuns.run
        : null;
    _recordPlaybackDiagnostic(
      error,
      category: failure.category,
      failureStage: failure.stage,
    );
    _showPlaybackError(
      context.l10n.format('$_engineLabel 播放失败：{error}', {
        'error': context.l10n.text(failure.message),
      }),
      category: failure.category,
    );
    _revealControls();
  }

  bool get _hasCompletionTarget => switch (_completionBehavior) {
    _CompletionBehavior.next => _hasNext,
    _CompletionBehavior.repeatAll => true,
    _ => false,
  };

  Future<void> _playCompletionTarget() async {
    switch (_completionBehavior) {
      case _CompletionBehavior.next:
        await _playNext();
      case _CompletionBehavior.repeatAll:
        if (_queue.length <= 1) {
          await _repeatCurrent();
        } else {
          await _switchTo(_hasNext ? _queueIndex + 1 : 0);
        }
      case _CompletionBehavior.stop:
      case _CompletionBehavior.repeatOne:
        break;
    }
  }

  Future<void> _repeatCurrent() async {
    if (_isServerPlayback) {
      await _refreshPlaybackTarget(fromBeginning: true);
      return;
    }
    await _control('seekTo', {'positionMs': 0});
    _localPlaybackCompleted = false;
    if (mounted) {
      setState(() {
        _target = _target.copyWith(resumePosition: Duration.zero);
        _position = Duration.zero;
      });
    }
  }

  void _onCompleted() {
    if (_switchingItem) {
      _completedDuringItemSwitch = true;
      return;
    }
    if (_isLocalPlayback || _source.offlineOnly) {
      unawaited(_recordLocalProgress(completed: true));
    }
    if ((_nextEpisodeTimer?.isActive ?? false) ||
        _refreshingStream ||
        _switchingEngine) {
      return;
    }
    _simklPlaybackReporter.stop(
      position: _position,
      duration: _duration,
      completed: true,
    );
    _recordCurrentTraktCompletion();
    _updateTraktPlayback(pause: true);
    final action = PlaybackCompletionPolicy.resolve(
      stopAfterCurrentItem: _sleepTimer.completeCurrentItem(),
      repeatCurrent: _completionBehavior == _CompletionBehavior.repeatOne,
      hasCompletionTarget: _hasCompletionTarget,
      isAudio: _isCurrentQueueItemAudio,
    );
    _playing = false;
    switch (action) {
      case PlaybackCompletionAction.pauseForSleepTimer:
        _cancelNextEpisode();
        unawaited(_pauseForSleepTimer());
      case PlaybackCompletionAction.repeatCurrent:
        unawaited(_repeatCurrent());
      case PlaybackCompletionAction.advanceImmediately:
        unawaited(_playCompletionTarget());
      case PlaybackCompletionAction.showAdvanceCountdown:
        _revealControls();
        _nextEpisodeTimer?.cancel();
        setState(() => _nextEpisodeSeconds = 8);
        _nextEpisodeTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
          final seconds = _nextEpisodeSeconds;
          if (!mounted || seconds == null) {
            timer.cancel();
            return;
          }
          if (seconds <= 1) {
            timer.cancel();
            _nextEpisodeSeconds = null;
            unawaited(_playCompletionTarget());
            return;
          }
          setState(() => _nextEpisodeSeconds = seconds - 1);
        });
      case PlaybackCompletionAction.stop:
        _sendLocalPlaybackResult(completed: true);
        _revealControls();
    }
  }

  void _recordCurrentTraktCompletion() {
    final completedItem = _currentItem;
    if (_isServerPlayback &&
        widget.preferences.trakt.syncEnabled &&
        completedItem != null &&
        completedItem.type == 'Episode' &&
        _traktCompletedItems.add(completedItem.id)) {
      unawaited(_recordTraktCompletion(completedItem));
    }
  }

  Future<void> _recordTraktCompletion(MediaItem item) async {
    final trakt = widget.preferences.trakt;
    final server = _serverForTarget(_target);
    try {
      await trakt.load();
      if (!trakt.syncEnabled) return;
      final season = item.parentIndexNumber;
      final episode = item.indexNumber;
      if (season == null || episode == null) {
        trakt.reportSyncError('无法同步 ${item.name}：缺少季集号');
        return;
      }
      MediaItem? series = _programDetailItem;
      if (series?.id != item.seriesId) {
        final ancestors = await _repository.ancestors(server, item.id);
        series = ancestors
            .where((ancestor) => ancestor.id == item.seriesId)
            .firstOrNull;
      }
      final showId = int.tryParse(series?.tmdbId ?? '');
      if (showId == null) {
        trakt.reportSyncError('无法同步 ${item.name}：系列缺少 TMDB ID');
        return;
      }
      await trakt.recordWatched(
        showTmdbId: showId,
        episodeTmdbId: int.tryParse(item.tmdbId ?? ''),
        season: season,
        episode: episode,
        title: '${series?.name ?? item.seriesName} S${season}E$episode',
      );
    } on Object catch (error) {
      trakt.reportSyncError(error);
    }
  }

  void _maybeRecordTraktProgress() {
    final item = _currentItem;
    if (!_isServerPlayback ||
        item == null ||
        item.type != 'Episode' ||
        _duration <= Duration.zero ||
        !widget.preferences.trakt.syncEnabled) {
      return;
    }
    final threshold = widget.preferences.trakt.watchedThresholdPercent;
    if (_position.inMilliseconds * 100 < _duration.inMilliseconds * threshold) {
      return;
    }
    if (_traktCompletedItems.add(item.id)) {
      unawaited(_recordTraktCompletion(item));
    }
  }

  void _cancelNextEpisode() {
    _nextEpisodeTimer?.cancel();
    setState(() => _nextEpisodeSeconds = null);
  }

  Future<bool> _refreshPlaybackTarget({
    bool fromBeginning = false,
    bool forceServerFallback = false,
    String? retryReason,
    bool showRetryFeedback = true,
    bool forceTranscode = false,
    String? mediaSourceIdOverride,
    int? maxStreamingBitrateMbps,
    bool useNetworkBitrateLimit = false,
    PlaybackSubtitleMode? subtitleMode,
    bool preserveCurrentOnFailure = false,
    String? routeUrl,
  }) async {
    if (_isLeaving) return false;
    if (!_isServerPlayback) {
      await _control('retry');
      return true;
    }
    if (_refreshingStream || _switchingItem || _switchingEngine) return false;
    _cancelWholeSubtitleTranslation();
    _cancelNextPreload();
    _dismissPlaybackErrorFeedback();
    _networkFailurePlaybackRun = null;
    _cancelTransientPlayerInteractions();
    final replacement = _playbackRuns.beginReplacement();
    _refreshingRun = replacement;
    final itemId = _target.itemId;
    final selectingMediaSource = mediaSourceIdOverride != null;
    final mediaSourceId =
        selectingMediaSource || _mediaSourceLocked || routeUrl != null
        ? mediaSourceIdOverride ?? _target.mediaSourceId
        : '';
    final selectedAudioStream = _preferredMediaStream(
      _audioTracks,
      _target.audioStreams,
      _preferredAudioStreamIndex,
    );
    final selectedSubtitleStream = _preferredMediaStream(
      _subtitleTracks,
      _target.subtitleStreams,
      _preferredSubtitleStreamIndex,
    );
    final selectedSecondarySubtitleStream = _target.subtitleStreams
        .where(
          (stream) => stream.index == _preferredSecondarySubtitleStreamIndex,
        )
        .firstOrNull;
    final audioStreamIndex =
        selectedAudioStream?.index ?? _preferredAudioStreamIndex;
    final subtitleStreamIndex = _subtitleSelectionDisabled
        ? -1
        : selectedSubtitleStream?.index ?? _preferredSubtitleStreamIndex;
    _sleepTimer.cancelForPlaybackReplacement();
    final previouslyRefreshedCurrentStream = _refreshedCurrentStream;
    final previouslyAttemptedRemoteFallback = _remoteDirectFallbackAttempted;
    _refreshedCurrentStream = !fromBeginning;
    if (forceServerFallback) _remoteDirectFallbackAttempted = true;
    var resumePosition = fromBeginning ? Duration.zero : _position;
    final requestedSubtitleMode = subtitleMode ?? _subtitleMode;
    var requestedMaxBitrate = useNetworkBitrateLimit
        ? null
        : maxStreamingBitrateMbps ?? _sessionMaxStreamingBitrateMbps;
    var stoppedBeforeNegotiation = false;
    var currentPlaybackStopRequested = false;
    if (mounted) {
      setState(() => _buffering = true);
      if (!fromBeginning && showRetryFeedback) {
        final reason = context.l10n.text(retryReason ?? '播放地址已失效');
        showCoveFeedback(
          context,
          context.l10n.format('{reason}，正在重新协商…', {'reason': reason}),
        );
      }
    }
    try {
      if (!_ownsPlaybackReplacement(replacement)) return false;
      if (!preserveCurrentOnFailure) {
        currentPlaybackStopRequested = true;
        stoppedBeforeNegotiation = await _endCurrentPlaybackForReplacement(
          replacement,
          resumePosition,
        );
        if (!stoppedBeforeNegotiation ||
            !_ownsPlaybackReplacement(replacement)) {
          return false;
        }
      }
      Future<PlaybackTarget> resolveRefreshedTarget(int? maxBitrateMbps) =>
          _repository.playbackTarget(
            _activeServer,
            itemId,
            preferences: _preferences,
            runtime: _runtime,
            routeUrl: routeUrl ?? _playbackRouteUrl,
            mediaSourceId: mediaSourceId.isEmpty ? null : mediaSourceId,
            mediaSourceFingerprint: _mediaSourceLocked
                ? _preferredSourceFingerprint
                : null,
            audioStreamIndex: audioStreamIndex,
            subtitleStreamIndex: subtitleStreamIndex,
            startPosition: resumePosition,
            maxStreamingBitrateMbps: maxBitrateMbps,
            subtitleMode: requestedSubtitleMode,
            enableDirectPlay: !_remoteDirectFallbackAttempted && !forceTranscode,
            forceTranscode:
                forceTranscode ||
                requestedSubtitleMode == PlaybackSubtitleMode.burn,
            excludedVideoCodecs: _failedVideoCodecs,
            excludedAudioCodecs: _failedAudioCodecs,
          );
      late PlaybackTarget target;
      try {
        target = await resolveRefreshedTarget(requestedMaxBitrate);
      } on PlaybackBitrateLimitException catch (error) {
        requestedMaxBitrate = (error.sourceBitrate / 1000000).ceil() + 1;
        target = await resolveRefreshedTarget(requestedMaxBitrate);
      }
      if (!_ownsPlaybackReplacement(replacement)) return false;
      if (routeUrl != null && !fromBeginning) resumePosition = _position;
      final refreshedTarget = target.copyWith(resumePosition: resumePosition);
      final changedMediaSource = target.mediaSourceId != _target.mediaSourceId;
      final hadEmbyDanmaku = changedMediaSource &&
          _danmakuTracks.any((track) => track.id.startsWith(_embyDanmakuTrackPrefix));
      if (!stoppedBeforeNegotiation) {
        currentPlaybackStopRequested = true;
        final stopped = await _endCurrentPlaybackForReplacement(
          replacement,
          resumePosition,
        );
        if (!stopped || !_ownsPlaybackReplacement(replacement)) return false;
      }
      if (!_playbackRuns.commit(replacement)) return false;
      if (_aiTranslationSession?.active == true) {
        _aiTranslationSession!.playbackRun = _playbackRuns.run;
      }
      _sessionMaxStreamingBitrateMbps = requestedMaxBitrate;
      _playbackRouteUrl = routeUrl ?? _playbackRouteUrl;
      _subtitleMode = requestedSubtitleMode;
      _preferredSourceFingerprint = _mediaSourceLocked || selectingMediaSource
          ? target.mediaSourceFingerprint ?? _preferredSourceFingerprint
          : null;
      _preferredAudioStreamIndex =
          _matchingMediaStream(
            target.audioStreams,
            selectedAudioStream,
          )?.index ??
          _preferredAudioStreamIndex;
      _preferredSubtitleStreamIndex =
          _matchingMediaStream(
            target.subtitleStreams,
            selectedSubtitleStream,
          )?.index ??
          _preferredSubtitleStreamIndex;
      _preferredSecondarySubtitleStreamIndex = _matchingMediaStream(
        target.subtitleStreams,
        selectedSecondarySubtitleStream,
      )?.index;
      _updatePlayerState(() {
        _cancelEmbyDanmakuLoad();
        if (changedMediaSource) {
          _danmakuLoadGeneration++;
          _danmakuTracks = _danmakuTracks.where((track) =>
              track.id != _apiDanmakuTrackId &&
              !track.id.startsWith(_embyDanmakuTrackPrefix)).toList();
          _danmakuLoadState = _danmakuTracks.isEmpty
              ? _DanmakuLoadState.idle : _DanmakuLoadState.loaded;
          _danmakuLoadError = null;
          _loadingDanmakuFromApi = false;
        }
        _clearNonMpvSecondarySubtitle();
        _target = refreshedTarget;
        _source = PlayerSource(
          url: target.source,
          title: _source.title,
          subtitle: _source.subtitle,
          artworkUri: _artworkForTarget(target, _currentItem),
          headers: target.headers,
          mediaHeaders: target.mediaHeaders,
          offlineCacheKey: _source.offlineCacheKey,
          offlineOnly: _source.offlineOnly,
          danmakuComments: _source.danmakuComments,
          danmakuProvider: _source.danmakuProvider,
          danmakuTracks: _danmakuTracks,
          externalAudioTracks: _source.externalAudioTracks,
          externalAudioFailures: _source.externalAudioFailures,
          externalSubtitles: _mergePlayerSubtitles(
            _externalSubtitlesForTarget(
              target,
              primarySubtitleStreamIndex: _preferredSubtitleStreamIndex,
              secondarySubtitleStreamIndex:
                  _preferredSecondarySubtitleStreamIndex,
              burnedSubtitleStreamIndex: target.burnedSubtitleStreamIndex(
                _preferredSubtitleStreamIndex,
                requestedSubtitleMode,
                subtitlesDisabled: _subtitleSelectionDisabled,
              ),
              subtitlesDisabled: _subtitleSelectionDisabled,
            ),
            _source.externalSubtitles.where(
              (subtitle) =>
                  subtitle.url.scheme == 'file' ||
                  subtitle.url.scheme == 'content',
            ),
          ),
        );
        _externalAudioFailures = _source.externalAudioFailures;
        _position = resumePosition;
        _duration = _knownPlaybackDuration();
        _buffering = true;
        _audioTracks = const [];
        _subtitleTracks = const [];
        _mpvCoreCapabilities = const MpvCoreCapabilities.unknown();
        _mpvAnime4kPlan = null;
        _nativePrimaryMediaOpened = false;
        _media3PrimaryMediaOpened = false;
        _primaryFirstFrameRendered = false;
        _appliedAudioLanguage = false;
        _appliedSubtitleLanguage = false;
        _appliedSecondarySubtitleLanguage = false;
        _appliedInitialAudioSelection = false;
        _appliedInitialSubtitleSelection = false;
        _resetInspectorSnapshot();
      });
      _armPrimaryMediaStartupTimeout();
      CrashReporter.instance.setPlaybackContext(
        engine: _engineLabel,
        playMethod: _target.playMethod,
      );
      _sessionDiagnostics.recordEvent(PlaybackSessionEventKind.retrying);
      if (_usesNativeVideo) {
        _nativeReporter = _createNativeReporter(refreshedTarget);
      }
      _loadPlaybackMetadata(refreshedTarget);
      if (hadEmbyDanmaku && mounted) {
        showCoveFeedback(context, context.l10n.text('切换版本后请重新载入服务器弹幕'));
      }
      if (changedMediaSource && _sessionDanmakuEnabled && _hasEnabledDanmakuApiEndpoint) {
        switch (widget.preferences.danmakuMatchPolicy) {
          case DanmakuMatchPolicy.automatic:
            unawaited(_loadDanmakuFromApi(interactive: false));
          case DanmakuMatchPolicy.ask:
            unawaited(_loadDanmakuFromApi(interactive: true, forceRematch: true));
          case DanmakuMatchPolicy.manualOnly:
            break;
        }
      }
      return true;
    } on http.RequestAbortedException {
      if (!_ownsPlaybackReplacement(replacement)) return false;
      const message = '播放请求已取消，请重试。';
      if (preserveCurrentOnFailure && !stoppedBeforeNegotiation) {
        _refreshedCurrentStream = previouslyRefreshedCurrentStream;
        _remoteDirectFallbackAttempted = previouslyAttemptedRemoteFallback;
        _finishInteractiveRefreshFailure(
          replacement,
          message,
          retryReason: retryReason,
        );
        return false;
      }
      if (!await _finishFailedPlaybackReplacement(
        replacement,
        resumePosition,
        alreadyStopped: stoppedBeforeNegotiation,
      )) {
        return false;
      }
      if (!mounted) return false;
      final diagnostic = _recordPlaybackDiagnostic(
        message,
        category: 'negotiation',
      );
      _showPlaybackError(diagnostic.message, category: 'negotiation');
      return false;
    } on MediaServerException catch (error) {
      if (!_ownsPlaybackReplacement(replacement)) return false;
      if (preserveCurrentOnFailure && !stoppedBeforeNegotiation) {
        _refreshedCurrentStream = previouslyRefreshedCurrentStream;
        _remoteDirectFallbackAttempted = previouslyAttemptedRemoteFallback;
        _finishInteractiveRefreshFailure(
          replacement,
          error.message,
          retryReason: retryReason,
        );
        return false;
      }
      if (!await _finishFailedPlaybackReplacement(
        replacement,
        resumePosition,
        alreadyStopped: stoppedBeforeNegotiation,
      )) {
        return false;
      }
      if (!mounted) return false;
      final diagnostic = _recordPlaybackDiagnostic(
        error.message,
        category: 'negotiation',
      );
      _showPlaybackError(
        context.l10n.format('{reason}失败：{error}', {
          'reason': context.l10n.text(retryReason ?? '重新协商播放地址'),
          'error': context.l10n.text(diagnostic.message),
        }),
        category: 'negotiation',
      );
      return false;
    } on PlaybackException catch (error) {
      if (!_ownsPlaybackReplacement(replacement)) return false;
      if (preserveCurrentOnFailure && !stoppedBeforeNegotiation) {
        _refreshedCurrentStream = previouslyRefreshedCurrentStream;
        _remoteDirectFallbackAttempted = previouslyAttemptedRemoteFallback;
        _finishInteractiveRefreshFailure(
          replacement,
          error.message,
          retryReason: retryReason,
        );
        return false;
      }
      if (!await _finishFailedPlaybackReplacement(
        replacement,
        resumePosition,
        alreadyStopped: stoppedBeforeNegotiation,
      )) {
        return false;
      }
      if (!mounted) return false;
      final diagnostic = _recordPlaybackDiagnostic(
        error.message,
        category: 'negotiation',
      );
      _showPlaybackError(
        context.l10n.format('{reason}失败：{error}', {
          'reason': context.l10n.text(retryReason ?? '重新协商播放地址'),
          'error': context.l10n.text(diagnostic.message),
        }),
        category: 'negotiation',
      );
      return false;
    } finally {
      if (_refreshingRun == replacement) {
        _refreshingRun = null;
        if (!currentPlaybackStopRequested &&
            _ownsPlaybackReplacement(replacement) &&
            _media3PrimaryMediaOpened) {
          unawaited(_preloadNextEpisode());
        }
      }
    }
  }

  void _rememberFailedPlaybackCodecs() {
    final mediaSource = _target.mediaSources
        .where((source) => source.id == _target.mediaSourceId)
        .firstOrNull;
    final selectedAudio = _target.audioStreams
        .where((stream) => stream.index == _preferredAudioStreamIndex)
        .firstOrNull;
    final defaultAudio = _target.audioStreams
        .where((stream) => stream.isDefault)
        .firstOrNull;
    final video = _negotiationCodec(
      _inspectorSnapshot.videoCodec ?? mediaSource?.videoCodec,
    );
    final audio = _negotiationCodec(
      _inspectorSnapshot.audioCodec ??
          selectedAudio?.codec ??
          defaultAudio?.codec ??
          _target.audioStreams.firstOrNull?.codec,
    );
    if (video != null) _failedVideoCodecs.add(video);
    if (audio != null) _failedAudioCodecs.add(audio);
  }

  String? _negotiationCodec(String? value) {
    final codec = value?.trim().toLowerCase();
    if (codec == null || codec.isEmpty) return null;
    if (codec.contains('avc') || codec.contains('h264')) return 'h264';
    if (codec.contains('hevc') || codec.contains('h265')) return 'hevc';
    if (codec.contains('av01') || codec.contains('av1')) return 'av1';
    if (codec.contains('vp9')) return 'vp9';
    if (codec.contains('vp8')) return 'vp8';
    if (codec.contains('eac3')) return 'eac3';
    if (codec.contains('ac3')) return 'ac3';
    if (codec.contains('aac')) return 'aac';
    if (codec.contains('opus')) return 'opus';
    if (codec.contains('vorbis')) return 'vorbis';
    if (codec.contains('flac')) return 'flac';
    if (codec.contains('mp3') || codec.contains('mpeg audio')) return 'mp3';
    return null;
  }

  void _finishInteractiveRefreshFailure(
    PlaybackRunToken replacement,
    String message, {
    String? retryReason,
  }) {
    if (!_ownsPlaybackReplacement(replacement)) return;
    setState(() => _buffering = false);
    final diagnostic = _recordPlaybackDiagnostic(
      message,
      category: 'negotiation',
    );
    _showPlaybackError(
      context.l10n.format('{reason}失败：{error}', {
        'reason': context.l10n.text(retryReason ?? '切换播放设置'),
        'error': context.l10n.text(diagnostic.message),
      }),
      category: 'negotiation',
    );
  }

  List<_Track> _tracksFromEvent(Object? value) {
    final values = value as List<dynamic>? ?? const [];
    return values
        .cast<Map<dynamic, dynamic>>()
        .map(
          (track) => _Track(
            groupIndex: (track['groupIndex'] as num?)?.toInt(),
            trackIndex: (track['trackIndex'] as num?)?.toInt(),
            id: track['id'] as String?,
            label: track['label'] as String? ?? context.l10n.text('未知音轨'),
            language: track['language'] as String?,
            selected: track['selected'] as bool? ?? false,
          ),
        )
        .toList();
  }

  int? _defaultStreamIndex(List<MediaStream> streams) => streams
      .where((stream) => stream.isDefault)
      .map((stream) => stream.index)
      .firstOrNull;

  int? _streamIndexForFingerprint(
    Iterable<MediaStream> streams,
    PlaybackTrackFingerprint? fingerprint,
  ) {
    if (fingerprint == null || fingerprint.isEmpty) return null;
    MediaStream? result;
    var score = 0;
    for (final stream in streams) {
      final candidateScore = fingerprint.matchScore(_trackFingerprint(stream));
      if (candidateScore > score) {
        result = stream;
        score = candidateScore;
      }
    }
    return result?.index;
  }

  PlaybackTrackFingerprint _trackFingerprint(MediaStream stream) =>
      PlaybackTrackFingerprint(
        type: stream.type.toLowerCase() == 'audio' ? 'audio' : 'subtitle',
        label: stream.label,
        language: stream.language,
        codec: stream.codec,
        channelLayout: stream.channelLayout,
        isExternal: stream.isExternal,
        isForced: stream.isForced,
      );

  List<_Track> get _subtitleTracksForPicker {
    final tracks = _mergeServerTracks(
      _subtitleTracks,
      _target.subtitleStreams,
      selectedStreamIndex: _subtitleSelectionDisabled
          ? null
          : _preferredSubtitleStreamIndex,
      secondaryStreamIndex: _preferredSecondarySubtitleStreamIndex,
      selectionDisabled: _subtitleSelectionDisabled,
    ).toList();
    if (_isAndroid && !_usesMpv) {
      for (final entry in _source.externalSubtitles.indexed) {
        final subtitle = entry.$2;
        if (!subtitle.isVobSubSidecar) continue;
        final id = 'external-${entry.$1}';
        if (tracks.any((track) => track.id == id)) continue;
        tracks.add(
          _Track(
            id: id,
            label: subtitle.label,
            selected: false,
            secondarySelected:
                _nonMpvSecondaryTrack?.id == id &&
                _nonMpvSecondaryTrack?.label == subtitle.label,
            secondaryOnly: true,
          ),
        );
      }
    }
    return List.unmodifiable(tracks);
  }

  List<_Track> get _audioTracksForPicker {
    final tracks = _mergeServerTracks(
      _audioTracks,
      _target.audioStreams,
      selectedStreamIndex: _preferredAudioStreamIndex,
    ).toList();
    if (!_playerCapabilities.supportsExternalAudio) {
      return tracks;
    }
    final failureKeys = <String>{};
    for (final failure in _externalAudioFailures) {
      if (!failureKeys.add(playerAudioTrackFailureIdentity(failure))) continue;
      tracks.add(
        _Track(
          label: failure.label,
          language: failure.language,
          selected: false,
          selectable: false,
          failureMessage: failure.message,
        ),
      );
    }
    return tracks;
  }

  List<_Track> _mergeServerTracks(
    List<_Track> nativeTracks,
    List<MediaStream> streams, {
    int? selectedStreamIndex,
    int? secondaryStreamIndex,
    bool selectionDisabled = false,
  }) {
    final result = <_Track>[];
    final claimedStreamIndexes = <int>{};
    for (final track in nativeTracks) {
      final stream = _matchingStream(
        streams,
        track,
        excludedIndexes: claimedStreamIndexes,
      );
      final streamIndex = stream?.index;
      if (streamIndex != null) claimedStreamIndexes.add(streamIndex);
      result.add(
        _Track(
          groupIndex: track.groupIndex,
          trackIndex: track.trackIndex,
          id: track.id,
          streamIndex: streamIndex,
          label: track.label,
          language: track.language,
          selected: track.selected,
          secondarySelected: _usesMpv
              ? track.secondarySelected
              : _nonMpvSecondaryTrack != null &&
                    (streamIndex != null
                        ? streamIndex == _preferredSecondarySubtitleStreamIndex
                        : track.id == _nonMpvSecondaryTrack!.id &&
                              track.label == _nonMpvSecondaryTrack!.label),
          selectable: track.selectable,
          failureMessage: track.failureMessage,
        ),
      );
    }
    for (final stream in streams) {
      final streamIndex = stream.index;
      if (streamIndex != null && claimedStreamIndexes.contains(streamIndex)) {
        continue;
      }
      result.add(
        _Track(
          streamIndex: streamIndex,
          label: stream.label,
          language: stream.language,
          selected:
              !selectionDisabled &&
              (streamIndex == selectedStreamIndex ||
                  (selectedStreamIndex == null && stream.isDefault)),
          secondarySelected: _usesMpv
              ? streamIndex == secondaryStreamIndex
              : _nonMpvSecondaryTrack != null &&
                    streamIndex != null &&
                    streamIndex == secondaryStreamIndex,
        ),
      );
    }
    return List.unmodifiable(result);
  }

  void _applyLanguagePreferences() {
    if (_usesMdk && _mdkController?.textureId.value == null) return;
    _applyInitialTrackSelection();
    if (!_appliedAudioLanguage && _audioTracks.isNotEmpty) {
      _appliedAudioLanguage = true;
      final audio = _firstMatchingTrack(
        _audioTracks,
        _preferences.audioLanguage,
      );
      if (audio != null) _selectTrack('audio', audio, revealControls: false);
    }
    if (!_appliedSubtitleLanguage && _subtitleTracks.isNotEmpty) {
      _appliedSubtitleLanguage = true;
      final subtitle = _firstMatchingTrack(
        _subtitleTracks,
        _preferences.subtitleLanguage,
      );
      if (subtitle != null && (!_usesMdk || subtitle.id != null)) {
        _selectTrack('subtitle', subtitle, revealControls: false);
      }
    }
    _applyPreferredSecondarySubtitle();
  }

  void _applyInitialTrackSelection() {
    if (!_appliedInitialAudioSelection && _audioTracks.isNotEmpty) {
      _appliedInitialAudioSelection = true;
      if (_isLocalPlayback && _localSavedSelection != null) {
        final localSelection = _localSavedSelection!;
        if (localSelection.audioDefault != true &&
            localSelection.audio != null) {
          final audio = _bestTrackForFingerprint(
            _audioTracks,
            'audio',
            localSelection.audio!,
          );
          if (audio != null) {
            _appliedAudioLanguage = true;
            _selectTrack('audio', audio, revealControls: false);
          }
        }
      } else {
        final audioIndex = _preferredAudioStreamIndex;
        if (audioIndex != null) {
          final audio = _trackForStreamIndex(
            _audioTracks,
            _target.audioStreams,
            audioIndex,
          );
          if (audio != null) {
            _appliedAudioLanguage = true;
            _selectTrack('audio', audio, revealControls: false);
          }
        }
      }
    }
    if (!_appliedInitialSubtitleSelection && _subtitleTracks.isNotEmpty) {
      _appliedInitialSubtitleSelection = true;
      if (_isLocalPlayback && _localSavedSelection != null) {
        final localSelection = _localSavedSelection!;
        if (localSelection.subtitlesDisabled == true) {
          _appliedSubtitleLanguage = true;
          _selectTrack('subtitle', null, revealControls: false);
        } else if (localSelection.primarySubtitleDefault != true &&
            localSelection.primarySubtitle != null) {
          final subtitle = _bestTrackForFingerprint(
            _subtitleTracks,
            'subtitle',
            localSelection.primarySubtitle!,
          );
          if (subtitle != null && (!_usesMdk || subtitle.id != null)) {
            _appliedSubtitleLanguage = true;
            _selectTrack('subtitle', subtitle, revealControls: false);
          }
        }
      } else {
        final subtitleIndex = _preferredSubtitleStreamIndex;
        if (_usesMdk &&
            _source.externalSubtitles.any((entry) => entry.selectedByDefault)) {
          _appliedSubtitleLanguage = true;
        }
        if (subtitleIndex != null) {
          final subtitle = _trackForStreamIndex(
            _subtitleTracks,
            _target.subtitleStreams,
            subtitleIndex,
          );
          if (subtitle != null &&
              (!_usesMdk ||
                  (subtitle.id != null &&
                      !_source.externalSubtitles.any(
                        (entry) => entry.selectedByDefault,
                      )))) {
            _appliedSubtitleLanguage = true;
            _selectTrack('subtitle', subtitle, revealControls: false);
          }
        } else if (_subtitleSelectionDisabled) {
          _appliedSubtitleLanguage = true;
          _selectTrack('subtitle', null, revealControls: false);
        }
      }
    }
  }

  _Track? _bestTrackForFingerprint(
    List<_Track> tracks,
    String type,
    PlaybackTrackFingerprint fingerprint,
  ) {
    _Track? best;
    var bestScore = 0;
    for (final track in tracks) {
      final candidate = _localTrackFingerprint(type, track);
      if (candidate == null) continue;
      final score = fingerprint.matchScore(candidate);
      if (score > bestScore) {
        bestScore = score;
        best = track;
      }
    }
    return best;
  }

  PlaybackTrackFingerprint? _localTrackFingerprint(String type, _Track track) {
    final label = track.label.trim();
    final language = normalizePlaybackLanguageCode(track.language);
    if (label.isEmpty && language == null) return null;
    return PlaybackTrackFingerprint(
      type: type == 'audio' ? 'audio' : 'subtitle',
      label: label.isEmpty ? null : label,
      language: language,
    );
  }

  void _applyPreferredSecondarySubtitle({bool forcePreference = false}) {
    final availableTracks = _usesMpv
        ? _subtitleTracks
        : _subtitleTracksForPicker;
    if (!_supportsSecondarySubtitle ||
        availableTracks.isEmpty ||
        _appliedSecondarySubtitleLanguage) {
      return;
    }
    _appliedSecondarySubtitleLanguage = true;
    if (!forcePreference && _secondarySubtitleSelectionDisabled) return;
    final secondaryIndex = forcePreference
        ? null
        : _preferredSecondarySubtitleStreamIndex;
    final remembered = secondaryIndex == null
        ? null
        : _trackForStreamIndex(
            availableTracks,
            _target.subtitleStreams,
            secondaryIndex,
          );
    if (remembered != null) {
      _selectTrack('secondarySubtitle', remembered, revealControls: false);
      return;
    }
    final language = _preferences.secondarySubtitleLanguage;
    if (language == TrackLanguagePreference.system) {
      if (forcePreference) {
        _selectTrack('secondarySubtitle', null, revealControls: false);
      }
      return;
    }
    final secondary = availableTracks.where((track) {
      return (track.id != null || !_usesMpv) &&
          track.streamIndex != _preferredSubtitleStreamIndex &&
          matchesTrackLanguage(
            language,
            label: track.label,
            language: track.language,
          );
    }).firstOrNull;
    if (secondary != null) {
      _selectTrack('secondarySubtitle', secondary, revealControls: false);
    }
  }

  MediaStream? _selectedMediaStream(
    List<_Track> tracks,
    List<MediaStream> streams,
  ) {
    final selected = tracks.where((track) => track.selected).firstOrNull;
    return _matchingStream(streams, selected);
  }

  MediaStream? _preferredMediaStream(
    List<_Track> tracks,
    List<MediaStream> streams,
    int? preferredIndex,
  ) =>
      streams.where((stream) => stream.index == preferredIndex).firstOrNull ??
      _selectedMediaStream(tracks, streams);

  MediaStream? _matchingStream(
    List<MediaStream> streams,
    _Track? track, {
    Set<int>? excludedIndexes,
  }) {
    if (track == null || streams.isEmpty) return null;
    final pool = excludedIndexes == null || excludedIndexes.isEmpty
        ? streams
        : streams
              .where(
                (stream) =>
                    stream.index == null ||
                    !excludedIndexes.contains(stream.index),
              )
              .toList(growable: false);
    if (pool.isEmpty) return null;
    if (track.streamIndex != null) {
      final indexed = pool
          .where((stream) => stream.index == track.streamIndex)
          .firstOrNull;
      if (indexed != null) return indexed;
    }
    final trackLabel = track.label.trim().toLowerCase();
    final trackLanguage = normalizePlaybackLanguageCode(track.language);
    final trackTokens = playbackTrackLabelTokens(track.label);
    final trackScript = playbackTrackScriptVariant(
      label: track.label,
      language: track.language,
    );

    MediaStream? best;
    var bestScore = 0;
    for (final stream in pool) {
      var score = 0;
      final streamLanguage = normalizePlaybackLanguageCode(stream.language);
      if (trackLanguage != null && streamLanguage != null) {
        if (trackLanguage == streamLanguage) {
          score += 24;
        } else {
          continue;
        }
      }
      final streamLabel = stream.label.trim().toLowerCase();
      if (trackLabel.isNotEmpty && streamLabel == trackLabel) {
        score += 40;
      } else if (trackLabel.isNotEmpty &&
          streamLabel.isNotEmpty &&
          (streamLabel.contains(trackLabel) ||
              trackLabel.contains(streamLabel))) {
        score += 20;
      } else if (trackTokens.isNotEmpty) {
        final shared = trackTokens
            .intersection(playbackTrackLabelTokens(stream.label))
            .length;
        if (shared > 0) score += shared * 8;
      }
      final streamScript = playbackTrackScriptVariant(
        label: stream.label,
        language: stream.language,
      );
      if (trackScript.script != null && streamScript.script != null) {
        score += trackScript.script == streamScript.script ? 12 : -6;
      }
      if (score > bestScore) {
        bestScore = score;
        best = stream;
      }
    }
    return best;
  }

  MediaStream? _matchingMediaStream(
    List<MediaStream> streams,
    MediaStream? stream,
  ) {
    if (stream == null) return null;
    return streams.where((entry) => entry.label == stream.label).firstOrNull ??
        streams
            .where(
              (entry) =>
                  stream.language != null && entry.language == stream.language,
            )
            .firstOrNull;
  }

  _Track? _trackForStreamIndex(
    List<_Track> tracks,
    List<MediaStream> streams,
    int streamIndex,
  ) {
    final stream = streams
        .where((entry) => entry.index == streamIndex)
        .firstOrNull;
    if (stream == null) return null;
    return tracks
            .where((track) => track.streamIndex == streamIndex)
            .firstOrNull ??
        tracks.where((track) => track.label == stream.label).firstOrNull;
  }

  _Track? _firstMatchingTrack(
    List<_Track> tracks,
    TrackLanguagePreference preference,
  ) {
    if (preference == TrackLanguagePreference.system) return null;
    return tracks.where((track) {
      return matchesTrackLanguage(
        preference,
        label: track.label,
        language: track.language,
      );
    }).firstOrNull;
  }

  void _scheduleControlHide() {
    _hideControlsTimer?.cancel();
    if (_playing &&
        _showControls &&
        !_controlsHaveFocus &&
        _openControlPanels == 0) {
      _hideControlsTimer = Timer(
        Duration(seconds: _preferences.controlOverlayDurationSeconds),
        () {
          if (mounted) setState(() => _showControls = false);
        },
      );
    }
  }

  void _revealControls() {
    if (_controlsLocked) return;
    setState(() => _showControls = true);
    _scheduleControlHide();
  }

  void _onPlayerControlFocusChange(bool focused) {
    if (!(_isWindows || DeviceLayout.isTv(context)) ||
        !mounted ||
        _controlsHaveFocus == focused) {
      return;
    }
    setState(() => _controlsHaveFocus = focused);
    if (focused) {
      _hideControlsTimer?.cancel();
    } else {
      _scheduleControlHide();
    }
  }

  void _onPlayerControlPanelChanged(bool open) {
    if (!mounted) return;
    if (open) {
      _cancelTransientPlayerInteractions();
      setState(() {
        _openControlPanels += 1;
        if (!_showControls && !_controlsLocked) _showControls = true;
      });
      _hideControlsTimer?.cancel();
      return;
    }
    if (_openControlPanels > 0) {
      setState(() => _openControlPanels -= 1);
    }
    if (_openControlPanels == 0) _scheduleControlHide();
  }

  void _toggleWindowsSideDrawer({int? tab}) {
    if (!_isWindows || !mounted) return;
    final switchingTab =
        _windowsSideDrawerOpen && tab != null && tab != _windowsSideDrawerTab;
    final nextOpen = switchingTab ? true : !_windowsSideDrawerOpen;
    final nextTab = tab ?? _windowsSideDrawerTab;
    _updatePlayerState(() {
      _windowsSideDrawerOpen = nextOpen;
      _windowsSideDrawerTab = nextTab;
    });
    if (nextOpen && !_windowsSideDrawerHoldingPanel) {
      _windowsSideDrawerHoldingPanel = true;
      _onPlayerControlPanelChanged(true);
    } else if (!nextOpen && _windowsSideDrawerHoldingPanel) {
      _windowsSideDrawerHoldingPanel = false;
      _onPlayerControlPanelChanged(false);
    }
  }

  void _closeWindowsSideDrawer() {
    if (!_windowsSideDrawerOpen) return;
    _toggleWindowsSideDrawer();
  }

  void _showWindowsPlayerOsd(
    String message, {
    CoveFeedbackSeverity severity = CoveFeedbackSeverity.info,
    CoveFeedbackAction? action,
    Duration duration = const Duration(seconds: 3),
  }) {
    if (!_isWindows || !mounted || _isLeaving) return;
    _windowsOsdTimer?.cancel();
    _updatePlayerState(() {
      _windowsOsdMessage = message;
      _windowsOsdSeverity = severity;
      _windowsOsdAction = action;
    });
    _windowsOsdTimer = Timer(duration, () {
      _windowsOsdTimer = null;
      _dismissWindowsPlayerOsd();
    });
  }

  void _dismissWindowsPlayerOsd() {
    _windowsOsdTimer?.cancel();
    _windowsOsdTimer = null;
    if (!mounted || _windowsOsdMessage == null) return;
    _updatePlayerState(() {
      _windowsOsdMessage = null;
      _windowsOsdAction = null;
    });
  }

  void _onPlayerSidePanelChanged(bool open) {
    if (!mounted) return;
    setState(() {
      if (open) {
        _openSidePanels++;
      } else if (_openSidePanels > 0) {
        _openSidePanels--;
      }
    });
  }

  Future<T> _withPlayerControlPanel<T>(Future<T> Function() showPanel) async {
    _onPlayerControlPanelChanged(true);
    if (_isAndroid && !DeviceLayout.isTv(context)) {
      _onPlayerSidePanelChanged(true);
    }
    try {
      return await showPanel();
    } finally {
      if (_isAndroid && mounted && !DeviceLayout.isTv(context)) {
        _onPlayerSidePanelChanged(false);
      }
      _onPlayerControlPanelChanged(false);
    }
  }

  void _onDesktopHover(PointerHoverEvent _) {
    if (!_isWindows || _controlsLocked) return;
    _revealControls();
  }

  void _onDesktopPointerSignal(PointerSignalEvent event) {
    if (!_isWindows || _controlsLocked || !_canSeek) return;
    if (event is! PointerScrollEvent) return;
    final delta = event.scrollDelta.dy;
    if (delta == 0) return;
    final ui = widget.preferences.playerUiPreferences;
    unawaited(
      _seekBy((delta > 0 ? -ui.rewindSeconds : ui.forwardSeconds) * 1000),
    );
  }

  List<CoveWindowsMenuItem> _desktopContextMenu(BuildContext context) {
    final ui = widget.preferences.playerUiPreferences;
    return [
      CoveWindowsMenuItem(
        label: context.l10n.text(_playing ? '暂停' : '播放'),
        icon: _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
        onPressed: _togglePlayback,
      ),
      CoveWindowsMenuItem(
        label: context.l10n.format('后退 {seconds} 秒', {
          'seconds': ui.rewindSeconds,
        }),
        icon: Icons.replay_rounded,
        onPressed: _canSeek
            ? () => unawaited(_seekBy(-ui.rewindSeconds * 1000))
            : null,
      ),
      CoveWindowsMenuItem(
        label: context.l10n.format('前进 {seconds} 秒', {
          'seconds': ui.forwardSeconds,
        }),
        icon: Icons.forward_rounded,
        onPressed: _canSeek
            ? () => unawaited(_seekBy(ui.forwardSeconds * 1000))
            : null,
      ),
      if (_queue.isNotEmpty)
        CoveWindowsMenuItem(
          label: context.l10n.text('选集与播放队列'),
          icon: Icons.playlist_play_rounded,
          separatorBefore: true,
          onPressed: () => unawaited(_showQueue()),
        ),
      if (_supportsInSessionEngineSwitch)
        CoveWindowsMenuItem(
          label: '${context.l10n.text('播放内核')}: $_engineLabel',
          icon: Icons.swap_horiz_rounded,
          separatorBefore: _queue.isEmpty,
          onPressed: () => unawaited(_togglePlaybackEngine(context)),
        ),
      if (_usesMpv)
        CoveWindowsMenuItem(
          label: context.l10n.text('动态去黑边'),
          icon: Icons.crop_rounded,
          selected: _dynamicBlackBarCropEnabled,
          separatorBefore: _queue.isEmpty && !_supportsInSessionEngineSwitch,
          onPressed: () => unawaited(_toggleDynamicBlackBarCrop()),
        ),
      CoveWindowsMenuItem(
        label: context.l10n.text('播放信息'),
        icon: Icons.memory_outlined,
        selected: _showPlaybackStatistics,
        separatorBefore: true,
        onPressed: _togglePlaybackStatistics,
      ),
      if (_isWindows) ...[
        CoveWindowsMenuItem(
          label: context.l10n.text(
            _windowsPlayerWindowMode == WindowsPlayerWindowMode.detached
                ? '返回主窗口'
                : '独立播放窗口',
          ),
          icon: Icons.open_in_new_rounded,
          selected:
              _windowsPlayerWindowMode == WindowsPlayerWindowMode.detached,
          onPressed: _toggleWindowsPlayerWindow,
        ),
        CoveWindowsMenuItem(
          label: context.l10n.text(
            _windowsPlayerWindowMode == WindowsPlayerWindowMode.pictureInPicture
                ? '退出画中画'
                : '画中画',
          ),
          icon: Icons.picture_in_picture_alt_outlined,
          selected:
              _windowsPlayerWindowMode ==
              WindowsPlayerWindowMode.pictureInPicture,
          onPressed: () => unawaited(_enterPip()),
        ),
        CoveWindowsMenuItem(
          label: context.l10n.text('全屏时遮黑副屏'),
          icon: Icons.contrast_rounded,
          selected: _dimSecondaryDisplays,
          onPressed: () => unawaited(_toggleDimSecondaryDisplays()),
        ),
        CoveWindowsMenuItem(
          label: context.l10n.text(_windowsFullscreen ? '退出全屏' : '全屏'),
          icon: _windowsFullscreen
              ? Icons.fullscreen_exit_rounded
              : Icons.fullscreen_rounded,
          onPressed: _toggleWindowsFullscreen,
        ),
      ],
      if (_isWindows && _usesNativeVideo)
        CoveWindowsMenuItem(
          label: context.l10n.text('导出当前帧'),
          icon: Icons.photo_camera_outlined,
          onPressed: () => unawaited(_exportCurrentFrame()),
        ),
      CoveWindowsMenuItem(
        label: context.l10n.text('退出播放器'),
        icon: Icons.close_rounded,
        separatorBefore: true,
        onPressed: _leavePlayer,
      ),
    ];
  }

  void _toggleControlsLock() {
    final locking = !_controlsLocked;
    if (locking) _cancelTransientPlayerInteractions();
    setState(() {
      _controlsLocked = locking;
      _showControls = !_controlsLocked;
      if (locking) {
        _controlsHaveFocus = false;
        _openControlPanels = 0;
      }
    });
    if (_controlsLocked) {
      _hideControlsTimer?.cancel();
    } else {
      _scheduleControlHide();
    }
  }

  void _showUnlockButton() {
    if (_controlsLocked) setState(() => _showControls = true);
  }

  PlaybackSessionReporter _createNativeReporter(PlaybackTarget target) {
    final server = _activeServer;
    final pinToServerUrl = _playbackRouteUrl != null;
    return PlaybackSessionReporter(
      onStart: (snapshot) => _ignoreReportError(
        _repository.reportStart(
          server,
          target,
          snapshot.position,
          audioStreamIndex: snapshot.audioStreamIndex,
          subtitleStreamIndex: snapshot.subtitleStreamIndex,
          pinToServerUrl: pinToServerUrl,
        ),
      ),
      onProgress: (snapshot) => _ignoreReportError(
        _repository.reportProgress(
          server,
          target,
          snapshot.position,
          isPaused: snapshot.isPaused,
          audioStreamIndex: snapshot.audioStreamIndex,
          subtitleStreamIndex: snapshot.subtitleStreamIndex,
          pinToServerUrl: pinToServerUrl,
        ),
      ),
      onStop: (snapshot) => _ignoreReportError(
        _repository.reportStopped(
          server,
          target,
          snapshot.position,
          pinToServerUrl: pinToServerUrl,
        ),
      ),
    );
  }

  MediaResource? get _localResource {
    final session = widget.localSession;
    if (session == null ||
        _queueIndex < 0 ||
        _queueIndex >= session.queue.items.length) {
      return null;
    }
    return session.queue.items[_queueIndex];
  }

  bool _localPlaybackResultSent = false;

  void _sendLocalPlaybackResult({bool completed = false}) {
    final callback = widget.onLocalPlaybackResult;
    if (callback == null || _localPlaybackResultSent) return;
    _localPlaybackResultSent = true;
    callback((
      resource: _localResource?.ref,
      position: _primaryMediaOpened ? _position : null,
      duration: _duration > Duration.zero ? _duration : null,
      completed: completed,
      status: _playbackErrorFeedback != null
          ? 'failed'
          : completed || _primaryMediaOpened ? 'ready' : 'cancelled',
    ));
  }

  @override
  void dispose() {
    _sendLocalPlaybackResult();
    _cancelNextPreload();
    _cancelEmbyDanmakuLoad();
    _isLeaving = true;
    unawaited(cancelPlatformStream(_castEventChanges));
    _castEventChanges = null;
    _aiTranslationSession = null;
    _cancelWholeSubtitleTranslation();
    _nextAutomaticSubtitleGeneration(false);
    _nextAutomaticSubtitleGeneration(true);
    AutomaticSubtitleCache.shared.release(_automaticSubtitleCacheOwner);
    _aiSubtitleTranslator.dispose();
    _aiSubtitleSource.dispose();
    _aiSpeechRecognizer.dispose();
    unawaited(_embeddedSecondaryEvents?.cancel() ?? Future<void>.value());
    if (_isAndroid) {
      unawaited(
        const MethodChannel(CovePlatformChannels.secondarySubtitleData)
            .invokeMethod<void>('closeEmbedded'),
      );
    }
    _updateTraktPlayback(pause: true);
    _simklPlaybackReporter.stop(position: _position, duration: _duration);
    _lanRemoteStateTimer?.cancel();
    LanRemoteBridge.shared.detach(_lanRemoteOwner);
    _windowsOsdTimer?.cancel();
    _windowsOsdTimer = null;
    _dismissPlaybackErrorFeedback();
    if (PlaybackSupportBundle.ownsSession(this)) {
      _sessionDiagnostics.buildBundle(
        _inspectorSnapshot,
        appVersion: _appVersion,
      );
    }
    PlaybackSupportBundle.detach(this);
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'playback_stopped',
      fields: {'engine': _engineLabel},
    );
    unawaited(_setKeepScreenOn(false));
    unawaited(_setAutoPictureInPicture(false));
    widget.preferences.removeListener(_onPreferencesChanged);
    if (_isWindows) {
      _clearWindowsTaskbarPlaybackState();
      _disposeLinuxMpris();
      if (_dimSecondaryDisplays) {
        _dimSecondaryDisplays = false;
        unawaited(WindowsPlayerWindow.setDimSecondaryDisplays(false));
      }
      CoveWindowsWindowControls.fullscreenState.removeListener(
        _onWindowsFullscreenChanged,
      );
      CoveWindowsWindowControls.playerWindowMode.removeListener(
        _onWindowsPlayerWindowChanged,
      );
      CoveWindowsWindowControls.playerWindowAlwaysOnTop.removeListener(
        _onWindowsPlayerWindowChanged,
      );
      CoveWindowsWindowControls.unregisterPlayerWindowCloseRequested(
        _onWindowsPlayerWindowCloseRequested,
      );
      CoveWindowsWindowControls.unregisterSystemMediaCommand(
        _onWindowsSystemMediaCommand,
      );
      CoveWindowsWindowControls.unregisterPlayerOpenMediaExit(
        _windowsOpenMediaExit,
      );
      unawaited(WindowsPlayerWindow.setMode(WindowsPlayerWindowMode.main));
    }
    WidgetsBinding.instance.removeObserver(this);
    _playbackRuns.invalidatePendingReplacements();
    _rightArrowHoldTimer?.cancel();
    _rightArrowHoldTimer = null;
    _cancelTransientPlayerInteractions(notify: false);
    _hideControlsTimer?.cancel();
    _playbackStatisticsTimer?.cancel();
    _playbackStatisticsRefresh.dispose();
    _trackPanelRevision.dispose();
    _nextEpisodeTimer?.cancel();
    _primaryMediaStartupTimer?.cancel();
    _systemLevelTimer?.cancel();
    _stopDeviceStatusUpdates();
    _timelineCache.clear();
    _localProgressCheckpoint?.cancel();
    if (widget.source.offlineOnly) {
      unawaited(_recordLocalProgress().whenComplete(
        () => OfflinePlaybackProgress.shared.end(widget.server, widget.target.itemId),
      ));
    } else if (_isLocalPlayback) {
      unawaited(_recordLocalProgress());
    }
    unawaited(_releaseActiveLocalPlayback());
    CrashReporter.instance.clearPlaybackContext();
    _sleepTimer
      ..removeListener(_onSleepTimerChanged)
      ..dispose();
    unawaited(_cancelMedia3Events());
    _remoteFocusNode.dispose();
    final reporter = _nativeReporter;
    _nativeReporter = null;
    // 已启动的旧会话清理仍可能使用仓库，先让它们结束再关闭客户端。
    final pendingStops = <Future<void>>[
      ..._pendingNativeStops,
      ..._pendingReplacementStops,
      if (reporter != null)
        reporter.stop(snapshot: _nativeReportingSnapshot(position: _position)),
    ];
    if (pendingStops.isEmpty) {
      _repository.dispose();
    } else {
      unawaited(
        _ignoreReportError(Future.wait(pendingStops).then<void>((_) {}))
            .whenComplete(_repository.dispose),
      );
    }
    _mpvController.dispose();
    unawaited(_mdkController?.dispose() ?? Future<void>.value());
    unawaited(_nativeBridge.detach());
    _trickplayLoader.dispose();
    _embyBifLoader.dispose();
    if (_isAndroid) {
      unawaited(_orientationController.dispose());
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _stopDeviceStatusUpdates();
      _cancelTransientPlayerInteractions();
      if ((state == AppLifecycleState.hidden ||
              state == AppLifecycleState.paused) &&
          _preferences.backgroundPlaybackBehavior ==
              BackgroundPlaybackBehavior.pause &&
          !_isInPictureInPicture) {
        unawaited(_control('pause'));
      }
      if (_isLocalPlayback || _source.offlineOnly) {
        unawaited(_recordLocalProgress());
      }
      return;
    }
    _startDeviceStatusUpdates();
    if (_isAndroid && !_isLeaving && !_isInPictureInPicture) {
      unawaited(_orientationController.refreshAutomaticOrientation());
      if (!_usesNativeVideo) {
        unawaited(Media3Video.control.invokeMethod<void>('recoverAfterResume'));
      }
    }
    if (_isServerPlayback &&
        !_isLeaving &&
        !_refreshingStream &&
        !_switchingItem &&
        !_switchingEngine &&
        !_acceptsPlaybackEvents &&
        _networkFailurePlaybackRun == _playbackRuns.run) {
      _networkFailurePlaybackRun = null;
      unawaited(_refreshPlaybackTarget(retryReason: '网络恢复'));
    }
  }

  Future<void> _control(
    String method, [
    Map<String, Object?>? arguments,
  ]) async {
    if (method == 'setSpeed') {
      return _playerCommands.execute(
        PlayerCommand.setSpeed,
        arguments: arguments ?? const {},
      );
    }
    if (method == 'setVolume') {
      return _playerCommands.execute(
        PlayerCommand.setVolume,
        arguments: arguments ?? const {},
      );
    }
    if (method == 'frameStep') {
      return _playerCommands.execute(
        PlayerCommand.frameStep,
        arguments: arguments ?? const {},
      );
    }
    if (method == 'selectTrack') {
      return _playerCommands.execute(
        PlayerCommand.selectTrack,
        arguments: arguments ?? const {},
      );
    }
    if (method == 'addSubtitle') {
      return _playerCommands.execute(
        PlayerCommand.addSubtitle,
        arguments: arguments ?? const {},
      );
    }
    if (method == 'addAudioTrack') {
      return _playerCommands.execute(
        PlayerCommand.addExternalAudio,
        arguments: arguments ?? const {},
      );
    }
    if (!_usesNativeVideo) {
      return Media3Video.control.invokeMethod<void>(
        method,
        method == 'stop'
            ? {...?arguments, 'sessionId': _media3SessionId}
            : arguments,
      );
    }
    if (_usesMdk) {
      if (method == 'setSeekMode') {
        _mdkController?.setSeekMode(
          SeekMode.values.byName(arguments!['mode'] as String),
        );
        return;
      }
      final playbackRun = _playbackRuns.run;
      final controller = _nativeController;
      if (method == 'play') {
        await _nativeBridge.requestFocus();
        if (_isLeaving || playbackRun != _playbackRuns.run || !_usesMdk) return;
        return controller.play();
      }
      if (method == 'pause' && arguments?['automatic'] != true) {
        try {
          await _nativeBridge.pauseRequested();
        } finally {
          if (playbackRun == _playbackRuns.run && _usesMdk) {
            await controller.pause();
          }
        }
        return;
      }
      if (method == 'enterPip') return _nativeBridge.enterPip();
      if (method == 'stop') {
        try {
          await _nativeBridge.detach();
        } on Object catch (error) {
          _recordPlaybackDiagnostic(
            error.toString(),
            category: 'system_media_session',
          );
          if (mounted) {
            showCoveFeedback(
              context,
              context.l10n.text('系统媒体会话释放失败'),
              severity: CoveFeedbackSeverity.error,
            );
          }
        } finally {
          if (playbackRun == _playbackRuns.run && _usesMdk) {
            await controller.stop();
          }
        }
        return;
      }
    }
    return switch (method) {
      'play' => _nativeController.play(),
      'pause' => _nativeController.pause(),
      'stop' => _nativeController.stop(),
      'seekTo' => _nativeController.seek(
        Duration(milliseconds: (arguments?['positionMs'] as num).round()),
      ),
      'seekBy' => _nativeController.seek(
        _position +
            Duration(milliseconds: (arguments?['offsetMs'] as num).round()),
      ),
      'setSpeed' => _nativeController.setRate(arguments?['speed'] as double),
      'frameStep' => _nativeController.frameStep(
        backward: arguments?['backward'] == true,
      ),
      _ => Future.value(),
    };
  }

  Future<void> _stepFrame({required bool backward}) async {
    if (!_playerCapabilities.supportsFrameStep || _isLeaving) return;
    try {
      await _control('frameStep', {'backward': backward});
    } on Object {
      if (mounted) {
        showCoveFeedback(context, context.l10n.text('逐帧控制失败'));
      }
    }
    _revealControls();
  }

  void _togglePlayback() {
    if (!_acceptsPlaybackEvents) {
      unawaited(_refreshPlaybackTarget(retryReason: '播放失败'));
      _revealControls();
      return;
    }
    _control(_playing ? 'pause' : 'play');
    _revealControls();
  }

  void _onWindowsSystemMediaCommand(String command) {
    if (!_isWindows || _isLeaving) return;
    switch (command) {
      case 'playPause':
        _togglePlayback();
        return;
      case 'play':
        if (!_playing) _togglePlayback();
        return;
      case 'pause':
        if (_playing) _togglePlayback();
        return;
      case 'rewind':
        unawaited(
          _seekBy(-widget.preferences.playerUiPreferences.rewindSeconds * 1000),
        );
        return;
      case 'fastForward':
        unawaited(
          _seekBy(widget.preferences.playerUiPreferences.forwardSeconds * 1000),
        );
        return;
      case 'previous':
        if (_position > const Duration(seconds: 3)) {
          unawaited(_commitSeek(0));
        } else if (_hasPrevious) {
          unawaited(_playPrevious());
        }
        return;
      case 'next':
        if (_hasNext) unawaited(_playNext());
        return;
      case 'stop':
        unawaited(_leavePlayer());
        return;
    }
  }

  Duration _segmentInferenceDuration(PlaybackTarget target) {
    final negotiated = target.mediaDuration;
    if (negotiated != null && negotiated > Duration.zero) return negotiated;
    final itemDuration = _metadataDuration(_currentItem);
    return itemDuration > Duration.zero ? itemDuration : _duration;
  }

  List<MediaSegment> get _effectiveMediaSegments {
    final itemId = _target.itemId;
    final duration = _segmentInferenceDuration(_target);
    final manual = _manualMarkerItemId == itemId
        ? <MediaSegment>[
            if (_manualIntroEnd != null)
              MediaSegment(
                type: 'Intro',
                start: _manualIntroStart ?? Duration.zero,
                end: _manualIntroEnd!,
              ),
            if (_manualOutroStart != null)
              MediaSegment(
                type: 'Outro',
                start: _manualOutroStart!,
                end: duration,
              ),
          ]
        : <MediaSegment>[];
    return mergeMediaSegmentsWithChapterFallback(
      [
        ..._target.mediaSegments.where(
          (segment) => !manual.any((value) => value.type == segment.type),
        ),
        ...manual,
      ],
      _target.chapters,
      duration: duration,
    );
  }

  Future<void> _loadManualMarkers() async {
    final generation = ++_manualMarkerGeneration;
    final itemId = _target.itemId;
    final serverId = _activeServer.id;
    final markers = await widget.preferences.manualSkipMarkers(
      serverId,
      itemId,
    );
    if (!mounted ||
        _target.itemId != itemId ||
        _activeServer.id != serverId ||
        generation != _manualMarkerGeneration) {
      return;
    }
    setState(() {
      _manualMarkerItemId = itemId;
      _manualIntroStart = markers.introStartMs == null
          ? null
          : Duration(milliseconds: markers.introStartMs!);
      _manualIntroEnd = markers.introEndMs == null
          ? null
          : Duration(milliseconds: markers.introEndMs!);
      _manualOutroStart = markers.outroStartMs == null
          ? null
          : Duration(milliseconds: markers.outroStartMs!);
    });
    _autoSkipSegmentAtPosition();
  }

  Future<void> _markManualIntroStart() async {
    final position = _position;
    if (position < Duration.zero || position >= _duration) return;
    setState(() => _manualIntroDraftStart = position);
    showCoveFeedback(
      context,
      context.l10n.text('片头起点已标记，请在结束处标记片头结束'),
    );
  }

  Future<void> _cancelManualIntroDraft() async {
    if (_manualIntroDraftStart == null) return;
    setState(() => _manualIntroDraftStart = null);
    _autoSkipSegmentAtPosition();
  }

  Future<void> _markManualIntro() async {
    final itemId = _target.itemId;
    final serverId = _activeServer.id;
    final position = _position;
    if (position <= Duration.zero || position >= _duration) return;
    final start = _manualIntroDraftStart ??
        (_manualMarkerItemId == itemId ? _manualIntroStart : null) ??
        Duration.zero;
    if (position <= start) {
      showCoveFeedback(
        context,
        context.l10n.text('片头结束必须晚于起点'),
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    final generation = ++_manualMarkerGeneration;
    try {
      await widget.preferences.setManualSkipMarker(
        serverId,
        itemId,
        introStartMs: start.inMilliseconds,
        introEndMs: position.inMilliseconds,
      );
    } on Object {
      if (mounted && _target.itemId == itemId && _activeServer.id == serverId) {
        showCoveFeedback(
          context,
          context.l10n.text('片头标记保存失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
      return;
    }
    if (!mounted ||
        _target.itemId != itemId ||
        _activeServer.id != serverId ||
        generation != _manualMarkerGeneration) {
      return;
    }
    setState(() => _manualIntroDraftStart = null);
    await _loadManualMarkers();
  }

  Future<void> _markManualOutro() async {
    final itemId = _target.itemId;
    final serverId = _activeServer.id;
    final position = _position;
    if (position <= Duration.zero || position >= _duration) return;
    ++_manualMarkerGeneration;
    await widget.preferences.setManualSkipMarker(
      serverId,
      itemId,
      outroStartMs: position.inMilliseconds,
    );
    if (!mounted || _target.itemId != itemId || _activeServer.id != serverId) {
      return;
    }
    await _loadManualMarkers();
  }

  Future<void> _clearManualMarker({required bool intro}) async {
    ++_manualMarkerGeneration;
    final itemId = _target.itemId;
    final serverId = _activeServer.id;
    try {
      await widget.preferences.clearManualSkipMarker(
        serverId,
        itemId,
        intro: intro,
      );
    } on Object {
      if (mounted && _target.itemId == itemId && _activeServer.id == serverId) {
        showCoveFeedback(
          context,
          context.l10n.text('跳过标记清除失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
      return;
    }
    if (!mounted || _target.itemId != itemId || _activeServer.id != serverId) {
      return;
    }
    if (intro) setState(() => _manualIntroDraftStart = null);
    await _loadManualMarkers();
  }

  MediaSegment? get _activeSkippableSegment => _effectiveMediaSegments.where((
    segment,
  ) {
    if (!segment.isSkippable ||
        (segment.type == 'Intro' && _manualIntroDraftStart != null) ||
        segment.end - segment.start < const Duration(seconds: 3) ||
        !segment.contains(_position)) {
      return false;
    }
    return switch (segment.type) {
      'Intro' => _preferences.introSkipPolicy == SegmentSkipPolicy.showButton,
      'Outro' => _preferences.outroSkipPolicy == SegmentSkipPolicy.showButton,
      _ => false,
    };
  }).firstOrNull;

  String _segmentId(MediaSegment segment) =>
      '${_target.itemId}:${segment.type}:${segment.start.inMilliseconds}:${segment.end.inMilliseconds}';

  void _autoSkipSegmentAtPosition() {
    if (_seekPreview != null || _gestureSeekStart != null) return;
    for (final segment in _effectiveMediaSegments) {
      if (_position <= segment.start) {
        _skippedSegmentIds.remove(_segmentId(segment));
      }
    }
    final preferences = _preferences;
    final segment = _effectiveMediaSegments.where((segment) {
      if (segment.type == 'Intro' && _manualIntroDraftStart != null) {
        return false;
      }
      final enabled = switch (segment.type) {
        'Intro' => preferences.introSkipPolicy == SegmentSkipPolicy.automatic,
        'Outro' => preferences.outroSkipPolicy == SegmentSkipPolicy.automatic,
        _ => false,
      };
      return enabled &&
          segment.end - segment.start >= const Duration(seconds: 1) &&
          segment.contains(_position) &&
          segment.end > _position;
    }).firstOrNull;
    if (segment != null && !_skippedSegmentIds.contains(_segmentId(segment))) {
      _skipSegment(segment, revealControls: false);
    }
  }

  Future<void> _skipSegment(
    MediaSegment segment, {
    bool revealControls = true,
  }) async {
    _skippedSegmentIds.add(_segmentId(segment));
    final endMilliseconds = (segment.end.inMicroseconds + 999) ~/ 1000;
    await _commitSeek(endMilliseconds.toDouble());
    if (revealControls) _revealControls();
  }

  Future<void> _leavePlayer() => _leaveTask ??= _leavePlayerNow();

  Future<void> _leavePlayerNow() async {
    if (_isLeaving) return;
    _cancelNextPreload();
    _dismissPlaybackErrorFeedback();
    _cancelNextEpisode();
    _cancelTransientPlayerInteractions();
    _sleepTimer.cancel();
    _cancelEmbyDanmakuLoad();
    _isLeaving = true;
    _cancelWholeSubtitleTranslation();
    _playbackRuns.invalidatePendingReplacements();
    if (_isLocalPlayback || _source.offlineOnly) await _recordLocalProgress();
    await _endCurrentPlayback(_position);
    await _traktPlaybackReporter
        .flushStop(
          item: _currentItem,
          position: _position,
          duration: _duration,
        )
        .timeout(const Duration(seconds: 5), onTimeout: () {});
    if (_usesMpv && _dynamicBlackBarCropEnabled) {
      await _mpvController.setDynamicBlackBarCrop(false);
    }
    _clearWindowsTaskbarPlaybackState();
    await _setWindowsFullscreen(false);
    if (_isWindows) {
      if (_dimSecondaryDisplays) {
        _dimSecondaryDisplays = false;
        await WindowsPlayerWindow.setDimSecondaryDisplays(false);
      }
      await WindowsPlayerWindow.setMode(WindowsPlayerWindowMode.main);
    }
    if (mounted) {
      Navigator.of(context).pop();
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  void _toggleOrientationLock() {
    final locked = !_orientationLocked;
    setState(() => _orientationLocked = locked);
    unawaited(_orientationController.setLandscapeLocked(locked));
    _revealControls();
  }

  void _setPlayerOrientation(PlayerScreenOrientation orientation) {
    if (!_isAndroid || _isLeaving) return;
    if (_orientationLocked && mounted) {
      setState(() => _orientationLocked = false);
    }
    unawaited(_orientationController.setScreenOrientation(orientation));
    _revealControls();
  }

  void _handleOrientationAction(PlayerScreenOrientation? orientation) {
    if (orientation == null) {
      _toggleOrientationLock();
      return;
    }
    _setPlayerOrientation(orientation);
  }

  Map<String, Object?> _reportableMediaStream(MediaStream stream) => {
    'index': stream.index,
    'label': stream.label,
    'language': stream.language,
  };

  void _selectTrack(String type, _Track? track, {bool revealControls = true}) {
    if (revealControls &&
        _refreshingStream &&
        (type == 'audio' ||
            type == 'subtitle' ||
            type == 'secondarySubtitle')) {
      if (mounted && !_isLeaving) {
        showCoveFeedback(context, context.l10n.text('播放器正在准备，请稍后重试'));
      }
      return;
    }
    if (type == 'secondarySubtitle' &&
        track != null &&
        _subtitleTracksForPicker.any(
          (primary) => primary.selected && primary.hasSameIdentity(track),
        )) {
      if (revealControls && mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('副字幕不能与当前主字幕使用同一轨道'),
          severity: CoveFeedbackSeverity.warning,
        );
      }
      return;
    }
    if (type == 'subtitle' &&
        revealControls &&
        _subtitleOperationInProgress &&
        _aiTranslationSession?.active == false) {
      showCoveFeedback(context, '正在准备 AI 字幕，请稍后选择轨道');
      return;
    }
    if (_usesMdk &&
        (_isLeaving ||
            _refreshingStream ||
            _switchingItem ||
            _switchingEngine ||
            _mdkController?.textureId.value == null)) {
      if (mounted) {
        showCoveFeedback(context, context.l10n.text('播放器正在准备，请稍后重试'));
      }
      return;
    }
    if (track != null && !track.selectable) {
      if (mounted) showCoveFeedback(context, context.l10n.text('外挂音轨无法打开'));
      return;
    }
    if (type == 'subtitle') {
      if (revealControls && !_usesNativeVideo &&
          _automaticPrimaryPendingSelection != null &&
          track != null && track.id == null) {
        if (mounted) {
          showCoveFeedback(context, context.l10n.text('播放器正在准备，请稍后重试'));
        }
        return;
      }
      if (revealControls) {
        _cancelPendingAutomaticSubtitleSelection();
        _automaticPrimaryRestoring = false;
      }
      _nextAutomaticSubtitleGeneration(false);
      _automaticSubtitleAttempts.removeWhere((value) => value.contains('|primary|'));
      if (track == null || !_isAutomaticSubtitleTrack(track)) {
        _automaticSubtitleOriginalPrimary = track;
      }
    } else if (type == 'secondarySubtitle') {
      _nextAutomaticSubtitleGeneration(true);
      _automaticSubtitleAttempts.removeWhere((value) => value.contains('|secondary|'));
      if (track == null || !_isAutomaticSubtitleTrack(track)) {
        _automaticSubtitleOriginalSecondary = track;
      }
    }
    if (revealControls &&
        (type == 'subtitle' || type == 'secondarySubtitle')) {
      _cancelWholeSubtitleTranslation();
    }
    if (type == 'subtitle' && revealControls && _aiTranslationSession != null) {
      _stopAiTranslation();
    }
    if (type == 'secondarySubtitle' && !_usesMpv) {
      if (revealControls) _appliedSecondarySubtitleLanguage = true;
      unawaited(
        _selectNonMpvSecondarySubtitle(track, remember: revealControls),
      );
      if (revealControls) _revealControls();
      return;
    }
    final playbackRun = _playbackRuns.run;
    final subtitleChoiceRun = type == 'subtitle' ? ++_subtitleChoiceRun : null;
    final audioChoiceRun = type == 'audio' ? ++_audioChoiceRun : null;
    final previousAudioStreamIndex = _preferredAudioStreamIndex;
    final previousSubtitleStreamIndex = _preferredSubtitleStreamIndex;
    final previousSubtitleSelectionDisabled = _subtitleSelectionDisabled;
    final currentBurnedSubtitle = _target.burnedSubtitleStreamIndex(
      _preferredSubtitleStreamIndex,
      _subtitleMode,
      subtitlesDisabled: _subtitleSelectionDisabled,
    );
    MediaStream? selectedStream;
    if (type == 'audio') {
      selectedStream = _matchingStream(_target.audioStreams, track);
    } else if (type == 'subtitle') {
      selectedStream = _matchingStream(_target.subtitleStreams, track);
    } else if (type == 'secondarySubtitle') {
      selectedStream = _matchingStream(_target.subtitleStreams, track);
    }
    final trackIsNative = track == null
        ? true
        : _usesNativeVideo
        ? track.id != null
        : track.groupIndex != null && track.trackIndex != null;
    if (type == 'secondarySubtitle' &&
        selectedStream != null &&
        !trackIsNative) {
      if (mounted) {
        showCoveFeedback(context, context.l10n.text('当前播放地址无法将该字幕作为副字幕'));
      }
      return;
    }
    if (type == 'audio') {
      _preferredAudioStreamIndex = selectedStream?.index;
    } else if (type == 'subtitle') {
      _preferredSubtitleStreamIndex = selectedStream?.index;
      _subtitleSelectionDisabled = track == null;
      if (revealControls) _appliedSubtitleLanguage = true;
    } else if (type == 'secondarySubtitle') {
      _preferredSecondarySubtitleStreamIndex = selectedStream?.index;
      if (revealControls) {
        _secondarySubtitleSelectionDisabled = track == null;
        _appliedSecondarySubtitleLanguage = true;
      }
    }
    final targetNeedsServerRendering =
        type == 'subtitle' &&
        selectedStream != null &&
        _target.subtitleNeedsServerRendering(selectedStream, _subtitleMode);
    final mustRenegotiate =
        _isServerPlayback &&
        (type == 'audio' || type == 'subtitle') &&
        ((!trackIsNative && selectedStream != null) ||
            targetNeedsServerRendering ||
            (type == 'subtitle' && currentBurnedSubtitle != null));
    if (mustRenegotiate) {
      unawaited(
        _renegotiateTrackSelection(
          type: type,
          track: track,
          selectedStream: selectedStream,
          previousAudioStreamIndex: previousAudioStreamIndex,
          previousSubtitleStreamIndex: previousSubtitleStreamIndex,
          previousSubtitleSelectionDisabled: previousSubtitleSelectionDisabled,
          rememberSelection: revealControls,
        ),
      );
      if (revealControls) _revealControls();
      return;
    } else if (_usesNativeVideo) {
      final delivery =
          _usesMdk &&
              _mdkController?.usesFlutterSubtitleOverlay == true &&
              type == 'subtitle' &&
              track?.id != null &&
              !track!.id!.startsWith('external-')
          ? _target.subtitleDeliveryUrls[selectedStream?.index]
          : null;
      final selection = _control('selectTrack', {
        'type': type == 'secondarySubtitle' ? 'secondarySubtitle' : type,
        'id': track?.id,
        if (delivery != null &&
            isTextSubtitleCodec(delivery.codec) &&
            delivery.codec?.trim().toLowerCase() != 'smi')
          'subtitle': PlayerSubtitle(
            url: delivery.url,
            label: delivery.label,
            codec: delivery.codec,
          ),
      });
      if (_usesMdk) {
        unawaited(
          selection
              .then((_) {
                if (!mounted ||
                    _isLeaving ||
                    playbackRun != _playbackRuns.run ||
                    (audioChoiceRun != null &&
                        audioChoiceRun != _audioChoiceRun) ||
                    (subtitleChoiceRun != null &&
                        subtitleChoiceRun != _subtitleChoiceRun) ||
                    !revealControls) {
                  return;
                }
                if (track == null ||
                    selectedStream != null ||
                    _isLocalPlayback) {
                  _rememberTrackSelection(type, selectedStream, track: track);
                }
                if (type == 'subtitle') {
                  _rememberLocalSubtitleSelection(track);
                }
              })
              .catchError((Object error) {
                if (!mounted ||
                    _isLeaving ||
                    _refreshingStream ||
                    _switchingItem ||
                    _switchingEngine ||
                    playbackRun != _playbackRuns.run ||
                    (audioChoiceRun != null &&
                        audioChoiceRun != _audioChoiceRun) ||
                    (subtitleChoiceRun != null &&
                        subtitleChoiceRun != _subtitleChoiceRun)) {
                  return;
                }
                if (type == 'audio' || type == 'subtitle') {
                  setState(() {
                    if (type == 'audio') {
                      _preferredAudioStreamIndex = previousAudioStreamIndex;
                    } else {
                      _preferredSubtitleStreamIndex =
                          previousSubtitleStreamIndex;
                      _subtitleSelectionDisabled =
                          previousSubtitleSelectionDisabled;
                    }
                  });
                }
                RuntimeDiagnosticLog.instance.record(
                  level: RuntimeDiagnosticLevel.warning,
                  category: RuntimeDiagnosticCategory.playback,
                  event: 'mdk_track_selection_failed',
                  fields: {
                    'track_type': type,
                    'error': PlaybackDiagnostic.redact(
                      error.toString(),
                      sensitiveValues: _diagnosticSensitiveValues,
                    ),
                  },
                );
                showCoveFeedback(
                  context,
                  context.l10n.text('切换轨道失败，请重试'),
                  severity: CoveFeedbackSeverity.error,
                );
              }),
        );
      } else {
        unawaited(selection.catchError((Object _) {
          if (mounted && !_isLeaving && playbackRun == _playbackRuns.run) {
            showCoveFeedback(context, context.l10n.text('切换轨道失败，请重试'),
                severity: CoveFeedbackSeverity.error);
          }
        }));
      }
      if (type == 'secondarySubtitle' && mounted) {
        setState(() {
          _subtitleTracks = _subtitleTracks
              .map(
                (current) => _Track(
                  groupIndex: current.groupIndex,
                  trackIndex: current.trackIndex,
                  id: current.id,
                  streamIndex: current.streamIndex,
                  label: current.label,
                  language: current.language,
                  selected: current.selected,
                  secondarySelected: current.id == track?.id,
                  selectable: current.selectable,
                  failureMessage: current.failureMessage,
                ),
              )
              .toList(growable: false);
        });
        _trackPanelRevision.value++;
        scheduleMicrotask(() {
          if (mounted && !_isLeaving) _observeAutomaticSubtitleTracks();
        });
      }
    } else if (type == 'subtitle' &&
        track != null &&
        track.groupIndex == null) {
      // Media3 did not expose this server-declared subtitle as a local text
      // track. Re-negotiate with its stream index so the server can deliver it.
      unawaited(_refreshPlaybackTarget());
    } else {
      unawaited(
        _selectMedia3Track(
          type: type,
          track: track,
          selectedStream: selectedStream,
          playbackRun: playbackRun,
          audioChoiceRun: audioChoiceRun,
          subtitleChoiceRun: subtitleChoiceRun,
          previousAudioStreamIndex: previousAudioStreamIndex,
          previousSubtitleStreamIndex: previousSubtitleStreamIndex,
          previousSubtitleSelectionDisabled: previousSubtitleSelectionDisabled,
          remember: revealControls,
        ),
      );
    }
    if (revealControls &&
        _usesMpv &&
        (type == 'audio' ||
            type == 'subtitle' ||
            type == 'secondarySubtitle')) {
      if (track == null || selectedStream != null || _isLocalPlayback) {
        _rememberTrackSelection(type, selectedStream, track: track);
      }
      if (type == 'subtitle') _rememberLocalSubtitleSelection(track);
    }
    if (revealControls) _revealControls();
  }

  Future<void> _selectMedia3Track({
    required String type,
    required _Track? track,
    required MediaStream? selectedStream,
    required int playbackRun,
    required int? audioChoiceRun,
    required int? subtitleChoiceRun,
    required int? previousAudioStreamIndex,
    required int? previousSubtitleStreamIndex,
    required bool previousSubtitleSelectionDisabled,
    required bool remember,
  }) async {
    try {
      await _control('selectTrack', {
        'type': type,
        'groupIndex': track?.groupIndex ?? -1,
        'trackIndex': track?.trackIndex ?? -1,
        if (type == 'subtitle' && track?.id != null) 'id': track!.id,
      });
      if (!mounted ||
          _isLeaving ||
          playbackRun != _playbackRuns.run ||
          audioChoiceRun != null && audioChoiceRun != _audioChoiceRun ||
          subtitleChoiceRun != null &&
              subtitleChoiceRun != _subtitleChoiceRun ||
          !remember) {
        return;
      }
      if (track == null || selectedStream != null || _isLocalPlayback) {
        _rememberTrackSelection(type, selectedStream, track: track);
      }
      if (type == 'subtitle') _rememberLocalSubtitleSelection(track);
    } on Object catch (error) {
      if (!mounted ||
          _isLeaving ||
          playbackRun != _playbackRuns.run ||
          audioChoiceRun != null && audioChoiceRun != _audioChoiceRun ||
          subtitleChoiceRun != null &&
              subtitleChoiceRun != _subtitleChoiceRun) {
        return;
      }
      setState(() {
        if (type == 'audio') {
          _preferredAudioStreamIndex = previousAudioStreamIndex;
        }
        if (type == 'subtitle') {
          _preferredSubtitleStreamIndex = previousSubtitleStreamIndex;
          _subtitleSelectionDisabled = previousSubtitleSelectionDisabled;
        }
      });
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'media3_track_selection_failed',
        fields: {'track_type': type, 'error_type': error.runtimeType},
      );
      showCoveFeedback(
        context,
        context.l10n.text('切换轨道失败，请重试'),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  Future<void> _renegotiateTrackSelection({
    required String type,
    required _Track? track,
    required MediaStream? selectedStream,
    required int? previousAudioStreamIndex,
    required int? previousSubtitleStreamIndex,
    required bool previousSubtitleSelectionDisabled,
    required bool rememberSelection,
  }) async {
    final playbackRun = _playbackRuns.run;
    final serverId = _activeServer.id;
    final userId = _activeServer.userId;
    final itemId = _target.itemId;
    final succeeded = await _refreshPlaybackTarget(
      retryReason: type == 'audio' ? '切换音轨' : '切换字幕',
      preserveCurrentOnFailure: true,
    );
    if (!mounted ||
        _isLeaving ||
        _activeServer.id != serverId ||
        _activeServer.userId != userId ||
        _target.itemId != itemId) {
      return;
    }
    if (!succeeded) {
      if (_playbackRuns.run != playbackRun) return;
      setState(() {
        if (type == 'audio') {
          _preferredAudioStreamIndex = previousAudioStreamIndex;
        } else if (type == 'subtitle') {
          _preferredSubtitleStreamIndex = previousSubtitleStreamIndex;
          _subtitleSelectionDisabled = previousSubtitleSelectionDisabled;
        }
      });
      return;
    }
    if (!rememberSelection || _playbackRuns.run != playbackRun + 1) return;
    if (track == null || selectedStream != null || _isLocalPlayback) {
      _rememberTrackSelection(type, selectedStream, track: track);
    }
    if (type == 'subtitle') _rememberLocalSubtitleSelection(track);
  }

  void _rememberTrackSelection(
    String type,
    MediaStream? stream, {
    _Track? track,
  }) {
    final item = _currentItem;
    if (item == null || (!_isServerPlayback && !_isLocalPlayback)) return;
    final fingerprint = stream != null
        ? _trackFingerprint(stream)
        : track != null
        ? _localTrackFingerprint(type, track)
        : null;
    if (track != null && fingerprint == null) return;
    final preference = type == 'audio'
        ? fingerprint == null
              ? const PlaybackSelectionPreference(audioDefault: true)
              : PlaybackSelectionPreference(audio: fingerprint)
        : type == 'secondarySubtitle'
        ? fingerprint == null
              ? const PlaybackSelectionPreference(
                  secondarySubtitleDisabled: true,
                )
              : PlaybackSelectionPreference(secondarySubtitle: fingerprint)
        : fingerprint == null
        ? const PlaybackSelectionPreference(subtitlesDisabled: true)
        : PlaybackSelectionPreference(primarySubtitle: fingerprint);
    unawaited(_rememberPlaybackSelection(item, preference));
  }

  void _rememberLocalSubtitleSelection(_Track? track) {
    final session = widget.localSession;
    final item = _currentItem;
    if (session == null ||
        item == null ||
        session.source is! MediaSubtitlePreferenceSource) {
      return;
    }
    unawaited(
      (session.source as MediaSubtitlePreferenceSource)
          .rememberExternalSubtitle(
            MediaResourceRef(
              sourceId: session.source.descriptor.id,
              resourceId: item.id,
            ),
            label: track?.label,
          ),
    );
  }

  Future<void> _rememberPlaybackSelection(
    MediaItem item,
    PlaybackSelectionPreference preference,
  ) async {
    if (preference.isEmpty) return;
    if (_isLocalPlayback) {
      final session = widget.localSession;
      if (session == null) return;
      final currentResource =
          _queueIndex >= 0 && _queueIndex < session.queue.items.length
          ? session.queue.items[_queueIndex]
          : session.resource;
      await widget.preferences.rememberScopedPlaybackSelection(
        serverId: 'local:${session.source.descriptor.id}',
        userId: 'local',
        itemId: item.id,
        seriesId: localDirectorySelectionScope(currentResource, _source.url),
        preference: preference,
      );
      return;
    }
    final server = _activeServer;
    await widget.preferences.rememberScopedPlaybackSelection(
      serverId: server.id,
      userId: server.userId,
      itemId: item.id,
      seriesId: item.seriesId,
      preference: preference,
    );
  }

  bool get _hasPrevious => _queueIndex > 0;
  bool get _hasNext => _queueIndex + 1 < _queue.length;

  void _showPlaybackError(String message, {String? category}) {
    final recoveryDenied =
        category == 'authentication' || category == 'forbidden';
    final canRetryWithMpv =
        !recoveryDenied &&
        _supportsInSessionEngineSwitch &&
        widget.engine == PlayerEnginePreference.automatic &&
        !_usesNativeVideo &&
        (category == null || category == 'decoder' || category == 'unknown');
    final canRenegotiate =
        !recoveryDenied &&
        _isServerPlayback &&
        !canRetryWithMpv &&
        const {
          'decoder',
          'network',
          'server_busy',
          'server_unavailable',
          'transcode',
          'stream_expired',
          'stream_ended',
          'first_frame_timeout',
          'negotiation',
          'unknown',
        }.contains(category);
    CoveFeedbackAction? action;
    if (canRetryWithMpv) {
      action = CoveFeedbackAction(
        label: context.l10n.text('改用 MPV 重试'),
        onPressed: () => unawaited(_switchToMpv(reason: 'manual')),
      );
    } else if (canRenegotiate) {
      action = CoveFeedbackAction(
        label: context.l10n.text('重新协商播放地址'),
        onPressed: () {
          if (category != 'decoder') _remoteDirectFallbackAttempted = false;
          unawaited(
            _refreshPlaybackTarget(
              forceTranscode: category == 'decoder',
              retryReason: category == 'decoder' ? '设备解码失败' : null,
            ),
          );
        },
      );
    } else if (!recoveryDenied &&
        _isLocalPlayback &&
        (category == null ||
            const {
              'decoder',
              'network',
              'server_busy',
              'server_unavailable',
              'stream_expired',
              'stream_ended',
              'first_frame_timeout',
              'queue',
              'unknown',
            }.contains(category))) {
      action = CoveFeedbackAction(
        label: context.l10n.text('重试播放'),
        onPressed: () => unawaited(
          _switchTo(_queueIndex, startPosition: _position),
        ),
      );
    } else {
      action = null;
    }
    _dismissPlaybackErrorFeedback();
    final textMessage = context.l10n.text(message);
    final retryAction = action;
    if (retryAction != null) {
      _updatePlayerState(() {
        _playbackRetry = (message: textMessage, action: retryAction);
      });
      return;
    }
    if (_isWindows) {
      setState(() {});
      _showWindowsPlayerOsd(
        textMessage,
        severity: CoveFeedbackSeverity.error,
        duration: const Duration(seconds: 6),
      );
      return;
    }
    setState(() {});
    _playbackErrorFeedback = showCoveFeedback(
      context,
      textMessage,
      severity: CoveFeedbackSeverity.error,
      scaffoldMessenger: _playbackFeedbackMessengerKey.currentState,
    );
  }

  void _dismissPlaybackErrorFeedback() {
    _playbackRetry = null;
    final feedback = _playbackErrorFeedback;
    _playbackErrorFeedback = null;
    feedback?.dismiss();
  }

  PlaybackDiagnostic _recordPlaybackDiagnostic(
    String message, {
    String? category,
    String? failureStage,
  }) {
    final diagnostic = PlaybackDiagnostic.capture(
      engine: _engineLabel,
      playMethod: _target.playMethod,
      message: message,
      category: category,
      failureStage: failureStage,
      sensitiveValues: _diagnosticSensitiveValues,
    );
    _sessionDiagnostics.recordDiagnostic(diagnostic);
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.error,
      category: RuntimeDiagnosticCategory.playback,
      event: 'playback_error',
      fields: {
        'engine': diagnostic.engine,
        'play_method': diagnostic.playMethod,
        'category': diagnostic.category,
        'failure_stage': diagnostic.failureStage,
        'error': diagnostic.message,
      },
    );
    return diagnostic;
  }

  Iterable<String> get _diagnosticSensitiveValues sync* {
    yield _source.title;
    if (_source.subtitle != null) yield _source.subtitle!;
    yield _source.url.toString();
    yield _target.source.toString();
    yield _activeServer.url;
    yield _activeServer.token;
    yield _target.itemId;
    yield _target.mediaSourceId;
    yield _target.playSessionId;
    yield _target.liveStreamId;
    yield* _source.headers.values;
    yield* _source.requestHeaders.values;
    yield* _target.headers.values;
    yield* _target.mediaHeaders.values;
  }

  void _togglePlaybackStatistics() {
    final visible = !_showPlaybackStatistics;
    _playbackStatisticsTimer?.cancel();
    if (visible) {
      _playbackStatisticsRefresh.value++;
      _playbackStatisticsTimer = Timer.periodic(const Duration(seconds: 1), (
        _,
      ) {
        if (mounted && _showPlaybackStatistics) {
          _playbackStatisticsRefresh.value++;
        }
      });
    } else {
      _playbackStatisticsTimer = null;
    }
    setState(() {
      _showPlaybackStatistics = visible;
    });
    _restoreRemoteFocus();
  }

  Future<void> _showPlaybackInformation({BuildContext? host}) async {
    final refresh = ValueNotifier<int>(0);
    final timer = Timer.periodic(const Duration(seconds: 1), (_) {
      refresh.value++;
    });
    try {
      await _withPlayerControlPanel(
        () => _showPlayerPanel<void>(
          host ?? context,
          builder: (panelContext) => ValueListenableBuilder<int>(
            valueListenable: refresh,
            builder: (context, _, _) => _PlaybackStatisticsOverlay(
              snapshot: _inspectorSnapshot,
              clock: _clock,
              deviceStatus: _deviceStatus,
              playbackSpeed: _speed,
              asPanel: true,
            ),
          ),
        ),
      );
    } finally {
      timer.cancel();
      refresh.dispose();
    }
  }

  Future<void> _exportCurrentFrame() async {
    if (_usesNativeVideo && (_isWindows || _isAndroid)) {
      await _exportNativeFrame();
      return;
    }
    if (!_isAndroid) return;
    String? status;
    try {
      status = await Media3Video.control.invokeMethod<String>('exportFrame', {
        'positionMs': _position.inMilliseconds,
      });
    } on Object {
      status = 'failed';
    }
    if (!mounted) return;
    final message = switch (status) {
      'saved' => '已保存当前帧',
      'cancelled' => '已取消导出当前帧',
      'in_progress' => '当前帧导出进行中',
      'unsupported' => '当前播放器不支持导出帧',
      _ => '导出当前帧失败',
    };
    showCoveFeedback(context, context.l10n.text(message));
  }

  Future<void> _exportNativeFrame() async {
    Uint8List? bytes;
    try {
      bytes = await _nativeController.screenshot();
    } on Object {
      bytes = null;
    }
    if (!mounted) return;
    if (bytes == null || bytes.isEmpty) {
      _showFrameExportMessage('导出当前帧失败');
      return;
    }
    if (_isAndroid) {
      try {
        final status = await _nativeBridge.exportImage(bytes);
        _showFrameExportMessage(switch (status) {
          'saved' => '已保存当前帧',
          'cancelled' => '已取消导出当前帧',
          'in_progress' => '当前帧导出进行中',
          _ => '导出当前帧失败',
        });
      } on Object {
        _showFrameExportMessage('导出当前帧失败');
      }
      return;
    }
    final fileName =
        'CovePlayer-frame-${DateTime.now().millisecondsSinceEpoch}.png';
    try {
      final location = await getSaveLocation(
        suggestedName: fileName,
        acceptedTypeGroups: const [
          XTypeGroup(label: 'PNG image', extensions: ['png']),
        ],
      );
      if (location == null) {
        _showFrameExportMessage('已取消导出当前帧');
        return;
      }
      final file = XFile.fromData(bytes, mimeType: 'image/png', name: fileName);
      await file.saveTo(location.path);
      _showFrameExportMessage('已保存当前帧');
    } on Object {
      _showFrameExportMessage('导出当前帧失败');
    }
  }

  void _showFrameExportMessage(String message) {
    if (!mounted) return;
    showCoveFeedback(context, context.l10n.text(message));
  }

  Future<void> _showShortcuts() async {
    try {
      await _withPlayerControlPanel(
        () => showCoveAdaptiveSheet<void>(
          context,
          interfaceStyle: _playerModalStyle(context),
          barrierLabel: context.l10n.text('关闭快捷键'),
          builder: (context) => _PlayerShortcutsSheet(
            supportsFrameStep: _playerCapabilities.supportsFrameStep,
          ),
        ),
      );
    } finally {
      _restoreRemoteFocus();
    }
  }

  Future<void> _showSleepTimer() async {
    try {
      await _withPlayerControlPanel(
        () => showCoveAdaptiveSheet<void>(
          context,
          interfaceStyle: _playerModalStyle(context),
          barrierLabel: context.l10n.text('关闭睡眠定时'),
          builder: (context) => _SleepTimerSheet(controller: _sleepTimer),
        ),
      );
    } finally {
      _restoreRemoteFocus();
    }
  }

  Future<void> _showQueue() async {
    if (_queue.isEmpty) return;
    ({int index, List<MediaItem> queue})? selection;
    try {
      selection = await _withPlayerControlPanel(() {
        if (_isAndroid && !DeviceLayout.isTv(context)) {
          return showGeneralDialog<({int index, List<MediaItem> queue})>(
            context: context,
            barrierDismissible: true,
            barrierLabel: context.l10n.text('关闭播放队列'),
            barrierColor: Colors.transparent,
            pageBuilder: (panelContext, _, _) => AnimatedBuilder(
              animation: _trackPanelRevision,
              builder: (panelContext, _) => Align(
                alignment: Alignment.bottomCenter,
                child: _PlayerEpisodeStrip(
                  server: _activeServer,
                  repository: _repository,
                  items: _queue,
                  selectedIndex: _queueIndex,
                  loadSeasons: _isServerPlayback,
                ),
              ),
            ),
          );
        }
        return _showPlayerPanel<int>(
          context,
          builder: (context) =>
              _PlayerQueuePanel(items: _queue, selectedIndex: _queueIndex),
        ).then((index) => index == null ? null : (index: index, queue: _queue));
      });
    } finally {
      _restoreRemoteFocus();
    }
    if (selection != null &&
        selection.queue[selection.index].id != _currentItem?.id) {
      await _switchTo(selection.index, queue: selection.queue);
    }
  }

  Future<void> _showTimelineSearch() async {
    final playbackRun = _playbackRuns.run;
    final entries = _timelineEntries;
    final chapters = _timelineChapters;
    if (entries.isEmpty && chapters.isEmpty) {
      showCoveFeedback(context, context.l10n.text('当前媒体没有可检索的时间轴内容'));
      return;
    }
    Duration? position;
    try {
      position = await _withPlayerControlPanel(
        () => _showPlayerPanel<Duration>(
          context,
          builder: (panelContext) => PlayerTimelinePanel(
            entries: entries,
            chapters: chapters,
            currentPosition: () => _position,
            clock: _clock,
            onSelectPosition: (position) =>
                _popPlayerPanel(panelContext, position),
          ),
        ),
      );
    } finally {
      _restoreRemoteFocus();
    }
    if (position == null ||
        !mounted ||
        _isLeaving ||
        playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents) {
      return;
    }
    await _commitSeek(position.inMilliseconds.toDouble());
    _revealControls();
  }

  Future<void> _showChapterPicker() async {
    final playbackRun = _playbackRuns.run;
    final chapters = _target.chapters;
    if (chapters.isEmpty) return;
    MediaChapter? chapter;
    try {
      chapter = await _withPlayerControlPanel(
        () => _showPlayerPanel<MediaChapter>(
          context,
          builder: (sheetContext) => FocusTraversalGroup(
            policy: WidgetOrderTraversalPolicy(),
            child: _PlayerOverlayPanel(
              title: sheetContext.l10n.text('章节'),
              children: [
                SizedBox(
                  height: (MediaQuery.sizeOf(sheetContext).height * .5)
                      .clamp(180.0, 420.0)
                      .toDouble(),
                  child: ListView.builder(
                    primary: false,
                    itemCount: chapters.length,
                    itemBuilder: (context, index) {
                      final value = chapters[index];
                      return _PlayerTimelineListTile(
                        key: ValueKey(
                          'player-chapter-${value.position.inMilliseconds}',
                        ),
                        icon: Icons.bookmark_outline_rounded,
                        title: value.name,
                        detail: _clock(value.position),
                        active: false,
                        autofocus: index == 0,
                        onTap: () => _popPlayerPanel(context, value),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      _restoreRemoteFocus();
    }
    if (chapter == null ||
        !mounted ||
        _isLeaving ||
        playbackRun != _playbackRuns.run ||
        !_acceptsPlaybackEvents) {
      return;
    }
    await _commitSeek(chapter.position.inMilliseconds.toDouble());
    _revealControls();
  }

  void _restoreRemoteFocus() {
    if (!mounted ||
        !(DeviceLayout.isTv(context) || _isWindows) ||
        _remoteFocusNode.hasFocus ||
        _hasTextInputFocus()) {
      return;
    }
    _remoteFocusNode.requestFocus();
  }

  bool _hasTextInputFocus() {
    final focus = FocusManager.instance.primaryFocus;
    final focusContext = focus?.context;
    return focusContext != null &&
        (focusContext.widget is EditableText ||
            focusContext.findAncestorWidgetOfExactType<EditableText>() != null);
  }

  @override
  Widget build(BuildContext context) => _buildPlayerPage(context);
}
