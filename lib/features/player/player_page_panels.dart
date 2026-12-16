part of 'player_page.dart';

class _UnlockControlsButton extends StatelessWidget {
  const _UnlockControlsButton({required this.visible, required this.onUnlock});

  final bool visible;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !visible,
    child: AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 180),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final padding = MediaQuery.paddingOf(context);
          final safeWidth = constraints.maxWidth - padding.horizontal;
          final safeHeight = constraints.maxHeight - padding.vertical;
          final appleLandscape =
              _isCupertinoAndroidPlayer(context) &&
              safeWidth >= 520 &&
              safeWidth > safeHeight;
          if (appleLandscape) {
            return SafeArea(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: _PlayerOverlayIconButton(
                    tooltip: context.l10n.text('解锁控制'),
                    icon: Icons.lock_outline_rounded,
                    onPressed: onUnlock,
                  ),
                ),
              ),
            );
          }
          return Center(
            child: CoveButton(
              onPressed: onUnlock,
              icon: const Icon(Icons.lock_open),
              child: Text(context.l10n.text('解锁控制')),
            ),
          );
        },
      ),
    ),
  );
}

class _NextEpisodeOverlay extends StatelessWidget {
  static const _bottomClearance = 112.0;

  const _NextEpisodeOverlay({
    this.seconds,
    this.onCancel,
    required this.onPlayNow,
  });

  final int? seconds;
  final VoidCallback? onCancel;
  final Future<void> Function() onPlayNow;

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    return Align(
      alignment: Alignment.bottomRight,
      child: SafeArea(
        // Keep the completion action above the progress and track controls.
        minimum: const EdgeInsets.only(
          left: 20,
          top: 20,
          right: 20,
          bottom: _bottomClearance,
        ),
        child: Material(
          color: const Color(0xE6202124),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  seconds == null
                      ? text.text('本集播放完成')
                      : text.format('即将播放下一集 {seconds}', {'seconds': seconds}),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onCancel != null)
                      CoveButton(
                        onPressed: onCancel,
                        tone: CoveButtonTone.text,
                        child: Text(text.text('取消')),
                      ),
                    const SizedBox(width: 8),
                    CoveButton(
                      onPressed: onPlayNow,
                      child: Text(text.text('播放下一集')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SleepTimerSheet extends StatefulWidget {
  const _SleepTimerSheet({required this.controller});

  final SleepTimerController controller;

  @override
  State<_SleepTimerSheet> createState() => _SleepTimerSheetState();
}

class _SleepTimerSheetState extends State<_SleepTimerSheet> {
  final _minutesController = TextEditingController();
  String? _customDurationError;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_refresh);
    _refreshTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (widget.controller.state.isCountdown) _refresh();
    });
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    widget.controller.removeListener(_refresh);
    _minutesController.dispose();
    super.dispose();
  }

  void _start(Duration duration) {
    widget.controller.start(duration);
    Navigator.of(context).pop();
  }

  void _startCustomDuration() {
    final minutes = int.tryParse(_minutesController.text.trim());
    if (minutes == null || minutes <= 0) {
      setState(() => _customDurationError = context.l10n.text('请输入大于 0 的分钟数'));
      return;
    }
    _start(Duration(minutes: minutes));
  }

  String? _subtitle() {
    final state = widget.controller.state;
    final text = context.l10n;
    if (state.isCountdown) {
      final remaining = widget.controller.remaining ?? Duration.zero;
      final seconds = (remaining.inMilliseconds + 999) ~/ 1000;
      final hours = seconds ~/ 3600;
      final minutes = (seconds ~/ 60) % 60;
      final secondPart = (seconds % 60).toString().padLeft(2, '0');
      final minutePart = minutes.toString().padLeft(2, '0');
      final time = hours > 0
          ? '$hours:$minutePart:$secondPart'
          : '$minutePart:$secondPart';
      return text.format('剩余 {time} 后暂停', {'time': time});
    }
    if (state.stopsAfterCurrentItem) {
      return text.text('当前媒体结束后暂停');
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final state = widget.controller.state;
    return CoveModalSheetContent(
      title: text.text('睡眠定时'),
      subtitle: _subtitle(),
      showDragHandle: MediaQuery.sizeOf(context).width < 720,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final preset in SleepTimerPreset.options)
            CoveInteractiveSurface(
              onTap: () => _start(preset.duration),
              semanticLabel: text.format('{minutes} 分钟', {
                'minutes': preset.minutes,
              }),
              borderRadius: const BorderRadius.all(Radius.circular(12)),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.timer_outlined),
                title: Text(
                  text.format('{minutes} 分钟', {'minutes': preset.minutes}),
                ),
                trailing: state.isCountdown && state.duration == preset.duration
                    ? const Icon(Icons.check_rounded)
                    : null,
              ),
            ),
          const Divider(height: 24),
          CoveInteractiveSurface(
            onTap: () {
              widget.controller.stopAfterCurrentItem();
              Navigator.of(context).pop();
            },
            semanticLabel: text.text('当前媒体结束后暂停'),
            borderRadius: const BorderRadius.all(Radius.circular(12)),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.playlist_add_check_outlined),
              title: Text(text.text('当前媒体结束后暂停')),
              trailing: state.stopsAfterCurrentItem
                  ? const Icon(Icons.check_rounded)
                  : null,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: CoveTextField(
                  controller: _minutesController,
                  autofocus: false,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onSubmitted: (_) => _startCustomDuration(),
                  label: text.text('自定义分钟数'),
                  errorText: _customDurationError,
                ),
              ),
              const SizedBox(width: 8),
              CoveIconButton(
                tooltip: text.text('开始定时'),
                onPressed: _startCustomDuration,
                icon: const Icon(Icons.check_rounded),
              ),
            ],
          ),
        ],
      ),
      footer: state.isActive
          ? Align(
              alignment: Alignment.centerRight,
              child: CoveButton(
                onPressed: () {
                  widget.controller.cancel();
                  Navigator.of(context).pop();
                },
                tone: CoveButtonTone.text,
                icon: const Icon(Icons.timer_off_outlined),
                child: Text(text.text('取消睡眠定时')),
              ),
            )
          : null,
    );
  }
}

