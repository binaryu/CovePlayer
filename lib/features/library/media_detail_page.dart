import 'dart:async';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/cupertino.dart' as cupertino;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../../app/cove_interactive.dart';
import '../../app/cove_cupertino_design.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_fluent.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_motion.dart';
import '../../app/cove_navigation.dart';
import '../../app/artwork_average_color.dart';
import '../../app/cove_artwork_toolbar.dart';
import '../../app/cove_tv_focus.dart';
import '../../app/device_layout.dart';
import '../../app/display_layout.dart';
import '../../app/platform_interactions.dart';
import '../../app/router.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../../core/cache/media_snapshot_store.dart';
import '../../core/platform/safe_stream_cancel.dart';
import '../../core/storage/app_preferences.dart';
import '../../ui/typography.dart';
import '../home/media_rail.dart';
import 'cupertino_media_menu.dart';
import '../home/cupertino_home_components.dart';
import '../player/offline_download.dart';
import '../player/offline_playback_progress.dart';
import '../player/offline_download_manifest.dart';
import '../player/offline_download_plan.dart';
import '../player/offline_playback_policy.dart';
import '../player/device_profile.dart';
import '../player/external_playback_policy.dart';
import '../player/player_setting_models.dart';
import '../player/playback_runtime_selection.dart';
import '../player/server_playback_history_resume.dart';
import '../player/simkl_playback_resume.dart';
import '../player/playback_target.dart';
import '../player/windows_external_mpv_session.dart';
import '../../player/player_engine.dart';
import '../../player/platform_channel_contract.dart';
import '../servers/server.dart';
import '../servers/server_icon_cache.dart';
import '../servers/server_routes_page.dart';
import '../servers/session_controller.dart';
import 'media_image_request.dart';
import 'cupertino_detail_components.dart';
import 'cupertino_episode_browser.dart';
import 'media_brand_icons.dart';
import 'media_detail_info_builder.dart';
import 'media_item.dart';
import 'playback_media_source.dart';
import 'person_page.dart';
import 'media_server_repository.dart';
import 'media_swr_controller.dart';
import 'tmdb_api.dart';
import 'tmdb_widgets.dart';
import 'windows_dlna_cast_service.dart';

part 'media_detail_widgets.dart';
part 'media_detail_body.dart';
part 'media_detail_context_sections.dart';
part 'media_detail_metadata_sections.dart';
part 'media_detail_windows_widgets.dart';
part 'media_detail_playback_configuration.dart';
part 'media_detail_sections.dart';
part 'media_detail_hero.dart';
part 'media_detail_other_sources.dart';
part 'media_detail_data_actions.dart';
part 'media_detail_playback_actions.dart';
part 'media_detail_cast_actions.dart';
part 'media_detail_media_actions.dart';

typedef _OpenMediaChild = void Function(
  MediaItem item, {
  List<MediaItem>? playbackQueue,
});

typedef _PlayEpisodeQueue = Future<void> Function(
  MediaItem episode,
  List<MediaItem> playbackQueue,
);

bool _requiresDetailHierarchy(MediaDetail detail) => switch (detail.type) {
  'Series' || 'Season' || 'Playlist' || 'BoxSet' || 'MusicAlbum' => true,
  _ => false,
};

String _detailLoadFailureMessage(Object? error) {
  if (error is MediaServerException) {
    if (error.statusCode == 401 || error.statusCode == 403) {
      return '服务器登录状态已失效，请重新登录';
    }
    if (error.isTransportFailure) {
      return '无法连接服务器，请检查网络后重试';
    }
  }
  return '无法加载详情，请重试';
}

bool isSafeExternalPlaybackUrl(Server server, Uri source) {
  return ExternalPlaybackPolicy.isSafeServerMediaUrl(server, source);
}

class MediaDetailPage extends StatefulWidget {
  const MediaDetailPage({
    super.key,
    required this.server,
    required this.item,
    required this.preferences,
    this.sessionController,
    this.repository,
    this.playbackQueue = const [],
    this.initialMediaSourceId,
    this.autoplay = false,
  });

  final Server server;
  final MediaItem item;
  final AppPreferences preferences;
  final SessionController? sessionController;
  final MediaServerRepository? repository;
  final List<MediaItem> playbackQueue;
  final String? initialMediaSourceId;
  final bool autoplay;

