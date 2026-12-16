part of 'media_detail_page.dart';

Future<({OtherPlaybackSource entry, PlaybackMediaSource? mediaSource})?>
chooseCupertinoPlaybackSource(
  BuildContext context,
  OtherPlaybackSourceSearchResult result, {
  required bool showBadges,
  }
) async {
  final selection = await showCoveAdaptiveSheet<_OtherPlaybackSourceSelection>(
    context,
    barrierLabel: '关闭资源',
    builder: (_) => _OtherPlaybackSourceSheet(
      showBadges: showBadges,
      useCupertinoStyle: true,
      selectedServerId: null,
      selectedMediaSourceId: null,
      pinnedSources: const [],
      refreshOnOpen: false,
      initialResult: result,
      onRefresh: null,
    ),
  );
  if (selection == null) return null;
  return (entry: selection.entry, mediaSource: selection.mediaSource);
}

class _OtherPlaybackSourceSelection {
  const _OtherPlaybackSourceSelection({required this.entry, this.mediaSource});

  final OtherPlaybackSource entry;
  final PlaybackMediaSource? mediaSource;
}

typedef _VisibleOtherSource = ({
  OtherPlaybackSource entry,
  PlaybackMediaSource? source,
});

class _OtherPlaybackSourceSheet extends StatefulWidget {
  const _OtherPlaybackSourceSheet({
    required this.showBadges,
    required this.useCupertinoStyle,
    required this.selectedServerId,
    required this.selectedMediaSourceId,
    required this.pinnedSources,
    required this.onRefresh,
    required this.refreshOnOpen,
    this.initialResult,
  });

  final bool showBadges;
  final bool useCupertinoStyle;
  final String? selectedServerId;
  final String? selectedMediaSourceId;
  final List<OtherPlaybackSource> pinnedSources;
  final Stream<OtherPlaybackSourceSearchResult> Function()? onRefresh;
  final bool refreshOnOpen;
  final OtherPlaybackSourceSearchResult? initialResult;

  @override
  State<_OtherPlaybackSourceSheet> createState() =>
      _OtherPlaybackSourceSheetState();
}

class _OtherPlaybackSourceSheetState extends State<_OtherPlaybackSourceSheet> {
  StreamSubscription<OtherPlaybackSourceSearchResult>? _subscription;
  OtherPlaybackSourceSearchResult? _result;
  var _failed = false;
  final _resolutions = <String>{};
  final _ranges = <String>{};
  final _subtitleLanguages = <String>{};
  final _audioLanguages = <String>{};
  final _bitrates = <String>{};
  var _highFrameRate = false;
  var _refreshing = false;

  @override
  void initState() {
    super.initState();
    _result = widget.initialResult;
    if (widget.refreshOnOpen) _refresh(notify: false);
  }

  void _refresh({bool notify = true}) {
    final createStream = widget.onRefresh;
    if (createStream == null || _refreshing) return;
    if (notify) {
      setState(() {
        _refreshing = true;
        _failed = false;
      });
    } else {
      _refreshing = true;
      _failed = false;
    }
    unawaited(_subscription?.cancel());
    _subscription = createStream().listen(
      (result) {
        if (!mounted) return;
        setState(() {
          final previous = _result;
          _result =
              result.entries.isEmpty &&
                  previous?.entries.isNotEmpty == true &&
                  !result.isComplete
              ? OtherPlaybackSourceSearchResult(
                  entries: previous!.entries,
                  completedServers: result.completedServers,
                  totalServers: result.totalServers,
                  unavailableServers: result.unavailableServers,
                )
              : result;
          if (result.isComplete) _refreshing = false;
        });
      },
      onError: (_) {
        if (mounted) {
          setState(() {
            _failed = true;
            _refreshing = false;
          });
        }
      },
      onDone: () {
        if (mounted && _refreshing) setState(() => _refreshing = false);
      },
    );
  }

  @override
  void dispose() {
    final subscription = _subscription;
    if (subscription != null) unawaited(subscription.cancel());
    super.dispose();
  }

  void _toggle(Set<String> values, String value) => setState(() {
    if (!values.add(value)) values.remove(value);
  });

