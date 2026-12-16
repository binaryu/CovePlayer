part of 'media_detail_page.dart';

class _DetailBody extends StatelessWidget {
  const _DetailBody({
    required this.server,
    required this.detail,
    required this.isStartingPlayback,
    required this.isResumeHidden,
    required this.hierarchy,
    required this.onRetryHierarchy,
    required this.similarItems,
    required this.ancestors,
    required this.localExtras,
    required this.onRetryLocalExtras,
    required this.onPlay,
    required this.onExternalPlay,
    required this.onSearchOtherSources,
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
    this.onBatchSetPlayed,
    required this.episodeQueue,
    required this.episodeSeasons,
    required this.onLoadSeasonEpisodes,
    required this.onEpisodeJump,
    required this.onEpisodeNavigate,
    required this.onOpenChild,
    required this.onOpenPerson,
    required this.seasonEpisodeLayout,
    required this.theme,
    this.showSummary = true,
    this.showPlaybackActions = true,
    this.showPlaybackConfiguration = true,
    this.showOverview = true,
    this.continueWatchingEpisodes,
    required this.onRetryContinueWatching,
  });

  final Server server;
  final MediaDetail detail;
  final bool isStartingPlayback;
  final bool isResumeHidden;
  final Future<MediaDetail>? hierarchy;
  final VoidCallback onRetryHierarchy;
  final MediaSwrController<List<MediaItem>>? similarItems;
  final Future<List<MediaItem>>? ancestors;
  final Future<List<MediaItem>>? localExtras;
  final VoidCallback onRetryLocalExtras;

  final ValueChanged<bool>? onPlay;
  final Future<void> Function()? onExternalPlay;
  final Future<void> Function()? onSearchOtherSources;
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
  final Future<({int succeeded, int failed, Set<String> failedIds})> Function(
    List<MediaItem> episodes,
    bool played, {
    required void Function(int completed, int total) onProgress,
  })?
  onBatchSetPlayed;
  final List<MediaItem> episodeQueue;
  final List<MediaItem> episodeSeasons;
  final Future<List<MediaItem>> Function(MediaItem season) onLoadSeasonEpisodes;
  final Future<void> Function(List<MediaItem> episodes, MediaItem? current)?
  onEpisodeJump;
  final void Function(MediaItem episode, List<MediaItem> episodes)?
  onEpisodeNavigate;
  final _OpenMediaChild? onOpenChild;
  final ValueChanged<MediaPerson>? onOpenPerson;
  final _SeasonEpisodeLayout seasonEpisodeLayout;
  final ThemeData theme;
  final bool showSummary;
  final bool showPlaybackActions;
  final bool showPlaybackConfiguration;
  final bool showOverview;
  final Future<List<MediaItem>>? continueWatchingEpisodes;
  final VoidCallback onRetryContinueWatching;