  @override
  State<MediaDetailPage> createState() => _MediaDetailPageState();
}

class _MediaDetailPageState extends State<MediaDetailPage> {
  static const _externalPlayerChannel = MethodChannel(
    CovePlatformChannels.externalPlayer,
  );
  static const _castControlChannel = MethodChannel(
    CovePlatformChannels.castControl,
  );
  static const _castEventsChannel = EventChannel(
    CovePlatformChannels.castEvents,
  );

  late final MediaServerRepository _repository;
  late final bool _ownsRepository;
  late final MediaSnapshotStore _snapshotStore;
  late Server _server;
  late MediaItem _activeItem;
  late Future<MediaDetail> _detail;
  late List<MediaItem> _episodeQueue;
  Future<MediaDetail>? _hierarchy;
  MediaDetail? _hierarchyDetail;
  MediaDetail? _baseDetail;
  Future<MediaDetail>? _seriesContextRequest;
  MediaDetail? _seriesContextDetail;
  Future<List<MediaItem>>? _seriesContinueEpisodes;
  String? _seriesContinueEpisodesKey;
  var _detailGeneration = 0;
  MediaSwrController<List<MediaItem>>? _similarItems;
  Future<List<MediaItem>>? _ancestors;
  Future<List<MediaItem>>? _localExtras;
  late final TmdbClient _tmdbClient;
  var _isStartingPlayback = false;
  var _isResolvingPlayback = false;
  late bool _isFavorite;
  var _isUpdatingFavorite = false;
  bool? _playedOverride;
  var _isUpdatingPlayed = false;
  var _resumeHidden = false;
  var _isUpdatingResume = false;
  OfflineDownload? _offlineDownload;
  StreamSubscription<OfflineDownload>? _offlineDownloadChanges;
  StreamSubscription<dynamic>? _castEventChanges;
  var _isUpdatingOfflineDownload = false;
  var _isPreparingOfflineDownloadPlan = false;
  String? _selectedMediaSourceId;
  int? _selectedAudioStreamIndex;
  int? _selectedSubtitleStreamIndex;
  int? _selectedSecondarySubtitleStreamIndex;
  var _subtitleSelectionDisabled = false;
  var _audioSelectionOverridden = false;
  var _subtitleSelectionOverridden = false;
  var _subtitleSelectionUsesServerDefault = false;
  var _secondarySubtitleSelectionOverridden = false;
  var _autoplayScheduled = false;
  var _castRequestSerial = 0;
  String? _activeCastRequestId;
  MediaDetail? _activeCastDetail;
  var _activeCastForceTranscode = false;
  var _castTranscodeRetryAttempted = false;
  StreamSubscription<OtherPlaybackSourceSearchResult>?
  _otherSourceSearchSubscription;
  OtherPlaybackSourceSearchResult? _otherSourceSearchResult;
  Object? _otherSourceSearchError;
  String? _otherSourceSearchKey;
  int _otherSourceSearchGeneration = 0;

