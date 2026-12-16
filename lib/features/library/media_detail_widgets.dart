part of 'media_detail_page.dart';

enum _DetailLoadState { loading, error, ready }

enum _SeasonEpisodeLayout { list, grid }

enum _CupertinoDetailMenuAction {
  switchRoute,
  playerEngineMenu,
  engineAutomatic,
  engineMpv,
  engineMdk,
  engineExo,
  restart,
  refresh,
  externalPlayer,
  cast,
  download,
  hideFromResume,
  audio,
  subtitle,
  secondarySubtitle,
  openSelectedEpisode,
}

const _materialLandscapeDetailMinWidth = 720.0;

bool _isAndroidMaterialDetail(BuildContext context) =>
    !kIsWeb &&
    defaultTargetPlatform == TargetPlatform.android &&
    !DeviceLayout.isTv(context) &&
    CoveDesignSystemScope.of(context) == CoveInterfaceStyle.material3;

bool _isMaterialLandscapeDetailLayout(BuildContext context) {
  if (CoveDesignSystemScope.of(context) != CoveInterfaceStyle.material3 ||
      DeviceLayout.isTv(context)) {
    return false;
  }
  final size = MediaQuery.sizeOf(context);
  // 720 logical px leaves room for a readable summary beside the 320 px action panel.
  return MediaQuery.orientationOf(context) == Orientation.landscape &&
      size.width >= _materialLandscapeDetailMinWidth;
}

class _DetailContent extends StatefulWidget {
  const _DetailContent({
    required this.server,
    required this.initialItem,
    required this.detail,
    required this.contextDetail,
    required this.showDetailArtwork,
    required this.state,
    required this.failureMessage,
    required this.isStartingPlayback,
    required this.isFavorite,
    required this.isUpdatingFavorite,
    required this.isPlayed,
    required this.isUpdatingPlayed,
    required this.onSetPlayed,
    required this.isResumeHidden,
    required this.isUpdatingResume,
    required this.onHideFromResume,
    required this.onRetry,
    required this.hierarchy,
    required this.onRetryHierarchy,
    required this.similarItems,
    required this.ancestors,
    required this.localExtras,
    required this.onRetryLocalExtras,
    required this.onToggleFavorite,
    required this.offlineDownload,
    required this.isUpdatingOfflineDownload,
    required this.onOfflineDownload,
    required this.isPreparingOfflineDownloadPlan,
    required this.onDownloadSeason,
    required this.continueWatchingEpisodes,
    required this.onRetryContinueWatching,
    required this.useCupertinoInlineEpisodes,
    required this.onLoadSeasonEpisodes,
    required this.onLoadEpisodeDetail,
    required this.onSetCupertinoItemFavorite,
    required this.onSetCupertinoItemPlayed,
    required this.onBatchSetCupertinoPlayed,
    required this.playerEngine,
    required this.onSelectPlayerEngine,
    required this.onSwitchRoute,
    required this.onCupertinoPlaybackDetailChanged,
    required this.onPlayCupertinoDetail,
    required this.onPlay,
    required this.onExternalPlay,
    required this.onSearchOtherSources,
    required this.onOpenCupertinoSources,
    required this.otherSourceSearchResult,
    required this.otherSourceSearchFailed,
    required this.otherSourceSearchInProgress,
    required this.onSelectOtherSource,
    required this.onCast,
    required this.selectedMediaSourceId,
    required this.selectedAudioStreamIndex,
    required this.selectedSubtitleStreamIndex,
    required this.selectedSecondarySubtitleStreamIndex,
    required this.subtitleSelectionDisabled,
    required this.onSelectVersion,
    required this.onSelectAudioTrack,
    required this.onSelectSubtitleTrack,
    required this.onUseServerDefaultSubtitle,
    required this.onDisableSubtitle,
    required this.onSelectSecondarySubtitleTrack,
    required this.onEpisode,
    required this.onContinueEpisode,
    required this.episodeQueue,
    required this.onEpisodeJump,
    required this.onEpisodeNavigate,
    required this.onOpenChild,
    required this.onOpenPerson,
  });

  final Server server;
  final MediaItem initialItem;
  final MediaDetail? detail;
  final MediaDetail? contextDetail;
  final bool showDetailArtwork;
  final _DetailLoadState state;
  final String failureMessage;
  final bool isStartingPlayback;
  final bool isFavorite;
  final bool isUpdatingFavorite;
  final bool isPlayed;
  final bool isUpdatingPlayed;
  final Future<void> Function(bool played)? onSetPlayed;
  final bool isResumeHidden;
  final bool isUpdatingResume;
  final Future<void> Function()? onHideFromResume;
  final VoidCallback onRetry;
  final Future<MediaDetail>? hierarchy;
  final VoidCallback onRetryHierarchy;
  final MediaSwrController<List<MediaItem>>? similarItems;
  final Future<List<MediaItem>>? ancestors;
  final Future<List<MediaItem>>? localExtras;
  final VoidCallback onRetryLocalExtras;
  final Future<void> Function() onToggleFavorite;
  final OfflineDownload? offlineDownload;
  final bool isUpdatingOfflineDownload;
  final Future<void> Function()? onOfflineDownload;
  final bool isPreparingOfflineDownloadPlan;
  final Future<void> Function(List<MediaItem> episodes)? onDownloadSeason;
  final Future<List<MediaItem>>? continueWatchingEpisodes;
  final VoidCallback onRetryContinueWatching;
  final bool useCupertinoInlineEpisodes;
  final Future<List<MediaItem>> Function(MediaItem season) onLoadSeasonEpisodes;
  final Future<MediaDetail> Function(MediaItem episode) onLoadEpisodeDetail;
  final Future<bool> Function(MediaItem item, bool favorite)
  onSetCupertinoItemFavorite;
  final Future<bool> Function(MediaItem item, bool played)
  onSetCupertinoItemPlayed;
  final Future<({int succeeded, int failed, Set<String> failedIds})> Function(
    List<MediaItem> episodes,
    bool played, {
    required void Function(int completed, int total) onProgress,
  })
  onBatchSetCupertinoPlayed;
  final PlayerEnginePreference playerEngine;
  final Future<void> Function(PlayerEnginePreference engine)
  onSelectPlayerEngine;
  final Future<void> Function()? onSwitchRoute;
  final ValueChanged<MediaDetail> onCupertinoPlaybackDetailChanged;
  final Future<void> Function(MediaDetail detail, bool fromBeginning)
  onPlayCupertinoDetail;
  final ValueChanged<bool>? onPlay;
  final Future<void> Function()? onExternalPlay;
  final Future<void> Function()? onSearchOtherSources;
  final Future<void> Function(MediaDetail detail)? onOpenCupertinoSources;
  final OtherPlaybackSourceSearchResult? otherSourceSearchResult;
  final bool otherSourceSearchFailed;
  final bool otherSourceSearchInProgress;
  final Future<void> Function(_OtherPlaybackSourceSelection selection)
  onSelectOtherSource;
  final Future<void> Function()? onCast;
  final String? selectedMediaSourceId;
  final int? selectedAudioStreamIndex;
  final int? selectedSubtitleStreamIndex;
  final int? selectedSecondarySubtitleStreamIndex;
  final bool subtitleSelectionDisabled;
  final ValueChanged<PlaybackMediaSource>? onSelectVersion;
  final ValueChanged<PlaybackMediaStream?> onSelectAudioTrack;
  final ValueChanged<PlaybackMediaStream?> onSelectSubtitleTrack;
  final VoidCallback onUseServerDefaultSubtitle;
  final VoidCallback onDisableSubtitle;
  final ValueChanged<PlaybackMediaStream?> onSelectSecondarySubtitleTrack;
  final ValueChanged<MediaItem>? onEpisode;
  final _PlayEpisodeQueue? onContinueEpisode;
  final List<MediaItem> episodeQueue;
  final Future<void> Function(List<MediaItem> episodes, MediaItem? current)?
  onEpisodeJump;
  final void Function(MediaItem episode, List<MediaItem> episodes)?
  onEpisodeNavigate;
  final _OpenMediaChild? onOpenChild;
  final ValueChanged<MediaPerson>? onOpenPerson;

  @override
  State<_DetailContent> createState() => _DetailContentState();
}

class _DetailContentState extends State<_DetailContent> {
  var _seasonEpisodeLayout = _SeasonEpisodeLayout.list;
  var _cupertinoEpisodeGroupIndex = 0;
  String? _cupertinoEpisodeGroupScopeId;
  String? _cupertinoDetailId;
  String? _cupertinoSelectedSeasonId;
  String? _cupertinoPreferredEpisodeId;
  Future<List<MediaItem>>? _cupertinoSeasonEpisodes;
  final Map<String, Future<List<MediaItem>>> _cupertinoSeasonEpisodeRequests =
      {};
  MediaItem? _cupertinoSelectedEpisode;
  MediaDetail? _cupertinoSelectedEpisodeDetail;
  var _cupertinoEpisodeDetailLoading = false;
  var _cupertinoEpisodeDetailFailed = false;
  var _cupertinoEpisodeSelectionScheduled = false;
  var _cupertinoEpisodeRequestGeneration = 0;
  var _cupertinoContextGeneration = 0;
  final Map<String, bool> _cupertinoFavoriteOverrides = {};
  final Map<String, bool> _cupertinoPlayedOverrides = {};
  final ValueNotifier<int> _cupertinoPlayedRevision = ValueNotifier<int>(0);
  String? _cupertinoUpdatingFavoriteItemId;
  String? _cupertinoUpdatingPlayedItemId;
  final _cupertinoScrollController = CupertinoDetailScrollController();
  var _showCupertinoNavigationTitle = false;
  Color? _artworkSurfaceColor;
  Color? _cinemaSurfaceColor;
  String? _artworkColorKey;
  bool _artworkColorRequested = false;
  ImageProvider? _cupertinoArtworkImage;
  bool _cupertinoHeroHasImage = false;
  int _cupertinoArtworkGeneration = 0;

  @override
  void initState() {
    super.initState();
    _cupertinoScrollController.addListener(_handleCupertinoScroll);
    _synchronizeCupertinoEpisodeBrowser();
  }

  @override
  void didUpdateWidget(_DetailContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    _synchronizeCupertinoEpisodeBrowser();
  }

  @override
  void dispose() {
    _cupertinoPlayedRevision.dispose();
    _cupertinoScrollController
      ..removeListener(_handleCupertinoScroll)
      ..dispose();
    super.dispose();
  }

  void _synchronizeCupertinoEpisodeBrowser() {
    if (!widget.useCupertinoInlineEpisodes) return;
    final resolvedDetail = widget.detail;
    final resolvedContext = widget.contextDetail ?? resolvedDetail;
    final contextKey = resolvedContext == null
        ? null
        : [
            widget.server.id,
            widget.server.url,
            widget.server.userId,
            widget.server.token.hashCode,
            resolvedContext.type,
            resolvedContext.id,
            resolvedDetail?.type,
            resolvedDetail?.id,
          ].join('\u0000');
    if (_cupertinoDetailId != contextKey) {
      _cupertinoDetailId = contextKey;
      _cupertinoPreferredEpisodeId = resolvedDetail?.type == 'Episode'
          ? resolvedDetail!.id
          : null;
      _cupertinoSelectedSeasonId = null;
      _cupertinoSeasonEpisodes = null;
      _cupertinoSeasonEpisodeRequests.clear();
      _cupertinoSelectedEpisode = null;
      _cupertinoSelectedEpisodeDetail = null;
      _cupertinoEpisodeDetailLoading = false;
      _cupertinoEpisodeDetailFailed = false;
      _cupertinoEpisodeSelectionScheduled = false;
      _cupertinoEpisodeGroupIndex = 0;
      _cupertinoEpisodeGroupScopeId = null;
      _cupertinoFavoriteOverrides.clear();
      _cupertinoPlayedOverrides.clear();
      _cupertinoPlayedRevision.value++;
      _cupertinoUpdatingFavoriteItemId = null;
      _cupertinoUpdatingPlayedItemId = null;
      _cupertinoEpisodeRequestGeneration++;
      _cupertinoContextGeneration++;
    }
    if (resolvedDetail == null || resolvedContext == null) return;
    if (!resolvedContext.isSeries && !resolvedContext.isSeason) return;
    if (resolvedContext.seasons.isNotEmpty) {
      final selectedSeasonExists = resolvedContext.seasons.any(
        (season) => season.id == _cupertinoSelectedSeasonId,
      );
      if (!selectedSeasonExists) {
        final currentSeasonId = resolvedDetail.type == 'Episode'
            ? resolvedDetail.seasonId
            : null;
        _setCupertinoSeason(
          resolvedContext.seasons
                  .where((season) => season.id == currentSeasonId)
                  .firstOrNull ??
              _preferredCupertinoSeason(resolvedContext.seasons),
          rebuild: false,
        );
      }
      return;
    }
    _cupertinoSelectedSeasonId = null;
    _cupertinoSeasonEpisodes = null;
  }

  MediaItem _preferredCupertinoSeason(List<MediaItem> seasons) =>
      seasons.where((season) => season.indexNumber == 1).firstOrNull ??
      seasons.where((season) => (season.indexNumber ?? 0) > 0).firstOrNull ??
      seasons.first;

  void _setCupertinoSeason(
    MediaItem season, {
    required bool rebuild,
    bool refresh = false,
  }) {
    if (refresh) _cupertinoSeasonEpisodeRequests.remove(season.id);
    final request = _cupertinoSeasonEpisodeRequests.putIfAbsent(
      season.id,
      () => widget.onLoadSeasonEpisodes(season),
    );
    void update() {
      _cupertinoSelectedSeasonId = season.id;
      _cupertinoSeasonEpisodes = request;
      _cupertinoSelectedEpisode = null;
      _cupertinoSelectedEpisodeDetail = null;
      _cupertinoEpisodeDetailLoading = false;
      _cupertinoEpisodeDetailFailed = false;
      _cupertinoEpisodeSelectionScheduled = false;
      _cupertinoEpisodeGroupIndex = 0;
      _cupertinoEpisodeGroupScopeId = null;
      _cupertinoEpisodeRequestGeneration++;
    }

    if (rebuild) {
      setState(update);
    } else {
      update();
    }
  }