  @override
  Widget build(BuildContext context) {
    final compactMaterialLayout =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.material3 &&
        !DeviceLayout.isWideLayout(context);
    final summary = _DetailSummary(
      detail: detail,
      theme: theme,
      showTitle: !isWindowsDesktop,
      compact: compactMaterialLayout,
      preferSeriesTitle: _isAndroidMaterialDetail(context),
    );
    final selectedSource =
        detail.mediaVersions
            .where((source) => source.id == selectedMediaSourceId)
            .firstOrNull ??
        detail.mediaVersions.firstOrNull;
    final playableItem = detail.playableItem ?? detail;
    final hasResume =
        !isResumeHidden &&
        (detail.hasResume ||
            detail.playableItem?.hasResume == true ||
            detail.lastWatchedEpisode?.hasResume == true);
    final overview = detail.overview?.trim();
    final mediaContent = _mediaContent(context);
    final hierarchyState =
        mediaContent == null &&
            hierarchy != null &&
            _requiresDetailHierarchy(detail)
        ? _DetailHierarchyState(
            detail: detail,
            future: hierarchy!,
            onRetry: onRetryHierarchy,
          )
        : null;
    final hasEpisodeContext =
        detail.type == 'Episode' && episodeQueue.length > 1;
    // A season is a browsing surface for its episodes. Its inherited credits
    // are repeated from the series and belong on the series or episode page.
    final hasPeople =
        !detail.isSeason &&
        onOpenPerson != null &&
        detail.people.any((person) => person.hasId);
    final groupMediaSources =
        _isAndroidMaterialDetail(context) && detail.mediaVersions.isNotEmpty;
    final showMediaInformation =
        !detail.isSeason &&
        detail.isPlayable &&
        (groupMediaSources || _hasDetailInformation(detail, selectedSource));
    final hasPlaybackConfiguration =
        showPlaybackConfiguration &&
        detail.isPlayable &&
        selectedSource != null;
    final hasPlaybackActions = showPlaybackActions && onPlay != null;
    final hasOverview =
        showOverview &&
        !detail.isSeason &&
        overview != null &&
        overview.isNotEmpty;
    final widePlaybackLayout =
        (DeviceLayout.isWideLayout(context) ||
            _isMaterialLandscapeDetailLayout(context)) &&
        (hasPlaybackConfiguration || hasPlaybackActions);

    Widget playbackConfiguration() => _PlaybackDropdownConfigurationCard(
      sources: detail.mediaVersions,
      selectedSource: selectedSource!,
      selectedAudioStreamIndex: selectedAudioStreamIndex,
      selectedSubtitleStreamIndex: selectedSubtitleStreamIndex,
      selectedSecondarySubtitleStreamIndex:
          selectedSecondarySubtitleStreamIndex,
      subtitleSelectionDisabled: subtitleSelectionDisabled,
      onSelectSource: onSelectVersion,
      onSelectAudioTrack: onSelectAudioTrack,
      onSelectSubtitleTrack: onSelectSubtitleTrack,
      onUseServerDefaultSubtitle: onUseServerDefaultSubtitle,
      onDisableSubtitle: onDisableSubtitle,
      onSelectSecondarySubtitleTrack: onSelectSecondarySubtitleTrack,
    );

    Widget playbackActions() => _PlaybackActions(
      playableItem: playableItem,
      hasResume: hasResume,
      isLoading: isStartingPlayback,
      onPlay: onPlay,
      onExternalPlay: onExternalPlay,
      onSearchOtherSources: onSearchOtherSources,
      onCast: onCast,
    );

    Widget overviewSection() => _OverviewSection(overview: overview!);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!compactMaterialLayout && ancestors != null)
          FutureBuilder<List<MediaItem>>(
            future: ancestors,
            builder: (context, snapshot) {
              final items = snapshot.data ?? const <MediaItem>[];
              if (items.isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _DetailBreadcrumbs(items: items, onOpen: onOpenChild),
              );
            },
          ),
        if (widePlaybackLayout)
          LayoutBuilder(
            builder: (context, constraints) {
              final panelWidth = (constraints.maxWidth * .34)
                  .clamp(320.0, 400.0)
                  .toDouble();
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: FocusTraversalGroup(
                      policy: WidgetOrderTraversalPolicy(),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (showSummary) summary,
                          if (hasOverview) ...[
                            const SizedBox(height: 28),
                            overviewSection(),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 24),
                  SizedBox(
                    width: panelWidth,
                    child: FocusTraversalGroup(
                      policy: WidgetOrderTraversalPolicy(),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (hasPlaybackConfiguration) ...[
                            Text(
                              context.l10n.text('播放准备'),
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            playbackConfiguration(),
                          ],
                          if (hasPlaybackActions) ...[
                            SizedBox(height: hasPlaybackConfiguration ? 10 : 0),
                            playbackActions(),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          )
        else ...[
          if (showSummary) summary,
          if (hasPlaybackActions) ...[
            const SizedBox(height: 16),
            playbackActions(),
          ],
          if (hasPlaybackConfiguration) ...[
            const SizedBox(height: 16),
            playbackConfiguration(),
          ],
          if (hasOverview) ...[const SizedBox(height: 28), overviewSection()],
        ],
        if (hasEpisodeContext) ...[
          const SizedBox(height: 32),
          _EpisodeContextSection(
            server: server,
            episode: detail,
            episodes: episodeQueue,
            seasons: episodeSeasons,
            onLoadSeasonEpisodes: onLoadSeasonEpisodes,
            onJump: onEpisodeJump,
            onOpen: onEpisodeNavigate,
          ),
        ],
        if (detail.isSeries &&
            continueWatchingEpisodes != null &&
            onContinueEpisode != null) ...[
          const SizedBox(height: 32),
          _ContinueWatchingSection(
            server: server,
            episodes: continueWatchingEpisodes!,
            onPlay: onContinueEpisode!,
            onRetry: onRetryContinueWatching,
          ),
        ],
        if (mediaContent != null || hierarchyState != null) ...[
          const SizedBox(height: 32),
          mediaContent ?? hierarchyState!,
        ],
        if (hasPeople) ...[
          const SizedBox(height: 32),
          _PeopleStrip(
            server: server,
            people: detail.people,
            onOpen: onOpenPerson!,
          ),
        ],
        if (showMediaInformation) ...[
          const SizedBox(height: 32),
          if (isWindowsDesktop)
            _WindowsDetailMediaInfoSection(
              info: buildMediaDetailInfo(
                detail,
                selectedSource,
                stageDetail: detail,
                serverName: server.displayName,
              ),
            )
          else
            _DetailInformation(
              detail: detail,
              source: selectedSource,
              groupMediaSources: groupMediaSources,
            ),
        ],
        if (isWindowsDesktop) ...[
          if (buildMediaDetailLinks(detail) case final detailLinks
              when detailLinks.isNotEmpty) ...[
            const SizedBox(height: 28),
            _WindowsDetailLinksSection(links: detailLinks),
          ],
        ],
        if (similarItems != null && onOpenChild != null)
          _SimilarItemsSection(
            server: server,
            items: similarItems!,
            onOpen: (item) => onOpenChild!(item),
          ),
        TmdbMediaSection(item: detail),
        if (localExtras != null && onOpenChild != null)
          MediaRailSection(
            title: context.l10n.text('预告与花絮'),
            server: server,
            future: localExtras,
            onRetry: onRetryLocalExtras,
            onOpen: onOpenChild!,
            hideWhenEmpty: true,
            horizontalPadding: 0,
          ),
      ],
    );
  }

  Widget? _mediaContent(BuildContext context) {
    if (isWindowsDesktop && onOpenChild != null) {
      if (detail.isSeries && detail.seasons.isNotEmpty) {
        return _WindowsSeasonEpisodeBrowser(
          server: server,
          seasons: detail.seasons,
          initialEpisodes: detail.children,
          isSingleSeason: false,
          layout: seasonEpisodeLayout,
          onLoadSeasonEpisodes: onLoadSeasonEpisodes,
          onOpenEpisode: onOpenChild!,
          onPlayEpisode: onEpisode,
          onBatchSetPlayed: onBatchSetPlayed,
        );
      }
      if (detail.isSeason && detail.children.isNotEmpty) {
        return _WindowsSeasonEpisodeBrowser(
          server: server,
          seasons: const [],
          initialEpisodes: detail.children,
          isSingleSeason: true,
          layout: seasonEpisodeLayout,
          onLoadSeasonEpisodes: onLoadSeasonEpisodes,
          onOpenEpisode: onOpenChild!,
          onPlayEpisode: onEpisode,
          onBatchSetPlayed: onBatchSetPlayed,
        );
      }
    }
    if (detail.isSeries) {
      if (detail.seasons.isNotEmpty) {
        return _SeasonsSection(
          server: server,
          seasons: detail.seasons,
          episodes: detail.children,
          onOpen: onOpenChild,
        );
      }
      if (detail.children.isNotEmpty && onOpenChild != null) {
        return _SeasonEpisodeList(
          server: server,
          episodes: detail.children,
          onOpen: onOpenChild!,
          onPlay: onEpisode,
          layout: seasonEpisodeLayout,
        );
      }
      return null;
    }
    if (detail.isSeason && detail.children.isNotEmpty && onOpenChild != null) {
      return _SeasonEpisodeList(
        server: server,
        episodes: detail.children,
        onOpen: onOpenChild!,
        onPlay: onEpisode,
        layout: seasonEpisodeLayout,
      );
    }
    if (detail.isPlaylist && detail.children.isNotEmpty) {
      return _CollectionItemsSection(
        title: context.l10n.text('播放列表内容'),
        items: detail.children,
        onPlay: detail.playableChildren.isEmpty ? null : onEpisode,
      );
    }
    if (detail.isBoxSet && detail.children.isNotEmpty) {
      return _CollectionItemsSection(
        title: context.l10n.text('合集内容'),
        items: detail.children,
        onOpen: onOpenChild == null ? null : (item) => onOpenChild!(item),
      );
    }
    if (detail.isMusicAlbum &&
        detail.children.isNotEmpty &&
        onEpisode != null) {
      return _MusicTrackSection(tracks: detail.children, onPlay: onEpisode!);
    }
    return null;
  }
}

class _DetailHierarchyState extends StatelessWidget {
  const _DetailHierarchyState({
    required this.detail,
    required this.future,
    required this.onRetry,
  });

  final MediaDetail detail;
  final Future<MediaDetail> future;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => FutureBuilder<MediaDetail>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return _DetailHierarchyLoading(detail: detail);
      }
      if (snapshot.hasError) {
        return _DetailHierarchyFailure(onRetry: onRetry);
      }
      return const SizedBox.shrink();
    },
  );
}