  List<_VisibleOtherSource> get _visibleSources {
    final values = <_VisibleOtherSource>[];
    final seen = <String>{};
    for (final entry in [...widget.pinnedSources, ...?_result?.entries]) {
      if (entry.mediaSources.isEmpty) {
        final key = '${entry.server.id}\u0000${entry.item.id}\u0000';
        if (seen.add(key) && _matchesFilters(null)) {
          values.add((entry: entry, source: null));
        }
        continue;
      }
      for (final source in entry.mediaSources) {
        final key =
            '${entry.server.id}\u0000${entry.item.id}\u0000${source.id}';
        if (seen.add(key) && _matchesFilters(source)) {
          values.add((entry: entry, source: source));
        }
      }
    }
    values.sort((left, right) {
      final leftSelected = _isSelected(left.entry, left.source);
      final rightSelected = _isSelected(right.entry, right.source);
      if (leftSelected != rightSelected) return leftSelected ? -1 : 1;
      final sourceComparison = _compareNullableSources(
        left.source,
        right.source,
      );
      if (sourceComparison != 0) return sourceComparison;
      return left.entry.server.displayName.toLowerCase().compareTo(
        right.entry.server.displayName.toLowerCase(),
      );
    });
    return values;
  }

  bool _isSelected(OtherPlaybackSource entry, PlaybackMediaSource? source) =>
      source != null &&
      widget.selectedServerId == entry.server.id &&
      widget.selectedMediaSourceId == source.id;

  int _compareSources(PlaybackMediaSource left, PlaybackMediaSource right) =>
      comparePlaybackMediaSourceQuality(left, right);

  int _compareNullableSources(
    PlaybackMediaSource? left,
    PlaybackMediaSource? right,
  ) {
    if (left == null) return right == null ? 0 : 1;
    if (right == null) return -1;
    return _compareSources(left, right);
  }

