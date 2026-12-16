part of 'media_detail_page.dart';

class _DetailSurface extends StatelessWidget {
  const _DetailSurface({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) =>
      CoveCard(padding: padding, child: child);
}

class _ContinueWatchingSection extends StatelessWidget {
  const _ContinueWatchingSection({
    required this.server,
    required this.episodes,
    required this.onPlay,
    required this.onRetry,
  });

  final Server server;
  final Future<List<MediaItem>> episodes;
  final _PlayEpisodeQueue onPlay;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => FutureBuilder<List<MediaItem>>(
    future: episodes,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.text('继续观看'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(
              height: 158,
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
          ],
        );
      }
      if (snapshot.hasError) {
        return Row(
          children: [
            Expanded(
              child: Text(
                context.l10n.text('继续观看加载失败'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            CoveButton(
              tone: CoveButtonTone.text,
              icon: const Icon(Icons.refresh_rounded),
              onPressed: onRetry,
              child: Text(context.l10n.text('重试')),
            ),
          ],
        );
      }
      final items = snapshot.data ?? const <MediaItem>[];
      if (items.isEmpty) return const SizedBox.shrink();
      return MediaRail(
        title: context.l10n.text('继续观看'),
        server: server,
        items: items,
        onOpen: (episode) => unawaited(onPlay(episode, items)),
        showProgress: true,
        showMediaType: false,
        showRemainingTime: true,
        landscape: true,
        horizontalPadding: 0,
      );
    },
  );
}

class _SeasonsSection extends StatefulWidget {
  const _SeasonsSection({
    required this.server,
    required this.seasons,
    required this.episodes,
    required this.onOpen,
  });

  final Server server;
  final List<MediaItem> seasons;
  final List<MediaItem> episodes;
  final _OpenMediaChild? onOpen;

  @override
  State<_SeasonsSection> createState() => _SeasonsSectionState();
}

class _SeasonsSectionState extends State<_SeasonsSection> {
  static const _seasonCardExtent = 150.0;

  final _scrollController = ScrollController();
  String? _positionedSeasonId;
  var _positionPending = false;

  @override
  void initState() {
    super.initState();
    _scheduleLastWatchedSeasonPosition();
  }

  @override
  void didUpdateWidget(covariant _SeasonsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_positionedSeasonId == null) {
      _scheduleLastWatchedSeasonPosition();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scheduleLastWatchedSeasonPosition() {
    if (_positionPending || _positionedSeasonId != null) return;
    final episode = MediaDetail.lastWatchedEpisodeFor(widget.episodes);
    final seasonId = episode?.seasonId;
    final index = seasonId == null
        ? -1
        : widget.seasons.indexWhere((season) => season.id == seasonId);
    if (index < 0) return;
    _positionPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _positionPending = false;
      if (!mounted || !_scrollController.hasClients) return;
      _positionedSeasonId = seasonId;
      final position = _scrollController.position;
      final target = (index * _seasonCardExtent)
          .clamp(position.minScrollExtent, position.maxScrollExtent)
          .toDouble();
      if ((position.pixels - target).abs() > .5) {
        _scrollController.jumpTo(target);
      }
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        context.l10n.text('季'),
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 12),
      SizedBox(
        height: 250,
        child: ListView.separated(
          controller: _scrollController,
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          itemCount: widget.seasons.length,
          separatorBuilder: (_, _) => const SizedBox(width: 14),
          itemBuilder: (context, index) {
            final season = widget.seasons[index];
            final unplayedEpisodeCount =
                season.unplayedItemCount ??
                widget.episodes
                    .where(
                      (episode) =>
                          episode.seasonId == season.id && !episode.isPlayed,
                    )
                    .length;
            return _SeasonCard(
              server: widget.server,
              season: season,
              unplayedEpisodeCount: unplayedEpisodeCount,
              onTap: widget.onOpen == null
                  ? null
                  : () => widget.onOpen!(season),
            );
          },
        ),
      ),
    ],
  );
}

class _SeasonCard extends StatelessWidget {
  const _SeasonCard({
    required this.server,
    required this.season,
    required this.unplayedEpisodeCount,
    required this.onTap,
  });