class _DetailHierarchyLoading extends StatelessWidget {
  const _DetailHierarchyLoading({required this.detail});

  final MediaDetail detail;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    final title = context.l10n.text(switch (detail.type) {
      'Series' => '季',
      'Season' => '剧集',
      'Playlist' => '播放列表内容',
      'BoxSet' => '合集内容',
      'MusicAlbum' => '曲目',
      _ => '内容',
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(width: 10),
            const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (detail.isSeries)
          SizedBox(
            height: 250,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: 3,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (_, _) => SizedBox(
                width: 136,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(height: 214, child: ColoredBox(color: color)),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: 96,
                      height: 18,
                      child: ColoredBox(color: color),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          Column(
            children: [
              for (var index = 0; index < 3; index++) ...[
                Row(
                  children: [
                    SizedBox(
                      width: 128,
                      height: 72,
                      child: ColoredBox(color: color),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 76,
                            height: 14,
                            child: ColoredBox(color: color),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(height: 18, child: ColoredBox(color: color)),
                        ],
                      ),
                    ),
                  ],
                ),
                if (index < 2) const SizedBox(height: 12),
              ],
            ],
          ),
      ],
    );
  }
}

class _DetailHierarchyFailure extends StatelessWidget {
  const _DetailHierarchyFailure({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(
        Icons.error_outline_rounded,
        color: Theme.of(context).colorScheme.error,
      ),
      const SizedBox(width: 10),
      Expanded(child: Text(context.l10n.text('分集加载失败'))),
      CoveButton(
        tone: CoveButtonTone.outlined,
        icon: const Icon(Icons.refresh_rounded),
        onPressed: onRetry,
        child: Text(context.l10n.text('重试')),
      ),
    ],
  );
}