class _PlayerQueuePanel extends StatelessWidget {
  const _PlayerQueuePanel({required this.items, required this.selectedIndex});

  final List<MediaItem> items;
  final int selectedIndex;

  @override
  Widget build(BuildContext context) => _PlayerOverlayPanel(
    title: context.l10n.text('播放队列'),
    subtitle: context.l10n.format('{count} 个项目', {'count': items.length}),
    children: [
      for (var index = 0; index < items.length; index++)
        _PlayerOverlayPanelAction(
          icon: index == selectedIndex
              ? Icons.equalizer
              : index < selectedIndex
              ? Icons.check_rounded
              : Icons.play_circle_outline,
          label: '${index + 1}. ${items[index].title}',
          detail: items[index].seriesName,
          selected: index == selectedIndex,
          autofocus: index == selectedIndex && DeviceLayout.isTv(context),
          onTap: () => _popPlayerPanel(context, index),
        ),
    ],
  );
}

class _PlayerEpisodeStrip extends StatefulWidget {
  const _PlayerEpisodeStrip({
    required this.server,
    required this.repository,
    required this.items,
    required this.selectedIndex,
    required this.loadSeasons,
  });

  final Server server;
  final MediaServerRepository repository;
  final List<MediaItem> items;
  final int selectedIndex;
  final bool loadSeasons;

  @override
  State<_PlayerEpisodeStrip> createState() => _PlayerEpisodeStripState();
}

class _PlayerEpisodeStripState extends State<_PlayerEpisodeStrip> {
  late final ScrollController _scrollController;
  late List<MediaItem> _visibleItems;
  List<MediaItem> _seasons = const [];
  MediaItem? _pendingSeason;
  Object? _seasonError;
  Object? _episodeError;
  bool _loadingSeasons = false;
  bool _loadingEpisodes = false;
  String? _selectedSeasonId;
  late double _tileWidth;
  bool _initialized = false;
  int _seasonLoadGeneration = 0;
  int _episodeLoadGeneration = 0;