  bool _matchesFilters(PlaybackMediaSource? source) {
    if (source == null) {
      return _resolutions.isEmpty &&
          _ranges.isEmpty &&
          _bitrates.isEmpty &&
          !_highFrameRate &&
          _subtitleLanguages.isEmpty &&
          _audioLanguages.isEmpty;
    }
    if (_resolutions.isNotEmpty &&
        !_resolutions.contains(_otherSourceResolution(source))) {
      return false;
    }
    if (_ranges.isNotEmpty &&
        !_ranges.contains(_otherSourceDynamicRange(source))) {
      return false;
    }
    if (_highFrameRate && (source.videoFrameRate ?? 0) < 50) return false;
    if (_bitrates.isNotEmpty &&
        !_bitrates.contains(_otherSourceBitrateRange(source))) {
      return false;
    }
    if (_subtitleLanguages.isNotEmpty &&
        !source.selectableSubtitleTracks.any(
          (track) => _subtitleLanguages.contains(
            _otherSourceTrackLanguage(track, subtitle: true),
          ),
        )) {
      return false;
    }
    if (_audioLanguages.isNotEmpty &&
        !source.selectableAudioTracks.any(
          (track) => _audioLanguages.contains(
            _otherSourceTrackLanguage(track, subtitle: false),
          ),
        )) {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final result = _result;
    final sources = _visibleSources;
    final bestIndex = findBestPlaybackSourceIndex([
      for (final item in sources) item.source,
    ]);
    final bestSource = bestIndex == null ? null : sources[bestIndex];
    final complete = result?.isComplete ?? false;
    if (widget.useCupertinoStyle) {
      return _buildCupertinoSheet(
        context,
        sources: sources,
        bestSource: bestSource,
        result: result,
      );
    }
    return CoveModalSheetContent(
      title: text.text('搜索其他播放源'),
      showDragHandle: MediaQuery.sizeOf(context).width < 720,
      contentPadding: EdgeInsets.zero,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Row(
              children: [
                _OtherSourceFilterButton(
                  icon: Icons.high_quality_rounded,
                  values: const ['8K', '4K', '1080P', '其他'],
                  selected: _resolutions,
                  onSelected: (value) => _toggle(_resolutions, value),
                ),
                const SizedBox(width: 8),
                _OtherSourceFilterButton(
                  icon: Icons.hdr_on_rounded,
                  values: const ['Dolby Vision', 'HDR', 'SDR'],
                  selected: _ranges,
                  onSelected: (value) => _toggle(_ranges, value),
                ),
                const SizedBox(width: 8),
                _OtherSourceFilterButton(
                  icon: Icons.sixty_fps_rounded,
                  values: const ['高帧率'],
                  selected: _highFrameRate ? const {'高帧率'} : const {},
                  onSelected: (_) =>
                      setState(() => _highFrameRate = !_highFrameRate),
                ),
                const SizedBox(width: 8),
                _OtherSourceFilterButton(
                  icon: Icons.subtitles_rounded,
                  values: const ['简体中文', '繁体中文', '英文', '日文', '韩文', '其他'],
                  selected: _subtitleLanguages,
                  onSelected: (value) => _toggle(_subtitleLanguages, value),
                ),
                const SizedBox(width: 8),
                _OtherSourceFilterButton(
                  icon: Icons.audiotrack_rounded,
                  values: const ['中文', '英文', '日文', '韩文', '其他'],
                  selected: _audioLanguages,
                  onSelected: (value) => _toggle(_audioLanguages, value),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    text.format('共找到 {count} 个播放源', {'count': sources.length}),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                if (!complete) ...[
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${result?.completedServers ?? 0}/${result?.totalServers ?? 0}',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ],
              ],
            ),
          ),
          if (_failed)
            _OtherPlaybackSourceState(
              icon: Icons.cloud_off_outlined,
              message: text.text('暂时无法搜索其他播放源'),
            )
          else if (sources.isEmpty && !complete)
            const SizedBox(height: 150)
          else if (sources.isEmpty)
            _OtherPlaybackSourceState(
              icon: Icons.search_off_rounded,
              message: text.text('没有找到其他播放源'),
            )
          else ...[
            for (final value in sources)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: _OtherPlaybackSourceTile(
                  entry: value.entry,
                  mediaSource: value.source,
                  isHighestBitrate:
                      identical(value.entry, bestSource?.entry) &&
                      identical(value.source, bestSource?.source),
                  onTap: () => Navigator.of(context).pop(
                    _OtherPlaybackSourceSelection(
                      entry: value.entry,
                      mediaSource: value.source,
                    ),
                  ),
                ),
              ),
            if (complete && (result?.unavailableServers ?? 0) > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 12),
                child: Text(
                  text.format('有 {count} 个服务器暂时无法搜索', {
                    'count': result!.unavailableServers,
                  }),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildCupertinoSheet(
    BuildContext context, {
    required List<_VisibleOtherSource> sources,
    required _VisibleOtherSource? bestSource,
    required OtherPlaybackSourceSearchResult? result,
  }) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      CoveModalHeader(
        title: context.l10n.text('资源'),
        showDragHandle: true,
        cupertinoTrailing: widget.onRefresh == null
            ? null
            : Semantics(
              button: true,
              label: context.l10n.text('刷新资源'),
              child: cupertino.CupertinoButton(
                minimumSize: const Size.square(40),
                padding: EdgeInsets.zero,
                onPressed: _refreshing ? null : _refresh,
                child: _refreshing
                    ? const cupertino.CupertinoActivityIndicator(radius: 9)
                    : const Icon(cupertino.CupertinoIcons.refresh, size: 21),
              ),
            ),
      ),
      Flexible(
        child: ListView(
          shrinkWrap: true,
          primary: false,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          children: [
            _cupertinoFilters(context),
            if (_refreshing)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  '${result?.completedServers ?? 0}/${result?.totalServers ?? 0}',
                  style: CoveCupertinoTypography.metadata(context),
                ),
              ),
            if (sources.isEmpty && _refreshing)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: cupertino.CupertinoActivityIndicator()),
              )
            else if (sources.isEmpty &&
                !_failed &&
                (result?.unavailableServers ?? 0) == 0)
              const CoveCupertinoStatus(message: '没有符合筛选条件的资源')
            else
              for (final (index, value) in sources.indexed)
                CoveCupertinoGroupedRow(
                  first: index == 0,
                  last: index == sources.length - 1,
                  inset: 12,
                  child: _CupertinoOtherPlaybackSourceTile(
                    showBadges: widget.showBadges,
                    entry: value.entry,
                    mediaSource: value.source,
                    isHighestBitrate:
                        identical(value.entry, bestSource?.entry) &&
                        identical(value.source, bestSource?.source),
                    isSelected: _isSelected(value.entry, value.source),
                    onTap: () => Navigator.of(context).pop(
                      _OtherPlaybackSourceSelection(
                        entry: value.entry,
                        mediaSource: value.source,
                      ),
                    ),
                  ),
                ),
            if (_failed)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: CoveCupertinoStatus(message: '暂时无法刷新其他播放源'),
              ),
            if (!_refreshing && (result?.unavailableServers ?? 0) > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  context.l10n.format('有 {count} 个服务器暂时无法搜索', {
                    'count': result!.unavailableServers,
                  }),
                  style: CoveCupertinoTypography.metadata(context),
                ),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _cupertinoFilters(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        _CupertinoSourceFilterButton(
          label: _resolutions.isEmpty ? '画质' : _resolutions.first,
          active: _resolutions.isNotEmpty,
          onPressed: () => _selectCupertinoFilter(
            title: '画质',
            values: const ['8K', '4K', '1080P', '其他'],
            selected: _resolutions,
          ),
        ),
        const SizedBox(width: 8),
        _CupertinoSourceFilterButton(
          label: _ranges.isEmpty ? '动态范围' : _ranges.first,
          active: _ranges.isNotEmpty,
          onPressed: () => _selectCupertinoFilter(
            title: '动态范围',
            values: const ['Dolby Vision', 'HDR', 'SDR'],
            selected: _ranges,
          ),
        ),
        const SizedBox(width: 8),
        _CupertinoSourceFilterButton(
          label: _bitrates.isEmpty ? '比特率' : _bitrates.first,
          active: _bitrates.isNotEmpty,
          onPressed: () => _selectCupertinoFilter(
            title: '比特率',
            values: const ['20 Mbps 以上', '10–20 Mbps', '10 Mbps 以下'],
            selected: _bitrates,
          ),
        ),
        const SizedBox(width: 8),
        _CupertinoSourceFilterButton(
          label: _highFrameRate ? '高帧率' : '帧率',
          toggle: true,
          active: _highFrameRate,
          onPressed: () => setState(() => _highFrameRate = !_highFrameRate),
        ),
        const SizedBox(width: 8),
        _CupertinoSourceFilterButton(
          label: _subtitleLanguages.isEmpty ? '字幕' : _subtitleLanguages.first,
          active: _subtitleLanguages.isNotEmpty,
          onPressed: () => _selectCupertinoFilter(
            title: '字幕',
            values: const ['简体中文', '繁体中文', '英文', '日文', '韩文', '其他'],
            selected: _subtitleLanguages,
          ),
        ),
        const SizedBox(width: 8),
        _CupertinoSourceFilterButton(
          label: _audioLanguages.isEmpty ? '音频' : _audioLanguages.first,
          active: _audioLanguages.isNotEmpty,
          onPressed: () => _selectCupertinoFilter(
            title: '音频',
            values: const ['中文', '英文', '日文', '韩文', '其他'],
            selected: _audioLanguages,
          ),
        ),
      ],
    ),
  );

  Future<void> _selectCupertinoFilter({
    required String title,
    required List<String> values,
    required Set<String> selected,
  }) async {
    final options = <String, String>{
      '': '全部',
      for (final value in values) value: value,
    };
    final value = await showCoveCupertinoPicker<String>(
      context,
      title: title,
      options: options,
      selected: selected.firstOrNull ?? '',
    );
    if (!mounted || value == null) return;
    setState(() {
      selected
        ..clear()
        ..addAll(value.isEmpty ? const [] : [value]);
    });
  }
}

class _CupertinoSourceFilterButton extends StatelessWidget {
  const _CupertinoSourceFilterButton({
    required this.label,
    required this.active,
    required this.onPressed,
    this.toggle = false,
  });