  final Server server;
  final MediaItem season;
  final int unplayedEpisodeCount;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final image = MediaImageRequest.primary(
      server,
      season,
      role: MediaImageRole.poster,
      quality: AppDisplayLayoutScope.imageQualityOf(context),
    );
    final name = season.name.trim();
    final label = name.isEmpty
        ? context.l10n.format('第 {season} 季', {
            'season': season.indexNumber ?? '—',
          })
        : name;
    return SizedBox(
      width: 136,
      child: _DetailFocusable(
        enabled: onTap != null,
        onActivate: onTap ?? () {},
        child: InkWell(
          key: ValueKey('season-card-${season.id}'),
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ClipRSuperellipse(
                  borderRadius: BorderRadius.circular(8),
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
                          child: const Center(
                            child: Icon(Icons.tv_outlined, size: 30),
                          ),
                        ),
                      ),
                      if (unplayedEpisodeCount > 0)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: const Color(0xFF2F88FF),
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: .45),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ],
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                              ),
                              child: Text(
                                unplayedEpisodeCount > 99
                                    ? '99+'
                                    : '$unplayedEpisodeCount',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  height: 1,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SeasonEpisodeList extends StatelessWidget {
  const _SeasonEpisodeList({
    required this.server,
    required this.episodes,
    required this.onOpen,
    this.onPlay,
    required this.layout,
  });

  final Server server;
  final List<MediaItem> episodes;
  final _OpenMediaChild onOpen;
  final ValueChanged<MediaItem>? onPlay;
  final _SeasonEpisodeLayout layout;

  void _openEpisode(MediaItem episode) {
    if (onPlay != null) {
      onPlay!(episode);
      return;
    }
    onOpen(episode, playbackQueue: episodes);
  }

  @override
  Widget build(BuildContext context) {
    if (layout == _SeasonEpisodeLayout.grid) {
      return _SeasonEpisodeGrid(episodes: episodes, onOpen: _openEpisode);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < episodes.length; index++) ...[
          _SeasonEpisodeTile(
            server: server,
            episode: episodes[index],
            onTap: () => _openEpisode(episodes[index]),
          ),
          if (index + 1 < episodes.length) const SizedBox(height: 12),
        ],
      ],
    );
  }
}

String _seasonEpisodeLayoutTooltip(
  BuildContext context, {
  required bool isGrid,
}) => context.l10n.isEnglish
    ? (isGrid ? 'Switch to list view' : 'Switch to grid view')
    : (isGrid ? '切换为列表视图' : '切换为网格视图');

class _SeasonEpisodeGrid extends StatelessWidget {
  const _SeasonEpisodeGrid({required this.episodes, required this.onOpen});

  final List<MediaItem> episodes;
  final ValueChanged<MediaItem> onOpen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final layout = AppDisplayLayoutScope.of(context);
      final columns =
          CoveDesignSystemScope.of(context) == CoveInterfaceStyle.material3
          ? 6
          : (constraints.maxWidth / 88).floor().clamp(3, 8);
      return GridView.builder(
        key: const ValueKey('season-episode-grid'),
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: layout.gridCrossAxisSpacing,
          mainAxisSpacing: layout.gridMainAxisSpacing,
          childAspectRatio: 1,
        ),
        itemCount: episodes.length,
        itemBuilder: (context, index) => _SeasonEpisodeGridTile(
          episode: episodes[index],
          number: episodes[index].indexNumber ?? index + 1,
          onTap: () => onOpen(episodes[index]),
        ),
      );
    },
  );
}

class _SeasonEpisodeGridTile extends StatelessWidget {
  const _SeasonEpisodeGridTile({
    required this.episode,
    required this.number,
    required this.onTap,
  });

  final MediaItem episode;
  final int number;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final numberStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w700,
      color: episode.isPlayed ? scheme.onSurfaceVariant : scheme.onSurface,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Semantics(
      button: true,
      label: '${_episodeCode(context, episode)} ${episode.name}',
      onTap: onTap,
      child: _DetailFocusable(
        onActivate: onTap,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey('season-episode-grid-${episode.id}'),
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Ink(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
                border: episode.hasResume
                    ? Border.all(color: scheme.primary, width: 1.5)
                    : null,
              ),
              child: Center(child: Text('$number', style: numberStyle)),
            ),
          ),
        ),
      ),
    );
  }
}

class _SeasonEpisodeTile extends StatelessWidget {
  const _SeasonEpisodeTile({
    required this.server,
    required this.episode,
    required this.onTap,
  });

