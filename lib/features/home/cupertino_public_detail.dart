import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' as material;
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/artwork_average_color.dart';
import '../../app/cove_cupertino_design.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/device_layout.dart';
import '../../app/router.dart';
import '../../core/storage/app_preferences.dart';
import '../library/media_item.dart';
import '../library/cupertino_detail_components.dart';
import '../library/cupertino_episode_browser.dart';
import '../../app/display_layout.dart';
import '../library/media_detail_page.dart';
import '../library/media_server_repository.dart';
import '../library/playback_media_source.dart';
import '../library/tmdb_api.dart';
import '../servers/session_controller.dart';
import '../../ui/shape.dart';
import '../../ui/typography.dart';
import 'cupertino_home_components.dart';
import 'cupertino_search_components.dart';
import 'cupertino_search_page.dart' show CupertinoPublicPersonDetail;
import 'cupertino_public_home.dart' show CupertinoPublicImage;

part 'cupertino_public_detail_sections.dart';

class CupertinoPublicDetail extends StatefulWidget {
  const CupertinoPublicDetail({
    super.key,
    required this.item,
    required this.session,
    required this.tmdbToken,
    this.preferences,
  });

  final TmdbDiscoveryItem item;
  final SessionController session;
  final String tmdbToken;
  final AppPreferences? preferences;

  @override
  State<CupertinoPublicDetail> createState() => _CupertinoPublicDetailState();
}