  final String label;
  final bool active;
  final bool toggle;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => cupertino.CupertinoButton(
    minimumSize: const Size(0, 34),
    padding: const EdgeInsets.symmetric(horizontal: 10),
    color: active
        ? CoveCupertinoColors.selectionAccent(context)
        : cupertino.CupertinoColors.tertiarySystemFill.resolveFrom(context),
    borderRadius: BorderRadius.circular(19),
    onPressed: onPressed,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          context.l10n.text(label),
          style: CoveCupertinoTypography.body(context).copyWith(
            fontSize: 13,
            color: active
                ? Theme.of(context).colorScheme.onPrimary
                : CoveCupertinoColors.primaryText(context),
          ),
        ),
        if (!toggle) ...[
          const SizedBox(width: 4),
          Icon(
            cupertino.CupertinoIcons.chevron_down,
            size: 11,
            color: active
                ? Theme.of(context).colorScheme.onPrimary
                : CoveCupertinoColors.secondaryText(context),
          ),
        ],
      ],
    ),
  );
}

class _CupertinoOtherPlaybackSourceTile extends StatelessWidget {
  const _CupertinoOtherPlaybackSourceTile({
    required this.showBadges,
    required this.entry,
    required this.mediaSource,
    required this.isHighestBitrate,
    required this.isSelected,
    required this.onTap,
  });