  void _ensureCupertinoEpisodeSelection(List<MediaItem> episodes) {
    if (episodes.isEmpty ||
        episodes.any((item) => item.id == _cupertinoSelectedEpisode?.id) ||
        _cupertinoEpisodeSelectionScheduled) {
      return;
    }
    final preferred =
        episodes
            .where((item) => item.id == _cupertinoPreferredEpisodeId)
            .firstOrNull ??
        MediaDetail.lastWatchedEpisodeFor(episodes) ??
        episodes.first;
    final generation = _cupertinoEpisodeRequestGeneration;
    _cupertinoEpisodeSelectionScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (generation != _cupertinoEpisodeRequestGeneration) return;
      _cupertinoEpisodeSelectionScheduled = false;
      if (!mounted ||
          !widget.useCupertinoInlineEpisodes ||
          episodes.every((item) => item.id != preferred.id)) {
        return;
      }
      _selectCupertinoEpisode(preferred);
    });
  }

  void _selectCupertinoEpisode(MediaItem episode) {
    if (_cupertinoSelectedEpisode?.id == episode.id &&
        _cupertinoSelectedEpisodeDetail != null) {
      return;
    }
    final generation = ++_cupertinoEpisodeRequestGeneration;
    _cupertinoPreferredEpisodeId = episode.id;
    setState(() {
      _cupertinoSelectedEpisode = episode;
      _cupertinoSelectedEpisodeDetail = null;
      _cupertinoEpisodeDetailLoading = true;
      _cupertinoEpisodeDetailFailed = false;
    });
    unawaited(_loadCupertinoEpisodeDetail(episode, generation));
  }

  Future<void> _loadCupertinoEpisodeDetail(
    MediaItem episode,
    int generation,
  ) async {
    try {
      final resolved = await widget.onLoadEpisodeDetail(episode);
      if (!mounted ||
          !widget.useCupertinoInlineEpisodes ||
          generation != _cupertinoEpisodeRequestGeneration ||
          _cupertinoSelectedEpisode?.id != episode.id) {
        return;
      }
      setState(() {
        _cupertinoSelectedEpisodeDetail = resolved;
        _cupertinoEpisodeDetailLoading = false;
        _cupertinoEpisodeDetailFailed = false;
      });
      widget.onCupertinoPlaybackDetailChanged(resolved);
    } on Object {
      if (!mounted ||
          !widget.useCupertinoInlineEpisodes ||
          generation != _cupertinoEpisodeRequestGeneration) {
        return;
      }
      setState(() {
        _cupertinoEpisodeDetailLoading = false;
        _cupertinoEpisodeDetailFailed = true;
      });
    }
  }

  Future<void> _setCupertinoFavorite(MediaItem item, bool favorite) async {
    if (_cupertinoUpdatingFavoriteItemId != null) return;
    final contextGeneration = _cupertinoContextGeneration;
    final hadOverride = _cupertinoFavoriteOverrides.containsKey(item.id);
    final previous = _cupertinoFavoriteOverrides[item.id];
    setState(() {
      _cupertinoUpdatingFavoriteItemId = item.id;
      _cupertinoFavoriteOverrides[item.id] = favorite;
    });
    final succeeded = await widget.onSetCupertinoItemFavorite(item, favorite);
    if (!mounted || contextGeneration != _cupertinoContextGeneration) return;
    setState(() {
      _cupertinoUpdatingFavoriteItemId = null;
      if (!succeeded) {
        if (hadOverride) {
          _cupertinoFavoriteOverrides[item.id] = previous!;
        } else {
          _cupertinoFavoriteOverrides.remove(item.id);
        }
      }
    });
  }

  Future<void> _setCupertinoPlayed(MediaItem item, bool played) async {
    if (_cupertinoUpdatingPlayedItemId != null) return;
    final contextGeneration = _cupertinoContextGeneration;
    final hadOverride = _cupertinoPlayedOverrides.containsKey(item.id);
    final previous = _cupertinoPlayedOverrides[item.id];
    setState(() {
      _cupertinoUpdatingPlayedItemId = item.id;
      _cupertinoPlayedOverrides[item.id] = played;
      _cupertinoPlayedRevision.value++;
    });
    final succeeded = await widget.onSetCupertinoItemPlayed(item, played);
    if (!mounted || contextGeneration != _cupertinoContextGeneration) return;
    setState(() {
      _cupertinoUpdatingPlayedItemId = null;
      if (!succeeded) {
        if (hadOverride) {
          _cupertinoPlayedOverrides[item.id] = previous!;
        } else {
          _cupertinoPlayedOverrides.remove(item.id);
        }
        _cupertinoPlayedRevision.value++;
      }
    });
  }

  void _handleCupertinoScroll() {
    final showTitle =
        _cupertinoScrollController.titleProgress >= .5;
    if (showTitle == _showCupertinoNavigationTitle) return;
    setState(() => _showCupertinoNavigationTitle = showTitle);
  }

  Future<void> _resolveArtworkSurfaceColor(
    String key,
    ImageProvider provider,
    Color baseColor,
  ) async {
    if (_artworkColorKey != key || _artworkColorRequested) return;
    _artworkColorRequested = true;
    try {
      final seedColor = await artworkAverageColor(provider);
      if (!mounted) return;
      final scheme = ColorScheme.fromSeed(
        seedColor: seedColor,
        brightness: Theme.of(context).brightness,
        dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      );
      if (!mounted || _artworkColorKey != key) return;
      setState(() {
        _artworkSurfaceColor = Color.lerp(
          baseColor,
          scheme.surfaceContainer,
          .6,
        );
      });
      CoveCupertinoGeneralScope.updateArtwork(
        context,
        provider,
        _artworkSurfaceColor!,
      );
    } on Object {
      // 图片无法取色时沿用当前页面背景。
    }
  }

  Future<void> _resolveWindowsAmbientColor(
    String key,
    ImageProvider provider,
  ) async {
    if (_artworkColorKey != key || _artworkColorRequested) return;
    _artworkColorRequested = true;
    try {
      final seedColor = await artworkAverageColor(provider);
      if (!mounted || _artworkColorKey != key) return;
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final hsl = HSLColor.fromColor(seedColor);
      final ambient = hsl
          .withSaturation(hsl.saturation.clamp(0.16, 0.38))
          .withLightness(
            isDark
                ? hsl.lightness.clamp(0.26, 0.38)
                : hsl.lightness.clamp(0.55, 0.72),
          )
          .toColor();
      setState(() => _cinemaSurfaceColor = ambient);
    } on Object {
      // Keep clean default surface if artwork sampling fails.
    }
  }

  static Color _cinemaBackdropFromSeed(Color seed) {
    final hsl = HSLColor.fromColor(seed);
    final saturation = hsl.saturation < 0.08
        ? hsl.saturation
        : (hsl.saturation * 0.88).clamp(0.24, 0.50);
    final lightness = hsl.lightness.clamp(0.14, 0.20);
    return hsl.withSaturation(saturation).withLightness(lightness).toColor();
  }

  void _acceptCupertinoArtwork(
    String key,
    ImageProvider provider, {
    required CupertinoBackgroundStyle backgroundStyle,
    required Color baseColor,
    required Brightness brightness,
  }) {
    if (!mounted || _artworkColorKey != key) return;
    if (_cupertinoArtworkImage != provider || !_cupertinoHeroHasImage) {
      setState(() {
        _cupertinoArtworkImage = provider;
        _cupertinoHeroHasImage = true;
        _artworkSurfaceColor = null;
        _cinemaSurfaceColor = null;
        _artworkColorRequested = false;
        _cupertinoArtworkGeneration++;
      });
    }
    // Artwork preference uses the image itself; default & dynamicColor extract
    // a rich poster tone for cinema immersion or page background.
    if (backgroundStyle == CupertinoBackgroundStyle.artwork ||
        _artworkColorRequested) {
      return;
    }
    _artworkColorRequested = true;
    final generation = _cupertinoArtworkGeneration;
    unawaited(() async {
      try {
        final seed = await artworkAverageColor(provider);
        final scheme = ColorScheme.fromSeed(
          seedColor: seed,
          brightness: brightness,
          dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
        );
        final cinemaColor = _cinemaBackdropFromSeed(seed);
        if (!mounted ||
            _artworkColorKey != key ||
            _cupertinoArtworkGeneration != generation ||
            _cupertinoArtworkImage != provider) {
          return;
        }
        setState(() {
          _cinemaSurfaceColor = cinemaColor;
          _artworkSurfaceColor = Color.lerp(
            baseColor,
            scheme.surfaceContainer,
            .6,
          );
        });
      } on Object {
        // Keep the theme background if this particular image cannot be sampled.
      }
    }());
  }

  void _clearCupertinoArtwork(String key) {
    if (!mounted || _artworkColorKey != key) return;
    if (_cupertinoArtworkImage == null && !_cupertinoHeroHasImage) return;
    setState(() {
      _cupertinoArtworkImage = null;
      _cupertinoHeroHasImage = false;
      _artworkSurfaceColor = null;
      _cinemaSurfaceColor = null;
      _artworkColorRequested = false;
      _cupertinoArtworkGeneration++;
    });
  }

  Server get server => widget.server;
  MediaDetail? get detail => widget.detail;
  MediaDetail? get contextDetail => widget.contextDetail;
  _DetailLoadState get state => widget.state;
  bool get isStartingPlayback => widget.isStartingPlayback;
  bool get isFavorite => widget.isFavorite;
  bool get isUpdatingFavorite => widget.isUpdatingFavorite;
  bool get isPlayed => widget.isPlayed;
  bool get isUpdatingPlayed => widget.isUpdatingPlayed;
  Future<void> Function(bool played)? get onSetPlayed => widget.onSetPlayed;
  bool get isResumeHidden => widget.isResumeHidden;
  bool get isUpdatingResume => widget.isUpdatingResume;
  Future<void> Function()? get onHideFromResume => widget.onHideFromResume;
  VoidCallback get onRetry => widget.onRetry;
  Future<MediaDetail>? get hierarchy => widget.hierarchy;
  VoidCallback get onRetryHierarchy => widget.onRetryHierarchy;
  MediaSwrController<List<MediaItem>>? get similarItems => widget.similarItems;
  Future<List<MediaItem>>? get ancestors => widget.ancestors;
  Future<List<MediaItem>>? get localExtras => widget.localExtras;
  VoidCallback get onRetryLocalExtras => widget.onRetryLocalExtras;
  Future<void> Function() get onToggleFavorite => widget.onToggleFavorite;
  OfflineDownload? get offlineDownload => widget.offlineDownload;
  bool get isUpdatingOfflineDownload => widget.isUpdatingOfflineDownload;
  Future<void> Function()? get onOfflineDownload => widget.onOfflineDownload;
  bool get isPreparingOfflineDownloadPlan =>
      widget.isPreparingOfflineDownloadPlan;
  Future<void> Function(List<MediaItem> episodes)? get onDownloadSeason =>
      widget.onDownloadSeason;
  Future<List<MediaItem>>? get continueWatchingEpisodes =>
      widget.continueWatchingEpisodes;
  VoidCallback get onRetryContinueWatching => widget.onRetryContinueWatching;
  Future<void> Function(MediaDetail detail, bool fromBeginning)
  get onPlayCupertinoDetail => widget.onPlayCupertinoDetail;
  ValueChanged<bool>? get onPlay => widget.onPlay;
  Future<void> Function()? get onExternalPlay => widget.onExternalPlay;
  Future<void> Function()? get onSearchOtherSources =>
      widget.onSearchOtherSources;
  Future<void> Function(MediaDetail detail)? get onOpenCupertinoSources =>
      widget.onOpenCupertinoSources;
  OtherPlaybackSourceSearchResult? get otherSourceSearchResult =>
      widget.otherSourceSearchResult;
  bool get otherSourceSearchFailed => widget.otherSourceSearchFailed;
  bool get otherSourceSearchInProgress => widget.otherSourceSearchInProgress;
  Future<void> Function(_OtherPlaybackSourceSelection selection)
  get onSelectOtherSource => widget.onSelectOtherSource;
  Future<void> Function()? get onCast => widget.onCast;
  String? get selectedMediaSourceId => widget.selectedMediaSourceId;
  int? get selectedAudioStreamIndex => widget.selectedAudioStreamIndex;
  int? get selectedSubtitleStreamIndex => widget.selectedSubtitleStreamIndex;
  int? get selectedSecondarySubtitleStreamIndex =>
      widget.selectedSecondarySubtitleStreamIndex;
  bool get subtitleSelectionDisabled => widget.subtitleSelectionDisabled;
  ValueChanged<PlaybackMediaSource>? get onSelectVersion =>
      widget.onSelectVersion;
  ValueChanged<PlaybackMediaStream?> get onSelectAudioTrack =>
      widget.onSelectAudioTrack;
  ValueChanged<PlaybackMediaStream?> get onSelectSubtitleTrack =>
      widget.onSelectSubtitleTrack;
  VoidCallback get onUseServerDefaultSubtitle =>
      widget.onUseServerDefaultSubtitle;
  VoidCallback get onDisableSubtitle => widget.onDisableSubtitle;
  ValueChanged<PlaybackMediaStream?> get onSelectSecondarySubtitleTrack =>
      widget.onSelectSecondarySubtitleTrack;
  ValueChanged<MediaItem>? get onEpisode => widget.onEpisode;
  _PlayEpisodeQueue? get onContinueEpisode => widget.onContinueEpisode;
  List<MediaItem> get episodeQueue => widget.episodeQueue;
  Future<void> Function(List<MediaItem> episodes, MediaItem? current)?
  get onEpisodeJump => widget.onEpisodeJump;
  void Function(MediaItem episode, List<MediaItem> episodes)?
  get onEpisodeNavigate => widget.onEpisodeNavigate;
  _OpenMediaChild? get onOpenChild => widget.onOpenChild;
  ValueChanged<MediaPerson>? get onOpenPerson => widget.onOpenPerson;

  void _toggleSeasonEpisodeLayout() {
    setState(() {
      _seasonEpisodeLayout = _seasonEpisodeLayout == _SeasonEpisodeLayout.grid
          ? _SeasonEpisodeLayout.list
          : _SeasonEpisodeLayout.grid;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fluentWindows = isWindowsDesktop;
    final resolvedDetail = detail;
    final downloadAction =
        resolvedDetail == null || resolvedDetail.canDownload == false
        ? null
        : onOfflineDownload ??
              (resolvedDetail.isSeason &&
                      onDownloadSeason != null &&
                      resolvedDetail.playableChildren.isNotEmpty
                  ? () => onDownloadSeason!(resolvedDetail.playableChildren)
                  : null);
    final hasSeasonEpisodeBrowser =
        resolvedDetail != null &&
        onOpenChild != null &&
        (((widget.useCupertinoInlineEpisodes || fluentWindows) &&
                resolvedDetail.isSeries &&
                resolvedDetail.seasons.isNotEmpty) ||
            (resolvedDetail.children.isNotEmpty &&
                (resolvedDetail.isSeason ||
                    (resolvedDetail.isSeries &&
                        resolvedDetail.seasons.isEmpty))));
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final materialLandscapeLayout = _isMaterialLandscapeDetailLayout(context);
    final materialLandscapeHeroHeight =
        (MediaQuery.sizeOf(context).height * .55)
            .clamp(220.0, 280.0)
            .toDouble();
    final materialColorKey = resolvedDetail == null
        ? null
        : '${server.id}:${resolvedDetail.id}:${resolvedDetail.backdropImageTag}:${resolvedDetail.parentBackdropImageTag}:${resolvedDetail.primaryImageTag}';
    // Cupertino 使用所展示的分集取色，不能先用 Material 的键清除其结果。
    if ((fluentWindows ||
            CoveDesignSystemScope.of(context) !=
                CoveInterfaceStyle.cupertino) &&
        _artworkColorKey != materialColorKey) {
      _artworkColorKey = materialColorKey;
      _artworkColorRequested = false;
      _artworkSurfaceColor = null;
      _cinemaSurfaceColor = null;
    }
    final androidMaterialDetail = _isAndroidMaterialDetail(context);
    final backgroundColor = androidMaterialDetail
        ? theme.colorScheme.surface
        : _artworkSurfaceColor ?? theme.colorScheme.surface;
    final detailBody = Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: DeviceLayout.isTv(context) ? 1360 : double.infinity,
          minHeight: 280,
        ),
        child: switch (state) {
          _DetailLoadState.loading => const _DetailLoadingBody(),
          _DetailLoadState.error => _DetailFailure(
            message: widget.failureMessage,
            onRetry: onRetry,
          ),
          _DetailLoadState.ready => _DetailBody(
            server: server,
            detail: detail!,
            isStartingPlayback: isStartingPlayback,
            isResumeHidden: isResumeHidden,
            hierarchy: hierarchy,
            onRetryHierarchy: onRetryHierarchy,
            similarItems: similarItems,
            ancestors: ancestors,
            localExtras: localExtras,
            onRetryLocalExtras: onRetryLocalExtras,
            continueWatchingEpisodes: continueWatchingEpisodes,
            onRetryContinueWatching: onRetryContinueWatching,
            onPlay: onPlay,
            onExternalPlay: onExternalPlay,
            onSearchOtherSources: onSearchOtherSources,
            onCast: onCast,
            selectedMediaSourceId: selectedMediaSourceId,
            selectedAudioStreamIndex: selectedAudioStreamIndex,
            selectedSubtitleStreamIndex: selectedSubtitleStreamIndex,
            selectedSecondarySubtitleStreamIndex:
                selectedSecondarySubtitleStreamIndex,
            subtitleSelectionDisabled: subtitleSelectionDisabled,
            onSelectVersion: onSelectVersion,
            onSelectAudioTrack: onSelectAudioTrack,
            onSelectSubtitleTrack: onSelectSubtitleTrack,
            onUseServerDefaultSubtitle: onUseServerDefaultSubtitle,
            onDisableSubtitle: onDisableSubtitle,
            onSelectSecondarySubtitleTrack: onSelectSecondarySubtitleTrack,
            onEpisode: onEpisode,
            onContinueEpisode: onContinueEpisode,
            onBatchSetPlayed: widget.onBatchSetCupertinoPlayed,
            episodeQueue: episodeQueue,
            episodeSeasons:
                CoveDesignSystemScope.of(context) ==
                    CoveInterfaceStyle.material3
                ? contextDetail?.seasons ?? const []
                : const [],
            onLoadSeasonEpisodes: widget.onLoadSeasonEpisodes,
            onEpisodeJump: onEpisodeJump,
            onEpisodeNavigate: onEpisodeNavigate,
            onOpenChild: onOpenChild,
            onOpenPerson: onOpenPerson,
            seasonEpisodeLayout: _seasonEpisodeLayout,
            theme: theme,
            showSummary: !fluentWindows,
            showPlaybackActions: !fluentWindows,
            showPlaybackConfiguration: !fluentWindows,
            showOverview: !fluentWindows,
          ),
        },
      ),
    );
    final heroActions = resolvedDetail == null
        ? null
        : _DetailHeroActions(
            isFavorite: isFavorite,
            isUpdatingFavorite: isUpdatingFavorite,
            onToggleFavorite: onToggleFavorite,
            isPlayed: isPlayed,
            isUpdatingPlayed: isUpdatingPlayed,
            onSetPlayed: onSetPlayed,
            offlineDownload: offlineDownload,
            isUpdatingOfflineDownload: isUpdatingOfflineDownload,
            onOfflineDownload: downloadAction,
            isBatchDownload:
                resolvedDetail.isSeason &&
                onOfflineDownload == null &&
                downloadAction != null,
            isPreparingDownloadPlan: isPreparingOfflineDownloadPlan,
            hasResume:
                !isResumeHidden &&
                (resolvedDetail.hasResume ||
                    resolvedDetail.playableItem?.hasResume == true ||
                    resolvedDetail.lastWatchedEpisode?.hasResume == true),
            isResumeHidden: isResumeHidden,
            isUpdatingResume: isUpdatingResume,
            onPlayFromBeginning: onPlay == null ? null : () => onPlay!(true),
            onHideFromResume: onHideFromResume,
          );
    if (isWindowsDesktop) {
      return _buildFluentWindowsDetail(
        context,
        resolvedDetail: resolvedDetail,
        detailBody: detailBody,
        heroActions: heroActions,
        hasSeasonEpisodeBrowser: hasSeasonEpisodeBrowser,
        backgroundColor: CoveWindowsFluentTokens.pageBackground(
          theme.brightness,
        ),
        ambientColorKey: materialColorKey,
      );
    }
    if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
      return _buildCupertinoDetail(
        context,
        resolvedDetail: resolvedDetail,
        contextDetail: contextDetail,
        downloadAction: downloadAction,
        isBatchDownload:
            resolvedDetail?.isSeason == true &&
            onOfflineDownload == null &&
            downloadAction != null,
      );
    }
    final seriesTitle = resolvedDetail?.seriesName?.trim();
    final toolbarTitle =
        resolvedDetail?.type == 'Episode' && seriesTitle?.isNotEmpty == true
        ? seriesTitle
        : resolvedDetail?.name;
    return ColoredBox(
      color: backgroundColor,
      child: Stack(
        children: [
          CustomScrollView(
            slivers: [
              SliverLayoutBuilder(
                builder: (context, constraints) {
                  final expandedHeight = DeviceLayout.isTv(context)
                      ? 460.0
                      : materialLandscapeLayout
                      ? materialLandscapeHeroHeight
                      : DeviceLayout.isWideLayout(context)
                      ? 360.0
                      : 280.0;
                  final collapseOffset =
                      expandedHeight -
                      kToolbarHeight -
                      MediaQuery.paddingOf(context).top;
                  final toolbarCollapsed =
                      constraints.scrollOffset >= collapseOffset;
                  final artworkReady = _artworkSurfaceColor != null;
                  final darkArtworkToolbar = !toolbarCollapsed && artworkReady;
                  final toolbarForeground =
                      toolbarCollapsed || (androidMaterialDetail && !artworkReady)
                      ? theme.colorScheme.onSurface
                      : Colors.white;
                  final showToolbarTitle =
                      androidMaterialDetail &&
                      toolbarCollapsed &&
                      toolbarTitle != null;
                  return SliverAppBar(
                    pinned: true,
                    expandedHeight: expandedHeight,
                    stretch: true,
                    leading: const BackButton(),
                    backgroundColor: backgroundColor,
                    surfaceTintColor: Colors.transparent,
                    foregroundColor: toolbarForeground,
                    systemOverlayStyle: androidMaterialDetail
                        ? darkArtworkToolbar || theme.brightness == Brightness.dark
                              ? SystemUiOverlayStyle.light
                              : SystemUiOverlayStyle.dark
                        : null,
                    title: showToolbarTitle
                        ? Text(
                            toolbarTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          )
                        : null,
                    actions: heroActions == null ? const [] : [heroActions],
                    flexibleSpace: Stack(
                      fit: StackFit.expand,
                      children: [
                        FlexibleSpaceBar(
                          background: resolvedDetail == null
                              ? _DetailHeroPlaceholder(
                                  loading: state == _DetailLoadState.loading,
                                )
                              : _DetailHero(
                                  server: server,
                                  detail: resolvedDetail,
                                  showLogo: androidMaterialDetail,
                                  logoDetail:
                                      resolvedDetail.type == 'Episode' &&
                                          contextDetail?.isSeries == true &&
                                          contextDetail?.logoImageTag
                                                  ?.trim()
                                                  .isNotEmpty ==
                                              true
                                      ? contextDetail
                                      : resolvedDetail,
                                  backgroundColor: backgroundColor,
                                  artworkTint: androidMaterialDetail
                                      ? _artworkSurfaceColor
                                      : null,
                                  onImageReady: materialColorKey == null
                                      ? null
                                      : (provider) =>
                                            _resolveArtworkSurfaceColor(
                                              materialColorKey,
                                              provider,
                                              theme.colorScheme.surface,
                                            ),
                                ),
                        ),
                        if (androidMaterialDetail && !toolbarCollapsed)
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            child: CoveArtworkToolbarBackdrop(
                              artworkReady: artworkReady,
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  20,
                  20,
                  hasSeasonEpisodeBrowser ? 104 + bottomInset : 36,
                ),
                sliver: SliverToBoxAdapter(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: DeviceLayout.isTv(context)
                            ? 1360
                            : double.infinity,
                        minHeight: 280,
                      ),
                      child: detailBody,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (hasSeasonEpisodeBrowser)
            PositionedDirectional(
              end: 20,
              bottom: 20 + bottomInset,
              child: FloatingActionButton(
                key: const ValueKey('season-episode-layout-toggle'),
                heroTag: 'season-episode-layout-toggle-fab',
                tooltip: _seasonEpisodeLayoutTooltip(
                  context,
                  isGrid: _seasonEpisodeLayout == _SeasonEpisodeLayout.grid,
                ),
                onPressed: _toggleSeasonEpisodeLayout,
                backgroundColor: theme.colorScheme.primaryContainer,
                foregroundColor: theme.colorScheme.onPrimaryContainer,
                elevation: 3,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(
                  _seasonEpisodeLayout == _SeasonEpisodeLayout.grid
                      ? Icons.format_list_bulleted_rounded
                      : Icons.grid_view_rounded,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCupertinoDetail(
    BuildContext context, {
    required MediaDetail? resolvedDetail,
    required MediaDetail? contextDetail,
    required Future<void> Function()? downloadAction,
    required bool isBatchDownload,
  }) {
    final resolvedContext = contextDetail ?? resolvedDetail;
    final isSeriesStage =
        resolvedContext != null &&
        (resolvedContext.isSeries || resolvedContext.isSeason);
    final MediaDetail? stageDetail = isSeriesStage
        ? resolvedContext
        : resolvedDetail;
    final presentedDetail = resolvedDetail?.type == 'Episode'
        ? _cupertinoSelectedEpisodeDetail ?? resolvedDetail
        : resolvedDetail;
    final MediaItem? presentedItem = resolvedDetail?.type == 'Episode'
        ? _cupertinoSelectedEpisodeDetail ??
              _cupertinoSelectedEpisode ??
              resolvedDetail
        : presentedDetail;
    final phone = CoveCupertinoLayout.usesAndroidPhoneLayout(context);
    final MediaItem? heroIdentityItem =
        stageDetail ?? presentedItem ?? (phone ? widget.initialItem : null);
    final episodeSeriesTitle =
        heroIdentityItem?.type == 'Episode' &&
            heroIdentityItem?.seriesName?.trim().isNotEmpty == true
        ? heroIdentityItem!.seriesName!.trim()
        : null;

    final preferences = CoveCupertinoGeneralScope.maybeOf(context);
    final backgroundStyle =
        preferences?.cupertinoBackgroundStyle ??
        CupertinoBackgroundStyle.defaultColor;
    final useCinemaImmersion =
        backgroundStyle == CupertinoBackgroundStyle.defaultColor ||
        backgroundStyle == CupertinoBackgroundStyle.dynamicColor;
    final outerBaseColor = CoveCupertinoColors.baseBackground(context);
    final outerBrightness = Theme.of(context).brightness;
    final imageQuality = AppDisplayLayoutScope.imageQualityOf(context);
    final requests = heroIdentityItem == null
        ? const <MediaImageRequest>[]
        : _cupertinoDetailHeroRequests(server, heroIdentityItem, imageQuality);
    final colorKey = heroIdentityItem == null
        ? null
        : [
            server.id,
            server.url,
            server.userId,
            server.token.hashCode,
            heroIdentityItem.id,
            outerBrightness.name,
            backgroundStyle.name,
            ...requests.map((request) => request.cacheKey),
          ].join('\u0000');
    if (_artworkColorKey != colorKey) {
      _artworkColorKey = colorKey;
      _artworkColorRequested = false;
      _artworkSurfaceColor = null;
      _cinemaSurfaceColor = null;
      _cupertinoArtworkImage = null;
      _cupertinoHeroHasImage = false;
      _cupertinoArtworkGeneration++;
    }

    final targetCinemaColor = _cupertinoCinemaBackground(
      context,
      backgroundStyle,
    );
    final background = useCinemaImmersion
        ? targetCinemaColor
        : (backgroundStyle == CupertinoBackgroundStyle.dynamicColor
              ? _artworkSurfaceColor ?? outerBaseColor
              : outerBaseColor);

    final topInset = MediaQuery.paddingOf(context).top;
    final size = MediaQuery.sizeOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final portrait = size.height >= size.width;
    final artworkHeight = portrait
        ? (size.width * 1.18).clamp(340.0, 620.0).toDouble()
        : (size.height * .74).clamp(220.0, 460.0).toDouble();
    final heroHeight =
        (portrait
                ? (size.width * 1.18).clamp(360.0, 640.0)
                : (size.height * .74 + 120).clamp(310.0, 560.0))
            .toDouble() +
        (textScale - 1).clamp(0.0, 1.5) * 110;

    final heroInStatusBar =
        useCinemaImmersion ||
        (!_showCupertinoNavigationTitle && _cupertinoHeroHasImage);
    final lightStatusIcons =
        useCinemaImmersion ||
        heroInStatusBar ||
        background.computeLuminance() <= .35;

    final activePlaybackDetail =
        _cupertinoSelectedEpisodeDetail ??
        (resolvedDetail?.type == 'Episode' ? resolvedDetail : presentedDetail);
    final playbackSelectionPending =
        _cupertinoSelectedEpisode != null &&
        _cupertinoSelectedEpisodeDetail == null;
    final menuSource = playbackSelectionPending || activePlaybackDetail == null
        ? null
        : activePlaybackDetail.mediaVersions
                  .where((source) => source.id == selectedMediaSourceId)
                  .firstOrNull ??
              activePlaybackDetail.mediaVersions.firstOrNull;
    final detailMenuItems = _cupertinoDetailMenuItems(
      downloadAction: downloadAction,
      isBatchDownload: isBatchDownload,
      source: menuSource,
    );
    final canQuickSearchEpisodes =
        isSeriesStage ||
        (resolvedDetail?.type == 'Episode' && episodeQueue.length > 1);
    final canQuickSearchSources =
        !canQuickSearchEpisodes &&
        activePlaybackDetail != null &&
        activePlaybackDetail.isPlayable &&
        onOpenCupertinoSources != null;
    final hasSearchButton = canQuickSearchEpisodes || canQuickSearchSources;

    final outerTheme = Theme.of(context);
    final effectiveTheme = useCinemaImmersion
        ? outerTheme.copyWith(
            brightness: Brightness.dark,
            colorScheme: ColorScheme.fromSeed(
              seedColor: targetCinemaColor,
              brightness: Brightness.dark,
            ).copyWith(surface: targetCinemaColor),
          )
        : outerTheme;
    final effectiveCupertinoTheme = useCinemaImmersion
        ? cupertino.CupertinoTheme.of(
            context,
          ).copyWith(brightness: Brightness.dark)
        : cupertino.CupertinoTheme.of(context);

    final navDisplayTitle = episodeSeriesTitle ?? heroIdentityItem?.name ?? '';

    final pageContent = Builder(
      builder: (innerContext) => TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: background),
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
        builder: (innerContext, animatedBg, _) {
          final currentBg = animatedBg ?? background;
          return cupertino.CupertinoPageScaffold(
            backgroundColor: currentBg,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (useCinemaImmersion || preferences == null)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0, 0.52, 1],
                        colors: [
                          currentBg,
                          Color.lerp(currentBg, const Color(0xFF0E1015), 0.18)!,
                          Color.lerp(currentBg, const Color(0xFF0A0C10), 0.34)!,
                        ],
                      ),
                    ),
                  )
                else
                  _CupertinoDetailArtworkScope(
                    preferences: preferences,
                    image: _cupertinoArtworkImage,
                    color: _artworkSurfaceColor,
                    child: CoveCupertinoBackdrop(color: currentBg),
                  ),
                CustomScrollView(
                  controller: _cupertinoScrollController,
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  slivers: [
                    SliverToBoxAdapter(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: heroHeight),
                        child: heroIdentityItem == null
                            ? SizedBox(
                                height: heroHeight,
                                child: state == _DetailLoadState.loading
                                    ? const Center(
                                        child:
                                            cupertino.CupertinoActivityIndicator(),
                                      )
                                    : const SizedBox.shrink(),
                              )
                            : Stack(
                                alignment: Alignment.bottomCenter,
                                children: [
                                  Positioned(
                                    left: 0,
                                    right: 0,
                                    top: 0,
                                    height: artworkHeight,
                                    child: _CupertinoDetailHero(
                                      key: ValueKey(colorKey),
                                      requests: requests,
                                      onImageReady: (provider) =>
                                          _acceptCupertinoArtwork(
                                            colorKey!,
                                            provider,
                                            backgroundStyle: backgroundStyle,
                                            baseColor: outerBaseColor,
                                            brightness: outerBrightness,
                                          ),
                                      onImagesUnavailable: () =>
                                          _clearCupertinoArtwork(colorKey!),
                                    ),
                                  ),
                                  Padding(
                                    padding: EdgeInsets.fromLTRB(
                                      CoveCupertinoTokens.pageHorizontalInset,
                                      topInset + 72,
                                      CoveCupertinoTokens.pageHorizontalInset,
                                      8,
                                    ),
                                    child: Align(
                                      heightFactor: 1,
                                      child: _cupertinoDetailIdentity(
                                        innerContext,
                                        heroIdentityItem,
                                        activeItem:
                                            _cupertinoSelectedEpisodeDetail ??
                                            _cupertinoSelectedEpisode ??
                                            presentedItem,
                                        fallbackTitle: episodeSeriesTitle,
                                        showTitleWhileLogoLoads: phone,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        CoveCupertinoTokens.pageHorizontalInset,
                        8,
                        CoveCupertinoTokens.pageHorizontalInset,
                        CoveCupertinoTokens.pageBottomInset +
                            CoveCupertinoTokens.rootNavigationClearance +
                            MediaQuery.paddingOf(innerContext).bottom,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: presentedDetail == null
                            ? switch (state) {
                                _DetailLoadState.loading =>
                                  const _DetailLoadingBody(),
                                _DetailLoadState.error => _DetailFailure(
                                  message: widget.failureMessage,
                                  onRetry: onRetry,
                                ),
                                _DetailLoadState.ready =>
                                  const SizedBox.shrink(),
                              }
                            : _cupertinoDetailBody(
                                innerContext,
                                presentedDetail,
                                contextDetail:
                                    resolvedContext ?? resolvedDetail!,
                              ),
                      ),
                    ),
                  ],
                ),
                if (heroInStatusBar)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    height: topInset + 28,
                    child: const IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x8C000000), Colors.transparent],
                          ),
                        ),
                      ),
                    ),
                  ),
                CupertinoDetailNavigation(
                  controller: _cupertinoScrollController,
                  title: navDisplayTitle,
                  background: currentBg,
                  trailingInset: hasSearchButton ? 114 : 68,
                ),
                Positioned(
                  left: 14,
                  top: topInset + 8,
                  child: _cupertinoNavigationAction(
                    innerContext,
                    icon: cupertino.CupertinoIcons.back,
                    label: innerContext.l10n.text('返回'),
                    onMedia: useCinemaImmersion || heroInStatusBar,
                    onPressed: () => Navigator.maybePop(innerContext),
                  ),
                ),
                Positioned(
                  right: 14,
                  top: topInset + 8,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (hasSearchButton) ...[
                        _cupertinoNavigationAction(
                          innerContext,
                          icon: cupertino.CupertinoIcons.search,
                          label: innerContext.l10n.text(
                            canQuickSearchEpisodes ? '搜索分集' : '查找同名资源',
                          ),
                          onMedia: useCinemaImmersion || heroInStatusBar,
                          onPressed: () {
                            if (canQuickSearchEpisodes &&
                                resolvedContext != null) {
                              unawaited(
                                _showCupertinoEpisodeQuickSearch(
                                  innerContext,
                                  resolvedContext,
                                ),
                              );
                            } else if (activePlaybackDetail != null &&
                                onOpenCupertinoSources != null) {
                              unawaited(
                                onOpenCupertinoSources!(activePlaybackDetail),
                              );
                            }
                          },
                        ),
                        const SizedBox(width: 8),
                      ],
                      CoveCupertinoMenuAnchor(
                        enabled: CoveCupertinoLayout.usesAndroidStyle(
                          innerContext,
                        ),
                        onPointerOpen: detailMenuItems.isEmpty
                            ? null
                            : (anchorContext) => unawaited(
                                _showCupertinoDetailMenu(
                                  anchorContext,
                                  detailMenuItems,
                                  downloadAction,
                                  menuSource,
                                ),
                              ),
                        builder: (anchorContext) => _cupertinoNavigationAction(
                          innerContext,
                          icon: cupertino.CupertinoIcons.ellipsis,
                          label: innerContext.l10n.text('更多操作'),
                          onMedia: useCinemaImmersion || heroInStatusBar,
                          onPressed: detailMenuItems.isEmpty
                              ? null
                              : () => unawaited(
                                  _showCupertinoDetailMenu(
                                    anchorContext,
                                    detailMenuItems,
                                    downloadAction,
                                    menuSource,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    return Theme(
      data: effectiveTheme,
      child: cupertino.CupertinoTheme(
        data: effectiveCupertinoTheme,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value:
              (lightStatusIcons
                      ? SystemUiOverlayStyle.light
                      : SystemUiOverlayStyle.dark)
                  .copyWith(statusBarColor: Colors.transparent),
          child: pageContent,
        ),
      ),
    );
  }

  Widget _cupertinoDetailBody(
    BuildContext context,
    MediaDetail detail, {
    required MediaDetail contextDetail,
  }) {
    final isSeriesStage = contextDetail.isSeries || contextDetail.isSeason;
    final stageDetail = isSeriesStage ? contextDetail : detail;
    final playbackDetail = _cupertinoSelectedEpisodeDetail ?? detail;
    final playbackSelectionPending =
        _cupertinoSelectedEpisode != null &&
        _cupertinoSelectedEpisodeDetail == null;
    final selectedSource = playbackSelectionPending
        ? null
        : playbackDetail.mediaVersions
                  .where((source) => source.id == selectedMediaSourceId)
                  .firstOrNull ??
              playbackDetail.mediaVersions.firstOrNull;
    final canOpenOtherSources =
        !playbackSelectionPending &&
        playbackDetail.isPlayable &&
        onOpenCupertinoSources != null;
    final showSources =
        !playbackSelectionPending &&
        (playbackDetail.mediaVersions.isNotEmpty || canOpenOtherSources);
    final playableItem =
        _cupertinoSelectedEpisodeDetail ??
        _cupertinoSelectedEpisode ??
        (detail.type == 'Episode' ? detail : null) ??
        playbackDetail.playableItem ??
        playbackDetail.lastWatchedEpisode ??
        playbackDetail;
    final hasResume =
        !isResumeHidden &&
        (_cupertinoSelectedEpisode != null
            ? playableItem.hasResume
            : playbackDetail.hasResume ||
                  playableItem.hasResume ||
                  playbackDetail.lastWatchedEpisode?.hasResume == true);

    final overview =
        (stageDetail.overview?.trim().isNotEmpty == true
                ? stageDetail.overview
                : (_cupertinoSelectedEpisodeDetail?.overview ??
                      _cupertinoSelectedEpisode?.overview ??
                      detail.overview))
            ?.trim();
    final contextPrefix = isSeriesStage
        ? _buildEpisodeContextPrefix(
            stageDetail,
            episode:
                _cupertinoSelectedEpisodeDetail ??
                _cupertinoSelectedEpisode ??
                (detail.type == 'Episode' ? detail : playableItem),
          )
        : null;
    final ratingBadges = _buildDetailRatingBadges(stageDetail);

    final VoidCallback? playbackAction = _cupertinoSelectedEpisodeDetail != null
        ? () => unawaited(
            onPlayCupertinoDetail(_cupertinoSelectedEpisodeDetail!, false),
          )
        : _cupertinoSelectedEpisode != null
        ? !_cupertinoEpisodeDetailLoading && onEpisode != null
              ? () => onEpisode!(_cupertinoSelectedEpisode!)
              : null
        : onPlay == null
        ? null
        : () => onPlay!(false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (playbackAction != null || _cupertinoEpisodeDetailLoading) ...[
          const SizedBox(height: 6),
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: CoveCupertinoLayout.isTablet(context)
                    ? 400
                    : MediaQuery.sizeOf(context).width * .76,
              ),
              child: _cupertinoPlaybackButton(
                context,
                playableItem: playableItem,
                hasResume: hasResume,
                loading: isStartingPlayback || _cupertinoEpisodeDetailLoading,
                onPressed: playbackAction,
              ),
            ),
          ),
        ],
        const SizedBox(height: 8),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 284),
            child: _cupertinoDetailActions(
              context,
              detail,
              source: selectedSource,
              hasResume: hasResume,
            ),
          ),
        ),
        if (overview != null && overview.isNotEmpty) ...[
          const SizedBox(height: 12),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: CupertinoDetailOverview(
                overview: overview,
                contextPrefix: contextPrefix,
                tagline: isSeriesStage ? null : stageDetail.tagline,
              ),
            ),
          ),
        ],
        if (ratingBadges.isNotEmpty) ...[
          const SizedBox(height: 12),
          CupertinoDetailRatingsRow(badges: ratingBadges),
        ],
        if (isSeriesStage) ...[
          const SizedBox(height: 24),
          _cupertinoEpisodeSection(context, contextDetail),
          if (hierarchy != null &&
              contextDetail.children.isEmpty &&
              contextDetail.seasons.isEmpty)
            FutureBuilder<MediaDetail>(
              future: hierarchy,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(
                      child: cupertino.CupertinoActivityIndicator(),
                    ),
                  );
                }
                if (snapshot.hasError) {
                  return CoveCupertinoStatus(
                    message: context.l10n.text('暂时无法加载分集'),
                    onRetry: onRetryHierarchy,
                  );
                }
                return const SizedBox.shrink();
              },
            ),
        ] else if (contextDetail.type == 'Episode' &&
            episodeQueue.length > 1) ...[
          const SizedBox(height: 24),
          _cupertinoEpisodeBrowser(
            context,
            title: '更多剧集',
            episodes: episodeQueue,
            selectedItemId: _cupertinoSelectedEpisode?.id ?? detail.id,
            autoSelect: false,
          ),
        ],
        if (contextDetail.isPlaylist ||
            contextDetail.isBoxSet ||
            contextDetail.isMusicAlbum) ...[
          const SizedBox(height: 24),
          _cupertinoCollectionSection(context, contextDetail),
        ],
        if (showSources) ...[
          const SizedBox(height: 24),
          _cupertinoSourceSection(context, playbackDetail, selectedSource),
        ],
        if (!contextDetail.isSeason &&
            stageDetail.people.any(
              (person) => person.name.trim().isNotEmpty,
            )) ...[
          const SizedBox(height: 24),
          _cupertinoPeopleSection(context, stageDetail),
        ],
        if (localExtras != null && onOpenChild != null)
          FutureBuilder<List<MediaItem>>(
            future: localExtras,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const SizedBox.shrink();
              }
              if (snapshot.hasError) {
                return Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: CoveCupertinoStatus(
                    message: context.l10n.text('暂时无法加载预告与花絮'),
                    onRetry: onRetryLocalExtras,
                  ),
                );
              }
              final items = snapshot.data ?? const <MediaItem>[];
              if (items.isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 24),
                child: _cupertinoRailSection(
                  context,
                  title: '预告与花絮',
                  items: items,
                  onOpen: onOpenChild!,
                ),
              );
            },
          ),
        if (similarItems != null && onOpenChild != null)
          AnimatedBuilder(
            animation: similarItems!,
            builder: (context, _) {
              final items = similarItems!.data ?? const <MediaItem>[];
              if (items.isEmpty && similarItems!.error != null) {
                return Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: CoveCupertinoStatus(
                    message: context.l10n.text('暂时无法加载类似作品'),
                    onRetry: () => unawaited(similarItems!.refresh()),
                  ),
                );
              }
              if (items.isEmpty && similarItems!.isLoading) {
                return const SizedBox.shrink();
              }
              if (items.isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 24),
                child: _cupertinoRailSection(
                  context,
                  title: '类似作品',
                  items: items,
                  onOpen: onOpenChild!,
                ),
              );
            },
          ),
        if (widget.showDetailArtwork &&
            (stageDetail.backdropImageTag?.trim().isNotEmpty == true ||
                (stageDetail.parentBackdropItemId?.trim().isNotEmpty == true &&
                    stageDetail.parentBackdropImageTag?.trim().isNotEmpty ==
                        true) ||
                stageDetail.primaryImageTag?.trim().isNotEmpty == true ||
                (stageDetail.seriesId?.trim().isNotEmpty == true &&
                    stageDetail.seriesPrimaryImageTag?.trim().isNotEmpty ==
                        true))) ...[
          const SizedBox(height: 24),
          _cupertinoArtworkSection(context, stageDetail),
        ],
        if (buildMediaDetailLinks(
              stageDetail,
              playbackDetail: playbackDetail,
            )
            case final detailLinks when detailLinks.isNotEmpty) ...[
          const SizedBox(height: 24),
          _cupertinoLinksSection(context, detailLinks),
        ],
        if (!playbackSelectionPending)
          if (buildMediaDetailInfo(
                playbackDetail,
                selectedSource,
                stageDetail: stageDetail,
                serverName: widget.server.displayName,
              )
              case final detailInfo when !detailInfo.isEmpty) ...[
            const SizedBox(height: 24),
            _cupertinoTechnicalSection(context, detailInfo),
          ],
      ],
    );
  }

  String? _buildEpisodeContextPrefix(
    MediaDetail stageDetail, {
    required MediaItem? episode,
  }) {
    final seriesTitle = stageDetail.name.trim();
    if (seriesTitle.isEmpty) return null;
    final normalSeasons = stageDetail.seasons
        .where((s) => (s.indexNumber ?? 0) > 0)
        .toList();
    final totalSeasons = normalSeasons.isNotEmpty
        ? normalSeasons.length
        : stageDetail.seasons.length;
    final selectedSeason = stageDetail.seasons
        .where((s) => s.id == _cupertinoSelectedSeasonId)
        .firstOrNull;
    final seasonNum =
        episode?.parentIndexNumber ?? selectedSeason?.indexNumber;
    final epNum = episode?.indexNumber;
    final parts = <String>[
      seriesTitle,
      if (seasonNum != null && seasonNum > 0)
        totalSeasons > 1 ? '第$seasonNum/$totalSeasons季' : '第$seasonNum季'
      else if (selectedSeason != null && selectedSeason.name.trim().isNotEmpty)
        selectedSeason.name.trim(),
      if (epNum != null) '第$epNum集',
    ];
    return '[${parts.join(' · ')}]';
  }

  List<CupertinoDetailRatingBadge> _buildDetailRatingBadges(
    MediaDetail detail,
  ) {
    final badges = <CupertinoDetailRatingBadge>[];
    final isTv = detail.isSeries || detail.isSeason || detail.type == 'Episode';
    final tmdbId = detail.tmdbId;
    if (detail.rating != null || tmdbId != null) {
      final uri = tmdbId == null
          ? null
          : Uri.parse(
              'https://www.themoviedb.org/${isTv ? 'tv' : 'movie'}/$tmdbId',
            );
      badges.add(
        CupertinoDetailRatingBadge(
          source: CupertinoRatingSource.tmdb,
          value: detail.rating?.toStringAsFixed(1),
          onTap: uri == null
              ? null
              : () => unawaited(
                  launchUrl(uri, mode: LaunchMode.externalApplication),
                ),
        ),
      );
    }
    if (detail.imdbId case final imdbId?) {
      final uri = Uri.parse('https://www.imdb.com/title/$imdbId/');
      badges.add(
        CupertinoDetailRatingBadge(
          source: CupertinoRatingSource.imdb,
          onTap: () =>
              unawaited(launchUrl(uri, mode: LaunchMode.externalApplication)),
        ),
      );
    }
    if (detail.criticRating != null && detail.criticRating! > 0) {
      badges.add(
        CupertinoDetailRatingBadge(
          source: CupertinoRatingSource.rottenTomatoes,
          value: '${detail.criticRating!.round()}%',
        ),
      );
    }
    String? providerIgnoreCase(String key) {
      for (final entry in detail.providerIds.entries) {
        if (entry.key.toLowerCase() == key.toLowerCase() &&
            entry.value.trim().isNotEmpty) {
          return entry.value.trim();
        }
      }
      return null;
    }

    if (providerIgnoreCase('Douban') case final doubanId?) {
      final uri = Uri.parse('https://movie.douban.com/subject/$doubanId/');
      badges.add(
        CupertinoDetailRatingBadge(
          source: CupertinoRatingSource.douban,
          onTap: () =>
              unawaited(launchUrl(uri, mode: LaunchMode.externalApplication)),
        ),
      );
    }
    if (detail.tvdbId case final tvdbId?) {
      final uri = Uri.parse('https://thetvdb.com/?id=$tvdbId');
      badges.add(
        CupertinoDetailRatingBadge(
          source: CupertinoRatingSource.tvdb,
          onTap: () =>
              unawaited(launchUrl(uri, mode: LaunchMode.externalApplication)),
        ),
      );
    }
    if (providerIgnoreCase('Trakt') case final traktId?) {
      final uri = Uri.parse(
        'https://trakt.tv/${isTv ? 'shows' : 'movies'}/$traktId',
      );
      badges.add(
        CupertinoDetailRatingBadge(
          source: CupertinoRatingSource.trakt,
          onTap: () =>
              unawaited(launchUrl(uri, mode: LaunchMode.externalApplication)),
        ),
      );
    }
    return badges;
  }

  Widget _cupertinoNavigationAction(
    BuildContext context, {
    required IconData icon,
    required String label,
    required bool onMedia,
    required VoidCallback? onPressed,
  }) {
    final foreground = onMedia
        ? cupertino.CupertinoColors.white
        : cupertino.CupertinoColors.label.resolveFrom(context);
    final circle = DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: onMedia
            ? const Color(0x45000000)
            : foreground.withValues(alpha: .07),
        border: Border.all(
          color: onMedia
              ? const Color(0x24FFFFFF)
              : foreground.withValues(alpha: .08),
          width: 0.6,
        ),
      ),
      child: SizedBox.square(
        dimension: 42,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: IconButton(
            tooltip: label,
            onPressed: onPressed,
            padding: EdgeInsets.zero,
            color: foreground,
            disabledColor: foreground.withValues(alpha: .35),
            icon: Icon(icon, size: 19),
          ),
        ),
      ),
    );
    if (!onMedia || MediaQuery.disableAnimationsOf(context)) return circle;
    return ClipOval(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: circle,
      ),
    );
  }

  Widget _cupertinoDetailIdentity(
    BuildContext context,
    MediaItem detail, {
    MediaItem? activeItem,
    String? fallbackTitle,
    bool showTitleWhileLogoLoads = false,
  }) {
    final imageServer = detail.imageBaseUrl == null
        ? server
        : server.copyWith(url: detail.imageBaseUrl);
    final logo = detail.logoImageTag == null
        ? null
        : MediaImageRequest.logo(
            imageServer,
            detail,
            quality: AppDisplayLayoutScope.imageQualityOf(context),
          );
    final displayTitle =
        detail.type == 'Episode' && fallbackTitle?.trim().isNotEmpty == true
        ? fallbackTitle!.trim()
        : detail.name;
    final foreground = CoveCupertinoColors.primaryText(context);
    final titleStyle = CoveTextStyle.pageTitle
        .of(context, emphasized: true)
        .copyWith(color: foreground);
    Widget title() => Semantics(
      header: true,
      child: Text(
        displayTitle,
        maxLines: 2,
        textAlign: TextAlign.center,
        overflow: TextOverflow.ellipsis,
        style: titleStyle,
      ),
    );

    final durationTarget = activeItem ?? detail;
    final dateStr = detail.premiereDate ?? activeItem?.premiereDate;
    final releaseDate = DateTime.tryParse(dateStr ?? '');

    final secondaryText = CoveCupertinoColors.secondaryText(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    return CupertinoDetailIdentity(
      key: _cupertinoScrollController.identityKey,
      title: displayTitle,
      titleStyle: titleStyle,
      metadataStyle: CoveTextStyle.footnote
          .of(context, emphasized: true)
          .copyWith(color: foreground.withValues(alpha: 0.92)),
      genreStyle: CoveTextStyle.footnote
          .of(context, emphasized: true)
          .copyWith(color: secondaryText),
      year: (detail.year ?? releaseDate?.year ?? activeItem?.year)?.toString(),
      duration:
          _mediaDurationLabel(durationTarget) ?? _mediaDurationLabel(detail),
      officialRating: detail.officialRating,
      genres: detail.genres.where((genre) => genre.trim().isNotEmpty).toList(),
      titleWidget: logo == null
          ? title()
          : Semantics(
              header: true,
              label: displayTitle,
              child: ExcludeSemantics(
                child: SizedBox(
                  height: 86,
                  width: (screenWidth * 0.78).clamp(220.0, 340.0),
                  child: CachedNetworkImage(
                    imageUrl: logo.uri.toString(),
                    httpHeaders: logo.headers,
                    cacheKey: logo.cacheKey,
                    cacheManager: CoveImageCacheManager.instance,
                    fit: BoxFit.contain,
                    alignment: Alignment.center,
                    fadeInDuration: const Duration(milliseconds: 140),
                    fadeOutDuration: Duration.zero,
                    placeholder: (context, url) => showTitleWhileLogoLoads
                        ? Center(child: title())
                        : const SizedBox.shrink(),
                    errorWidget: (context, url, error) =>
                        Center(child: title()),
                  ),
                ),
              ),
            ),
    );
  }

  static String? _compactResolutionLabel(PlaybackMediaSource? source) {
    final width = source?.width ?? 0;
    final height = source?.height ?? 0;
    if (width <= 0 && height <= 0) return null;
    if (width >= 7600 || height >= 4300) return '8K';
    if (width >= 3800 || height >= 2100) return '4K';
    if (width >= 2500 || height >= 1400) return '2K';
    if (width >= 1900 || height >= 1000) return '1080P';
    if (width >= 1200 || height >= 700) return '720P';
    return '${height}P';
  }

  static CupertinoDetailTechBadge? _compactRangeBadge(
    PlaybackMediaSource? source,
  ) {
    final raw = source?.videoRange?.trim();
    if (raw == null || raw.isEmpty) return null;
    final lower = raw.toLowerCase();
    if (lower.contains('dolby') || lower.contains('dovi')) {
      return const CupertinoDetailTechBadge(label: 'DoVi', highlighted: true);
    }
    if (lower.contains('hdr10+') || lower.contains('hdr10plus')) {
      return const CupertinoDetailTechBadge(label: 'HDR10+', highlighted: true);
    }
    if (lower.contains('hlg')) {
      return const CupertinoDetailTechBadge(label: 'HLG', highlighted: true);
    }
    if (lower.contains('hdr')) {
      return const CupertinoDetailTechBadge(label: 'HDR', highlighted: true);
    }
    return CupertinoDetailTechBadge(label: raw.toUpperCase());
  }

  static String _compactFpsLabel(double fps) {
    final rounded = fps.roundToDouble();
    if ((fps - rounded).abs() < 0.01) {
      return '${rounded.toInt()}FPS';
    }
    return '${fps.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')}FPS';
  }

  static String? _paddedResumeClock(MediaItem item) {
    final ticks = item.resumeTicks;
    if (ticks == null || ticks <= 0) return null;
    final totalSeconds = ticks ~/ 10000000;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  Color _cupertinoCinemaBackground(
    BuildContext context,
    CupertinoBackgroundStyle style,
  ) {
    if (CoveCupertinoLayout.usesAndroidStyle(context) &&
        style == CupertinoBackgroundStyle.defaultColor) {
      return const Color(0xFF17181A);
    }
    return _cinemaSurfaceColor ?? const Color(0xFF15181E);
  }

  Widget _cupertinoPlaybackButton(
    BuildContext context, {
    required MediaItem playableItem,
    required bool hasResume,
    required bool loading,
    required VoidCallback? onPressed,
  }) {
    final label = hasResume ? '继续播放' : '播放';
    // Always preserve the crisp pure-white cinema Play pill.
    const buttonColor = Colors.white;
    const foreground = Colors.black;
    final progress =
        hasResume &&
            (playableItem.resumeTicks ?? 0) > 0 &&
            (playableItem.runtimeTicks ?? 0) > 0
        ? (playableItem.resumeTicks! / playableItem.runtimeTicks!).clamp(
            0.0,
            1.0,
          )
        : null;
    final episodeCode = playableItem.type == 'Episode'
        ? _episodeCode(context, playableItem).replaceAllMapped(
            RegExp(r'S(\d+)E(\d+)'),
            (match) => 'S${match.group(1)} E${match.group(2)}',
          )
        : null;
    final resumeClock = hasResume ? _paddedResumeClock(playableItem) : null;
    final isDefaultFirstEpisode =
        playableItem.type == 'Episode' &&
        (playableItem.parentIndexNumber ?? 1) == 1 &&
        (playableItem.indexNumber ?? 1) == 1;
    final String? target = hasResume
        ? (playableItem.type == 'Episode' &&
                  episodeCode != null &&
                  !isDefaultFirstEpisode &&
                  resumeClock != null
              ? '$episodeCode · $resumeClock'
              : (resumeClock ?? episodeCode))
        : (episodeCode != null && !isDefaultFirstEpisode ? episodeCode : null);

    return Semantics(
      button: true,
      label: context.l10n.text(label),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(26),
          ),
          shadows: const [
            BoxShadow(
              color: Color(0x26000000),
              blurRadius: 16,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: buttonColor,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(26),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: loading ? null : onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (progress != null)
                    Positioned.fill(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: progress,
                          heightFactor: 1,
                          child: const ColoredBox(color: Color(0x16000000)),
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 11,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (loading)
                          const cupertino.CupertinoActivityIndicator(
                            color: foreground,
                          )
                        else
                          const Icon(
                            cupertino.CupertinoIcons.play_fill,
                            size: 20,
                            color: foreground,
                          ),
                        const SizedBox(width: 9),
                        Flexible(
                          child: Text(
                            context.l10n.text(label),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: foreground,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        if (target != null) ...[
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              target,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w500,
                                color: foreground.withValues(alpha: 0.65),
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cupertinoDetailActions(
    BuildContext context,
    MediaDetail detail, {
    required PlaybackMediaSource? source,
    required bool hasResume,
  }) {
    final inlineEpisode =
        _cupertinoSelectedEpisodeDetail ??
        _cupertinoSelectedEpisode ??
        (detail.type == 'Episode' ? detail : null);
    final favorite = inlineEpisode == null
        ? isFavorite
        : _cupertinoFavoriteOverrides[inlineEpisode.id] ??
              inlineEpisode.isFavorite;
    final played = inlineEpisode == null
        ? isPlayed
        : _cupertinoPlayedOverrides[inlineEpisode.id] ?? inlineEpisode.isPlayed;
    final favoriteUpdating = inlineEpisode == null
        ? isUpdatingFavorite
        : _cupertinoUpdatingFavoriteItemId == inlineEpisode.id;
    final playedUpdating = inlineEpisode == null
        ? isUpdatingPlayed
        : _cupertinoUpdatingPlayedItemId == inlineEpisode.id;

    final canRestart =
        hasResume &&
        (_cupertinoSelectedEpisode == null ||
            _cupertinoSelectedEpisodeDetail != null) &&
        (_cupertinoSelectedEpisodeDetail != null || onPlay != null);

    final hasAudioPicker = source != null && source.audioTracks.isNotEmpty;
    final hasSubtitlePicker = source != null;

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 16,
      runSpacing: 6,
      children: [
        if (canRestart)
          _cupertinoBareAction(
            context,
            icon: cupertino.CupertinoIcons.arrow_counterclockwise,
            label: '从头播放',
            onPressed: isStartingPlayback
                ? null
                : () {
                    final episode = _cupertinoSelectedEpisodeDetail;
                    if (episode == null) {
                      onPlay?.call(true);
                    } else {
                      unawaited(onPlayCupertinoDetail(episode, true));
                    }
                  },
          ),
        if (onSetPlayed != null || inlineEpisode != null)
          _cupertinoBareAction(
            context,
            icon: played
                ? cupertino.CupertinoIcons.checkmark_circle_fill
                : cupertino.CupertinoIcons.check_mark_circled,
            label: played ? '已看' : '标为已看',
            semanticLabel: inlineEpisode == null
                ? (played ? '标为未看' : '标为已看')
                : (played ? '将所选分集标为未看' : '将所选分集标为已看'),
            selected: played,
            selectedColor: const Color(0xFF34C759),
            onPressed: playedUpdating
                ? null
                : inlineEpisode == null
                ? () => unawaited(onSetPlayed!(!played))
                : () => unawaited(_setCupertinoPlayed(inlineEpisode, !played)),
          ),
        _cupertinoBareAction(
          context,
          icon: favorite
              ? cupertino.CupertinoIcons.heart_fill
              : cupertino.CupertinoIcons.heart,
          label: favorite ? '已收藏' : '收藏',
          semanticLabel: inlineEpisode == null
              ? (favorite ? '取消收藏' : '收藏')
              : (favorite ? '取消收藏所选分集' : '收藏所选分集'),
          selected: favorite,
          selectedColor: const Color(0xFFFF453A),
          onPressed: favoriteUpdating
              ? null
              : inlineEpisode == null
              ? () => unawaited(onToggleFavorite())
              : () =>
                    unawaited(_setCupertinoFavorite(inlineEpisode, !favorite)),
        ),
        if (hasAudioPicker)
          CoveCupertinoMenuAnchor(
            enabled: CoveCupertinoLayout.usesAndroidStyle(context),
            onPointerOpen: source.selectableAudioTracks.length <= 3
                ? (anchorContext) => unawaited(
                    _showCupertinoAudioPicker(source, anchorContext),
                  )
                : null,
            builder: (anchorContext) => _cupertinoBareAction(
              context,
              icon: cupertino.CupertinoIcons.headphones,
              label: '音轨',
              selected: selectedAudioStreamIndex != null,
              selectedColor: const Color(0xFF64D2FF),
              onPressed: () =>
                  unawaited(_showCupertinoAudioPicker(source, anchorContext)),
            ),
          ),
        if (hasSubtitlePicker)
          CoveCupertinoMenuAnchor(
            enabled: CoveCupertinoLayout.usesAndroidStyle(context),
            onPointerOpen: source.selectableSubtitleTracks.length <= 2
                ? (anchorContext) => unawaited(
                    _showCupertinoSubtitlePicker(source, anchorContext),
                  )
                : null,
            builder: (anchorContext) => _cupertinoBareAction(
              context,
              icon: cupertino.CupertinoIcons.captions_bubble,
              label: '字幕',
              selected:
                  selectedSubtitleStreamIndex != null &&
                  !subtitleSelectionDisabled,
              selectedColor: const Color(0xFF64D2FF),
              onPressed: () => unawaited(
                _showCupertinoSubtitlePicker(source, anchorContext),
              ),
            ),
          ),
      ],
    );
  }

  Widget _cupertinoBareAction(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
    String? semanticLabel,
    bool selected = false,
    Color selectedColor = cupertino.CupertinoColors.activeBlue,
  }) {
    final baseColor = CoveCupertinoColors.primaryText(
      context,
    ).withValues(alpha: 0.80);
    final color = selected ? selectedColor : baseColor;
    return Tooltip(
      message: context.l10n.text(semanticLabel ?? label),
      child: Semantics(
        button: true,
        selected: selected,
        enabled: onPressed != null,
        label: context.l10n.text(semanticLabel ?? label),
        onTap: onPressed,
        child: ExcludeSemantics(
          child: cupertino.CupertinoButton(
            padding: EdgeInsets.zero,
            minimumSize: const Size(44, 44),
            onPressed: onPressed,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: color.withValues(alpha: .10),
                  child: Icon(icon, size: 18, color: color),
                ),
                const SizedBox(height: 3),
                Text(
                  context.l10n.text(label),
                  style: CoveTextStyle.caption2.of(context).copyWith(color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _cupertinoDetailSectionTitle(BuildContext context, String title) =>
      Text(
        context.l10n.text(title),
        style: CoveCupertinoTypography.sectionTitle(context),
      );

  Widget _cupertinoEpisodeSection(BuildContext context, MediaDetail detail) {
    final seasons = detail.seasons;
    if (seasons.isEmpty) {
      if (detail.children.isEmpty) return const SizedBox.shrink();
      return _cupertinoEpisodeBrowser(
        context,
        title: detail.name,
        episodes: detail.children,
      );
    }
    final selectedSeason = seasons
        .where((season) => season.id == _cupertinoSelectedSeasonId)
        .firstOrNull;
    final request = _cupertinoSeasonEpisodes;
    if (selectedSeason == null || request == null) {
      return const CoveCupertinoStatus(message: '正在加载分集');
    }
    return FutureBuilder<List<MediaItem>>(
      future: request,
      builder: (context, snapshot) {
        final episodes = snapshot.data ?? const <MediaItem>[];
        return _cupertinoEpisodeBrowser(
          context,
          title: selectedSeason.name,
          seasons: seasons,
          episodes: episodes,
          loading: snapshot.connectionState != ConnectionState.done,
          failed: snapshot.hasError,
          onRetry: () =>
              _setCupertinoSeason(selectedSeason, rebuild: true, refresh: true),
        );
      },
    );
  }

  Widget _cupertinoEpisodeBrowser(
    BuildContext context, {
    required String title,
    required List<MediaItem> episodes,
    List<MediaItem> seasons = const [],
    String? selectedItemId,
    bool autoSelect = true,
    bool loading = false,
    bool failed = false,
    VoidCallback? onRetry,
  }) {
    if (autoSelect) _ensureCupertinoEpisodeSelection(episodes);
    final activeItemId =
        selectedItemId ??
        _cupertinoSelectedEpisode?.id ??
        (widget.detail?.type == 'Episode' ? widget.detail?.id : null);
    final groupSize = cupertinoAdaptiveEpisodeGroupSize(episodes.length);
    final scopeId =
        '${_cupertinoSelectedSeasonId ?? widget.detail?.id ?? title}:${episodes.length}';
    final selectedIndex = episodes.indexWhere(
      (item) => item.id == activeItemId,
    );
    final groupCount = episodes.isEmpty
        ? 0
        : (episodes.length / groupSize).ceil();
    final initialGroupIndex = selectedIndex < 0
        ? 0
        : selectedIndex ~/ groupSize;
    final groupIndex =
        (_cupertinoEpisodeGroupScopeId == scopeId
                ? _cupertinoEpisodeGroupIndex
                : initialGroupIndex)
            .clamp(0, (groupCount - 1).clamp(0, groupCount));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CupertinoEpisodeBrowser(
          title: title,
          episodeCount: episodes.length,
          groupSize: groupSize,
          groupIndex: groupIndex,
          selectedEpisodeIndex: selectedIndex >= 0 ? selectedIndex : null,
          onGroupChanged: (index) => setState(() {
            _cupertinoEpisodeGroupScopeId = scopeId;
            _cupertinoEpisodeGroupIndex = index;
          }),
          onJumpToEpisodeIndex: (epIndex) {
            if (epIndex >= 0 && epIndex < episodes.length) {
              _selectCupertinoEpisode(episodes[epIndex]);
            }
          },
          seasons: {
            for (final season in seasons)
              season.id:
                  season.recursiveItemCount != null &&
                      season.recursiveItemCount! > 0
                  ? '${season.name} (${season.recursiveItemCount}集)'
                  : season.name,
          },
          selectedSeasonId: _cupertinoSelectedSeasonId,
          onSelectSeason: (id) => _setCupertinoSeason(
            seasons.firstWhere((season) => season.id == id),
            rebuild: true,
          ),
          loading: loading,
          failed: failed,
          onRetry: onRetry,
          onViewAll: () => unawaited(
            _openCupertinoAllEpisodes(
              context,
              title: title,
              episodes: episodes,
              season: seasons
                  .where((season) => season.id == _cupertinoSelectedSeasonId)
                  .firstOrNull,
              selectedItemId: activeItemId,
              scopeId: scopeId,
            ),
          ),
          itemBuilder: (context, index, width) => _cupertinoMediaCard(
            context,
            episodes[index],
            landscape: true,
            cardWidth: width,
            selected: episodes[index].id == activeItemId,
            playedOverride: _cupertinoPlayedOverrides[episodes[index].id],
            onTap: () => _selectCupertinoEpisode(episodes[index]),
          ),
        ),
        if (_cupertinoEpisodeDetailFailed &&
            _cupertinoSelectedEpisode != null) ...[
          const SizedBox(height: 8),
          CoveCupertinoStatus(
            message: '无法读取所选分集的音轨和字幕',
            onRetry: () => _selectCupertinoEpisode(_cupertinoSelectedEpisode!),
          ),
        ],
      ],
    );
  }

  Future<void> _openCupertinoAllEpisodes(
    BuildContext context, {
    required String title,
    required List<MediaItem> episodes,
    MediaItem? season,
    required String? selectedItemId,
    required String scopeId,
  }) async {
    final preferences = CoveCupertinoGeneralScope.maybeOf(context);
    final backgroundStyle =
        preferences?.cupertinoBackgroundStyle ??
        CupertinoBackgroundStyle.defaultColor;
    final useCinemaImmersion =
        backgroundStyle == CupertinoBackgroundStyle.defaultColor ||
        backgroundStyle == CupertinoBackgroundStyle.dynamicColor;
    final cinemaBg = _cupertinoCinemaBackground(context, backgroundStyle);
    final capturedTheme = Theme.of(context);
    final capturedCupertinoTheme = cupertino.CupertinoTheme.of(context);
    final artworkImage = _cupertinoArtworkImage;
    final artworkColor = _artworkSurfaceColor;
    final episodeGeneration = _cupertinoEpisodeRequestGeneration;
    final contextGeneration = _cupertinoContextGeneration;
    final selected = await Navigator.of(context).push<MediaItem>(
      cupertino.CupertinoPageRoute<MediaItem>(
        builder: (routeContext) {
          Widget page = CupertinoSeasonEpisodesPage(
            title: title,
            backgroundColor: useCinemaImmersion ? cinemaBg : null,
            initialGrid: _seasonEpisodeLayout == _SeasonEpisodeLayout.grid,
            onLayoutChanged: (grid) {
              if (mounted) {
                setState(
                  () => _seasonEpisodeLayout = grid
                      ? _SeasonEpisodeLayout.grid
                      : _SeasonEpisodeLayout.list,
                );
              }
            },
            watchedRevisionListenable: _cupertinoPlayedRevision,
            isAllWatched: () =>
                episodes.isNotEmpty &&
                episodes.every(
                  (ep) => _cupertinoPlayedOverrides[ep.id] ?? ep.isPlayed,
                ),
            onToggleAllWatched: episodes.isEmpty
                ? null
                : (onProgress) async {
                    final targetPlayed = !episodes.every(
                      (ep) => _cupertinoPlayedOverrides[ep.id] ?? ep.isPlayed,
                    );
                    final previousOverrides = <String, bool?>{
                      for (final ep in episodes)
                        ep.id: _cupertinoPlayedOverrides.containsKey(ep.id)
                            ? _cupertinoPlayedOverrides[ep.id]
                            : null,
                    };
                    final alreadyMatching = <MediaItem>[];
                    final toUpdate = <MediaItem>[];
                    for (final ep in episodes) {
                      final current =
                          _cupertinoPlayedOverrides[ep.id] ?? ep.isPlayed;
                      if (current == targetPlayed) {
                        alreadyMatching.add(ep);
                      } else {
                        toUpdate.add(ep);
                      }
                      _cupertinoPlayedOverrides[ep.id] = targetPlayed;
                    }
                    _cupertinoPlayedRevision.value++;
                    if (mounted) setState(() {});
                    onProgress(
                      alreadyMatching.length,
                      episodes.length,
                      targetPlayed,
                    );
                    if (toUpdate.isEmpty) {
                      return (
                        completed: episodes.length,
                        total: episodes.length,
                        targetPlayed: targetPlayed,
                        hasFailure: false,
                      );
                    }
                    final result = await widget.onBatchSetCupertinoPlayed(
                      toUpdate,
                      targetPlayed,
                      onProgress: (done, _) => onProgress(
                        alreadyMatching.length + done,
                        episodes.length,
                        targetPlayed,
                      ),
                    );
                    if (result.failedIds.isNotEmpty) {
                      for (final failedId in result.failedIds) {
                        final prev = previousOverrides[failedId];
                        if (prev == null) {
                          _cupertinoPlayedOverrides.remove(failedId);
                        } else {
                          _cupertinoPlayedOverrides[failedId] = prev;
                        }
                      }
                      _cupertinoPlayedRevision.value++;
                      if (mounted) setState(() {});
                    }
                    return (
                      completed: alreadyMatching.length + result.succeeded,
                      total: episodes.length,
                      targetPlayed: targetPlayed,
                      hasFailure: result.failed > 0,
                    );
                  },
            summary: season == null
                ? null
                : _cupertinoAllEpisodesSummary(routeContext, season, episodes),
            collectionBuilder: (context, grid) => _cupertinoItemCollection(
              context,
              episodes,
              landscape: true,
              forceCompact: !grid,
              collectionLayout: grid
                  ? _SeasonEpisodeLayout.grid
                  : _SeasonEpisodeLayout.list,
              episodeGrid: true,
              compactImageWidthFactor: .44,
              selectedItemId: selectedItemId,
              onSelectItem: (episode) =>
                  Navigator.of(routeContext).pop(episode),
            ),
          );
          if (useCinemaImmersion) {
            page = Theme(
              data: capturedTheme,
              child: cupertino.CupertinoTheme(
                data: capturedCupertinoTheme,
                child: page,
              ),
            );
          } else if (preferences != null) {
            page = _CupertinoDetailArtworkScope(
              preferences: preferences,
              image: artworkImage,
              color: artworkColor,
              child: page,
            );
          }
          return page;
        },
      ),
    );
    if (!mounted ||
        selected == null ||
        episodeGeneration != _cupertinoEpisodeRequestGeneration ||
        contextGeneration != _cupertinoContextGeneration) {
      return;
    }
    final selectedIndex = episodes.indexWhere((item) => item.id == selected.id);
    if (selectedIndex < 0) return;
    final groupSize = cupertinoAdaptiveEpisodeGroupSize(episodes.length);
    _cupertinoEpisodeGroupScopeId = scopeId;
    _cupertinoEpisodeGroupIndex = selectedIndex ~/ groupSize;
    _selectCupertinoEpisode(selected);
  }

  Future<void> _showCupertinoEpisodeQuickSearch(
    BuildContext context,
    MediaDetail stageDetail,
  ) async {
    List<MediaItem> initialEpisodes = const [];
    if (_cupertinoSeasonEpisodes != null) {
      try {
        initialEpisodes = await _cupertinoSeasonEpisodes!;
      } on Object {
        initialEpisodes = const [];
      }
    }
    if (initialEpisodes.isEmpty) {
      initialEpisodes = stageDetail.children.isNotEmpty
          ? stageDetail.children
          : episodeQueue;
    }
    if (!context.mounted) return;
    final activePlayback = _cupertinoSelectedEpisodeDetail ?? detail;
    final canOpenSources =
        activePlayback != null &&
        activePlayback.isPlayable &&
        onOpenCupertinoSources != null;
    final useSharedSheet = CoveCupertinoLayout.usesAndroidPhoneLayout(context);
    Widget buildSheet(BuildContext sheetContext) =>
        _CupertinoEpisodeQuickSearchSheet(
          useSharedSheet: useSharedSheet,
          title: stageDetail.name,
          episodes: initialEpisodes,
          selectedEpisodeId:
              _cupertinoSelectedEpisode?.id ??
              (detail?.type == 'Episode' ? detail?.id : null),
          onOpenOtherSources: canOpenSources
              ? () {
                  Navigator.of(sheetContext).pop();
                  unawaited(onOpenCupertinoSources!(activePlayback));
                }
              : null,
        );
    final picked = useSharedSheet
        ? await showCoveAdaptiveSheet<({MediaItem item, bool play})>(
            context,
            cupertinoDarkSheet: Theme.of(context).brightness == Brightness.dark,
            builder: buildSheet,
          )
        : await showModalBottomSheet<({MediaItem item, bool play})>(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: buildSheet,
          );
    if (picked == null || !mounted) return;
    _selectCupertinoEpisode(picked.item);
    if (picked.play) {
      if (onEpisode != null) {
        onEpisode!(picked.item);
      } else {
        try {
          final epDetail = await widget.onLoadEpisodeDetail(picked.item);
          if (mounted) {
            await onPlayCupertinoDetail(epDetail, false);
          }
        } on Object {
          // Episode selection state already handles errors visibly.
        }
      }
    }
  }

  Widget _cupertinoAllEpisodesSummary(
    BuildContext context,
    MediaItem season,
    List<MediaItem> episodes,
  ) {
    final fallback = contextDetail ?? detail;
    final candidates = [
      MediaImageRequest.bestAvailable(
        server,
        season,
        landscape: true,
        role: MediaImageRole.detailHero,
        quality: AppDisplayLayoutScope.imageQualityOf(context),
      ),
      if (fallback != null)
        ..._cupertinoDetailHeroRequests(
          server,
          fallback,
          AppDisplayLayoutScope.imageQualityOf(context),
        ),
    ];
    final seasonTitle = season.name.trim().isEmpty
        ? context.l10n.format('第 {season} 季', {
            'season': season.indexNumber ?? '—',
          })
        : season.name.trim();
    return CupertinoSeasonSummary(
      title: seasonTitle,
      episodeCount: episodes.length,
      overview: season.overview?.trim(),
      image: _CupertinoFallbackRemoteImage(candidates: candidates),
    );
  }

  Widget _cupertinoCollectionSection(
    BuildContext context,
    MediaDetail detail,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _cupertinoDetailSectionTitle(
        context,
        detail.isMusicAlbum
            ? '曲目'
            : detail.isPlaylist
            ? '播放列表内容'
            : '合集内容',
      ),
      const SizedBox(height: 12),
      if (detail.children.isNotEmpty)
        _cupertinoItemCollection(
          context,
          detail.children,
          playItems: !detail.isBoxSet,
        )
      else if (hierarchy != null)
        FutureBuilder<MediaDetail>(
          future: hierarchy,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(
                child: cupertino.CupertinoActivityIndicator(),
              );
            }
            if (snapshot.hasError) {
              return CoveCupertinoStatus(
                message: '内容加载失败',
                onRetry: onRetryHierarchy,
              );
            }
            final items = snapshot.data?.children ?? const <MediaItem>[];
            return items.isEmpty
                ? const CoveCupertinoStatus(message: '暂无内容')
                : _cupertinoItemCollection(
                    context,
                    items,
                    playItems: !detail.isBoxSet,
                  );
          },
        )
      else
        const CoveCupertinoStatus(message: '暂无内容'),
    ],
  );

  Widget _cupertinoItemCollection(
    BuildContext context,
    List<MediaItem> items, {
    bool landscape = false,
    bool playItems = false,
    bool forceCompact = false,
    _SeasonEpisodeLayout? collectionLayout,
    bool episodeGrid = false,
    double? compactImageWidthFactor,
    String? selectedItemId,
    ValueChanged<MediaItem>? onSelectItem,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final grid =
            !forceCompact &&
            (collectionLayout ?? _seasonEpisodeLayout) ==
                _SeasonEpisodeLayout.grid;
        if (episodeGrid && grid) {
          return _cupertinoEpisodeNumberGrid(
            context,
            items,
            selectedItemId: selectedItemId,
            onSelectItem: onSelectItem,
          );
        }
        final columns = (constraints.maxWidth / 150).floor().clamp(1, 4);
        final width = grid
            ? (constraints.maxWidth - (columns - 1) * 12) / columns
            : constraints.maxWidth;
        return Wrap(
          spacing: 12,
          runSpacing: 16,
          children: [
            for (final item in items)
              _cupertinoMediaCard(
                context,
                item,
                landscape: landscape || !grid,
                compact: !grid,
                compactImageWidth: compactImageWidthFactor == null
                    ? null
                    : (width * compactImageWidthFactor)
                          .clamp(148.0, 420.0)
                          .toDouble(),
                cardWidth: width,
                selected: item.id == selectedItemId,
                playedOverride: _cupertinoPlayedOverrides[item.id],
                onTap: onSelectItem != null
                    ? () => onSelectItem(item)
                    : playItems && item.isPlayable && onEpisode != null
                    ? () => onEpisode!(item)
                    : onOpenChild == null
                    ? null
                    : () => onOpenChild!(
                        item,
                        playbackQueue: landscape ? items : null,
                      ),
              ),
          ],
        );
      },
    );
  }

  Widget _cupertinoEpisodeNumberGrid(
    BuildContext context,
    List<MediaItem> episodes, {
    String? selectedItemId,
    ValueChanged<MediaItem>? onSelectItem,
  }) {
    final layout = AppDisplayLayoutScope.of(context);
    final selectionColor = CoveCupertinoColors.selectionAccent(context);
    return GridView.builder(
      key: const ValueKey('cupertino-episode-number-grid'),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 6,
        crossAxisSpacing: layout.gridCrossAxisSpacing,
        mainAxisSpacing: layout.gridMainAxisSpacing,
        childAspectRatio: 1,
      ),
      itemCount: episodes.length,
      itemBuilder: (context, index) {
        final episode = episodes[index];
        final selected = episode.id == selectedItemId;
        final played =
            _cupertinoPlayedOverrides[episode.id] ?? episode.isPlayed;
        final hasResume = episode.hasResume;
        final borderColor = selected
            ? selectionColor
            : hasResume
            ? selectionColor.withValues(alpha: .55)
            : null;
        return Semantics(
          button: onSelectItem != null,
          selected: selected,
          label: '${_episodeCode(context, episode)} ${episode.name}',
          onTap: onSelectItem == null ? null : () => onSelectItem(episode),
          child: cupertino.CupertinoButton(
            padding: EdgeInsets.zero,
            minimumSize: Size.zero,
            onPressed: onSelectItem == null
                ? null
                : () => onSelectItem(episode),
            child: SizedBox.expand(
              child: CoveCupertinoLiquidSurface(
                radius: 12,
                elevated: false,
                borderColor: borderColor,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Center(
                      child: Text(
                        '${episode.indexNumber ?? index + 1}',
                        style: CoveCupertinoTypography.body(context).copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: played
                              ? CoveCupertinoColors.secondaryText(context)
                              : CoveCupertinoColors.primaryText(context),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    if (played)
                      const Positioned(
                        top: 5,
                        right: 5,
                        child: Icon(
                          cupertino.CupertinoIcons.checkmark_circle_fill,
                          size: 14,
                          color: Color(0xFF34C759),
                        ),
                      ),
                    if (hasResume)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: ClipRSuperellipse(
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(12),
                          ),
                          child: FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor:
                                (episode.resumeTicks! /
                                        (episode.runtimeTicks ??
                                            episode.resumeTicks!))
                                    .clamp(0.0, 1.0),
                            child: ColoredBox(
                              color: selectionColor,
                              child: const SizedBox(height: 3),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _cupertinoSourceSection(
    BuildContext context,
    MediaDetail detail,
    PlaybackMediaSource? selectedSource,
  ) {
    final canOpenOtherSources =
        detail.isPlayable && onOpenCupertinoSources != null;
    final otherSources = <_VisibleOtherSource>[
      for (final entry
          in otherSourceSearchResult?.entries ?? const <OtherPlaybackSource>[])
        for (final source in entry.mediaSources)
          if (entry.server.id != server.id ||
              entry.item.id != detail.id ||
              detail.mediaVersions.every((version) => version.id != source.id))
            (entry: entry, source: source),
    ];
    final cards =
        <({
          PlaybackMediaSource source,
          OtherPlaybackSource? otherSource,
          bool isCurrentServer,
          bool selected,
        })>[
          for (final version in detail.mediaVersions)
            (
              source: version,
              otherSource: null,
              isCurrentServer: true,
              selected: version.id == selectedSource?.id,
            ),
          for (final item in otherSources)
            (
              source: item.source!,
              otherSource: item.entry,
              isCurrentServer: false,
              selected: false,
            ),
        ];
    cards.sort((left, right) {
      if (left.selected != right.selected) return left.selected ? -1 : 1;
      final quality = comparePlaybackMediaSourceQuality(left.source, right.source);
      if (quality != 0) return quality;
      if (left.isCurrentServer != right.isCurrentServer) {
        return left.isCurrentServer ? -1 : 1;
      }
      final leftServer =
          left.otherSource?.server.displayName ?? server.displayName;
      final rightServer =
          right.otherSource?.server.displayName ?? server.displayName;
      return leftServer.toLowerCase().compareTo(rightServer.toLowerCase());
    });
    final bestIndex = findBestPlaybackSourceIndex([
      for (final card in cards) card.source,
    ]);
    final searching = otherSourceSearchInProgress;
    final textScale = (MediaQuery.textScalerOf(context).scale(15) / 15)
        .clamp(1.0, double.infinity);
    final sourceCardHeight = 126.0 * textScale;
    final totalCount = cards.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _cupertinoDetailSectionTitle(context, '资源')),
            if (detail.mediaVersions.isNotEmpty || canOpenOtherSources)
              cupertino.CupertinoButton(
                minimumSize: const Size(44, 38),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                onPressed: onOpenCupertinoSources == null
                    ? null
                    : () => unawaited(onOpenCupertinoSources!.call(detail)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      totalCount > 1
                          ? '${context.l10n.text('查看全部')} ($totalCount)'
                          : context.l10n.text('筛选资源'),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: CoveCupertinoColors.primaryText(
                          context,
                        ).withValues(alpha: 0.82),
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      cupertino.CupertinoIcons.chevron_right,
                      size: 14,
                      color: CoveCupertinoColors.primaryText(
                        context,
                      ).withValues(alpha: 0.65),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (totalCount > 0)
          SizedBox(
            height: sourceCardHeight,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: totalCount,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final card = cards[index];
                final source = card.source;
                final isCurrentServer = card.isCurrentServer;
                final otherSource = card.otherSource;
                return SizedBox(
                  width: (MediaQuery.sizeOf(context).width * .46)
                      .clamp(172.0, 236.0) * textScale,
                  child: _cupertinoSourceCard(
                    context,
                    source,
                    sourceServer: otherSource?.server,
                    isBest: bestIndex == index,
                    selected: card.selected,
                    onPressed: isCurrentServer
                        ? onSelectVersion == null
                              ? null
                              : () => onSelectVersion!(source)
                        : () => unawaited(
                            onSelectOtherSource(
                              _OtherPlaybackSourceSelection(
                                entry: otherSource!,
                                mediaSource: source,
                              ),
                            ),
                          ),
                  ),
                );
              },
            ),
          ),
        if (searching && otherSources.isEmpty) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              const cupertino.CupertinoActivityIndicator(radius: 8),
              const SizedBox(width: 8),
              Text(
                '正在查找其他来源',
                style: CoveCupertinoTypography.metadata(context),
              ),
            ],
          ),
        ],
        if (otherSourceSearchFailed && otherSources.isEmpty) ...[
          const SizedBox(height: 10),
          Text('暂时无法查找其他来源', style: CoveCupertinoTypography.metadata(context)),
        ],
        if (selectedSource == null && !searching)
          const CoveCupertinoStatus(message: '当前版本暂无资源信息'),
      ],
    );
  }

  Widget _cupertinoSourceCard(
    BuildContext context,
    PlaybackMediaSource source, {
    required bool selected,
    required VoidCallback? onPressed,
    Server? sourceServer,
    bool isBest = false,
    bool compact = false,
  }) {
    final resolvedServer = sourceServer ?? server;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primaryText = CoveCupertinoColors.primaryText(context);
    final secondaryText = CoveCupertinoColors.secondaryText(context);

    final resTag = _compactResolutionLabel(source);
    final rangeBadge = _compactRangeBadge(source);
    final codecTag = source.videoCodec?.trim().isNotEmpty == true
        ? source.videoCodec!.trim().toUpperCase()
        : null;
    final containerTag = source.container?.trim().isNotEmpty == true
        ? source.container!.trim().toUpperCase()
        : null;
    final audioCodec =
        source.audioTracks.firstOrNull?.codec?.trim().isNotEmpty == true
        ? source.audioTracks.first.codec!.trim().toUpperCase()
        : null;

    final microTags = <String>[
      ?resTag,
      if (rangeBadge != null) rangeBadge.label,
      ?codecTag,
      ?audioCodec,
      if (audioCodec == null && containerTag != null) containerTag,
    ];

    final sizeLabel = (source.sizeBytes ?? 0) > 0
        ? _mediaSourceSizeLabel(source.sizeBytes!)
        : null;
    final bitrateLabel = (source.bitrate ?? 0) > 0
        ? _technicalBitrateLabel(source.bitrate!)
        : null;
    final fpsLabel =
        source.videoFrameRate != null && source.videoFrameRate! > 0
        ? _compactFpsLabel(source.videoFrameRate!)
        : null;

    final bgColor = selected
        ? (dark
              ? Colors.white.withValues(alpha: 0.14)
              : Colors.black.withValues(alpha: 0.08))
        : (dark
              ? Colors.white.withValues(alpha: 0.075)
              : Colors.black.withValues(alpha: 0.04));
    final edgeColor = selected
        ? (dark
              ? Colors.white.withValues(alpha: 0.28)
              : Colors.black.withValues(alpha: 0.18))
        : (dark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06));

    final card = DecoratedBox(
      decoration: ShapeDecoration(
        color: bgColor,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: edgeColor, width: selected ? 0.9 : 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
          children: [
            Row(
              children: [
                _OtherSourceServerIcon(server: resolvedServer, size: 24),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    resolvedServer.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: primaryText,
                    ),
                  ),
                ),
                if (isBest) ...[
                  const SizedBox(width: 6),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0x2EFFC857),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 6.5,
                        vertical: 2.5,
                      ),
                      child: Text(
                        '★ 最佳',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          height: 1.1,
                          color: Color(0xFFFFD166),
                        ),
                      ),
                    ),
                  ),
                ],
                if (selected) ...[
                  const SizedBox(width: 6),
                  const Icon(
                    cupertino.CupertinoIcons.checkmark_circle_fill,
                    size: 17,
                    color: Color(0xFF34C759),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 9),
            if (microTags.isNotEmpty || fpsLabel != null)
              Text(
                [...microTags, ?fpsLabel].join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: CoveTextStyle.caption2.of(context).copyWith(color: primaryText),
              ),
            if (source.label.trim().isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                source.label.trim(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: secondaryText,
                ),
              ),
            ],
            if (!compact) const Spacer(),
            if (compact) const SizedBox(height: 8),
            if (sizeLabel != null || bitrateLabel != null)
              Row(
                children: [
                  if (sizeLabel != null) ...[
                    Icon(
                      cupertino.CupertinoIcons.archivebox,
                      size: 12.5,
                      color: secondaryText,
                    ),
                    const SizedBox(width: 3.5),
                    Text(
                      sizeLabel,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: secondaryText,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                  if (sizeLabel != null && bitrateLabel != null)
                    const SizedBox(width: 10),
                  if (bitrateLabel != null) ...[
                    Icon(
                      cupertino.CupertinoIcons.waveform,
                      size: 12.5,
                      color: secondaryText,
                    ),
                    const SizedBox(width: 3.5),
                    Flexible(
                      child: Text(
                        bitrateLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: secondaryText,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
    return Semantics(
      selected: selected,
      child: Padding(
        padding: EdgeInsets.only(bottom: compact ? 10 : 0),
        child: cupertino.CupertinoButton(
          padding: EdgeInsets.zero,
          alignment: Alignment.topLeft,
          onPressed: onPressed,
          child: SizedBox(
            width: double.infinity,
            height: compact ? null : double.infinity,
            child: card,
          ),
        ),
      ),
    );
  }

  bool _isCurrentCupertinoSource(
    PlaybackMediaSource source,
    String? detailId,
    String serverId,
    String serverUrl,
  ) {
    if (!mounted ||
        server.id != serverId ||
        server.url != serverUrl ||
        (_cupertinoSelectedEpisode != null &&
            _cupertinoSelectedEpisodeDetail == null)) {
      return false;
    }
    final current = _cupertinoSelectedEpisodeDetail ?? detail;
    if (current?.id != detailId) return false;
    final activeSource =
        current?.mediaVersions
            .where((candidate) => candidate.id == selectedMediaSourceId)
            .firstOrNull ??
        current?.mediaVersions.firstOrNull;
    return activeSource?.id == source.id;
  }

  Future<void> _showCupertinoAudioPicker(
    PlaybackMediaSource source,
    BuildContext anchorContext,
  ) async {
    final detailId = (_cupertinoSelectedEpisodeDetail ?? detail)?.id;
    final serverId = server.id;
    final serverUrl = server.url;
    if (!_isCurrentCupertinoSource(source, detailId, serverId, serverUrl)) {
      return;
    }
    final tracks = source.selectableAudioTracks;
    if (tracks.isEmpty && source.audioTracks.isEmpty) return;
    final options = <int, String>{
      -1: tracks.length == 1
          ? '默认 · ${tracks.first.label}'
          : '服务端默认',
      if (tracks.length > 1)
        for (final track in tracks) track.index!: track.label
      else if (tracks.isEmpty)
        for (var i = 0; i < source.audioTracks.length; i++)
          -(10 + i): source.audioTracks[i].label,
    };
    final selected = await showCoveCupertinoPicker<int>(
      context,
      title: '音轨',
      options: options,
      selected: selectedAudioStreamIndex ?? -1,
      anchorContext: anchorContext,
    );
    if (selected == null ||
        selected < -1 ||
        !_isCurrentCupertinoSource(source, detailId, serverId, serverUrl)) {
      return;
    }
    onSelectAudioTrack(
      selected == -1
          ? null
          : tracks.where((track) => track.index == selected).firstOrNull,
    );
  }

  Future<void> _showCupertinoSubtitlePicker(
    PlaybackMediaSource source,
    BuildContext anchorContext,
  ) async {
    final detailId = (_cupertinoSelectedEpisodeDetail ?? detail)?.id;
    final serverId = server.id;
    final serverUrl = server.url;
    if (!_isCurrentCupertinoSource(source, detailId, serverId, serverUrl)) {
      return;
    }
    final tracks = source.selectableSubtitleTracks;
    final options = <int, String>{
      -1: tracks.isEmpty ? '无内嵌或外挂字幕' : '服务端默认',
      -2: '关闭字幕',
      for (final track in tracks) track.index!: track.label,
      if (tracks.length > 1) -99: '设置副字幕…',
    };
    final selected = await showCoveCupertinoPicker<int>(
      context,
      title: '字幕',
      options: options,
      selected: subtitleSelectionDisabled
          ? -2
          : selectedSubtitleStreamIndex ?? -1,
      anchorContext: anchorContext,
    );
    if (selected == null ||
        !_isCurrentCupertinoSource(source, detailId, serverId, serverUrl)) {
      return;
    }
    if (selected == -99) {
      if (anchorContext.mounted) {
        await _showCupertinoSecondarySubtitlePicker(source, anchorContext);
      }
      return;
    }
    if (selected == -1) {
      onUseServerDefaultSubtitle();
    } else if (selected == -2) {
      onDisableSubtitle();
    } else {
      onSelectSubtitleTrack(
        tracks.where((track) => track.index == selected).firstOrNull,
      );
    }
  }

  Future<void> _showCupertinoSecondarySubtitlePicker(
    PlaybackMediaSource source,
    BuildContext anchorContext,
  ) async {
    final detailId = (_cupertinoSelectedEpisodeDetail ?? detail)?.id;
    final serverId = server.id;
    final serverUrl = server.url;
    if (!_isCurrentCupertinoSource(source, detailId, serverId, serverUrl)) {
      return;
    }
    final tracks = source.selectableSubtitleTracks
        .where((track) => track.index != selectedSubtitleStreamIndex)
        .toList(growable: false);
    if (tracks.isEmpty) return;
    final options = <int, String>{
      -1: '不启用副字幕',
      for (final track in tracks) track.index!: track.label,
    };
    final selected = await showCoveCupertinoPicker<int>(
      context,
      title: '副字幕',
      options: options,
      selected: selectedSecondarySubtitleStreamIndex ?? -1,
      anchorContext: anchorContext,
    );
    if (selected == null ||
        !_isCurrentCupertinoSource(source, detailId, serverId, serverUrl)) {
      return;
    }
    onSelectSecondarySubtitleTrack(
      selected == -1
          ? null
          : tracks.where((track) => track.index == selected).firstOrNull,
    );
  }

  Widget _cupertinoPeopleSection(BuildContext context, MediaDetail detail) {
    final people = detail.people
        .where((person) => person.name.trim().isNotEmpty)
        .toList(growable: false);
    final textScale = MediaQuery.textScalerOf(context).scale(12) / 12;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _cupertinoDetailSectionTitle(context, '演职人员'),
        const SizedBox(height: 12),
        SizedBox(
          height: 102 + 46 * textScale.clamp(1.0, 1.8),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: people.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final person = people[index];
              final image = !person.hasId || person.primaryImageTag == null
                  ? null
                  : MediaImageRequest.primaryForId(
                      server,
                      itemId: person.id!,
                      primaryImageTag: person.primaryImageTag,
                      imageBaseUrl: person.imageBaseUrl,
                      role: MediaImageRole.poster,
                      quality: AppDisplayLayoutScope.imageQualityOf(context),
                      maxHeight: 240,
                    );
              final subtitle = person.role?.trim().isNotEmpty == true
                  ? person.role!.trim()
                  : _creditTypeLabel(context, person.type);
              return SizedBox(
                width: 82,
                child: cupertino.CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: onOpenPerson == null || !person.hasId
                      ? null
                      : () => onOpenPerson!(person),
                  child: Column(
                    children: [
                      SizedBox(
                        width: 78,
                        height: 96,
                        child: ClipRSuperellipse(
                          borderRadius: BorderRadius.circular(16),
                          child: image == null
                              ? ColoredBox(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  child: Icon(
                                    cupertino.CupertinoIcons.person_fill,
                                    size: 28,
                                    color: CoveCupertinoColors.secondaryText(
                                      context,
                                    ),
                                  ),
                                )
                              : _cupertinoRemoteImage(context, image),
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        person.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: CoveTextStyle.caption1
                            .of(context, emphasized: true)
                            .copyWith(
                              fontWeight: FontWeight.w700,
                              color: CoveCupertinoColors.primaryText(context),
                            ),
                      ),
                      if (subtitle != null && subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: CoveTextStyle.caption2.of(context).copyWith(
                            color: CoveCupertinoColors.secondaryText(context),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _cupertinoArtworkSection(BuildContext context, MediaDetail detail) {
    final quality = AppDisplayLayoutScope.imageQualityOf(context);
    final backdropTag = detail.backdropImageTag?.trim();
    final parentBackdropId = detail.parentBackdropItemId?.trim();
    final parentBackdropTag = detail.parentBackdropImageTag?.trim();
    final backdrop = backdropTag?.isNotEmpty == true
        ? MediaImageRequest.backdrop(
            server,
            detail,
            role: MediaImageRole.detailHero,
            quality: quality,
          )
        : parentBackdropId?.isNotEmpty == true &&
              parentBackdropTag?.isNotEmpty == true
        ? MediaImageRequest.backdropForId(
            server,
            itemId: parentBackdropId!,
            backdropImageTag: parentBackdropTag!,
            imageBaseUrl: detail.imageBaseUrl,
            role: MediaImageRole.detailHero,
            quality: quality,
          )
        : null;
    final primaryTag = detail.primaryImageTag?.trim();
    final seriesId = detail.seriesId?.trim();
    final seriesPrimaryTag = detail.seriesPrimaryImageTag?.trim();
    final poster = primaryTag?.isNotEmpty == true
        ? MediaImageRequest.primary(
            server,
            detail,
            role: MediaImageRole.poster,
            quality: quality,
          )
        : seriesId?.isNotEmpty == true && seriesPrimaryTag?.isNotEmpty == true
        ? MediaImageRequest.primaryForId(
            server,
            itemId: seriesId!,
            primaryImageTag: seriesPrimaryTag,
            imageBaseUrl: detail.imageBaseUrl,
            role: MediaImageRole.poster,
            quality: quality,
          )
        : null;
    if (backdrop == null && poster == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _cupertinoDetailSectionTitle(context, '艺术图'),
        const SizedBox(height: 12),
        SizedBox(
          height: (MediaQuery.sizeOf(context).width * .46).clamp(160.0, 240.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (backdrop != null)
                Expanded(
                  flex: 5,
                  child: ClipRSuperellipse(
                    borderRadius: BorderRadius.circular(14),
                    child: _cupertinoRemoteImage(context, backdrop),
                  ),
                ),
              if (poster != null) ...[
                if (backdrop != null) const SizedBox(width: 12),
                Expanded(
                  flex: backdrop == null ? 5 : 2,
                  child: ClipRSuperellipse(
                    borderRadius: BorderRadius.circular(14),
                    child: _cupertinoRemoteImage(context, poster),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _cupertinoRailSection(
    BuildContext context, {
    required String title,
    required List<MediaItem> items,
    required ValueChanged<MediaItem> onOpen,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _cupertinoDetailSectionTitle(context, title),
      const SizedBox(height: 12),
      SizedBox(
        height:
            CoveCupertinoTokens.posterCardWidth /
                CoveCupertinoTokens.posterAspectRatio +
            48,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          itemCount: items.length,
          separatorBuilder: (_, _) =>
              const SizedBox(width: CoveCupertinoTokens.posterCardSpacing),
          itemBuilder: (context, index) => _cupertinoMediaCard(
            context,
            items[index],
            onTap: () => onOpen(items[index]),
          ),
        ),
      ),
    ],
  );

  Widget _cupertinoMediaCard(
    BuildContext context,
    MediaItem item, {
    required VoidCallback? onTap,
    bool landscape = false,
    double? cardWidth,
    bool compact = false,
    double? compactImageWidth,
    bool selected = false,
    bool? playedOverride,
  }) {
    final quality = AppDisplayLayoutScope.imageQualityOf(context);
    final candidates = landscape && item.type == 'Episode'
        ? MediaImageRequest.episodeCandidates(
            server,
            item,
            quality: quality,
            fallbackSeries: contextDetail ?? detail,
          )
        : [
            MediaImageRequest.bestAvailable(
              server,
              item,
              landscape: landscape,
              role: landscape ? MediaImageRole.episode : MediaImageRole.poster,
              quality: quality,
            ),
          ];
    final width =
        cardWidth ??
        (landscape
            ? CoveCupertinoTokens.landscapeCardWidth
            : CoveCupertinoTokens.posterCardWidth);
    final imageWidth = compact ? (compactImageWidth ?? 112.0) : width;
    final imageHeight = landscape
        ? imageWidth / CoveCupertinoTokens.landscapeAspectRatio
        : imageWidth / CoveCupertinoTokens.posterAspectRatio;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final activeBorderColor = dark
        ? Colors.white.withValues(alpha: 0.90)
        : CoveCupertinoColors.selectionAccent(context);
    final artwork = Container(
      width: imageWidth,
      height: imageHeight,
      decoration: ShapeDecoration(
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(13),
          side: selected
              ? BorderSide(color: activeBorderColor, width: 1.8)
              : BorderSide.none,
        ),
      ),
      padding: selected ? const EdgeInsets.all(2) : EdgeInsets.zero,
      child: ClipRSuperellipse(
        borderRadius: BorderRadius.circular(selected ? 11 : 13),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _CupertinoFallbackRemoteImage(candidates: candidates),
            if (item.type == 'Episode' && (playedOverride ?? item.isPlayed))
              Positioned(
                top: 7,
                right: 7,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    color: Color(0xE634C759),
                    shape: BoxShape.circle,
                  ),
                  child: const SizedBox.square(
                    dimension: 20,
                    child: Icon(
                      cupertino.CupertinoIcons.check_mark,
                      size: 12.5,
                      color: cupertino.CupertinoColors.white,
                    ),
                  ),
                ),
              ),
            if (item.hasResume)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 32,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0xB3000000)],
                    ),
                  ),
                ),
              ),
            if ((item.resumeTicks ?? 0) > 0 && (item.runtimeTicks ?? 0) > 0)
              Positioned(
                left: 8,
                right: 8,
                bottom: 7,
                child: ClipRSuperellipse(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    minHeight: 3,
                    value: (item.resumeTicks! / item.runtimeTicks!).clamp(
                      0.0,
                      1.0,
                    ),
                    color: cupertino.CupertinoColors.white,
                    backgroundColor: const Color(0x59FFFFFF),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    final epNumStr = item.indexNumber?.toString().padLeft(2, '0');
    final information = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.type == 'Episode' && epNumStr != null
              ? 'E$epNumStr · ${item.name}'
              : item.name,
          maxLines: compact ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: CoveTextStyle.subheadline
              .of(context, emphasized: true)
              .copyWith(
                fontWeight: FontWeight.w700,
                color: CoveCupertinoColors.primaryText(context),
              ),
        ),
        if (landscape) ...[
          const SizedBox(height: 3),
          Text(
            [
              ?_episodeDurationLabel(item),
              if (item.premiereDate?.isNotEmpty == true)
                item.premiereDate!.split('T').first
              else if (item.year != null)
                '${item.year}',
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CoveTextStyle.caption1.of(context).copyWith(
              color: CoveCupertinoColors.secondaryText(context),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (item.overview?.trim().isNotEmpty == true)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                item.overview!.trim(),
                maxLines: compact ? 2 : 2,
                overflow: TextOverflow.ellipsis,
                style: CoveTextStyle.footnote.of(context).copyWith(
                  height: 1.38,
                  color: CoveCupertinoColors.secondaryText(context),
                ),
              ),
            ),
        ],
      ],
    );
    final card = SizedBox(
      width: width,
      child: cupertino.CupertinoButton(
        padding: EdgeInsets.zero,
        alignment: Alignment.topLeft,
        onPressed: onTap,
        child: compact
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  artwork,
                  const SizedBox(width: 12),
                  Expanded(child: information),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [artwork, const SizedBox(height: 8), information],
              ),
      ),
    );
    if (onTap == null) return card;
    return CupertinoMediaMenu(
      server: server,
      item: item,
      played: playedOverride ?? _cupertinoPlayedOverrides[item.id],
      favorite: _cupertinoFavoriteOverrides[item.id],
      onFavorite: (value) => _setCupertinoFavorite(item, value),
      onPlayed: (value) => _setCupertinoPlayed(item, value),
      child: card,
    );
  }

  Widget _cupertinoLinksSection(
    BuildContext context,
    List<MediaDetailLinkItem> links,
  ) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primaryText = CoveCupertinoColors.primaryText(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _cupertinoDetailSectionTitle(context, '链接'),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < links.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => unawaited(
                      launchUrl(
                        links[i].uri,
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                    child: Ink(
                      decoration: BoxDecoration(
                        color: dark
                            ? Colors.black.withValues(alpha: 0.22)
                            : Colors.black.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: dark
                              ? Colors.white.withValues(alpha: 0.09)
                              : Colors.black.withValues(alpha: 0.07),
                          width: 0.5,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 9,
                        ),
                        child: Text(
                          links[i].label,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: primaryText.withValues(alpha: 0.92),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _cupertinoTechnicalSection(
    BuildContext context,
    MediaDetailInfoModel info,
  ) {
    if (info.isEmpty) return const SizedBox.shrink();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primaryText = CoveCupertinoColors.primaryText(context);
    final secondaryText = CoveCupertinoColors.secondaryText(context);
    final cardColor = dark
        ? Colors.black.withValues(alpha: 0.22)
        : Colors.black.withValues(alpha: 0.045);
    final borderColor = dark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);

    IconData iconForKind(MediaDetailInfoCardKind kind) => switch (kind) {
      MediaDetailInfoCardKind.video => cupertino.CupertinoIcons.videocam,
      MediaDetailInfoCardKind.audio => cupertino.CupertinoIcons.volume_up,
      MediaDetailInfoCardKind.subtitle =>
        cupertino.CupertinoIcons.captions_bubble,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _cupertinoDetailSectionTitle(context, '媒体信息'),
        const SizedBox(height: 12),
        if (info.cards.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < info.cards.length; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    SizedBox(
                      width: 236,
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: cardColor,
                          shape: RoundedSuperellipseBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: borderColor, width: 0.5),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    iconForKind(info.cards[i].kind),
                                    size: 16,
                                    color: primaryText.withValues(alpha: 0.88),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      info.cards[i].title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: primaryText,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              for (final field in info.cards[i].fields)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 3,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        field.$1,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: secondaryText,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          field.$2,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: primaryText.withValues(
                                              alpha: 0.88,
                                            ),
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        if (info.footerLines.isNotEmpty) ...[
          if (info.cards.isNotEmpty) const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: cardColor,
                shape: RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: borderColor, width: 0.5),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Text(
                  info.footerLines.join('\n'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.5,
                    color: primaryText.withValues(alpha: 0.86),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _cupertinoRemoteImage(BuildContext context, MediaImageRequest image) =>
      CachedNetworkImage(
        imageUrl: image.uri.toString(),
        httpHeaders: image.headers,
        cacheKey: image.cacheKey,
        cacheManager: CoveImageCacheManager.instance,
        fit: BoxFit.cover,
        placeholder: (_, _) => ColoredBox(
          color: Colors.white.withValues(alpha: 0.06),
        ),
        errorWidget: (_, _, _) => ColoredBox(
          color: Colors.white.withValues(alpha: 0.06),
          child: Icon(
            cupertino.CupertinoIcons.film,
            color: cupertino.CupertinoColors.tertiaryLabel.resolveFrom(context),
          ),
        ),
      );

  List<CoveCupertinoAnchoredMenuItem<_CupertinoDetailMenuAction>>
  _cupertinoDetailMenuItems({
    required Future<void> Function()? downloadAction,
    required bool isBatchDownload,
    required PlaybackMediaSource? source,
  }) {
    final selectedEpisode = _cupertinoSelectedEpisode;
    final pendingEpisode =
        selectedEpisode != null && _cupertinoSelectedEpisodeDetail == null;
    final originalActionTarget =
        selectedEpisode == null || selectedEpisode.id == widget.detail?.id;
    final currentEngine = widget.playerEngine;
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final engineChildren = [
      CoveCupertinoAnchoredMenuItem(
        value: _CupertinoDetailMenuAction.engineAutomatic,
        label: context.l10n.text('自动'),
        selected: currentEngine == PlayerEnginePreference.automatic,
        useCircleCheckmark: true,
      ),
      CoveCupertinoAnchoredMenuItem(
        value: _CupertinoDetailMenuAction.engineMpv,
        label: 'MPV',
        selected: currentEngine == PlayerEnginePreference.mpv,
        useCircleCheckmark: true,
      ),
      CoveCupertinoAnchoredMenuItem(
        value: _CupertinoDetailMenuAction.engineMdk,
        label: 'MDK',
        selected: currentEngine == PlayerEnginePreference.mdk,
        useCircleCheckmark: true,
      ),
      if (isAndroid)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.engineExo,
          label: 'EXO',
          selected: currentEngine == PlayerEnginePreference.exoPlayer,
          useCircleCheckmark: true,
        ),
    ];
    final hasRestart =
        !pendingEpisode &&
        (_cupertinoSelectedEpisodeDetail != null || onPlay != null);
    final hasTracks =
        source != null &&
        (source.selectableAudioTracks.length > 1 ||
            source.selectableSubtitleTracks.isNotEmpty);
    var separatedSecondarySection = false;
    bool nextNeedsSeparator() {
      if (separatedSecondarySection) return false;
      separatedSecondarySection = true;
      return true;
    }

    return [
      if (widget.onSwitchRoute != null)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.switchRoute,
          label: context.l10n.text('切换线路'),
          icon: cupertino.CupertinoIcons.arrow_branch,
        ),
      CoveCupertinoAnchoredMenuItem(
        value: _CupertinoDetailMenuAction.playerEngineMenu,
        label: context.l10n.text('播放引擎'),
        icon: cupertino.CupertinoIcons.gear,
        submenuTitle: context.l10n.text('播放引擎'),
        children: engineChildren,
      ),
      if (originalActionTarget && onCast != null)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.cast,
          label: context.l10n.text('投屏'),
          icon: cupertino.CupertinoIcons.tv,
        ),
      CoveCupertinoAnchoredMenuItem(
        value: _CupertinoDetailMenuAction.refresh,
        label: context.l10n.text('刷新'),
        icon: cupertino.CupertinoIcons.refresh,
      ),
      if (hasRestart)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.restart,
          label: context.l10n.text('从头播放'),
          icon: cupertino.CupertinoIcons.arrow_counterclockwise,
          separatorBefore: nextNeedsSeparator(),
        ),
      if (source != null && source.selectableAudioTracks.length > 1)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.audio,
          label: context.l10n.text('音轨'),
          icon: cupertino.CupertinoIcons.waveform,
          separatorBefore: nextNeedsSeparator(),
        ),
      if (source != null && source.selectableSubtitleTracks.isNotEmpty)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.subtitle,
          label: context.l10n.text('字幕'),
          icon: cupertino.CupertinoIcons.captions_bubble,
          separatorBefore: !hasRestart && source.selectableAudioTracks.length <= 1
              ? nextNeedsSeparator()
              : false,
        ),
      if (source != null && source.selectableSubtitleTracks.length > 1)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.secondarySubtitle,
          label: context.l10n.text('副字幕'),
          icon: cupertino.CupertinoIcons.text_bubble,
        ),
      if (originalActionTarget && onExternalPlay != null)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.externalPlayer,
          label: context.l10n.text('外部播放器播放'),
          icon: cupertino.CupertinoIcons.play_rectangle,
          separatorBefore: hasTracks ? true : nextNeedsSeparator(),
        ),
      if (downloadAction != null &&
          (originalActionTarget || isBatchDownload) &&
          !isUpdatingOfflineDownload &&
          !isPreparingOfflineDownloadPlan)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.download,
          label: _offlineActionLabel(
            context.l10n,
            offlineDownload,
            isBatchDownload: isBatchDownload,
          ),
          icon: cupertino.CupertinoIcons.arrow_down_circle,
          separatorBefore: nextNeedsSeparator(),
        ),
      if (!originalActionTarget && onOpenChild != null)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.openSelectedEpisode,
          label: context.l10n.text('打开所选分集详情'),
          icon: cupertino.CupertinoIcons.arrow_right_square,
          separatorBefore: nextNeedsSeparator(),
        ),
      if (onHideFromResume != null && !isResumeHidden)
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoDetailMenuAction.hideFromResume,
          label: context.l10n.text('从继续观看中移除'),
          icon: cupertino.CupertinoIcons.clear_circled,
          separatorBefore: nextNeedsSeparator(),
        ),
    ];
  }

  Future<void> _showCupertinoDetailMenu(
    BuildContext anchorContext,
    List<CoveCupertinoAnchoredMenuItem<_CupertinoDetailMenuAction>> items,
    Future<void> Function()? downloadAction,
    PlaybackMediaSource? source,
  ) async {
    final targetId = _cupertinoSelectedEpisode?.id ?? widget.detail?.id;
    final serverId = server.id;
    final serverUrl = server.url;
    final action =
        await showCoveCupertinoAnchoredMenu<_CupertinoDetailMenuAction>(
          context,
          anchorContext: anchorContext,
          barrierLabel: context.l10n.text('关闭更多操作'),
          items: items,
        );
    if (!mounted ||
        action == null ||
        server.id != serverId ||
        server.url != serverUrl ||
        (_cupertinoSelectedEpisode?.id ?? widget.detail?.id) != targetId) {
      return;
    }
    switch (action) {
      case _CupertinoDetailMenuAction.switchRoute:
        await widget.onSwitchRoute?.call();
        break;
      case _CupertinoDetailMenuAction.playerEngineMenu:
        break;
      case _CupertinoDetailMenuAction.engineAutomatic:
        await widget.onSelectPlayerEngine(PlayerEnginePreference.automatic);
        break;
      case _CupertinoDetailMenuAction.engineMpv:
        await widget.onSelectPlayerEngine(PlayerEnginePreference.mpv);
        break;
      case _CupertinoDetailMenuAction.engineMdk:
        await widget.onSelectPlayerEngine(PlayerEnginePreference.mdk);
        break;
      case _CupertinoDetailMenuAction.engineExo:
        await widget.onSelectPlayerEngine(PlayerEnginePreference.exoPlayer);
        break;
      case _CupertinoDetailMenuAction.restart:
        final episode = _cupertinoSelectedEpisodeDetail;
        if (episode == null) {
          onPlay?.call(true);
        } else {
          await onPlayCupertinoDetail(episode, true);
        }
        break;
      case _CupertinoDetailMenuAction.refresh:
        onRetry();
        break;
      case _CupertinoDetailMenuAction.externalPlayer:
        await onExternalPlay?.call();
        break;
      case _CupertinoDetailMenuAction.cast:
        await onCast?.call();
        break;
      case _CupertinoDetailMenuAction.download:
        if (downloadAction != null) await downloadAction();
        break;
      case _CupertinoDetailMenuAction.hideFromResume:
        await onHideFromResume?.call();
        break;
      case _CupertinoDetailMenuAction.audio:
        if (source != null && anchorContext.mounted) {
          await _showCupertinoAudioPicker(source, anchorContext);
        }
        break;
      case _CupertinoDetailMenuAction.subtitle:
        if (source != null && anchorContext.mounted) {
          await _showCupertinoSubtitlePicker(source, anchorContext);
        }
        break;
      case _CupertinoDetailMenuAction.secondarySubtitle:
        if (source != null && anchorContext.mounted) {
          await _showCupertinoSecondarySubtitlePicker(source, anchorContext);
        }
        break;
      case _CupertinoDetailMenuAction.openSelectedEpisode:
        final episode = _cupertinoSelectedEpisode;
        if (episode != null && onOpenChild != null) {
          onOpenChild!(
            episode,
            playbackQueue: episodeQueue.isEmpty ? null : episodeQueue,
          );
        }
        break;
    }
  }

  Widget _buildFluentWindowsDetail(
    BuildContext context, {
    required MediaDetail? resolvedDetail,
    required Widget detailBody,
    required Widget? heroActions,
    required bool hasSeasonEpisodeBrowser,
    required Color backgroundColor,
    required String? ambientColorKey,
  }) => CoveWindowsFluentTheme(
    child: Builder(
      builder: (context) {
        final selectedSource = resolvedDetail?.mediaVersions
            .where((source) => source.id == selectedMediaSourceId)
            .firstOrNull;
        final effectiveSource =
            selectedSource ?? resolvedDetail?.mediaVersions.firstOrNull;
        final overview = resolvedDetail?.overview?.trim();
        final hasResume =
            resolvedDetail != null &&
            !isResumeHidden &&
            (resolvedDetail.hasResume ||
                resolvedDetail.playableItem?.hasResume == true);
        final compactHero = MediaQuery.heightOf(context) < 760;
        final heroHeight = (MediaQuery.heightOf(context) * .57)
            .clamp(380.0, 540.0)
            .toDouble();
        final ratingBadges = resolvedDetail == null
            ? const <CupertinoDetailRatingBadge>[]
            : _buildDetailRatingBadges(resolvedDetail);
        final brightness = Theme.of(context).brightness;
        final isDark = brightness == Brightness.dark;
        final pageBg = CoveWindowsFluentTokens.pageBackground(brightness);
        final ambientColor = _cinemaSurfaceColor;
        return ColoredBox(
          color: backgroundColor,
          child: CustomScrollView(
            key: const ValueKey('windows-detail-scroll'),
            slivers: [
              SliverToBoxAdapter(
                child: ConstrainedBox(
                  key: const ValueKey('windows-detail-hero'),
                  constraints: BoxConstraints(minHeight: heroHeight),
                  child: Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      Positioned.fill(
                        child: resolvedDetail == null
                          ? _DetailHeroPlaceholder(
                              loading: state == _DetailLoadState.loading,
                            )
                          : _DetailHero(
                              server: server,
                              detail: resolvedDetail,
                              showLogo: false,
                              backgroundColor: backgroundColor,
                              onImageReady: ambientColorKey == null
                                  ? null
                                  : (provider) => unawaited(
                                      _resolveWindowsAmbientColor(
                                        ambientColorKey,
                                        provider,
                                      ),
                                    ),
                            ),
                      ),
                      Positioned.fill(child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0.0, 0.24, 0.56, 0.86, 1.0],
                            colors: isDark
                                ? [
                                    const Color(0x36000000),
                                    Colors.transparent,
                                    backgroundColor.withValues(alpha: .46),
                                    backgroundColor.withValues(alpha: .94),
                                    backgroundColor,
                                  ]
                                : [
                                    backgroundColor.withValues(alpha: .20),
                                    backgroundColor.withValues(alpha: .68),
                                    backgroundColor.withValues(alpha: .88),
                                    backgroundColor.withValues(alpha: .94),
                                    backgroundColor,
                                  ],
                          ),
                        ),
                      )),
                      if (ambientColor != null)
                        Positioned.fill(child: AnimatedContainer(
                          duration: const Duration(milliseconds: 420),
                          curve: Curves.easeOutCubic,
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: const Alignment(-0.78, -0.42),
                              radius: 1.15,
                              colors: [
                                ambientColor.withValues(
                                  alpha: isDark ? 0.24 : 0.14,
                                ),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        )),
                      if (isDark)
                        const Positioned.fill(child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                              stops: [0.0, 0.50, 1.0],
                              colors: [
                                Color(0x88000000),
                                Color(0x28000000),
                                Color(0x00000000),
                              ],
                            ),
                          ),
                        )),
                      if (context.findAncestorWidgetOfExactType<
                              CoveWindowsContentNavigator>() == null)
                        PositionedDirectional(
                        start: 24,
                        top: 16,
                        child: CoveWindowsGlassSurface(
                          borderRadius: BorderRadius.circular(999),
                          color: CoveWindowsFluentTokens.glassSurface(
                            Theme.of(context).brightness,
                          ),
                          borderColor: CoveWindowsFluentTokens.cardBorderColor(
                            Theme.of(context).brightness,
                          ),
                          blur: 16,
                          child: IconTheme.merge(
                            data: IconThemeData(
                              color: Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? Colors.white
                                  : const Color(0xFF202020),
                            ),
                            child: _HeroActionButton(
                              key: const ValueKey('windows-detail-back'),
                              tooltip: context.l10n.text('返回'),
                              onPressed: () => Navigator.of(context).maybePop(),
                              icon: const Icon(Icons.arrow_back_rounded),
                            ),
                          ),
                        ),
                      ),
                      PositionedDirectional(
                        end: 24,
                        top: 16,
                        child: CoveWindowsGlassSurface(
                          borderRadius: BorderRadius.circular(999),
                          color: CoveWindowsFluentTokens.glassSurface(
                            Theme.of(context).brightness,
                          ),
                          borderColor: CoveWindowsFluentTokens.cardBorderColor(
                            Theme.of(context).brightness,
                          ),
                          blur: 16,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: IconTheme.merge(
                            data: IconThemeData(
                              color: Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? Colors.white
                                  : const Color(0xFF202020),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (hasSeasonEpisodeBrowser) ...[
                                  _HeroActionButton(
                                    tooltip: _seasonEpisodeLayoutTooltip(
                                      context,
                                      isGrid:
                                          _seasonEpisodeLayout ==
                                          _SeasonEpisodeLayout.grid,
                                    ),
                                    onPressed: _toggleSeasonEpisodeLayout,
                                    icon: Icon(
                                      _seasonEpisodeLayout ==
                                              _SeasonEpisodeLayout.grid
                                          ? Icons.format_list_bulleted_rounded
                                          : Icons.grid_view_rounded,
                                    ),
                                  ),
                                ],
                                if (widget.onSwitchRoute != null) ...[
                                  _HeroActionButton(
                                    key: const ValueKey(
                                      'windows-detail-switch-route',
                                    ),
                                    tooltip: context.l10n.text('切换线路'),
                                    onPressed: () =>
                                        unawaited(widget.onSwitchRoute!()),
                                    icon: const Icon(Icons.alt_route_rounded),
                                  ),
                                ],
                                _WindowsDetailEngineMenuButton(
                                  selectedEngine: widget.playerEngine,
                                  onSelectEngine: widget.onSelectPlayerEngine,
                                ),
                                _HeroActionButton(
                                  key: const ValueKey('windows-detail-refresh'),
                                  tooltip: context.l10n.text('刷新'),
                                  onPressed: onRetry,
                                  icon: const Icon(Icons.refresh_rounded),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (resolvedDetail == null) SizedBox(height: heroHeight),
                      if (resolvedDetail == null &&
                          state == _DetailLoadState.loading)
                        PositionedDirectional(
                          start: 32,
                          end: 32,
                          bottom: 24,
                          child: Align(
                            alignment: AlignmentDirectional.bottomCenter,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1200),
                              child: _WindowsDetailHeroSkeleton(
                                fallbackColor: pageBg,
                              ),
                            ),
                          ),
                        )
                      else if (resolvedDetail != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(32, 64, 32, 24),
                          child: Align(
                            alignment: AlignmentDirectional.bottomCenter,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1200),
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final wideHero = constraints.maxWidth >= 680;
                                  final detailsColumn = Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _WindowsDetailLogoOrTitle(
                                        server: server,
                                        detail: resolvedDetail,
                                      ),
                                      if (ratingBadges.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        _WindowsDetailRatingsRow(
                                          badges: ratingBadges,
                                        ),
                                      ],
                                      const SizedBox(height: 8),
                                      _WindowsDetailMetadata(
                                        detail: resolvedDetail,
                                        selectedSource: effectiveSource,
                                      ),
                                      if (!compactHero && resolvedDetail
                                          .studios
                                          .isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          '${context.l10n.text('工作室')} · '
                                          '${resolvedDetail.studios.take(4).join(' · ')}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: fluent.FluentTheme.of(context)
                                              .typography
                                              .caption
                                              ?.copyWith(
                                                color:
                                                    fluent.FluentTheme.of(
                                                          context,
                                                        )
                                                        .resources
                                                        .textFillColorSecondary,
                                              ),
                                        ),
                                      ],
                                      if (overview != null &&
                                          overview.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        Text(
                                          overview,
                                          maxLines: compactHero ? 2 : 3,
                                          overflow: TextOverflow.ellipsis,
                                          style: fluent.FluentTheme.of(context)
                                              .typography
                                              .body
                                              ?.copyWith(
                                                color:
                                                    fluent.FluentTheme.of(
                                                          context,
                                                        )
                                                        .resources
                                                        .textFillColorSecondary,
                                              ),
                                        ),
                                      ],
                                      if (onPlay != null) ...[
                                        const SizedBox(height: 16),
                                        _WindowsDetailPlaybackControls(
                                          sources: resolvedDetail.mediaVersions,
                                          selectedSource: effectiveSource,
                                          selectedAudioStreamIndex:
                                              selectedAudioStreamIndex,
                                          selectedSubtitleStreamIndex:
                                              selectedSubtitleStreamIndex,
                                          selectedSecondarySubtitleStreamIndex:
                                              selectedSecondarySubtitleStreamIndex,
                                          subtitleSelectionDisabled:
                                              subtitleSelectionDisabled,
                                          isStartingPlayback:
                                              isStartingPlayback,
                                          hasResume: hasResume,
                                          onPlay: onPlay,
                                          onSelectSource: onSelectVersion,
                                          onSelectAudioTrack:
                                              onSelectAudioTrack,
                                          onSelectSubtitleTrack:
                                              onSelectSubtitleTrack,
                                          onUseServerDefaultSubtitle:
                                              onUseServerDefaultSubtitle,
                                          onDisableSubtitle: onDisableSubtitle,
                                          onSelectSecondarySubtitleTrack:
                                              onSelectSecondarySubtitleTrack,
                                        ),
                                      ],
                                      if (heroActions != null) ...[
                                        const SizedBox(height: 12),
                                        heroActions,
                                      ],
                                    ],
                                  );
                                  return wideHero
                                        ? Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.end,
                                            children: [
                                              _WindowsDetailPosterCard(
                                                server: server,
                                                detail: resolvedDetail,
                                              ),
                                              const SizedBox(width: 24),
                                              Expanded(child: detailsColumn),
                                            ],
                                          )
                                        : detailsColumn;
                                },
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(32, 24, 32, 48),
                sliver: SliverToBoxAdapter(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1200),
                      child: detailBody,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}


class _CupertinoFallbackRemoteImage extends StatefulWidget {
  const _CupertinoFallbackRemoteImage({required this.candidates});

  final List<MediaImageRequest> candidates;

  @override
  State<_CupertinoFallbackRemoteImage> createState() =>
      _CupertinoFallbackRemoteImageState();
}

class _CupertinoFallbackRemoteImageState
    extends State<_CupertinoFallbackRemoteImage> {
  int _index = 0;

  @override
  void didUpdateWidget(covariant _CupertinoFallbackRemoteImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldFirst = oldWidget.candidates.firstOrNull?.cacheKey;
    final newFirst = widget.candidates.firstOrNull?.cacheKey;
    if (oldFirst != newFirst ||
        oldWidget.candidates.length != widget.candidates.length) {
      _index = 0;
    }
  }

  void _advance(int failedIndex) {
    if (!mounted || failedIndex != _index) return;
    if (_index + 1 < widget.candidates.length) {
      setState(() => _index++);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.candidates.isEmpty) {
      return ColoredBox(
        color: Colors.white.withValues(alpha: 0.06),
        child: Icon(
          cupertino.CupertinoIcons.film,
          color: cupertino.CupertinoColors.tertiaryLabel.resolveFrom(context),
        ),
      );
    }
    final activeIndex = _index.clamp(0, widget.candidates.length - 1);
    final request = widget.candidates[activeIndex];
    return CachedNetworkImage(
      key: ValueKey(request.cacheKey),
      imageUrl: request.uri.toString(),
      httpHeaders: request.headers,
      cacheKey: request.cacheKey,
      cacheManager: CoveImageCacheManager.instance,
      fit: BoxFit.cover,
      placeholder: (_, _) =>
          ColoredBox(color: Colors.white.withValues(alpha: 0.06)),
      errorWidget: (_, _, _) {
        if (activeIndex + 1 < widget.candidates.length) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _advance(activeIndex);
          });
          return ColoredBox(color: Colors.white.withValues(alpha: 0.06));
        }
        return ColoredBox(
          color: Colors.white.withValues(alpha: 0.06),
          child: Icon(
            cupertino.CupertinoIcons.film,
            color: cupertino.CupertinoColors.tertiaryLabel.resolveFrom(context),
          ),
        );
      },
    );
  }
}

class _CupertinoEpisodeQuickSearchSheet extends StatefulWidget {
  const _CupertinoEpisodeQuickSearchSheet({
    required this.useSharedSheet,
    required this.title,
    required this.episodes,
    required this.selectedEpisodeId,
    this.onOpenOtherSources,
  });

  final String title;
  final List<MediaItem> episodes;
  final String? selectedEpisodeId;
  final VoidCallback? onOpenOtherSources;
  final bool useSharedSheet;

  @override
  State<_CupertinoEpisodeQuickSearchSheet> createState() =>
      _CupertinoEpisodeQuickSearchSheetState();
}

class _CupertinoEpisodeQuickSearchSheetState
    extends State<_CupertinoEpisodeQuickSearchSheet> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<MediaItem> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.episodes;
    final numeric = q
        .replaceFirst(RegExp(r'^[e第]\s*'), '')
        .replaceFirst('集', '');
    return widget.episodes.where((ep) {
      final numStr = '${ep.indexNumber ?? ''}';
      final padded = ep.indexNumber?.toString().padLeft(2, '0') ?? '';
      return numStr == numeric ||
          padded == numeric ||
          numStr.contains(q) ||
          ep.name.toLowerCase().contains(q) ||
          (ep.overview?.toLowerCase().contains(q) ?? false);
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final shared = widget.useSharedSheet;
    final results = _filtered;
    final text = context.l10n;
    final foreground = shared
        ? CoveCupertinoColors.primaryText(context)
        : Colors.white;
    final secondary = shared
        ? CoveCupertinoColors.secondaryText(context)
        : Colors.white.withValues(alpha: .65);
    final selectedColor = shared ? foreground : const Color(0xFF64D2FF);
    final safeBottom = shared ? 0.0 : MediaQuery.paddingOf(context).bottom;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (shared)
          CoveModalHeader(
            title: text.text('分集快搜'),
            subtitle: widget.title,
          )
        else ...[
          const SizedBox(height: 10),
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.24),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 14, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '分集快搜 · ${widget.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                if (widget.onOpenOtherSources != null)
                  cupertino.CupertinoButton(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    minimumSize: Size.zero,
                    onPressed: widget.onOpenOtherSources,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        child: Text(
                          '跨服搜源',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: cupertino.CupertinoSearchTextField(
                  controller: _controller,
                  autofocus: true,
                  placeholder: text.text('输入集号（如 5）或集名搜索…'),
                  style: TextStyle(color: foreground, fontSize: 14.5),
                  placeholderStyle: TextStyle(color: secondary, fontSize: 14.5),
                  backgroundColor: shared
                      ? CoveCupertinoColors.groupedSurface(context)
                      : Colors.white.withValues(alpha: .09),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              if (shared && widget.onOpenOtherSources != null)
                cupertino.CupertinoButton(
                  padding: const EdgeInsets.only(left: 10, right: 2),
                  onPressed: widget.onOpenOtherSources,
                  child: Text(
                    text.text('跨服搜源'),
                    style: TextStyle(fontSize: 13, color: foreground),
                  ),
                ),
            ],
          ),
        ),
        Flexible(
          child: results.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 36),
                  child: Text(
                    text.text('未找到匹配分集'),
                    style: TextStyle(fontSize: 14, color: secondary),
                  ),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.fromLTRB(16, 4, 16, 16 + safeBottom),
                  itemCount: results.length,
                  separatorBuilder: (_, _) => Divider(
                    height: .5,
                    thickness: .5,
                    color: shared
                        ? Theme.of(context).colorScheme.outlineVariant
                        : Colors.white.withValues(alpha: .08),
                  ),
                  itemBuilder: (context, index) {
                    final episode = results[index];
                    final selected = episode.id == widget.selectedEpisodeId;
                    final episodeLabel = episode.indexNumber != null
                        ? 'E${episode.indexNumber!.toString().padLeft(2, '0')}'
                        : text.text('分集');
                    return Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            selected: selected,
                            child: cupertino.CupertinoButton(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 8,
                              ),
                              alignment: Alignment.centerLeft,
                              onPressed: () =>
                                  Navigator.of(context)
                                      .pop((item: episode, play: false)),
                              child: Row(
                                children: [
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minWidth: 44,
                                    ),
                                    child: Text(
                                      episodeLabel,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: selected
                                            ? selectedColor
                                            : secondary,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      episode.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: selected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: selected
                                            ? selectedColor
                                            : foreground,
                                      ),
                                    ),
                                  ),
                                  if (shared && selected) ...[
                                    const SizedBox(width: 8),
                                    Icon(
                                      cupertino.CupertinoIcons.check_mark,
                                      size: 18,
                                      color: foreground,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                        Tooltip(
                          message: text.text('播放'),
                          child: cupertino.CupertinoButton(
                            padding: const EdgeInsets.all(8),
                            onPressed: () =>
                                Navigator.of(context)
                                    .pop((item: episode, play: true)),
                            child: Icon(
                              cupertino.CupertinoIcons.play_circle_fill,
                              size: 24,
                              color: foreground,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
    if (shared) return content;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final screenHeight = MediaQuery.sizeOf(context).height;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ClipRSuperellipse(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xEB181B22),
              border: Border(
                top: BorderSide(
                  color: Colors.white.withValues(alpha: 0.14),
                  width: 0.6,
                ),
              ),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: screenHeight * 0.72),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}