class _CupertinoPublicDetailState extends State<CupertinoPublicDetail> {
  final _repository = MediaServerRepository();
  final _scrollController = CupertinoDetailScrollController();
  late final _client = TmdbClient(
    token: widget.tmdbToken,
    preferences: widget.preferences,
  );
  StreamSubscription<OtherPlaybackSourceSearchResult>? _sourceSubscription;
  OtherPlaybackSourceSearchResult? _sourceResult;
  List<OtherPlaybackSource> get _sources => _sourceResult?.entries ?? const [];
  bool _startingPlayback = false;
  String? _playbackError;
  TmdbMediaDetail? _detail;
  List<TmdbEpisode>? _episodes;
  int? _seasonNumber;
  bool _episodeFailure = false;
  int _episodeRevision = 0;
  int _episodeGroupIndex = 0;
  int? _selectedEpisodeNumber;
  bool _episodeGrid = false;
  // The detail owns its artwork instead of publishing it into the root scope.
  // Nested pages and a later return to the home page cannot inherit stale art.
  final ValueNotifier<CoveCupertinoArtwork> _artwork = ValueNotifier(
    const CoveCupertinoArtwork(null, null),
  );
  String? _colorRequestKey;
  int _artworkRevision = 0;
  int _heroGeneration = 0;
  bool _heroFailed = false;
  bool _scrolledPastArtwork = false;
  bool _searching = false;
  bool _sourceFailure = false;
  bool _detailFailure = false;
  bool _detailLoading = true;
  int _revision = 0;
  int _detailRevision = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    unawaited(_loadDetail());
    _loadSources();
  }

  @override
  void didUpdateWidget(covariant CupertinoPublicDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id ||
        oldWidget.item.isMovie != widget.item.isMovie) {
      _detailRevision++;
      _episodeRevision++;
      _detail = null;
      _episodes = null;
      _seasonNumber = null;
      _selectedEpisodeNumber = null;
      _episodeGroupIndex = 0;
      _detailFailure = false;
      _detailLoading = true;
      _episodeFailure = false;
      _invalidateArtwork();
      unawaited(_loadDetail());
      _loadSources();
    } else if (oldWidget.item.backdropPath != widget.item.backdropPath ||
        oldWidget.item.posterPath != widget.item.posterPath) {
      _invalidateArtwork();
    }
  }

  @override
  void dispose() {
    _revision++;
    unawaited(_sourceSubscription?.cancel());
    _detailRevision++;
    _episodeRevision++;
    _artworkRevision++;
    _artwork.dispose();
    _scrollController.dispose();
    _client.dispose();
    _repository.dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    final pastArtwork =
        _scrollController.titleProgress >= .5;
    if (pastArtwork != _scrolledPastArtwork) {
      setState(() => _scrolledPastArtwork = pastArtwork);
    }
  }

  void _invalidateArtwork() {
    _artworkRevision++;
    _heroGeneration++;
    _colorRequestKey = null;
    _heroFailed = false;
    _artwork.value = const CoveCupertinoArtwork(null, null);
  }

  Future<void> _loadDetail() async {
    final revision = ++_detailRevision;
    final item = widget.item;
    try {
      final value = await _client.discoveryDetail(item);
      if (!mounted || revision != _detailRevision) return;
      final oldImage = _heroImagePaths.firstOrNull;
      final oldTitles = _sourceTitles;
      setState(() {
        _detail = value;
        _detailFailure = value == null;
        _detailLoading = false;
      });
      if (oldImage != _heroImagePaths.firstOrNull) _invalidateArtwork();
      if (item.isMovie &&
          !_startingPlayback &&
          !_sourceTitles.every(oldTitles.contains)) {
        _loadSources();
      }
      if (value?.seasons.isNotEmpty == true && _seasonNumber == null) {
        final season =
            value!.seasons.where((season) => season.number == 1).firstOrNull ??
            value.seasons.first;
        unawaited(_loadSeason(season.number));
      }
    } on Object {
      if (mounted && revision == _detailRevision) {
        setState(() {
          _detailFailure = true;
          _detailLoading = false;
        });
      }
    }
  }

  Future<void> _loadSeason(int number) async {
    if (_startingPlayback) return;
    final revision = ++_episodeRevision;
    setState(() {
      _seasonNumber = number;
      _episodes = null;
      _episodeFailure = false;
      _episodeGroupIndex = 0;
      _selectedEpisodeNumber = null;
    });
    _loadSources();
    try {
      final episodes = await _client.seasonEpisodes(widget.item.id, number);
      if (mounted && revision == _episodeRevision) {
        setState(() {
          _episodes = episodes;
          _selectedEpisodeNumber = episodes.firstOrNull?.number;
        });
        _loadSources();
      }
    } on Object {
      if (mounted && revision == _episodeRevision) {
        setState(() => _episodeFailure = true);
      }
    }
  }

  void _loadSources() {
    final revision = ++_revision;
    unawaited(_sourceSubscription?.cancel());

    final item = widget.item;
    final season = _seasonNumber;
    final episode = _selectedEpisodeNumber;
    final canSearch = item.isMovie || (season != null && episode != null);
    setState(() {
      _sourceResult = null;
      _sourceFailure = false;
      _playbackError = null;
      _searching = canSearch;
    });
    if (!canSearch) return;

    _sourceSubscription = _repository
        .searchOtherPlaybackSources(
          widget.session.servers,
          reference: MediaItem(
            id: item.isMovie
                ? 'tmdb:${item.id}'
                : 'tmdb:${item.id}:$season:$episode',
            name: item.title,
            type: item.isMovie ? 'Movie' : 'Episode',
            isFolder: false,
            isVirtual: true,
            year: int.tryParse(
              (_detail?.releaseDate ?? item.date)?.split('-').first ?? '',
            ),
            providerIds: item.isMovie ? {'Tmdb': '${item.id}'} : const {},
            seriesName: item.isMovie ? null : item.title,
            parentIndexNumber: season,
            indexNumber: episode,
          ),
          titleTerms: _sourceTitles,
          seriesTmdbId: item.isMovie ? null : '${item.id}',
          requireSeriesTmdbMatch: !item.isMovie,
        )
        .listen(
          (result) {
            if (!mounted || revision != _revision) return;
            setState(() {
              _sourceResult = result;
              _searching = !result.isComplete;
              _sourceFailure = result.unavailableServers > 0;
            });
          },
          onDone: () {
            if (mounted && revision == _revision && _searching) {
              setState(() => _searching = false);
            }
          },
        );
  }

  List<String> get _heroImagePaths {
    final poster = widget.item.posterPath?.trim();
    return <String>{
      if (widget.item.backdropPath?.trim().isNotEmpty == true)
        widget.item.backdropPath!.trim(),
      for (final path in _detail?.artwork ?? const <String>[])
        if (path.trim().isNotEmpty && path.trim() != poster) path.trim(),
      if (poster?.isNotEmpty == true) poster!,
    }.toList(growable: false);
  }

  String _heroIdentity(BuildContext context) =>
      '${widget.item.isMovie}:${widget.item.id}:${_heroImagePaths.join('|')}:'
      '${widget.preferences?.tmdbImageBaseUrl ?? ''}:'
      '${CupertinoTheme.brightnessOf(context)}:$_heroGeneration';

  Future<void> _setSurfaceColor(
    BuildContext sceneContext,
    ImageProvider provider,
    String identity,
    String path,
  ) async {
    if (!mounted ||
        !sceneContext.mounted ||
        identity != _heroIdentity(sceneContext)) {
      return;
    }
    final key = '$identity:$path';
    if (_colorRequestKey == key) return;
    _colorRequestKey = key;
    final revision = ++_artworkRevision;
    // Artwork mode can use the actual image even when color extraction fails.
    _artwork.value = CoveCupertinoArtwork(provider, null);
    final brightness = CupertinoTheme.brightnessOf(sceneContext);
    final base = CoveCupertinoColors.baseBackground(sceneContext);
    try {
      final seedColor = await artworkAverageColor(provider);
      if (!mounted ||
          !sceneContext.mounted ||
          revision != _artworkRevision ||
          identity != _heroIdentity(sceneContext)) {
        return;
      }
      final scheme = material.ColorScheme.fromSeed(
        seedColor: seedColor,
        brightness: brightness,
        dynamicSchemeVariant: material.DynamicSchemeVariant.fidelity,
      );
      _artwork.value = CoveCupertinoArtwork(
        provider,
        Color.lerp(base, scheme.surfaceContainer, .68),
      );
    } on Object {
      // Keep the real image for artwork mode and the theme fallback otherwise.
    }
  }

  @override
  Widget build(BuildContext context) {
    final preferences =
        widget.preferences ?? CoveCupertinoGeneralScope.maybeOf(context);
    final cinema = CoveCupertinoLayout.usesAndroidStyle(context) &&
        (preferences?.cupertinoBackgroundStyle ?? CupertinoBackgroundStyle.defaultColor) ==
            CupertinoBackgroundStyle.defaultColor;
    Widget scene = Builder(builder: _buildScene);
    if (cinema) {
      final outer = material.Theme.of(context);
      final scheme = material.ColorScheme.fromSeed(
        seedColor: const Color(0xFF17181A),
        brightness: Brightness.dark,
      ).copyWith(surface: const Color(0xFF17181A));
      scene = material.Theme(
        data: outer.copyWith(brightness: Brightness.dark, colorScheme: scheme),
        child: CupertinoTheme(
          data: CupertinoTheme.of(context).copyWith(brightness: Brightness.dark),
          child: scene,
        ),
      );
    }
    if (preferences == null) return scene;
    return CoveCupertinoGeneralScope(
      preferences: preferences,
      notifier: _artwork,
      child: scene,
    );
  }

  Widget _buildScene(BuildContext context) {
    final item = widget.item;
    final overview = _detail?.overview?.trim().isNotEmpty == true
        ? _detail!.overview!.trim()
        : item.overview.trim();
    final playButton = _primaryPlayButton(context);
    final background = CoveCupertinoColors.background(context);
    final page = CoveCupertinoImmersivePage(
      scrollController: _scrollController,
      overlays: [
        CupertinoDetailNavigation(
          controller: _scrollController,
          title: _detail?.title.trim().isNotEmpty == true
              ? _detail!.title.trim()
              : item.title,
          background: background,
        ),
        Positioned(
          left: 14,
          top: MediaQuery.paddingOf(context).top + 8,
          child: CoveCupertinoGlassIconButton(
            icon: CupertinoIcons.back,
            label: '返回',
            onPressed: () => Navigator.maybePop(context),
          ),
        ),
        Positioned(
          right: 14,
          top: MediaQuery.paddingOf(context).top + 8,
          child: CoveCupertinoMenuAnchor(
            enabled: CoveCupertinoLayout.usesAndroidStyle(context),
            onPointerOpen: _showMoreMenu,
            builder: (anchorContext) => CoveCupertinoGlassIconButton(
              icon: CupertinoIcons.ellipsis,
              label: '更多操作',
              onPressed: () => _showMoreMenu(anchorContext),
            ),
          ),
        ),
      ],
      slivers: [
        SliverToBoxAdapter(child: _buildHero(context, playButton)),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            CoveCupertinoTokens.pageHorizontalInset,
            12,
            CoveCupertinoTokens.pageHorizontalInset,
            CoveCupertinoTokens.rootNavigationClearance +
                MediaQuery.paddingOf(context).bottom,
          ),
          sliver: SliverList.list(
            children: [
              if (overview.isNotEmpty)
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: CupertinoDetailOverview(overview: overview),
                  ),
                ),
              if (_detailLoading && _detail == null)
                const CoveCupertinoStatus(message: '正在加载详细资料')
              else if (_detailFailure)
                CoveCupertinoStatus(
                  message: _client.isConfigured
                      ? '详细资料暂时无法加载'
                      : 'TMDB 未配置，无法加载详细资料',
                  onRetry: () {
                    setState(() {
                      _detailFailure = false;
                      _detailLoading = true;
                    });
                    unawaited(_loadDetail());
                  },
                ),
              if (_detail?.seasons.isNotEmpty == true) ...[
                const SizedBox(height: 26),
                _episodeSection(context),
              ] else if (_detail != null && !item.isMovie) ...[
                const SizedBox(height: 18),
                const CoveCupertinoSectionTitle('剧集'),
                const CoveCupertinoStatus(message: '暂无分集'),
              ],
              const SizedBox(height: 26),
              CoveCupertinoSectionTitle(
                '资源',
                trailing: _sources.isEmpty
                    ? null
                    : CoveCupertinoGlassIconButton(
                        icon: CupertinoIcons.refresh,
                        label: '刷新资源',
                        onPressed: _searching || _startingPlayback
                            ? null
                            : _loadSources,
                      ),
              ),
              if (_sources.isNotEmpty)
                SizedBox(
                  height:
                      124 * (MediaQuery.textScalerOf(context).scale(14) / 14),
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _sources.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, index) =>
                        _sourceCard(context, _sources[index]),
                  ),
                )
              else if (_searching)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CupertinoActivityIndicator()),
                )
              else if (_sourceFailure)
                CoveCupertinoStatus(message: '资源查找失败', onRetry: _loadSources)
              else
                CoveCupertinoStatus(
                  message:
                      widget.session.servers.any(
                        (server) => server.token.trim().isNotEmpty,
                      )
                      ? item.isMovie || _selectedEpisodeNumber != null
                            ? '未找到入库资源'
                            : '暂无可查询的分集'
                      : '尚未连接可用的服务器',
                ),
              if (_searching && _sources.isNotEmpty)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: CupertinoActivityIndicator(radius: 8),
                ),
              if (!_searching && _sourceFailure && _sources.isNotEmpty)
                CoveCupertinoStatus(message: '部分来源查找失败', onRetry: _loadSources),
              ..._additionalSections(context),
              if (_detail?.genres.isNotEmpty == true) ...[
                const SizedBox(height: 26),
                const CoveCupertinoSectionTitle('分类'),
                Wrap(
                  spacing: 10,
                  runSpacing: 9,
                  children: [
                    for (final genre in _detail!.genres)
                      CoveCupertinoLiquidSurface(
                        radius: 18,
                        elevated: false,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 8,
                          ),
                          child: Text(genre),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
    final onImage = !_scrolledPastArtwork && _artwork.value.image != null;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value:
          (onImage || background.computeLuminance() <= .35
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark)
              .copyWith(statusBarColor: const Color(0x00000000)),
      child: page,
    );
  }

  Widget _buildHero(BuildContext context, Widget? primaryButton) {
    final item = widget.item;
    final paths = _heroImagePaths;
    final hasArtwork = paths.isNotEmpty && !_heroFailed;
    final size = MediaQuery.sizeOf(context);
    final portrait = size.height >= size.width;
    final useSenPlayerLayout =
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        !DeviceLayout.isTv(context);
    final imageHeight = hasArtwork
        ? (portrait
                  ? (size.width * 1.10).clamp(300.0, 560.0)
                  : (size.height * .72).clamp(200.0, 440.0))
              .toDouble()
        : MediaQuery.paddingOf(context).top + 76;
    final rating = _detail?.voteAverage ?? item.rating;
    final releaseDateText = _detail?.releaseDate ?? item.date;
    final releaseDate = DateTime.tryParse(releaseDateText ?? '');
    final runtime = _detail?.runtimeMinutes;
    final secondaryMetadata = <String>[
      if (runtime != null && runtime > 0) '$runtime 分钟',
      if (releaseDate != null)
        material.MaterialLocalizations.of(context).formatMediumDate(releaseDate)
      else if (releaseDateText?.isNotEmpty == true)
        releaseDateText!.split('-').first,
    ];
    return Stack(
      children: [
        if (hasArtwork)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: imageHeight,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, .64, .95, 1],
                colors: [
                  CupertinoColors.white,
                  CupertinoColors.white,
                  Color(0x00000000),
                  Color(0x00000000),
                ],
              ).createShader(bounds),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _heroImage(context, paths, 0, _heroIdentity(context)),
                  if (_artwork.value.image != null)
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: [0, .30, .55],
                          colors: [
                            Color(0xA6000000),
                            Color(0x00000000),
                            Color(0x00000000),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            CoveCupertinoTokens.pageHorizontalInset,
            imageHeight -
                (hasArtwork ? (portrait ? imageHeight * .18 : 44) : 0),
            CoveCupertinoTokens.pageHorizontalInset,
            8,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CupertinoDetailIdentity(
                    key: _scrollController.identityKey,
                    titleStyle: CoveCupertinoLayout.usesAndroidStyle(context)
                        ? null
                        : TextStyle(
                            fontSize: 28,
                            height: 1.12,
                            fontWeight: FontWeight.w700,
                            color: CupertinoColors.label.resolveFrom(context),
                          ),
                    titleMetadataSpacing: useSenPlayerLayout ? 16 : 38,
                    metadataGenreSpacing: useSenPlayerLayout ? 8 : 12,
                    secondaryMetadata: useSenPlayerLayout
                        ? secondaryMetadata
                        : null,
                    ratingColor: useSenPlayerLayout
                        ? const Color(0xFFFF6B4A)
                        : CupertinoColors.systemYellow,
                    metadataStyle: CoveCupertinoLayout.usesAndroidStyle(context)
                        ? null
                        : TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: CupertinoColors.label.resolveFrom(context),
                          ),
                    genreStyle: CoveCupertinoLayout.usesAndroidStyle(context)
                        ? null
                        : TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: CupertinoColors.label.resolveFrom(context),
                          ),
                    title: _detail?.title.trim().isNotEmpty == true
                        ? _detail!.title.trim()
                        : item.title,
                    rating: rating != null && rating > 0 ? rating : null,
                    year: (_detail?.releaseDate ?? item.date)?.split('-').first,
                    duration: _detail?.runtimeMinutes == null
                        ? null
                        : '${_detail!.runtimeMinutes} 分钟',
                    officialRating: _sources.isEmpty
                        ? null
                        : _sources.first.item.officialRating,
                    genres: _detail?.genres ?? const [],
                  ),
                  if (_heroFailed)
                    CupertinoButton(
                      padding: EdgeInsets.zero,
                      onPressed: () => setState(_invalidateArtwork),
                      child: Text(
                        '图片加载失败，重试',
                        style: CoveCupertinoTypography.metadata(context),
                      ),
                    ),
                  if (primaryButton != null) ...[
                    const SizedBox(height: 18),
                    primaryButton,
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _heroImage(
    BuildContext sceneContext,
    List<String> paths,
    int index,
    String identity,
  ) {
    if (index >= paths.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            !sceneContext.mounted ||
            _heroFailed ||
            identity != _heroIdentity(sceneContext)) {
          return;
        }
        _artworkRevision++;
        _colorRequestKey = null;
        _artwork.value = const CoveCupertinoArtwork(null, null);
        setState(() => _heroFailed = true);
      });
      return const SizedBox.expand();
    }
    final path = paths[index];
    return CachedNetworkImage(
      key: ValueKey('$identity:$path'),
      imageUrl: tmdbImageUrl(
        path,
        size: 'w780',
        preferences: widget.preferences,
      )!,
      fit: BoxFit.cover,
      placeholder: (_, _) => const SizedBox.expand(),
      errorWidget: (_, _, _) =>
          _heroImage(sceneContext, paths, index + 1, identity),
      imageBuilder: (_, provider) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(_setSurfaceColor(sceneContext, provider, identity, path));
        });
        return Image(image: provider, fit: BoxFit.cover);
      },
    );
  }

  ({OtherPlaybackSource entry, PlaybackMediaSource mediaSource})?
      get _directPlaybackSource {
    final result = _sourceResult;
    if (result == null || !result.isComplete || result.unavailableServers > 0) {
      return null;
    }
    final entry = result.entries.singleOrNull;
    final version = entry?.mediaSources.singleOrNull;
    if (entry == null || version == null) return null;
    if (widget.item.isMovie && entry.item.tmdbId != '${widget.item.id}') {
      return null;
    }
    return (entry: entry, mediaSource: version);
  }

  Future<void> _playSelectedSource() async {
    final result = _sourceResult;
    if (_startingPlayback || result == null || result.entries.isEmpty) return;
    final revision = _revision;
    setState(() {
      _startingPlayback = true;
      _playbackError = null;
    });
    try {
      final selection =
          _directPlaybackSource ??
          await chooseCupertinoPlaybackSource(context, result,
              showBadges: widget.preferences?.playerUiPreferences.resourceBadges ?? true);
      if (selection == null || !mounted || revision != _revision) return;
      final entry = selection.entry;
      final preferences = widget.preferences;
      if (preferences == null) {
        await Navigator.of(context).pushNamed(
          AppRoutes.detail,
          arguments: ServerMediaItemArguments(
            server: entry.server,
            item: entry.item,
            initialMediaSourceId: selection.mediaSource?.id,
          ),
        );
        return;
      }
      await startServerMediaPlayback(
        context,
        repository: _repository,
        preferences: preferences,
        targetServer: entry.server,
        item: entry.item,
        mediaSourceId: selection.mediaSource?.id,
        resolveQueue: () async {
          final queue = await _repository.episodeQueue(
            entry.server,
            entry.item,
          );
          return queue.any((episode) => episode.id == entry.item.id)
              ? queue
              : [entry.item];
        },
        onNegotiated: (_) => unawaited(
          widget.session.markOpened(entry.server).catchError((_) {}),
        ),
        onError: (message) {
          if (!mounted || revision != _revision) return;
          setState(() => _playbackError = context.l10n.text(message));
        },
      );
    } finally {
      if (mounted) setState(() => _startingPlayback = false);
    }
  }

  Widget? _primaryPlayButton(BuildContext context) {
    if (_sources.isEmpty) return null;
    final directSource = _directPlaybackSource;
    final resume =
        widget.preferences != null && directSource?.entry.item.hasResume == true;
    final action = resume ? '继续播放' : '播放';
    final label = widget.item.isMovie
        ? action
        : '$action S$_seasonNumber E$_selectedEpisodeNumber';
    final button = _primaryButton(
      context,
      _startingPlayback ? '正在打开播放器…' : label,
      _startingPlayback ? null : () => unawaited(_playSelectedSource()),
    );
    final error = _playbackError;
    if (error == null) return button;
    return Column(
      children: [
        button,
        Semantics(
          liveRegion: true,
          child: CoveCupertinoStatus(message: error),
        ),
      ],
    );
  }

  Widget _primaryButton(
    BuildContext context,
    String label,
    VoidCallback? onPressed,
  ) {
    final dark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final darkButton = dark && !CoveCupertinoLayout.usesAndroidStyle(context);
    final foreground = darkButton ? CupertinoColors.white : CupertinoColors.black;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: CoveCupertinoLayout.isTablet(context)
              ? 400
              : MediaQuery.sizeOf(context).width * .74,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: double.infinity,
            minHeight: 54,
          ),
          child: material.FilledButton.icon(
            onPressed: onPressed,
            style: material.FilledButton.styleFrom(
              backgroundColor: darkButton
                  ? const Color(0xFF303034)
                  : CupertinoColors.white,
              foregroundColor: foreground,
              disabledBackgroundColor: darkButton
                  ? const Color(0xFF303034)
                  : CupertinoColors.white,
              disabledForegroundColor: foreground.withValues(alpha: .45),
              shape: CoveShape.full,
            ),
            icon: const Icon(CupertinoIcons.play_fill, size: 20),
            label: Text(label, textAlign: TextAlign.center),
          ),
        ),
      ),
    );
  }

  Widget _episodeSection(BuildContext context) {
    final seasons = _detail!.seasons;
    final selected =
        seasons.where((season) => season.number == _seasonNumber).firstOrNull ??
        seasons.first;
    final episodes = _episodes ?? const <TmdbEpisode>[];
    return CupertinoEpisodeBrowser(
      title: selected.name.trim().isEmpty
          ? '第 ${selected.number} 季'
          : selected.name,
      seasons: {
        for (final season in seasons)
          '${season.number}': season.name.trim().isEmpty
              ? '第 ${season.number} 季'
              : season.name,
      },
      selectedSeasonId: '${selected.number}',
      onSelectSeason: (number) => unawaited(_loadSeason(int.parse(number))),
      episodeCount: episodes.length,
      groupIndex: _episodeGroupIndex,
      onGroupChanged: (index) => setState(() => _episodeGroupIndex = index),
      loading: _episodes == null && !_episodeFailure,
      failed: _episodeFailure,
      onRetry: () => unawaited(_loadSeason(selected.number)),
      onViewAll: () => unawaited(_openAllEpisodes(selected, episodes)),
      itemBuilder: (context, index, width) => _episodeCard(
        context,
        episodes[index],
        width: width,
        onPressed: () => _selectEpisode(episodes[index]),
      ),
    );
  }

  void _selectEpisode(TmdbEpisode episode) {
    if (_startingPlayback || episode.number == _selectedEpisodeNumber) return;
    setState(() => _selectedEpisodeNumber = episode.number);
    _loadSources();
  }

  Widget _episodeCard(
    BuildContext context,
    TmdbEpisode episode, {
    required double width,
    required VoidCallback onPressed,
    bool compact = false,
  }) {
    final selected = episode.number == _selectedEpisodeNumber;
    final imageWidth = compact
        ? (width * .44).clamp(0.0, 420.0).toDouble()
        : width;
    final artwork = Container(
      width: imageWidth,
      height: imageWidth / CoveCupertinoTokens.landscapeAspectRatio,
      padding: selected && !compact ? const EdgeInsets.all(2) : EdgeInsets.zero,
      decoration: ShapeDecoration(
        shape:
            CoveShape.all(
              coveNestedCorner(CoveCupertinoTokens.thumbnailRadius, 2),
            ).copyWith(
              side: selected && !compact
                  ? BorderSide(
                      color: CupertinoColors.label.resolveFrom(context),
                      width: 2,
                    )
                  : BorderSide.none,
            ),
      ),
      child: ClipRSuperellipse(
        borderRadius: BorderRadius.circular(
          CoveCupertinoTokens.thumbnailRadius,
        ),
        child: _publicImage(episode.stillPath, 'w500'),
      ),
    );
    final name = episode.name.trim();
    final metadata = [
      if (episode.runtimeMinutes != null && episode.runtimeMinutes! > 0)
        '${episode.runtimeMinutes} 分钟',
      if (episode.airDate?.trim().isNotEmpty == true) episode.airDate!.trim(),
    ].join(' · ');
    final overview = episode.overview?.trim();
    final information = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name.isEmpty ? 'E${episode.number}' : 'E${episode.number}. $name',
          maxLines: compact ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: CoveCupertinoTypography.body(context),
        ),
        if (metadata.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            metadata,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CoveCupertinoTypography.metadata(context),
          ),
        ],
        if (overview?.isNotEmpty == true) ...[
          const SizedBox(height: 6),
          Text(
            overview!,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: CoveCupertinoTypography.metadata(context)
                .copyWith(height: 1.35),
          ),
        ],
      ],
    );
    final content = compact
        ? DecoratedBox(
            decoration: ShapeDecoration(
              shape: CoveShape.all(CoveCupertinoTokens.thumbnailRadius)
                  .copyWith(
                    side: selected
                        ? BorderSide(
                            color: CupertinoColors.label.resolveFrom(context),
                          )
                        : BorderSide.none,
                  ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                artwork,
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: information,
                  ),
                ),
              ],
            ),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [artwork, const SizedBox(height: 8), information],
          );
    return SizedBox(
      width: width,
      child: Semantics(
        selected: selected,
        child: CupertinoButton(
          minimumSize: Size.zero,
          padding: EdgeInsets.zero,
          alignment: Alignment.topLeft,
          onPressed: onPressed,
          child: content,
        ),
      ),
    );
  }

  Future<void> _openAllEpisodes(
    TmdbSeason season,
    List<TmdbEpisode> episodes,
  ) async {
    final artwork = _artwork.value;
    final preferences =
        widget.preferences ?? CoveCupertinoGeneralScope.maybeOf(context);
    final seriesOverview = _detail?.overview?.trim().isNotEmpty == true
        ? _detail!.overview!.trim()
        : widget.item.overview.trim();
    final selected = await Navigator.of(context).push<TmdbEpisode>(
      CupertinoPageRoute<TmdbEpisode>(
        builder: (routeContext) => _scopeSeasonPage(
          preferences,
          artwork,
          CupertinoSeasonEpisodesPage(
            title: season.name.trim().isEmpty
                ? '第 ${season.number} 季'
                : season.name,
            initialGrid: _episodeGrid,
            onLayoutChanged: (grid) {
              if (mounted) setState(() => _episodeGrid = grid);
            },
            summary: CupertinoSeasonSummary(
              title: season.name.trim().isEmpty
                  ? '第 ${season.number} 季'
                  : season.name,
              episodeCount: episodes.length,
              subtitle: _detail?.title.trim().isNotEmpty == true
                  ? _detail!.title.trim()
                  : widget.item.title,
              image: _publicImage(_heroImagePaths.firstOrNull, 'w780'),
              overview: seriesOverview.isEmpty
                  ? null
                  : '${context.l10n.text('剧集简介')}：$seriesOverview',
            ),
            collectionBuilder: (context, grid) {
              if (grid) {
                final layout = AppDisplayLayoutScope.of(context);
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final spacing = layout.gridCrossAxisSpacing;
                    final numberStyle = CoveCupertinoTypography.body(context);
                    final minCellExtent = math.max(
                      44.0,
                      MediaQuery.textScalerOf(context)
                                  .scale(numberStyle.fontSize ?? 15) *
                              (numberStyle.height ?? 1) +
                          16,
                    );
                    final columns =
                        ((constraints.maxWidth + spacing) /
                                (minCellExtent + spacing))
                            .floor()
                            .clamp(1, 6);
                    final cellWidth =
                        (constraints.maxWidth - (columns - 1) * spacing) /
                        columns;
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: spacing,
                        mainAxisSpacing: layout.gridMainAxisSpacing,
                        mainAxisExtent: math.max(minCellExtent, cellWidth),
                      ),
                      itemCount: episodes.length,
                      itemBuilder: (context, index) {
                        final isSelected =
                            episodes[index].number == _selectedEpisodeNumber;
                        return Semantics(
                          selected: isSelected,
                          child: CupertinoButton(
                            padding: EdgeInsets.zero,
                            minimumSize: Size.zero,
                            onPressed: () =>
                                Navigator.of(routeContext).pop(episodes[index]),
                            child: SizedBox.expand(
                              child: CoveCupertinoLiquidSurface(
                                radius: 12,
                                elevated: false,
                                borderColor: isSelected
                                    ? CoveCupertinoColors.selectionAccent(
                                        context,
                                      )
                                    : null,
                                child: Center(
                                  child: Text(
                                    '${episodes[index].number}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: isSelected
                                        ? numberStyle.copyWith(
                                            color:
                                                CoveCupertinoColors.selectionAccent(
                                                  context,
                                                ),
                                          )
                                        : numberStyle,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                );
              }
              return LayoutBuilder(
                builder: (context, constraints) => Column(
                  children: [
                    for (var index = 0; index < episodes.length; index++) ...[
                      if (index > 0) const SizedBox(height: 16),
                      _episodeCard(
                        context,
                        episodes[index],
                        width: constraints.maxWidth,
                        compact: true,
                        onPressed: () =>
                            Navigator.of(routeContext).pop(episodes[index]),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
    if (!mounted || selected == null || _seasonNumber != season.number) return;
    final index = episodes.indexOf(selected);
    if (index < 0) return;
    _episodeGroupIndex = index ~/ cupertinoEpisodeGroupSize;
    _selectEpisode(selected);
  }

  Widget _scopeSeasonPage(
    AppPreferences? preferences,
    CoveCupertinoArtwork artwork,
    Widget child,
  ) => preferences == null
      ? child
      : _PublicSeasonArtworkScope(
          preferences: preferences,
          artwork: artwork,
          child: child,
        );

  Widget _sourceCard(BuildContext context, OtherPlaybackSource source) {
    final version = source.mediaSources.singleOrNull;
    final size = version?.sizeBytes;
    final bitrate = version?.bitrate;
    final metrics = [
      if (version?.height case final int height when height > 0) '${height}p',
      if (version?.videoRangeType ?? version?.videoRange
          case final String range)
        range,
      if (size != null && size > 0)
        '${(size / (size >= 1073741824 ? 1073741824 : 1048576)).toStringAsFixed(1)} ${size >= 1073741824 ? 'GB' : 'MB'}',
      if (bitrate != null && bitrate > 0)
        '${(bitrate / 1000000).toStringAsFixed(1)} Mbps',
      if (version == null) '${source.mediaSources.length} 个版本',
    ];
    return SizedBox(
      width: (MediaQuery.sizeOf(context).width * .50).clamp(178.0, 238.0),
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: () => Navigator.of(context).pushNamed(
          AppRoutes.detail,
          arguments: ServerMediaItemArguments(
            server: source.server,
            item: source.item,
          ),
        ),
        child: CoveCupertinoLiquidSurface(
          radius: CoveCupertinoTokens.groupRadius,
          elevated: false,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CoveCupertinoServerIcon(server: source.server, size: 24),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        source.server.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CoveCupertinoTypography.body(context)
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (source.server.routeName.trim().isNotEmpty)
                      Flexible(
                        child: _sourceBadge(
                          context,
                          source.server.routeName.trim(),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  source.item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CoveCupertinoTypography.metadata(context),
                ),
                const Spacer(),
                Text(
                  metrics.join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: CoveCupertinoTypography.metadata(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 线路徽章：Capy 来源卡的“徽章”语义，用服务器已有线路名表达。
  Widget _sourceBadge(BuildContext context, String label) => ClipRSuperellipse(
    borderRadius: CoveRadius.full,
    child: ColoredBox(
      color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: CoveCupertinoTypography.metadata(context)
              .copyWith(fontWeight: FontWeight.w600),
        ),
      ),
    ),
  );

  Future<void> _showMoreMenu(BuildContext anchorContext) async {
    final action = await showCoveCupertinoAnchoredMenu<int>(
      context,
      anchorContext: anchorContext,
      barrierLabel: '关闭更多操作',
      items: const [
        CoveCupertinoAnchoredMenuItem(
          value: 0,
          icon: CupertinoIcons.arrow_up_right_square,
          label: '在 TMDB 查看',
        ),
      ],
    );
    if (action == 0 && mounted) await _openTmdb();
  }

  Future<void> _openTmdb() => _openExternal(
    Uri.https(
      'www.themoviedb.org',
      '/${widget.item.isMovie ? 'movie' : 'tv'}/${widget.item.id}',
    ),
  );
}

/// Routes are hosted above the detail's inherited scope. Give the season page
/// its own snapshot so it cannot inherit unrelated root-page artwork.
class _PublicSeasonArtworkScope extends StatefulWidget {
  const _PublicSeasonArtworkScope({
    required this.preferences,
    required this.artwork,
    required this.child,
  });

  final AppPreferences preferences;
  final CoveCupertinoArtwork artwork;
  final Widget child;

  @override
  State<_PublicSeasonArtworkScope> createState() =>
      _PublicSeasonArtworkScopeState();
}

class _PublicSeasonArtworkScopeState extends State<_PublicSeasonArtworkScope> {
  late final ValueNotifier<CoveCupertinoArtwork> _artwork = ValueNotifier(
    widget.artwork,
  );

  @override
  void dispose() {
    _artwork.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CoveCupertinoGeneralScope(
    preferences: widget.preferences,
    notifier: _artwork,
    child: widget.child,
  );
}