  final OtherPlaybackSource entry;
  final PlaybackMediaSource? mediaSource;
  final bool showBadges;
  final bool isHighestBitrate;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final source = mediaSource;
    final sourceLabel = source?.label ?? context.l10n.text('自动协商');
    final selectedColor = cupertino.CupertinoColors.systemGreen.resolveFrom(
      context,
    );
    const bestColor = Color(0xFFCA8A04);
    const bestBackgroundColor = Color(0xFFFEF3C7);
    final bitrateLabel = _bitrateLabel(source?.bitrate);
    final sizeLabel = source?.sizeBytes == null
        ? null
        : _mediaSourceSizeLabel(source!.sizeBytes!);
    final frameRate = source?.videoFrameRate;
    final metrics = <(IconData, String)>[
      if (bitrateLabel != null)
        (cupertino.CupertinoIcons.speedometer, bitrateLabel),
      if (frameRate != null && frameRate > 0 && frameRate.isFinite)
        (
          cupertino.CupertinoIcons.waveform_path_ecg,
          '${frameRate.toStringAsFixed(frameRate == frameRate.roundToDouble() ? 0 : 3)} fps',
        ),
      if (sizeLabel != null) (cupertino.CupertinoIcons.archivebox, sizeLabel),
    ];
    final semanticsLabel = [
      entry.server.displayName,
      sourceLabel,
      ...metrics.map((value) => value.$2),
      if (isSelected) context.l10n.text('当前'),
      if (isHighestBitrate) context.l10n.text('最高码率'),
    ].join(' · ');
    return Semantics(
      button: true,
      selected: isSelected,
      label: semanticsLabel,
      child: cupertino.CupertinoButton(
        minimumSize: Size.zero,
        padding: EdgeInsets.zero,
        pressedOpacity: .68,
        onPressed: onTap,
        child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _OtherSourceServerIcon(server: entry.server, size: 24),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        entry.server.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CoveCupertinoTypography.body(
                          context,
                        ).copyWith(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (isHighestBitrate) ...[
                      const SizedBox(width: 8),
                      _CupertinoSourceBadge(
                        label: context.l10n.text('最高码率'),
                        color: bestColor,
                        backgroundColor: bestBackgroundColor,
                      ),
                    ],
                    if (isSelected) ...[
                      const SizedBox(width: 8),
                      Icon(
                        cupertino.CupertinoIcons.check_mark_circled_solid,
                        size: 19,
                        color: selectedColor,
                      ),
                    ],
                  ],
                ),
                if (showBadges && source != null && source.specificationLabels.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(spacing: 5, runSpacing: 4, children: [
                    for (final label in source.specificationLabels)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: cupertino.CupertinoColors.tertiarySystemFill.resolveFrom(context),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(label, style: CoveCupertinoTypography.metadata(context)),
                      ),
                  ]),
                ],
                if (metrics.isNotEmpty) ...[
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      for (final metric in metrics)
                        _CupertinoSourceMetric(icon: metric.$1, label: metric.$2),
                    ],
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  sourceLabel,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: CoveCupertinoTypography.metadata(context),
                ),
              ],
            ),
        ),
      ),
    );
  }
}

class _CupertinoSourceMetric extends StatelessWidget {
  const _CupertinoSourceMetric({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(
        icon,
        size: 14,
        color: cupertino.CupertinoColors.secondaryLabel.resolveFrom(context),
      ),
      const SizedBox(width: 3),
      Text(label, style: CoveCupertinoTypography.metadata(context)),
    ],
  );
}