  MediaItem? get _currentItem =>
      widget.selectedIndex < 0 || widget.selectedIndex >= widget.items.length
      ? null
      : widget.items[widget.selectedIndex];

  @override
  void initState() {
    super.initState();
    _visibleItems = widget.items;
    _selectedSeasonId = _currentItem?.seasonId;
    if (widget.loadSeasons && _currentItem?.seriesId != null) {
      _loadingSeasons = true;
      unawaited(_loadSeasons());
    }
  }

  @override
  void didUpdateWidget(covariant _PlayerEpisodeStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.items, widget.items)) {
      _seasonLoadGeneration++;
      _episodeLoadGeneration++;
      _visibleItems = widget.items;
      _seasons = const [];
      _selectedSeasonId = _currentItem?.seasonId;
      _seasonError = null;
      _episodeError = null;
      _loadingSeasons = false;
      _loadingEpisodes = false;
      _pendingSeason = null;
      if (widget.loadSeasons && _currentItem?.seriesId != null) {
        _loadingSeasons = true;
        unawaited(_loadSeasons());
      }
      _scrollToCurrentItem();
    } else if (oldWidget.selectedIndex != widget.selectedIndex) {
      final previousItem =
          oldWidget.selectedIndex < 0 ||
              oldWidget.selectedIndex >= oldWidget.items.length
          ? null
          : oldWidget.items[oldWidget.selectedIndex];
      final currentItem = _currentItem;
      final currentSeasonId = currentItem?.seasonId;
      if (_selectedSeasonId == previousItem?.seasonId &&
          currentSeasonId != previousItem?.seasonId &&
          currentSeasonId != null) {
        final season = _seasons
            .where((entry) => entry.id == currentSeasonId)
            .firstOrNull;
        if (season != null) {
          unawaited(_loadSeason(season, revealItem: currentItem));
        }
      }
      _scrollToCurrentItem(currentItem);
    }
  }

  void _scrollToCurrentItem([MediaItem? item]) {
    final current = item ?? _currentItem;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final index = _visibleItems.indexWhere(
        (entry) => entry.id == current?.id,
      );
      if (index >= 0) {
        final position = _scrollController.position;
        final target = math.max(0, index - 2) * _tileWidth;
        position.jumpTo(target.clamp(0.0, position.maxScrollExtent).toDouble());
      }
    });
  }

  Future<void> _loadSeasons() async {
    final generation = ++_seasonLoadGeneration;
    final seriesId = _currentItem?.seriesId;
    if (seriesId == null) return;
    try {
      final detail = await widget.repository.detail(widget.server, seriesId);
      final hierarchy = await widget.repository.detailHierarchy(
        widget.server,
        detail,
      );
      if (!mounted || generation != _seasonLoadGeneration) return;
      setState(() {
        _seasons = hierarchy.seasons;
        _loadingSeasons = false;
        _seasonError = null;
      });
    } on Object catch (error) {
      if (!mounted || generation != _seasonLoadGeneration) return;
      setState(() {
        _loadingSeasons = false;
        _seasonError = error;
      });
    }
  }

  Future<void> _loadSeason(MediaItem season, {MediaItem? revealItem}) async {
    if (_loadingEpisodes) return;
    final generation = ++_episodeLoadGeneration;
    setState(() {
      _pendingSeason = season;
      _loadingEpisodes = true;
      _episodeError = null;
    });
    try {
      final episodes = await widget.repository.playableEpisodesFor(
        widget.server,
        season,
      );
      if (!mounted || generation != _episodeLoadGeneration) return;
      setState(() {
        _visibleItems = List.unmodifiable(episodes);
        _selectedSeasonId = season.id;
        _loadingEpisodes = false;
        _pendingSeason = null;
      });
      if (revealItem != null) {
        _scrollToCurrentItem(revealItem);
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _scrollController.hasClients) {
            _scrollController.jumpTo(0);
          }
        });
      }
    } on Object catch (error) {
      if (!mounted || generation != _episodeLoadGeneration) return;
      setState(() {
        _loadingEpisodes = false;
        _episodeError = error;
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tileWidth = (MediaQuery.sizeOf(context).width * .19)
        .clamp(112.0, 176.0)
        .toDouble();
    if (!_initialized) {
      _tileWidth = tileWidth;
      _scrollController = ScrollController();
      _initialized = true;
      _scrollToCurrentItem();
    } else if (_tileWidth != tileWidth) {
      _tileWidth = tileWidth;
      _scrollToCurrentItem();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  /// PP3:无缩略图数据或加载失败时的占位——纯色底 + 集号,不造假图。
  Widget _episodeThumbnailFallback(MediaItem item, int index) => ColoredBox(
    color: const Color(0xFF303034),
    child: Center(
      child: _isCupertinoAndroidPlayer(context) && item.indexNumber == null
          ? const Icon(Icons.movie_outlined, color: Colors.white38, size: 22)
          : Text(
              '${item.indexNumber ?? index + 1}',
              style: const TextStyle(
                color: Colors.white38,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final quality = AppDisplayLayoutScope.imageQualityOf(context);
    final viewportHeight = MediaQuery.sizeOf(context).height;
    final apple = _isCupertinoAndroidPlayer(context);
    final showSeasonSelector =
        widget.loadSeasons &&
        _currentItem?.seriesId != null &&
        (_loadingSeasons || _seasonError != null || _seasons.length > 1);
    final normalSeasonBarHeight = viewportHeight < 400 ? 36.0 : 44.0;
    final seasonBarHeight = apple
        ? math.max(
            _seasonError != null ? 48.0 : normalSeasonBarHeight,
            MediaQuery.textScalerOf(context)
                    .scale(CoveTextStyle.subheadline.size) *
                CoveTextStyle.subheadline.leading /
                CoveTextStyle.subheadline.size +
                16,
          )
        : normalSeasonBarHeight;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final stripHeight = apple
        ? (viewportHeight * .34 + math.max(0.0, textScale - 1) * 30)
              .clamp(100.0, 210.0)
              .toDouble()
        : (viewportHeight * .34).clamp(100.0, 182.0).toDouble();
    return Material(
      color: Colors.transparent,
      child: SafeArea(
        top: false,
        child: Container(
          height: stripHeight + (showSeasonSelector ? seasonBarHeight : 0),
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: apple
                  ? const [Color(0x99101012), Color(0xF20F1012)]
                  : const [Colors.transparent, Color(0xD9000000)],
            ),
          ),
          child: Column(
            children: [
              if (showSeasonSelector)
                SizedBox(
                  height: seasonBarHeight,
                  child: Row(
                    children: [
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          _currentItem?.seriesName ?? context.l10n.text('选季'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: apple
                              ? CoveTextStyle.subheadline.of(context).copyWith(
                                  color: Colors.white,
                                )
                              : const TextStyle(color: Colors.white),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_loadingSeasons)
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else if (_seasonError != null)
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * .4,
                          ),
                          child: TextButton(
                            onPressed: () {
                              setState(() {
                                _loadingSeasons = true;
                                _seasonError = null;
                              });
                              unawaited(_loadSeasons());
                            },
                            child: Text(
                              context.l10n.text('选季加载失败，重试'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                      else if (_seasons.isNotEmpty)
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * .4,
                          ),
                          child: PopupMenuButton<MediaItem>(
                            enabled: !_loadingEpisodes,
                            tooltip: context.l10n.text('选季'),
                            onSelected: (season) =>
                                unawaited(_loadSeason(season)),
                            itemBuilder: (context) => [
                              for (final season in _seasons)
                                PopupMenuItem(
                                  value: season,
                                  child: Text(season.name),
                                ),
                            ],
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      _seasons
                                              .where(
                                                (season) =>
                                                    season.id ==
                                                    _selectedSeasonId,
                                              )
                                              .firstOrNull
                                              ?.name ??
                                          context.l10n.text('选季'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: apple
                                          ? CoveTextStyle.subheadline
                                                .of(context)
                                                .copyWith(color: Colors.white)
                                          : const TextStyle(color: Colors.white),
                                    ),
                                  ),
                                  const Icon(
                                    Icons.arrow_drop_down,
                                    color: Colors.white,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(width: 12),
                    ],
                  ),
                ),
              if (_seasonError != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    _seasonError.toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70),
                  ),
                ),
              Expanded(
                child: _loadingEpisodes
                    ? const Center(child: CircularProgressIndicator())
                    : _episodeError != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _episodeError.toString(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white70),
                            ),
                            TextButton(
                              onPressed: () =>
                                  unawaited(_loadSeason(_pendingSeason!)),
                              child: Text(context.l10n.text('剧集加载失败，重试')),
                            ),
                          ],
                        ),
                      )
                    : _visibleItems.isEmpty
                    ? Center(
                        child: Text(
                          context.l10n.text('当前季没有可播放剧集'),
                          style: const TextStyle(color: Colors.white70),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        itemCount: _visibleItems.length,
                        itemBuilder: (context, index) {
                          final item = _visibleItems[index];
                          final selected = item.id == _currentItem?.id;
                          final hasArtwork =
                              item.primaryImageTag?.isNotEmpty == true ||
                              item.backdropImageTag?.isNotEmpty == true ||
                              item.parentBackdropImageTag?.isNotEmpty == true ||
                              item.seriesPrimaryImageTag?.isNotEmpty == true;
                          final image = hasArtwork
                              ? MediaImageRequest.bestAvailable(
                                  widget.server,
                                  item,
                                  landscape: true,
                                  role: MediaImageRole.episode,
                                  quality: quality,
                                )
                              : null;
                          return SizedBox(
                            width: _tileWidth,
                            child: InkWell(
                              onTap: () => Navigator.of(
                                context,
                                rootNavigator: true,
                              ).pop((index: index, queue: _visibleItems)),
                              child: Padding(
                                padding: const EdgeInsets.only(right: 12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // PP3:16:9 缩略卡。条带高度随窗口变化,
                                    // 放不完整 16:9 时按可用高度缩宽居中,不裁切变形。
                                    Expanded(
                                      child: Center(
                                        child: AspectRatio(
                                          aspectRatio: 16 / 9,
                                          child: DecoratedBox(
                                            // 选中白框必须画在前景层,
                                            // 否则会被满幅缩略图盖住。
                                            position:
                                                DecorationPosition.foreground,
                                            decoration: ShapeDecoration(
                                              shape: RoundedSuperellipseBorder(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      CoveCorner.xs,
                                                    ),
                                                side: BorderSide(
                                                  color: selected
                                                      ? Colors.white
                                                      : Colors.transparent,
                                                  width: 2,
                                                ),
                                              ),
                                            ),
                                            child: ClipRSuperellipse(
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    CoveCorner.xs,
                                                  ),
                                              child: image == null
                                                  ? _episodeThumbnailFallback(
                                                      item,
                                                      index,
                                                    )
                                                  : CachedNetworkImage(
                                                      imageUrl: image.uri
                                                          .toString(),
                                                      httpHeaders:
                                                          image.headers,
                                                      cacheKey: image.cacheKey,
                                                      fit: BoxFit.cover,
                                                      width: double.infinity,
                                                      placeholder: (_, _) =>
                                                          const ColoredBox(
                                                            color: Color(
                                                              0xFF303034,
                                                            ),
                                                          ),
                                                      errorWidget: (_, _, _) =>
                                                          _episodeThumbnailFallback(
                                                            item,
                                                            index,
                                                          ),
                                                    ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      item.indexNumber == null
                                          ? apple
                                                ? item.name
                                                : '${index + 1}. ${item.name}'
                                          : '${context.l10n.text('第')} ${item.indexNumber} ${context.l10n.text('集')}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: apple
                                          ? CoveTextStyle.subheadline
                                                .of(context, emphasized: true)
                                                .copyWith(color: Colors.white)
                                          : const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w700,
                                            ),
                                    ),
                                    if (!apple || item.indexNumber != null)
                                      Text(
                                        item.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: apple
                                            ? CoveTextStyle.caption1
                                                  .of(context)
                                                  .copyWith(
                                                    color: Colors.white70,
                                                  )
                                            : const TextStyle(
                                                color: Colors.white70,
                                                fontSize: 12,
                                              ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PlayerTimelinePanel extends StatefulWidget {
  const PlayerTimelinePanel({
    super.key,
    required this.entries,
    required this.chapters,
    required this.currentPosition,
    required this.clock,
    required this.onSelectPosition,
  });

  final List<PlayerTimelineEntry> entries;
  final List<PlayerTimelineChapter> chapters;
  final Duration Function() currentPosition;
  final String Function(Duration) clock;
  final ValueChanged<Duration> onSelectPosition;

  @override
  State<PlayerTimelinePanel> createState() => _PlayerTimelinePanelState();
}

class _PlayerTimelinePanelState extends State<PlayerTimelinePanel> {
  late final TextEditingController _searchController;
  late final ScrollController _chapterScrollController;
  late final ScrollController _entryScrollController;
  late List<PlayerTimelineEntry> _visibleEntries;
  Timer? _positionTimer;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _chapterScrollController = ScrollController();
    _entryScrollController = ScrollController();
    _visibleEntries = searchPlayerTimeline(widget.entries);
    _positionTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant PlayerTimelinePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.entries, widget.entries)) {
      _visibleEntries = searchPlayerTimeline(widget.entries, query: _query);
    }
  }

  void _updateQuery(String value) {
    if (_query == value) return;
    setState(() {
      _query = value;
      _visibleEntries = searchPlayerTimeline(widget.entries, query: value);
    });
  }

  @override
  void dispose() {
    _positionTimer?.cancel();
    _searchController.dispose();
    _chapterScrollController.dispose();
    _entryScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final androidTouch =
        defaultTargetPlatform == TargetPlatform.android &&
        !DeviceLayout.isTv(context);
    final entries = _visibleEntries;
    final position = widget.currentPosition();
    final subtitle = text.format('{chapters} 个章节，{entries} 个条目', {
      'chapters': widget.chapters.length,
      'entries': widget.entries.length,
    });
    final listHeight = (MediaQuery.sizeOf(context).height * .34)
        .clamp(150.0, 340.0)
        .toDouble();
    final chapterHeight = (MediaQuery.sizeOf(context).height * .18)
        .clamp(96.0, 170.0)
        .toDouble();
    return FocusTraversalGroup(
      policy: WidgetOrderTraversalPolicy(),
      child: _PlayerOverlayPanel(
        title: text.text('时间轴'),
        subtitle: subtitle,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: androidTouch
                ? TextField(
                    controller: _searchController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: text.text('搜索字幕和弹幕'),
                      hintStyle: const TextStyle(color: Colors.white54),
                      prefixIconColor: Colors.white70,
                      suffixIconColor: Colors.white70,
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: text.text('清除搜索'),
                              onPressed: () {
                                _searchController.clear();
                                _updateQuery('');
                              },
                              icon: const Icon(Icons.clear_rounded),
                            ),
                      filled: true,
                      fillColor: const Color(0xFF28282B),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    textInputAction: TextInputAction.search,
                    onChanged: _updateQuery,
                  )
                : CoveTextField(
                    controller: _searchController,
                    placeholder: text.text('搜索字幕和弹幕'),
                    prefix: const Icon(Icons.search_rounded),
                    suffix: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: text.text('清除搜索'),
                            onPressed: () {
                              _searchController.clear();
                              _updateQuery('');
                            },
                            icon: const Icon(Icons.clear_rounded),
                          ),
                    textInputAction: TextInputAction.search,
                    onChanged: _updateQuery,
                  ),
          ),
          if (widget.chapters.isNotEmpty) ...[
            _PlayerTimelineSectionTitle(
              icon: Icons.format_list_numbered_rounded,
              title: text.text('章节'),
            ),
            SizedBox(
              height: chapterHeight,
              child: ListView.builder(
                controller: _chapterScrollController,
                primary: false,
                itemCount: widget.chapters.length,
                itemBuilder: (context, index) {
                  final chapter = widget.chapters[index];
                  final active = chapter.contains(position);
                  return _PlayerTimelineListTile(
                    key: ValueKey(
                      'player-timeline-chapter-${chapter.start.inMilliseconds}',
                    ),
                    icon: Icons.bookmark_outline_rounded,
                    title: chapter.name,
                    detail: chapter.end == null
                        ? widget.clock(chapter.start)
                        : '${widget.clock(chapter.start)} - '
                              '${widget.clock(chapter.end!)}',
                    active: active,
                    autofocus: index == 0,
                    onTap: () => widget.onSelectPosition(chapter.start),
                  );
                },
              ),
            ),
          ],
          _PlayerTimelineSectionTitle(
            icon: Icons.notes_rounded,
            title: text.text('字幕和弹幕'),
          ),
          SizedBox(
            height: listHeight,
            child: entries.isEmpty
                ? Center(
                    child: Text(
                      text.text('没有匹配的时间轴条目'),
                      style: _isCupertinoAndroidPlayer(context)
                          ? const TextStyle(color: Colors.white70)
                          : null,
                    ),
                  )
                : ListView.builder(
                    controller: _entryScrollController,
                    primary: false,
                    itemCount: entries.length,
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      final active = entry.contains(position);
                      return _PlayerTimelineListTile(
                        key: ValueKey(
                          'player-timeline-entry-${entry.kind.name}-'
                          '${entry.start.inMilliseconds}-${entry.text}',
                        ),
                        icon: entry.kind == PlayerTimelineEntryKind.subtitle
                            ? Icons.subtitles_outlined
                            : Icons.chat_bubble_outline_rounded,
                        title: entry.text,
                        detail: '${entry.label}  ${widget.clock(entry.start)}',
                        active: active,
                        autofocus: widget.chapters.isEmpty && index == 0,
                        onTap: () => widget.onSelectPosition(entry.start),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _PlayerTimelineSectionTitle extends StatelessWidget {
  const _PlayerTimelineSectionTitle({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final style = CoveDesignSystemScope.of(context);
    final darkPanel =
        defaultTargetPlatform == TargetPlatform.android &&
            !DeviceLayout.isTv(context) ||
        style == CoveInterfaceStyle.material3;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
      child: Row(
        children: [
          Icon(icon, size: 18, color: darkPanel ? Colors.white70 : null),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
              color: darkPanel ? Colors.white : null,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayerTimelineListTile extends StatelessWidget {
  const _PlayerTimelineListTile({
    super.key,
    required this.icon,
    required this.title,
    required this.detail,
    required this.active,
    required this.autofocus,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final bool active;
  final bool autofocus;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = CoveDesignSystemScope.of(context);
    final darkPanel =
        defaultTargetPlatform == TargetPlatform.android &&
            !DeviceLayout.isTv(context) ||
        style == CoveInterfaceStyle.material3;
    final foreground = darkPanel
        ? Colors.white
        : Theme.of(context).colorScheme.onSurface;
    final secondary = darkPanel
        ? Colors.white60
        : Theme.of(context).colorScheme.onSurfaceVariant;
    final apple = _isCupertinoAndroidPlayer(context);
    return _PlayerTimelineFocusableTile(
      title: title,
      detail: detail,
      autofocus: autofocus,
      onTap: onTap,
      child: ListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
        selected: active,
        selectedTileColor: apple
            ? const Color(0x1FFFFFFF)
            : darkPanel
            ? const Color(0x339FC5FF)
            : Theme.of(context).colorScheme.secondaryContainer,
        leading: Icon(
          icon,
          color: active
              ? apple
                    ? Colors.white
                    : const Color(0xFF9FC5FF)
              : darkPanel
              ? Colors.white70
              : null,
        ),
        title: Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: apple
              ? CoveTextStyle.subheadline.of(context).copyWith(
                  color: foreground,
                )
              : TextStyle(color: foreground),
        ),
        subtitle: Text(
          detail,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: apple
              ? CoveTextStyle.footnote.of(context).copyWith(color: secondary)
              : TextStyle(color: secondary),
        ),
        onTap: onTap,
      ),
    );
  }
}

class _PlayerTimelineFocusableTile extends StatefulWidget {
  const _PlayerTimelineFocusableTile({
    required this.title,
    required this.detail,
    required this.autofocus,
    required this.onTap,
    required this.child,
  });

  final String title;
  final String detail;
  final bool autofocus;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_PlayerTimelineFocusableTile> createState() =>
      _PlayerTimelineFocusableTileState();
}

class _PlayerTimelineFocusableTileState
    extends State<_PlayerTimelineFocusableTile> {
  var _focused = false;
  var _hovered = false;

  void _keepFocusedTileVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_focused) return;
      unawaited(
        Scrollable.ensureVisible(
          context,
          duration: const Duration(milliseconds: 120),
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final style = CoveDesignSystemScope.of(context);
    final focusColor = style == CoveInterfaceStyle.fluent
        ? const Color(0xFF4CC2FF)
        : Theme.of(context).colorScheme.primary;
    return FocusableActionDetector(
      autofocus: widget.autofocus,
      shortcuts: coveActivationShortcuts,
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap();
            return null;
          },
        ),
      },
      onFocusChange: (value) {
        if (mounted && _focused != value) setState(() => _focused = value);
        if (value) _keepFocusedTileVisible();
      },
      onShowFocusHighlight: (value) {
        if (!value && mounted && _focused) setState(() => _focused = false);
      },
      mouseCursor: SystemMouseCursors.click,
      child: MouseRegion(
        onEnter: (_) {
          if (mounted && !_hovered) setState(() => _hovered = true);
        },
        onExit: (_) {
          if (mounted && _hovered) setState(() => _hovered = false);
        },
        child: Semantics(
          button: true,
          enabled: true,
          label: '${widget.title}, ${widget.detail}',
          onTap: widget.onTap,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _focused || _hovered
                  ? focusColor.withValues(alpha: _focused ? .10 : .08)
                  : null,
              borderRadius: BorderRadius.circular(4),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _PreciseSpeedEditor extends StatefulWidget {
  const _PreciseSpeedEditor({
    required this.initialSpeed,
    required this.onSaved,
  });

  final double initialSpeed;
  final ValueChanged<double> onSaved;

  @override
  State<_PreciseSpeedEditor> createState() => _PreciseSpeedEditorState();
}

class _PreciseSpeedEditorState extends State<_PreciseSpeedEditor> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialSpeed.toString());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final value = parsePlayerSpeed(_controller.text);
    if (value == null) {
      setState(() => _error = context.l10n.text('请输入 0.25 至 8.0 之间的数字'));
      return;
    }
    widget.onSaved(value);
    _popPlayerPanel(context);
  }

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    return _PlayerOverlayPanel(
      title: text.text('精确播放速度'),
      subtitle: text.text('范围 0.25x 至 8.0x'),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          child: CoveTextField(
            controller: _controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            label: text.text('播放速度'),
            errorText: _error,
            onSubmitted: (_) => _save(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          child: Align(
            alignment: Alignment.centerRight,
            child: CoveButton(
              onPressed: _save,
              icon: const Icon(Icons.check_rounded),
              child: Text(text.text('应用')),
            ),
          ),
        ),
      ],
    );
  }
}