  void _updateState(VoidCallback update) => setState(update);

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? MediaServerRepository();
    _ownsRepository = widget.repository == null;
    _snapshotStore = MediaSnapshotStore();
    _server = widget.server;
    _activeItem = widget.item;
    _selectedMediaSourceId = widget.initialMediaSourceId;
    _tmdbClient = TmdbClient(
      token: widget.preferences.tmdbReadAccessToken,
      preferences: widget.preferences,
    );
    _isFavorite = _activeItem.isFavorite;
    _episodeQueue = widget.playbackQueue;
    _detail = _loadDetail(generation: ++_detailGeneration);
    _hierarchy = null;
    _hierarchyDetail = null;
    _baseDetail = null;
    _seriesContextRequest = null;
    _seriesContextDetail = null;
    _seriesContinueEpisodes = null;
    _seriesContinueEpisodesKey = null;
    _similarItems = null;
    _ancestors = null;
    _localExtras = null;
    _loadOfflineDownload();
    if (OfflineDownloads.isSupported) {
      _offlineDownloadChanges = OfflineDownloads.changes.listen((download) {
        if (download.id == _offlineDownloadId && mounted) {
          setState(() => _offlineDownload = download);
        }
      });
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      _castEventChanges = _castEventsChannel.receiveBroadcastStream().listen(
        _handleCastEvent,
        onError: (_) {},
      );
    }
  }

  @override
  void dispose() {
    unawaited(cancelPlatformStream(_offlineDownloadChanges));
    unawaited(cancelPlatformStream(_castEventChanges));
    unawaited(_otherSourceSearchSubscription?.cancel());
    _offlineDownloadChanges = null;
    _castEventChanges = null;
    _otherSourceSearchSubscription = null;
    _similarItems?.dispose();
    if (_ownsRepository) _repository.dispose();
    _tmdbClient.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: FutureBuilder<MediaDetail>(
      future: _detail,
      builder: (context, snapshot) {
        final phoneCupertino =
            CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino &&
            CoveCupertinoLayout.usesAndroidPhoneLayout(context);
        final baseDetail = phoneCupertino ? _baseDetail : snapshot.data;
        final detail = _hierarchyDetail ?? baseDetail;
        final useCupertinoInlineEpisodes =
            CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
        if (widget.autoplay &&
            !_autoplayScheduled &&
            detail != null &&
            detail.isPlayable &&
            snapshot.connectionState == ConnectionState.done &&
            !snapshot.hasError) {
          _autoplayScheduled = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              unawaited(_play(detail, fromBeginning: false));
            }
          });
        }
        return _DetailContent(
          server: _server,
          initialItem: _activeItem,
          detail: detail,
          contextDetail: _seriesContextDetail ?? detail,
          showDetailArtwork: widget.preferences.showDetailArtwork,
          state: snapshot.connectionState != ConnectionState.done
              ? _DetailLoadState.loading
              : snapshot.hasError
              ? _DetailLoadState.error
              : _DetailLoadState.ready,
          failureMessage: _detailLoadFailureMessage(snapshot.error),
          isStartingPlayback: _isStartingPlayback || _isResolvingPlayback,
          isFavorite: _isFavorite,
          isUpdatingFavorite: _isUpdatingFavorite,
          isPlayed: _playedOverride ?? detail?.isPlayed ?? _activeItem.isPlayed,
          isUpdatingPlayed: _isUpdatingPlayed,
          onSetPlayed: detail == null ? null : _setPlayed,
          isResumeHidden: _resumeHidden,
          isUpdatingResume: _isUpdatingResume,
          onHideFromResume: detail == null
              ? null
              : () => _hideFromResume(detail),
          onRetry: _reload,
          hierarchy: _hierarchy,
          onRetryHierarchy: _retryHierarchy,
          similarItems: _similarItems,
          ancestors: _ancestors,
          localExtras: _localExtras,
          onRetryLocalExtras: _reloadLocalExtras,
          onToggleFavorite: _toggleFavorite,
          offlineDownload: _offlineDownload,
          isUpdatingOfflineDownload: _isUpdatingOfflineDownload,
          onOfflineDownload:
              detail == null ||
                  !detail.isPlayable ||
                  !OfflineDownloads.isSupported ||
                  detail.canDownload == false
              ? null
              : () => _toggleOfflineDownload(detail),
          isPreparingOfflineDownloadPlan: _isPreparingOfflineDownloadPlan,
          onDownloadSeason:
              detail == null ||
                  (!detail.isSeries && !detail.isSeason) ||
                  !OfflineDownloads.isSupported ||
                  detail.canDownload == false
              ? null
              : (episodes) => _prepareOfflineDownloadPlan(episodes),
          continueWatchingEpisodes: _seriesContinueEpisodes,
          onRetryContinueWatching: _retryContinueWatching,
          useCupertinoInlineEpisodes: useCupertinoInlineEpisodes,
          onLoadSeasonEpisodes: (season) =>
              _repository.playableEpisodesFor(_server, season),
          onLoadEpisodeDetail: (episode) => _repository.detail(
            _server,
            episode.id,
            versionPreference: widget.preferences.playbackVersionPreference,
          ),
          onSetCupertinoItemFavorite: _setCupertinoItemFavorite,
          onSetCupertinoItemPlayed: _setCupertinoItemPlayed,
          onBatchSetCupertinoPlayed: _batchSetCupertinoPlayed,
          playerEngine: widget.preferences.playerEngine,
          onSelectPlayerEngine: _selectPlayerEngine,
          onSwitchRoute:
              widget.sessionController == null ? null : _switchServerRoute,
          onCupertinoPlaybackDetailChanged: (playbackDetail) {
            _updateState(() {
              _selectedMediaSourceId = null;
              _selectedAudioStreamIndex = null;
              _selectedSubtitleStreamIndex = null;
              _selectedSecondarySubtitleStreamIndex = null;
              _subtitleSelectionDisabled = false;
              _audioSelectionOverridden = false;
              _subtitleSelectionOverridden = false;
              _subtitleSelectionUsesServerDefault = false;
              _secondarySubtitleSelectionOverridden = false;
            });
            _startOtherSourceSearch(playbackDetail);
          },
          onPlayCupertinoDetail: (playbackDetail, fromBeginning) =>
              _play(playbackDetail, fromBeginning: fromBeginning),
          onPlay: detail == null || !_canStartDetailPlayback(detail)
              ? null
              : (fromBeginning) => _play(detail, fromBeginning: fromBeginning),
          onExternalPlay: detail == null || !detail.isPlayable
              ? null
              : () => _openExternalPlayer(detail),
          onSearchOtherSources: detail == null || !detail.isPlayable
              ? null
              : () => _searchOtherSources(detail),
          onOpenCupertinoSources: detail == null ? null : _openCupertinoSources,
          otherSourceSearchResult: _otherSourceSearchResult,
          otherSourceSearchFailed: _otherSourceSearchError != null,
          otherSourceSearchInProgress:
              _otherSourceSearchKey != null &&
              _otherSourceSearchError == null &&
              _otherSourceSearchResult?.isComplete != true,
          onSelectOtherSource: _openOtherSource,
          onCast:
              detail == null ||
                  !detail.isPlayable ||
                  kIsWeb ||
                  (defaultTargetPlatform != TargetPlatform.android &&
                      defaultTargetPlatform != TargetPlatform.windows &&
                      defaultTargetPlatform != TargetPlatform.linux)
              ? null
              : () => _castToDevice(detail),
          selectedMediaSourceId: _selectedMediaSourceId,
          selectedAudioStreamIndex: _selectedAudioStreamIndex,
          selectedSubtitleStreamIndex: _selectedSubtitleStreamIndex,
          selectedSecondarySubtitleStreamIndex:
              _selectedSecondarySubtitleStreamIndex,
          subtitleSelectionDisabled: _subtitleSelectionDisabled,
          onSelectVersion: detail == null ? null : _selectVersion,
          onSelectAudioTrack: _selectAudioTrack,
          onSelectSubtitleTrack: _selectSubtitleTrack,
          onUseServerDefaultSubtitle: _useServerDefaultSubtitle,
          onDisableSubtitle: _disableSubtitle,
          onSelectSecondarySubtitleTrack: _selectSecondarySubtitleTrack,
          onEpisode: detail == null || detail.isSeries || detail.isSeason
              ? null
              : (episode) => _playEpisode(detail, episode),
          onContinueEpisode: detail == null
              ? null
              : (episode, playbackQueue) async =>
                    _openChild(episode, playbackQueue: playbackQueue),
          episodeQueue: detail == null || detail.type != 'Episode'
              ? const []
              : _playbackQueueFor(detail, detail),
          onEpisodeJump: detail == null || detail.type != 'Episode'
              ? null
              : (episodes, current) =>
                    _showEpisodeJump(episodes, current: current),
          onEpisodeNavigate: detail == null || !detail.isPlayable
              ? null
              : (episode, episodes) =>
                    _selectEpisodeInPlace(episode, playbackQueue: episodes),
          onOpenChild: detail == null ? null : _openChild,
          onOpenPerson: detail == null ? null : _openPerson,
        );
      },
    ),
  );

  bool _canStartDetailPlayback(MediaDetail detail) =>
      !detail.isBoxSet &&
      (detail.isSeries || detail.isSeason || detail.playableItem != null);

  void _showError(String message) {
    showCoveFeedback(
      context,
      context.l10n.text(message),
      severity: CoveFeedbackSeverity.error,
    );
  }
}