class _CupertinoSourceBadge extends StatelessWidget {
  const _CupertinoSourceBadge({
    required this.label,
    required this.color,
    this.backgroundColor,
  });

  final String label;
  final Color color;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: backgroundColor ?? color.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Text(
        label,
        style: CoveCupertinoTypography.metadata(context)
            .copyWith(color: color, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

class _OtherSourceFilterButton extends StatelessWidget {
  const _OtherSourceFilterButton({
    required this.icon,
    required this.values,
    required this.selected,
    required this.onSelected,
  });

  final IconData icon;
  final List<String> values;
  final Set<String> selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = selected.isEmpty
        ? context.l10n.text('任何')
        : selected.length == 1
        ? context.l10n.text(selected.first)
        : context.l10n.format('已选 {count} 项', {'count': selected.length});
    return CoveMenuButton(
      minimumWidth: 176,
      actions: [
        for (final value in values)
          CoveMenuAction(
            label: context.l10n.text(value),
            selected: selected.contains(value),
            onPressed: () => onSelected(value),
          ),
      ],
      builder: (context, onPressed, isOpen) => CoveInteractiveSurface(
        onTap: () => onPressed(),
        semanticLabel: label,
        child: Container(
          height: 44,
          constraints: const BoxConstraints(minWidth: 116, maxWidth: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: selected.isEmpty
                ? scheme.surfaceContainerHigh
                : scheme.secondaryContainer,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 21),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 5),
              const Icon(Icons.arrow_drop_down_rounded, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _OtherPlaybackSourceState extends StatelessWidget {
  const _OtherPlaybackSourceState({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 180,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 36, color: Theme.of(context).colorScheme.outline),
        const SizedBox(height: 12),
        Text(message, textAlign: TextAlign.center),
      ],
    ),
  );
}

class _OtherPlaybackSourceTile extends StatelessWidget {
  const _OtherPlaybackSourceTile({
    required this.entry,
    required this.mediaSource,
    required this.isHighestBitrate,
    required this.onTap,
  });

  final OtherPlaybackSource entry;
  final PlaybackMediaSource? mediaSource;
  final bool isHighestBitrate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = entry.item;
    final source = mediaSource;
    final sourceLabel = source?.label ?? context.l10n.text('自动协商');
    final timeLabels = <String>[
      if (entry.addedAt != null)
        _otherSourceRelativeDate(context, entry.addedAt!),
      if (item.lastPlayedAt != null)
        context.l10n.format('{days} 天前观看', {
          'days': DateTime.now()
              .difference(item.lastPlayedAt!)
              .inDays
              .clamp(0, 99999),
        }),
    ];
    final bitrateLabel = _bitrateLabel(source?.bitrate);
    final sizeLabel = source?.sizeBytes == null
        ? null
        : _mediaSourceSizeLabel(source!.sizeBytes!);
    final resolutionLabel = source == null
        ? null
        : _otherSourceResolution(source);
    final tags = <String>[
      ?bitrateLabel,
      ?sizeLabel,
      ?resolutionLabel,
      if (isHighestBitrate) context.l10n.text('最高码率'),
    ];
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: isHighestBitrate
            ? BorderSide(color: theme.colorScheme.primary, width: 2)
            : BorderSide(
                color: theme.colorScheme.outlineVariant.withValues(alpha: .5),
              ),
      ),
      child: CoveInteractiveSurface(
        onTap: onTap,
        semanticLabel:
            '${entry.server.displayName} · ${item.title} · $sourceLabel',
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _OtherSourceServerIcon(server: entry.server),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: entry.server.displayName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (entry.episodeCount != null)
                                TextSpan(
                                  text:
                                      '  (${context.l10n.format('共 {count} 集', {'count': entry.episodeCount})})',
                                  style: TextStyle(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                        if (timeLabels.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            timeLabels.join(' · '),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                sourceLabel,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (tags.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final tag in tags)
                      _OtherSourceTag(
                        label: tag,
                        emphasized: tag == context.l10n.text('最高码率'),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _OtherSourceServerIcon extends StatelessWidget {
  const _OtherSourceServerIcon({required this.server, this.size = 42});

  final Server server;
  final double size;

  @override
  Widget build(BuildContext context) {
    final icon = server.icon;
    final fallback = Image.asset(
      server.kind == ServerKind.emby
          ? 'assets/images/servers/emby.png'
          : 'assets/images/servers/jellyfin.png',
      width: size,
      height: size,
      fit: BoxFit.cover,
    );
    if (icon == null || icon.isEmpty) return fallback;
    final image = icon.startsWith('asset:')
        ? Image.asset(
            icon.substring('asset:'.length),
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback,
          )
        : CachedNetworkImage(
            imageUrl: icon,
            httpHeaders: ServerIconCache.headersFor(server, icon),
            cacheKey: ServerIconCache.keyFor(icon),
            cacheManager: CoveImageCacheManager.instance,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorWidget: (_, _, _) => fallback,
          );
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(8),
      child: image,
    );
  }
}

class _OtherSourceTag extends StatelessWidget {
  const _OtherSourceTag({required this.label, this.emphasized = false});

  final String label;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: emphasized
            ? scheme.tertiaryContainer
            : scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: emphasized
                ? scheme.onTertiaryContainer
                : scheme.onSecondaryContainer,
          ),
        ),
      ),
    );
  }
}

String _otherSourceResolution(PlaybackMediaSource source) {
  final width = source.width ?? 0;
  final height = source.height ?? 0;
  if (width >= 7680 || height >= 4320) return '8K';
  if (width >= 3840 || height >= 2160) return '4K';
  if (width >= 1920 || height >= 1080) return '1080P';
  return '其他';
}

String _otherSourceDynamicRange(PlaybackMediaSource source) {
  final value = [
    source.videoRange,
    source.videoProfile,
    source.videoColorSpace,
  ].whereType<String>().join(' ').toLowerCase();
  if (value.contains('dolby') || value.contains('dovi')) {
    return 'Dolby Vision';
  }
  if (value.contains('hdr') ||
      value.contains('hlg') ||
      value.contains('pq') ||
      value.contains('bt2020')) {
    return 'HDR';
  }
  return 'SDR';
}

String _otherSourceBitrateRange(PlaybackMediaSource source) {
  final bitrate = source.bitrate ?? 0;
  if (bitrate >= 20000000) return '20 Mbps 以上';
  if (bitrate >= 10000000) return '10–20 Mbps';
  return '10 Mbps 以下';
}

String _otherSourceTrackLanguage(
  PlaybackMediaStream track, {
  required bool subtitle,
}) {
  final value = '${track.language ?? ''} ${track.label}'.toLowerCase();
  if (subtitle &&
      (value.contains('zh-tw') ||
          value.contains('zh-hk') ||
          value.contains('cht') ||
          value.contains('traditional') ||
          value.contains('繁体'))) {
    return '繁体中文';
  }
  if (value.contains('zh') ||
      value.contains('chi') ||
      value.contains('zho') ||
      value.contains('chinese') ||
      value.contains('中文') ||
      value.contains('简体')) {
    return subtitle ? '简体中文' : '中文';
  }
  if (value.contains('eng') ||
      value.contains('english') ||
      value.contains('英文')) {
    return '英文';
  }
  if (value.contains('jpn') ||
      value.contains(' ja ') ||
      value.startsWith('ja ') ||
      value.contains('japanese') ||
      value.contains('日文')) {
    return '日文';
  }
  if (value.contains('kor') ||
      value.contains(' ko ') ||
      value.startsWith('ko ') ||
      value.contains('korean') ||
      value.contains('韩文')) {
    return '韩文';
  }
  return '其他';
}

String _otherSourceRelativeDate(BuildContext context, DateTime value) {
  final days = DateTime.now().difference(value).inDays;
  if (days <= 0) return context.l10n.text('今天');
  if (days == 1) return context.l10n.text('昨天');
  return context.l10n.format('{days} 天前', {'days': days});
}

String _mediaSourceSizeLabel(int bytes) {
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
}

class _PlaybackActions extends StatelessWidget {
  const _PlaybackActions({
    required this.playableItem,
    required this.hasResume,
    required this.isLoading,
    required this.onPlay,
    required this.onExternalPlay,
    required this.onSearchOtherSources,
    required this.onCast,
  });

  final MediaItem playableItem;
  final bool hasResume;
  final bool isLoading;
  final ValueChanged<bool>? onPlay;
  final Future<void> Function()? onExternalPlay;
  final Future<void> Function()? onSearchOtherSources;
  final Future<void> Function()? onCast;

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    if (onPlay == null) return const SizedBox.shrink();
    final isAndroid =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final progress =
        playableItem.runtimeTicks == null || playableItem.runtimeTicks! <= 0
        ? null
        : ((playableItem.resumeTicks ?? 0) / playableItem.runtimeTicks!)
              .clamp(0.0, 1.0)
              .toDouble();
    final resumePosition = _resumePositionLabel(playableItem);
    return Row(
      key: const ValueKey('media-detail-actions'),
      children: [
        Expanded(
          child: CoveButton(
            onPressed: isLoading ? null : () => onPlay!(false),
            padding: EdgeInsets.zero,
            child: SizedBox(
              height: 48,
              child: ClipRSuperellipse(
                borderRadius: BorderRadius.circular(24),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (hasResume && progress != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: progress,
                          heightFactor: 1,
                          child: ColoredBox(
                            color: Colors.black.withValues(alpha: .22),
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          isLoading
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.play_arrow_rounded, size: 22),
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(
                              text.text(hasResume ? '继续播放' : '开始播放'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (resumePosition != null) ...[
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '· $resumePosition',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFeatures: [FontFeature.tabularFigures()],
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
        const SizedBox(width: 8),
        CoveMenuButton(
          minimumWidth: 224,
          actions: [
            CoveMenuAction(
              key: const ValueKey('playback-restart-action'),
              onPressed: () => onPlay!(true),
              icon: Icons.replay_rounded,
              label: text.text('从头播放'),
            ),
            if (onCast != null)
              CoveMenuAction(
                key: const ValueKey('playback-cast-action'),
                onPressed: onCast,
                icon: Icons.cast_rounded,
                label: text.text('投屏'),
              ),
            if (onSearchOtherSources != null)
              CoveMenuAction(
                key: const ValueKey('playback-search-other-sources-action'),
                onPressed: onSearchOtherSources,
                icon: Icons.travel_explore_rounded,
                label: text.text('搜索其他播放源'),
              ),
            CoveMenuAction(
              key: const ValueKey('playback-external-action'),
              onPressed: onExternalPlay,
              icon: isAndroid
                  ? Icons.play_circle_outline_rounded
                  : Icons.open_in_new_rounded,
              label: text.text(isAndroid ? '外部播放器播放' : '在外部播放器中打开'),
            ),
          ],
          builder: (context, onPressed, isOpen) => CoveIconButton(
            key: const ValueKey('playback-more-actions'),
            tooltip: text.text('更多播放选项'),
            onPressed: onPressed,
            icon: const Icon(Icons.keyboard_arrow_down_rounded),
          ),
        ),
      ],
    );
  }
}

String? _resumePositionLabel(MediaItem item) {
  final ticks = item.resumeTicks;
  if (ticks == null || ticks <= 0) return null;
  final seconds = ticks ~/ 10000000;
  final minutes = seconds ~/ 60;
  final hours = minutes ~/ 60;
  final remainderMinutes = minutes % 60;
  final remainderSeconds = seconds % 60;
  if (hours > 0) {
    return '$hours:${remainderMinutes.toString().padLeft(2, '0')}:${remainderSeconds.toString().padLeft(2, '0')}';
  }
  return '$minutes:${remainderSeconds.toString().padLeft(2, '0')}';
}

Duration _resumePositionFor(MediaItem item) {
  final ticks = item.resumeTicks;
  if (ticks == null || ticks <= 0) return Duration.zero;
  return Duration(microseconds: ticks ~/ 10);
}

String _episodeCode(BuildContext context, MediaItem episode) {
  if (episode.parentIndexNumber != null && episode.indexNumber != null) {
    return 'S${episode.parentIndexNumber}E${episode.indexNumber}';
  }
  return context.l10n.format('第 {episode} 集', {
    'episode': episode.indexNumber ?? '—',
  });
}

class _DetailFailure extends StatelessWidget {
  const _DetailFailure({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
      return CoveCupertinoStatus(message: message, onRetry: onRetry);
    }
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.cloud_off_outlined,
            size: 44,
            color: Theme.of(context).colorScheme.outline,
          ),
          const SizedBox(height: 12),
          Text(
            context.l10n.text(message),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          CoveButton(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            child: Text(context.l10n.text('重试')),
          ),
        ],
      ),
    );
  }
}