  final Server server;
  final MediaItem episode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final image = MediaImageRequest.primary(
      server,
      episode,
      role: MediaImageRole.episode,
      quality: AppDisplayLayoutScope.imageQualityOf(context),
    );
    final duration = _episodeDurationLabel(episode);
    return _DetailFocusable(
      onActivate: onTap,
      child: InkWell(
        key: ValueKey('season-episode-${episode.id}'),
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRSuperellipse(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: 128,
                      height: 72,
                      child: CachedNetworkImage(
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
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _episodeCode(context, episode),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          episode.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                        if (duration != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            duration,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Padding(
                    padding: EdgeInsets.only(top: 24),
                    child: Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              if (episode.overview?.trim().isNotEmpty == true) ...[
                const SizedBox(height: 7),
                Text(
                  episode.overview!.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

String? _episodeDurationLabel(MediaItem episode) {
  final ticks = episode.runtimeTicks;
  if (ticks == null || ticks <= 0) return null;
  final seconds = ticks ~/ 10000000;
  if (seconds <= 0) return null;
  final minutes = seconds ~/ 60;
  final remainingSeconds = seconds % 60;
  if (minutes <= 0) return '$remainingSeconds 秒';
  return '$minutes 分${remainingSeconds.toString().padLeft(2, '0')} 秒';
}

String? _mediaDurationLabel(MediaItem item) {
  final ticks = item.runtimeTicks;
  if (ticks == null || ticks <= 0) return null;
  final totalMinutes = ticks ~/ 600000000;
  if (totalMinutes <= 0) return null;
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  if (hours <= 0) return '$minutes 分钟';
  if (minutes == 0) return '$hours 小时';
  return '$hours 小时 $minutes 分钟';
}

class _BatchDownloadPlanDialog extends StatelessWidget {
  const _BatchDownloadPlanDialog({
    required this.plan,
    required this.storage,
    required this.networkPolicy,
  });

  final OfflineDownloadPlan plan;
  final OfflineDownloadStorageStatus storage;
  final OfflineDownloadNetworkPolicy networkPolicy;

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final assessment = OfflineDownloadStorageAssessment(
      plan: plan,
      storage: storage,
    );
    final canConfirm =
        plan.downloadableCount > 0 && !assessment.knownSizeExceedsBudget;
    return CoveModalSheetContent(
      title: text.text('离线下载计划'),
      showDragHandle: MediaQuery.sizeOf(context).width < 720,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text.format('将加入 {count} 个下载任务', {'count': plan.downloadableCount}),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 16),
          _BatchPlanMetric(
            icon: Icons.wifi_outlined,
            label: text.text('下载网络'),
            value: text.text(
              networkPolicy == OfflineDownloadNetworkPolicy.wifiOnly
                  ? '仅 Wi-Fi'
                  : '任意网络',
            ),
          ),
          const SizedBox(height: 10),
          _BatchPlanMetric(
            icon: Icons.storage_outlined,
            label: text.text('已知下载大小'),
            value: _offlineSizeLabel(plan.knownBytes),
          ),
          const SizedBox(height: 10),
          _BatchPlanMetric(
            icon: Icons.shield_outlined,
            label: text.text('下载保留空间'),
            value: _offlineSizeLabel(storage.storageReserveBytes),
          ),
          const SizedBox(height: 10),
          _BatchPlanMetric(
            icon: Icons.sd_storage_outlined,
            label: text.text('可用下载空间'),
            value: _offlineSizeLabel(storage.bytesAvailableForDownloads),
          ),
          if (plan.unknownSizeCount > 0) ...[
            const SizedBox(height: 12),
            Text(
              text.format('另有 {count} 项大小未知，将在入队时检查空间', {
                'count': plan.unknownSizeCount,
              }),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (assessment.knownSizeExceedsBudget) ...[
            const SizedBox(height: 12),
            Text(
              text.text('已知下载大小超过当前可用空间'),
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: Theme.of(context).colorScheme.error),
            ),
          ],
          if (plan.skippedCount > 0) ...[
            const SizedBox(height: 20),
            Text(
              text.format('跳过 {count} 项', {'count': plan.skippedCount}),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            for (final reason in OfflineDownloadPlanSkipReason.values)
              if (plan.skippedCountFor(reason) > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '${_batchSkipLabel(text, reason)} ${plan.skippedCountFor(reason)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
          ],
          if (plan.downloadableCount == 0) ...[
            const SizedBox(height: 12),
            Text(
              text.text('没有符合当前下载条件的剧集'),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ],
      ),
      footer: Align(
        alignment: Alignment.centerRight,
        child: Wrap(
          spacing: 8,
          children: [
            CoveButton(
              tone: CoveButtonTone.text,
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(text.text('取消')),
            ),
            CoveButton(
              onPressed: canConfirm
                  ? () => Navigator.of(context).pop(true)
                  : null,
              child: Text(text.text('确认下载')),
            ),
          ],
        ),
      ),
    );
  }
}

class _BatchPlanMetric extends StatelessWidget {
  const _BatchPlanMetric({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 19),
      const SizedBox(width: 10),
      Expanded(child: Text(label)),
      const SizedBox(width: 12),
      Text(value, style: Theme.of(context).textTheme.bodyMedium),
    ],
  );
}

String _batchSkipLabel(
  CoveLocalizations text,
  OfflineDownloadPlanSkipReason reason,
) => text.text(switch (reason) {
  OfflineDownloadPlanSkipReason.existingDownload => '已有离线任务',
  OfflineDownloadPlanSkipReason.requiresTranscoding => '需要转码',
  OfflineDownloadPlanSkipReason.downloadDisabled => '服务器禁用下载',
  OfflineDownloadPlanSkipReason.unavailable => '暂时无法准备',
  OfflineDownloadPlanSkipReason.batchLimit => '超过单次计划上限',
  OfflineDownloadPlanSkipReason.duplicate => '重复项目',
});

String _offlineSizeLabel(int bytes) {
  if (bytes == 0) return 'Unlimited';
  if (bytes >= 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1024).toStringAsFixed(0)} KB';
}

class _MusicTrackSection extends StatelessWidget {
  const _MusicTrackSection({required this.tracks, required this.onPlay});

  final List<MediaItem> tracks;
  final ValueChanged<MediaItem> onPlay;

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                text.text('曲目'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            Text(
              text.format('{count} 首', {'count': tracks.length}),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (var index = 0; index < tracks.length; index++)
          CoveInteractiveSurface(
            semanticLabel: tracks[index].albumArtist == null
                ? tracks[index].name
                : '${tracks[index].name}, ${tracks[index].albumArtist}',
            onTap: () => onPlay(tracks[index]),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: SizedBox(
                width: 32,
                child: Text(
                  '${tracks[index].indexNumber ?? index + 1}',
                  textAlign: TextAlign.center,
                ),
              ),
              title: Text(
                tracks[index].name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: tracks[index].albumArtist == null
                  ? null
                  : Text(
                      tracks[index].albumArtist!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
              trailing: const Icon(Icons.play_arrow_rounded),
            ),
          ),
      ],
    );
  }
}

class _CollectionItemsSection extends StatelessWidget {
  const _CollectionItemsSection({
    required this.title,
    required this.items,
    this.onPlay,
    this.onOpen,
  });

  final String title;
  final List<MediaItem> items;
  final ValueChanged<MediaItem>? onPlay;
  final ValueChanged<MediaItem>? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
            Text('${items.length}', style: theme.textTheme.bodySmall),
          ],
        ),
        const SizedBox(height: 8),
        for (var index = 0; index < items.length; index++)
          Builder(
            builder: (context) {
              final item = items[index];
              final canActivate =
                  onOpen != null || (onPlay != null && item.isPlayable);
              return CoveInteractiveSurface(
                key: ValueKey('collection-item-${item.id}'),
                semanticLabel: item.seriesName == null
                    ? item.title
                    : '${item.title}, ${item.seriesName}',
                onTap: canActivate
                    ? () {
                        if (onOpen != null) {
                          onOpen!(item);
                        } else if (onPlay != null && item.isPlayable) {
                          onPlay!(item);
                        }
                      }
                    : null,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: SizedBox(
                    width: 32,
                    child: Text('${index + 1}', textAlign: TextAlign.center),
                  ),
                  title: Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: item.seriesName == null
                      ? null
                      : Text(
                          item.seriesName!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                  trailing: Icon(
                    onPlay != null && item.isPlayable
                        ? Icons.play_arrow_rounded
                        : Icons.chevron_right_rounded,
                  ),
                  enabled: canActivate,
                ),
              );
            },
          ),
      ],
    );
  }
}
