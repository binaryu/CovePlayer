part of 'media_detail_page.dart';

class _EpisodeContextSection extends StatefulWidget {
  const _EpisodeContextSection({
    required this.server,
    required this.episode,
    required this.episodes,
    required this.seasons,
    required this.onLoadSeasonEpisodes,
    required this.onJump,
    required this.onOpen,
  });

  final Server server;
  final MediaItem episode;
  final List<MediaItem> episodes;
  final List<MediaItem> seasons;
  final Future<List<MediaItem>> Function(MediaItem season) onLoadSeasonEpisodes;
  final Future<void> Function(List<MediaItem> episodes, MediaItem? current)?
  onJump;
  final void Function(MediaItem episode, List<MediaItem> episodes)? onOpen;

  @override
  State<_EpisodeContextSection> createState() => _EpisodeContextSectionState();
}

class _EpisodeContextSectionState extends State<_EpisodeContextSection> {
  final Map<String, List<MediaItem>> _seasonEpisodeCache = {};
  late List<MediaItem> _episodes;
  String? _selectedSeasonId;
  var _loading = false;
  Object? _loadError;
  var _requestGeneration = 0;

  @override
  void initState() {
    super.initState();
    _resetSelection();
  }

  @override
  void didUpdateWidget(_EpisodeContextSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.episode.id != widget.episode.id ||
        !_sameSeasonIds(oldWidget.seasons, widget.seasons)) {
      _resetSelection();
      return;
    }
    final currentSeason = _seasonForEpisode();
    if (currentSeason != null &&
        _selectedSeasonId == currentSeason.id &&
        !_sameEpisodeIds(_episodes, widget.episodes)) {
      _episodes = widget.episodes;
      _seasonEpisodeCache[currentSeason.id] = widget.episodes;
    }
  }

  MediaItem? _seasonForEpisode() =>
      widget.seasons
          .where((season) => season.id == widget.episode.seasonId)
          .firstOrNull ??
      widget.seasons
          .where(
            (season) => season.indexNumber == widget.episode.parentIndexNumber,
          )
          .firstOrNull;

  void _resetSelection() {
    _requestGeneration++;
    _seasonEpisodeCache.clear();
    _episodes = widget.episodes;
    final season = _seasonForEpisode();
    _selectedSeasonId = season?.id;
    if (season != null) _seasonEpisodeCache[season.id] = widget.episodes;
    _loading = false;
    _loadError = null;
  }

  bool _sameSeasonIds(List<MediaItem> left, List<MediaItem> right) {
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      if (left[index].id != right[index].id) return false;
    }
    return true;
  }

  bool _sameEpisodeIds(List<MediaItem> left, List<MediaItem> right) {
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      if (left[index].id != right[index].id) return false;
    }
    return true;
  }

  Future<void> _selectSeason(MediaItem season, {bool refresh = false}) async {
    if (!refresh && season.id == _selectedSeasonId) return;
    final cached = refresh ? null : _seasonEpisodeCache[season.id];
    final generation = ++_requestGeneration;
    setState(() {
      _selectedSeasonId = season.id;
      _episodes = cached ?? const [];
      _loading = cached == null;
      _loadError = null;
    });
    if (cached != null) return;
    try {
      final episodes = await widget.onLoadSeasonEpisodes(season);
      if (!mounted ||
          generation != _requestGeneration ||
          _selectedSeasonId != season.id) {
        return;
      }
      _seasonEpisodeCache[season.id] = episodes;
      setState(() {
        _episodes = episodes;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted ||
          generation != _requestGeneration ||
          _selectedSeasonId != season.id) {
        return;
      }
      setState(() {
        _loading = false;
        _loadError = error;
      });
    }
  }

  String _title(BuildContext context, MediaItem? season) {
    final number = season?.indexNumber ?? widget.episode.parentIndexNumber;
    final androidMaterial = _isAndroidMaterialDetail(context);
    if (number != null && number > 0) {
      if (androidMaterial) {
        return context.l10n.isEnglish ? 'Season $number' : '第 $number 季';
      }
      return context.l10n.isEnglish
          ? 'More from Season $number'
          : '更多来自 第 $number 季';
    }
    final name = season?.name.trim();
    if (name != null && name.isNotEmpty) {
      if (androidMaterial) return name;
      return context.l10n.isEnglish ? 'More from $name' : '更多来自 $name';
    }
    return context.l10n.isEnglish ? 'More episodes' : '更多剧集';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectedSeason = widget.seasons
        .where((season) => season.id == _selectedSeasonId)
        .firstOrNull;
    final currentIndex = _episodes.indexWhere(
      (item) => item.id == widget.episode.id,
    );
    final previous = currentIndex > 0 ? _episodes[currentIndex - 1] : null;
    final next = currentIndex >= 0 && currentIndex + 1 < _episodes.length
        ? _episodes[currentIndex + 1]
        : null;
    final title = _title(context, selectedSeason);
    final previousTooltip = context.l10n.isEnglish ? 'Previous episode' : '上一集';
    final nextTooltip = context.l10n.isEnglish ? 'Next episode' : '下一集';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: widget.seasons.length < 2
                  ? Text(title, style: theme.textTheme.titleLarge)
                  : Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: CoveMenuButton(
                        minimumWidth: 168,
                        maximumHeight: 360,
                        actions: [
                          for (final season in widget.seasons)
                            CoveMenuAction(
                              key: ValueKey('episode-season-${season.id}'),
                              label: season.name,
                              selected: season.id == _selectedSeasonId,
                              onPressed: () => _selectSeason(season),
                            ),
                        ],
                        builder: (context, open, isOpen) => TextButton(
                          key: const ValueKey('episode-season-selector'),
                          onPressed: () => open(),
                          style: TextButton.styleFrom(
                            foregroundColor: theme.colorScheme.onSurface,
                            padding: const EdgeInsetsDirectional.only(
                              start: 0,
                              end: 6,
                            ),
                            minimumSize: const Size(0, 48),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleLarge,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                isOpen
                                    ? Icons.arrow_drop_up_rounded
                                    : Icons.arrow_drop_down_rounded,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
            ),
            IconButton(
              key: const ValueKey('episode-previous'),
              tooltip: previousTooltip,
              onPressed: previous == null || widget.onOpen == null
                  ? null
                  : () => widget.onOpen!(previous, _episodes),
              icon: const Icon(Icons.skip_previous_rounded),
            ),
            IconButton(
              key: const ValueKey('episode-quick-jump'),
              tooltip: context.l10n.text('快速跳转'),
              onPressed: widget.onJump == null || _episodes.length < 2
                  ? null
                  : () => widget.onJump!(
                      _episodes,
                      currentIndex < 0 ? null : widget.episode,
                    ),
              icon: const Icon(Icons.numbers_rounded),
            ),
            IconButton(
              key: const ValueKey('episode-next'),
              tooltip: nextTooltip,
              onPressed: next == null || widget.onOpen == null
                  ? null
                  : () => widget.onOpen!(next, _episodes),
              icon: const Icon(Icons.skip_next_rounded),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 158,
          child: _buildEpisodeContent(context, currentIndex),
        ),
      ],
    );
  }

  Widget _buildEpisodeContent(BuildContext context, int currentIndex) {
    if (_loading) {
      return const Center(
        child: SizedBox.square(
          dimension: 24,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
      );
    }
    if (_loadError != null) {
      final selectedSeason = widget.seasons
          .where((season) => season.id == _selectedSeasonId)
          .firstOrNull;
      return Center(
        child: TextButton.icon(
          onPressed: selectedSeason == null
              ? null
              : () => _selectSeason(selectedSeason, refresh: true),
          icon: const Icon(Icons.refresh_rounded),
          label: Text(context.l10n.text('重新加载')),
        ),
      );
    }
    if (_episodes.isEmpty) {
      return Center(child: Text(context.l10n.text('该季暂无剧集')));
    }
    return ListView.separated(
      key: ValueKey('episode-context-strip-${_selectedSeasonId ?? 'current'}'),
      scrollDirection: Axis.horizontal,
      itemCount: _episodes.length,
      padding: const EdgeInsets.only(right: 4),
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (context, index) => _EpisodeContextTile(
        server: widget.server,
        episode: _episodes[index],
        isCurrent: index == currentIndex,
        progressItem: index == currentIndex ? widget.episode : _episodes[index],
        onTap: widget.onOpen == null
            ? null
            : () => widget.onOpen!(_episodes[index], _episodes),
      ),
    );
  }
}

class _EpisodeContextTile extends StatelessWidget {
  const _EpisodeContextTile({
    required this.server,
    required this.episode,
    required this.isCurrent,
    required this.progressItem,
    required this.onTap,
  });

  final Server server;
  final MediaItem episode;
  final bool isCurrent;
  final MediaItem progressItem;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final androidMaterial = _isAndroidMaterialDetail(context);
    final duration = progressItem.runtimeTicks ?? 0;
    final position = progressItem.resumeTicks ?? 0;
    final progress = androidMaterial && duration > 0 && position > 0
        ? (position / duration).clamp(0.0, 1.0).toDouble()
        : null;
    final image = MediaImageRequest.primary(
      server,
      episode,
      role: MediaImageRole.episode,
      quality: AppDisplayLayoutScope.imageQualityOf(context),
    );
    final number = episode.indexNumber == null
        ? null
        : '${episode.indexNumber}.';
    return Semantics(
      button: onTap != null,
      selected: isCurrent,
      label: '${_episodeCode(context, episode)} ${episode.name}',
      child: _DetailFocusable(
        enabled: onTap != null,
        onActivate: onTap ?? () {},
        child: SizedBox(
          width: 176,
          child: Material(
            key: ValueKey('episode-context-surface-${episode.id}'),
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              key: ValueKey('episode-context-${episode.id}'),
              onTap: onTap,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: DecoratedBox(
                      position: androidMaterial
                          ? DecorationPosition.foreground
                          : DecorationPosition.background,
                      decoration: BoxDecoration(
                        border: isCurrent
                            ? Border.all(
                                color: theme.colorScheme.primary,
                                width: 2,
                              )
                            : null,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: ClipRSuperellipse(
                        borderRadius: BorderRadius.circular(10),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CachedNetworkImage(
                              imageUrl: image.uri.toString(),
                              httpHeaders: image.headers,
                              cacheKey: image.cacheKey,
                              cacheManager: CoveImageCacheManager.instance,
                              fit: BoxFit.cover,
                              placeholder: (_, _) => ColoredBox(
                                color: theme.colorScheme.surfaceContainerHighest,
                              ),
                              errorWidget: (_, _, _) => ColoredBox(
                                color: theme.colorScheme.surfaceContainerHighest,
                                child: const Icon(Icons.movie_outlined),
                              ),
                            ),
                            if (progress != null)
                              Positioned(
                                left: 8,
                                right: 8,
                                bottom: 6,
                                child: LinearProgressIndicator(
                                  value: progress,
                                  minHeight: 4,
                                  borderRadius: BorderRadius.circular(2),
                                  color: Colors.white,
                                  backgroundColor: Colors.black54,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 7, 4, 8),
                    child: Text(
                      '${number ?? ''}${episode.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: androidMaterial && isCurrent
                          ? theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w700,
                            )
                          : theme.textTheme.labelLarge,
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
}

class _DetailFocusable extends StatefulWidget {
  const _DetailFocusable({
    required this.child,
    required this.onActivate,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback onActivate;
  final bool enabled;

  @override
  State<_DetailFocusable> createState() => _DetailFocusableState();
}

class _DetailFocusableState extends State<_DetailFocusable> {
  var _focused = false;

  bool get _usesDirectionalFocus =>
      DeviceLayout.isTv(context) || isWindowsDesktop;

  void _handleFocusChange(bool focused) {
    if (_focused == focused) return;
    setState(() => _focused = focused);
    if (!focused) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        alignment: .35,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
      );
    });
  }

  KeyEventResult _handleKey(FocusNode _, KeyEvent event) {
    if (isCoveActivationKey(event)) {
      widget.onActivate();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final directionalFocus = _usesDirectionalFocus && widget.enabled;
    final child = directionalFocus
        ? ExcludeFocus(child: widget.child)
        : widget.child;
    return Focus(
      canRequestFocus: directionalFocus,
      skipTraversal: !directionalFocus,
      onFocusChange: directionalFocus ? _handleFocusChange : null,
      onKeyEvent: directionalFocus ? _handleKey : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        decoration: BoxDecoration(
          color: _focused
              ? Theme.of(context).colorScheme.primary.withValues(alpha: .08)
              : null,
          borderRadius: BorderRadius.circular(10),
        ),
        foregroundDecoration: _focused
            ? BoxDecoration(
                color: Theme.of(context).colorScheme.primary
                    .withValues(alpha: .08),
                borderRadius: BorderRadius.circular(10),
              )
            : null,
        child: child,
      ),
    );
  }
}

class _SimilarItemsSection extends StatelessWidget {
  const _SimilarItemsSection({
    required this.server,
    required this.items,
    required this.onOpen,
  });

  final Server server;
  final MediaSwrController<List<MediaItem>> items;
  final ValueChanged<MediaItem> onOpen;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 36),
    child: MediaRailSection(
      title: context.l10n.text('相关推荐'),
      server: server,
      controller: items,
      onOpen: onOpen,
      hideWhenEmpty: true,
      horizontalPadding: 0,
    ),
  );
}

class _DetailSummary extends StatelessWidget {
  const _DetailSummary({
    required this.detail,
    required this.theme,
    this.showTitle = true,
    this.compact = false,
    this.preferSeriesTitle = false,
  });

  final MediaDetail detail;
  final ThemeData theme;
  final bool showTitle;
  final bool compact;
  final bool preferSeriesTitle;

  @override
  Widget build(BuildContext context) {
    final seriesName = detail.seriesName?.trim();
    final useSeriesTitle =
        preferSeriesTitle &&
        detail.type == 'Episode' &&
        seriesName?.isNotEmpty == true;
    final episodeSubtitle = useSeriesTitle ? detail.name : detail.seriesName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showTitle)
          Text(
            useSeriesTitle ? seriesName! : detail.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        if (detail.type == 'Episode') ...[
          const SizedBox(height: 5),
          Text(
            '${_episodeCode(context, detail)}${episodeSubtitle == null ? '' : ' · $episodeSubtitle'}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        if (!compact &&
            detail.originalTitle?.trim().isNotEmpty == true &&
            detail.originalTitle!.trim() != detail.name) ...[
          const SizedBox(height: 4),
          Text(
            detail.originalTitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (!compact && detail.tagline?.trim().isNotEmpty == true) ...[
          const SizedBox(height: 8),
          Text(
            detail.tagline!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
        const SizedBox(height: 10),
        _MetadataLine(detail: detail),
        if (!compact && detail.genres.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final genre in detail.genres.take(4))
                Chip(label: Text(genre)),
            ],
          ),
        ],
      ],
    );
  }
}

class _OverviewSection extends StatefulWidget {
  const _OverviewSection({required this.overview});

  final String overview;

  @override
  State<_OverviewSection> createState() => _OverviewSectionState();
}

class _OverviewSectionState extends State<_OverviewSection> {
  var _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      key: const ValueKey('media-detail-overview'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CoveInteractiveSurface(
          semanticLabel: context.l10n.text(_expanded ? '收起简介' : '展开简介'),
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.text('简介'),
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                Icon(_expanded ? Icons.expand_less : Icons.expand_more),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          widget.overview,
          maxLines: _expanded ? null : 3,
          overflow: _expanded ? null : TextOverflow.ellipsis,
          style: theme.textTheme.bodyLarge?.copyWith(height: 1.55),
        ),
      ],
    );
  }
}
