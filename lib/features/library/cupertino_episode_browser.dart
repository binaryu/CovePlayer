import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart' as cupertino;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_localizations.dart';
import '../../app/device_layout.dart';
import '../../ui/typography.dart';
import '../home/cupertino_home_components.dart';

/// Legacy constant retained for call-site compatibility.
const int cupertinoEpisodeGroupSize = 20;

int cupertinoAdaptiveEpisodeGroupSize(int episodeCount) {
  if (episodeCount <= 25) return 5;
  if (episodeCount <= 60) return 10;
  return 20;
}

class CupertinoEpisodeBrowser extends StatefulWidget {
  const CupertinoEpisodeBrowser({
    super.key,
    required this.title,
    required this.episodeCount,
    required this.groupIndex,
    required this.onGroupChanged,
    required this.itemBuilder,
    required this.onViewAll,
    this.groupSize,
    this.selectedEpisodeIndex,
    this.onJumpToEpisodeIndex,
    this.seasons = const {},
    this.selectedSeasonId,
    this.onSelectSeason,
    this.loading = false,
    this.failed = false,
    this.onRetry,
  });

  final String title;
  final int episodeCount;
  final int groupIndex;
  final int? groupSize;
  final int? selectedEpisodeIndex;
  final ValueChanged<int> onGroupChanged;
  final ValueChanged<int>? onJumpToEpisodeIndex;
  final Widget Function(BuildContext context, int index, double width)
  itemBuilder;
  final VoidCallback onViewAll;
  final Map<String, String> seasons;
  final String? selectedSeasonId;
  final ValueChanged<String>? onSelectSeason;
  final bool loading;
  final bool failed;
  final VoidCallback? onRetry;

  @override
  State<CupertinoEpisodeBrowser> createState() =>
      _CupertinoEpisodeBrowserState();
}

class _CupertinoEpisodeBrowserState extends State<CupertinoEpisodeBrowser> {
  final ScrollController _listController = ScrollController();
  final ScrollController _chipController = ScrollController();
  int _visibleGroup = 0;
  bool _programmaticScrolling = false;
  double _itemExtent = 212;

  int get _effectiveGroupSize =>
      widget.groupSize ?? cupertinoAdaptiveEpisodeGroupSize(widget.episodeCount);

  int get _groupCount => widget.episodeCount <= 0
      ? 0
      : (widget.episodeCount / _effectiveGroupSize).ceil();

  @override
  void initState() {
    super.initState();
    _visibleGroup = _initialGroup();
    _listController.addListener(_handleListScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToInitialTarget(animate: false);
    });
  }

  @override
  void didUpdateWidget(CupertinoEpisodeBrowser oldWidget) {
    super.didUpdateWidget(oldWidget);
    final seasonChanged = oldWidget.selectedSeasonId != widget.selectedSeasonId;
    final countChanged = oldWidget.episodeCount != widget.episodeCount;
    final selectedChanged =
        oldWidget.selectedEpisodeIndex != widget.selectedEpisodeIndex &&
        widget.selectedEpisodeIndex != null &&
        widget.selectedEpisodeIndex! >= 0;
    if (seasonChanged || countChanged) {
      _visibleGroup = _initialGroup();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToInitialTarget(animate: false);
      });
    } else if (selectedChanged) {
      final nextGroup =
          (widget.selectedEpisodeIndex! ~/ _effectiveGroupSize).clamp(
            0,
            (_groupCount - 1).clamp(0, _groupCount),
          );
      if (nextGroup != _visibleGroup) {
        setState(() => _visibleGroup = nextGroup);
        _ensureChipVisible(nextGroup);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToEpisodeIndex(widget.selectedEpisodeIndex!, animate: true);
      });
    } else if (oldWidget.groupIndex != widget.groupIndex &&
        widget.groupIndex != _visibleGroup) {
      final clamped = widget.groupIndex.clamp(
        0,
        (_groupCount - 1).clamp(0, _groupCount),
      );
      setState(() => _visibleGroup = clamped);
      _ensureChipVisible(clamped);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToEpisodeIndex(clamped * _effectiveGroupSize, animate: true);
      });
    }
  }

  @override
  void dispose() {
    _listController
      ..removeListener(_handleListScroll)
      ..dispose();
    _chipController.dispose();
    super.dispose();
  }

  int _initialGroup() {
    if (_groupCount <= 0) return 0;
    if (widget.selectedEpisodeIndex != null &&
        widget.selectedEpisodeIndex! >= 0) {
      return (widget.selectedEpisodeIndex! ~/ _effectiveGroupSize).clamp(
        0,
        _groupCount - 1,
      );
    }
    return widget.groupIndex.clamp(0, _groupCount - 1);
  }

  void _scrollToInitialTarget({required bool animate}) {
    if (!mounted || widget.episodeCount <= 0) return;
    final targetIndex =
        (widget.selectedEpisodeIndex != null &&
            widget.selectedEpisodeIndex! >= 0)
        ? widget.selectedEpisodeIndex!
        : _visibleGroup * _effectiveGroupSize;
    if (targetIndex > 0) {
      _scrollToEpisodeIndex(targetIndex, animate: animate);
    } else if (_listController.hasClients) {
      _listController.jumpTo(0);
    }
  }

  void _handleListScroll() {
    if (_programmaticScrolling ||
        !_listController.hasClients ||
        _groupCount <= 1 ||
        _itemExtent <= 0) {
      return;
    }
    final approxIndex = ((_listController.offset + _itemExtent * 0.35) /
            _itemExtent)
        .floor()
        .clamp(0, widget.episodeCount - 1);
    final group = (approxIndex ~/ _effectiveGroupSize).clamp(
      0,
      _groupCount - 1,
    );
    if (group != _visibleGroup) {
      setState(() => _visibleGroup = group);
      _ensureChipVisible(group);
    }
  }

  void _ensureChipVisible(int group) {
    if (!_chipController.hasClients) return;
    final target = (group * 68.0 - 48.0).clamp(
      0.0,
      _chipController.position.maxScrollExtent,
    );
    unawaited(
      _chipController.animateTo(
        target,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  Future<void> _scrollToEpisodeIndex(
    int episodeIndex, {
    required bool animate,
  }) async {
    if (!_listController.hasClients || widget.episodeCount <= 0) return;
    final clampedIndex = episodeIndex.clamp(0, widget.episodeCount - 1);
    final maxExtent = _listController.position.maxScrollExtent;
    final targetOffset = (clampedIndex * _itemExtent).clamp(0.0, maxExtent);
    if (!animate) {
      _listController.jumpTo(targetOffset);
      return;
    }
    _programmaticScrolling = true;
    try {
      await _listController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } finally {
      _programmaticScrolling = false;
    }
  }

  void _jumpToGroup(int index) {
    final clamped = index.clamp(0, (_groupCount - 1).clamp(0, _groupCount));
    setState(() => _visibleGroup = clamped);
    _ensureChipVisible(clamped);
    widget.onGroupChanged(clamped);
    unawaited(
      _scrollToEpisodeIndex(clamped * _effectiveGroupSize, animate: true),
    );
  }

  void _jumpToFirst() {
    if (widget.episodeCount <= 0) return;
    setState(() => _visibleGroup = 0);
    _ensureChipVisible(0);
    widget.onGroupChanged(0);
    widget.onJumpToEpisodeIndex?.call(0);
    unawaited(_scrollToEpisodeIndex(0, animate: true));
  }

  void _jumpToLast() {
    if (widget.episodeCount <= 0) return;
    final lastIndex = widget.episodeCount - 1;
    final lastGroup = (_groupCount - 1).clamp(0, _groupCount);
    setState(() => _visibleGroup = lastGroup);
    _ensureChipVisible(lastGroup);
    widget.onGroupChanged(lastGroup);
    widget.onJumpToEpisodeIndex?.call(lastIndex);
    unawaited(_scrollToEpisodeIndex(lastIndex, animate: true));
  }

  @override
  Widget build(BuildContext context) {
    final groupSize = _effectiveGroupSize;
    final groupCount = _groupCount;
    final activeGroup = _visibleGroup.clamp(
      0,
      (groupCount - 1).clamp(0, groupCount),
    );
    final episodeWidth = (MediaQuery.sizeOf(context).width * .48).clamp(
      164.0,
      252.0,
    );
    _itemExtent = episodeWidth + 12;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primaryText = CoveCupertinoColors.primaryText(context);
    final secondaryText = CoveCupertinoColors.secondaryText(context);

    final titleStyle = CoveCupertinoTypography.sectionTitle(context);

    final groupSelector = groupCount > 1
        ? SingleChildScrollView(
            controller: _chipController,
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                for (var index = 0; index < groupCount; index++) ...[
                  if (index > 0) const SizedBox(width: 8),
                  Semantics(
                    selected: index == activeGroup,
                    button: true,
                    child: cupertino.CupertinoButton(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(44, 34),
                      onPressed: () => _jumpToGroup(index),
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: index == activeGroup
                              ? (dark
                                    ? Colors.white.withValues(alpha: 0.18)
                                    : Colors.black.withValues(alpha: 0.11))
                              : (dark
                                    ? Colors.white.withValues(alpha: 0.07)
                                    : Colors.black.withValues(alpha: 0.045)),
                          shape: RoundedSuperellipseBorder(
                            borderRadius: BorderRadius.circular(17),
                            side: BorderSide(
                              color: index == activeGroup
                                  ? (dark
                                        ? Colors.white.withValues(alpha: 0.22)
                                        : Colors.black.withValues(alpha: 0.12))
                                  : Colors.transparent,
                              width: 0.6,
                            ),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 6.5,
                          ),
                          child: Text(
                            '${index * groupSize + 1}-${((index + 1) * groupSize).clamp(1, widget.episodeCount)}',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: index == activeGroup
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: index == activeGroup
                                  ? primaryText
                                  : secondaryText,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          )
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: widget.seasons.isEmpty
                  ? Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: titleStyle,
                    )
                  : Align(
                      alignment: Alignment.centerLeft,
                      child: Builder(
                        builder: (anchorContext) => cupertino.CupertinoButton(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(44, 40),
                          onPressed: widget.onSelectSeason == null
                              ? null
                              : () => unawaited(_showSeasonMenu(anchorContext)),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  widget.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: titleStyle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Icon(
                                cupertino.CupertinoIcons.chevron_down,
                                size: 15,
                                color: primaryText.withValues(alpha: 0.82),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
            ),
            if (widget.episodeCount > 1) ...[
              _SeasonHeaderIconButton(
                icon: cupertino.CupertinoIcons.backward_end,
                tooltip: context.l10n.text('定位到首集'),
                color: primaryText.withValues(alpha: 0.85),
                onPressed: _jumpToFirst,
              ),
              const SizedBox(width: 4),
              _SeasonHeaderIconButton(
                icon: cupertino.CupertinoIcons.forward_end,
                tooltip: context.l10n.text('定位到尾集'),
                color: primaryText.withValues(alpha: 0.85),
                onPressed: _jumpToLast,
              ),
              const SizedBox(width: 6),
            ],
            if (widget.episodeCount > 0)
              cupertino.CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                minimumSize: const Size(40, 40),
                onPressed: widget.onViewAll,
                child: Text(
                  context.l10n.text('更多'),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: primaryText.withValues(alpha: 0.88),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (groupSelector != null) ...[
          groupSelector,
          const SizedBox(height: 12),
        ],
        if (widget.loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: cupertino.CupertinoActivityIndicator()),
          )
        else if (widget.failed)
          CoveCupertinoStatus(
            message: context.l10n.text('暂时无法加载分集'),
            onRetry: widget.onRetry,
          )
        else if (widget.episodeCount == 0)
          const CoveCupertinoStatus(message: '暂无分集')
        else
          SizedBox(
            height:
                episodeWidth / CoveCupertinoTokens.landscapeAspectRatio +
                96 * textScale,
            child: ListView.separated(
              key: ValueKey('season-episodes:${widget.selectedSeasonId}'),
              controller: _listController,
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: widget.episodeCount,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) =>
                  widget.itemBuilder(context, index, episodeWidth),
            ),
          ),
      ],
    );
  }

  Future<void> _showSeasonMenu(BuildContext anchorContext) async {
    if (CoveCupertinoLayout.usesAndroidStyle(context)) {
      final selected = await showCoveCupertinoPicker<String>(
        context,
        title: '选择季',
        options: widget.seasons,
        selected: widget.selectedSeasonId,
        anchorContext: anchorContext,
      );
      if (mounted && selected != null && selected != widget.selectedSeasonId &&
          widget.seasons.containsKey(selected)) {
        widget.onSelectSeason?.call(selected);
      }
      return;
    }
    final dark = Theme.of(anchorContext).brightness == Brightness.dark;
    final textStyle = CoveTextStyle.subheadline
        .of(anchorContext, emphasized: true)
        .copyWith(color: CoveCupertinoColors.primaryText(anchorContext));
    final selectionColor = CoveCupertinoColors.selectionAccent(anchorContext);
    final selection = await showCoveCupertinoGlassMenu<String>(
      context: anchorContext,
      anchorContext: anchorContext,
      constraints: BoxConstraints(
        minWidth: 176,
        maxWidth: 256,
        maxHeight: (MediaQuery.sizeOf(anchorContext).height - 24).clamp(
          0.0,
          480.0,
        ),
      ),
      fallbackColor: dark ? const Color(0xF416181D) : const Color(0xF4F8F8F6),
      borderColor: dark ? const Color(0x2EFFFFFF) : const Color(0x263C3C43),
      fitToContent:
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android &&
          !DeviceLayout.isTv(anchorContext),
      builder: (menuContext) => ColoredBox(
        color: dark ? const Color(0x28000000) : const Color(0x22FFFFFF),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final season in widget.seasons.entries) ...[
                CoveCupertinoGlassMenuRow(
                  onPressed: season.key == widget.selectedSeasonId
                      ? () => Navigator.of(menuContext).pop()
                      : () => Navigator.of(menuContext).pop(season.key),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            season.value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textStyle,
                          ),
                        ),
                        if (season.key == widget.selectedSeasonId)
                          Icon(
                            cupertino.CupertinoIcons.check_mark,
                            size: 17,
                            color: selectionColor,
                          ),
                      ],
                    ),
                  ),
                ),
                if (season.key != widget.seasons.keys.last)
                  Container(
                    height: .5,
                    margin: const EdgeInsets.symmetric(horizontal: 14),
                    color: dark
                        ? const Color(0x29FFFFFF)
                        : const Color(0x263C3C43),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
    if (anchorContext.mounted &&
        selection != null &&
        selection != widget.selectedSeasonId) {
      widget.onSelectSeason?.call(selection);
    }
  }
}

class _SeasonHeaderIconButton extends StatelessWidget {
  const _SeasonHeaderIconButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: cupertino.CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: const Size(36, 36),
      onPressed: onPressed,
      child: Icon(icon, size: 17, color: color),
    ),
  );
}

class CupertinoSeasonSummary extends StatelessWidget {
  const CupertinoSeasonSummary({
    super.key,
    required this.title,
    required this.episodeCount,
    required this.image,
    this.subtitle,
    this.overview,
  });

  final String title;
  final int episodeCount;
  final Widget image;
  final String? subtitle;
  final String? overview;

  @override
  Widget build(BuildContext context) {
    final imageHeight = (MediaQuery.sizeOf(context).width * .88)
        .clamp(260.0, 480.0)
        .toDouble();
    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: imageHeight,
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, .50, 1],
              colors: [Colors.white, Colors.white, Colors.transparent],
            ).createShader(bounds),
            child: image,
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            CoveCupertinoTokens.pageHorizontalInset,
            imageHeight - 86,
            CoveCupertinoTokens.pageHorizontalInset,
            12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: CoveCupertinoTypography.rootTitle(context)),
              if (subtitle?.trim().isNotEmpty == true) ...[
                const SizedBox(height: 6),
                Text(
                  subtitle!.trim(),
                  style: CoveCupertinoTypography.metadata(context),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                context.l10n.format('{count} 集', {'count': episodeCount}),
                style: CoveCupertinoTypography.body(context),
              ),
              if (overview?.trim().isNotEmpty == true) ...[
                const SizedBox(height: 16),
                Text(
                  overview!.trim(),
                  style: CoveTextStyle.subheadline.of(context).copyWith(
                    height: 1.5,
                    color: CoveCupertinoColors.primaryText(context),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Text(
                context.l10n.text('剧集'),
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: CoveCupertinoColors.primaryText(context),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

typedef CupertinoSeasonBatchWatchedResult = ({
  int completed,
  int total,
  bool targetPlayed,
  bool hasFailure,
});

typedef CupertinoSeasonWatchedProgress = void Function(
  int completed,
  int total,
  bool targetPlayed,
);

class CupertinoSeasonEpisodesPage extends StatefulWidget {
  const CupertinoSeasonEpisodesPage({
    super.key,
    required this.title,
    required this.collectionBuilder,
    this.summary,
    this.initialGrid = false,
    this.onLayoutChanged,
    this.backgroundColor,
    this.watchedRevisionListenable,
    this.isAllWatched,
    this.onToggleAllWatched,
  });

  final String title;
  final Widget? summary;
  final Widget Function(BuildContext context, bool grid) collectionBuilder;
  final bool initialGrid;
  final ValueChanged<bool>? onLayoutChanged;
  final Color? backgroundColor;
  final ValueListenable<int>? watchedRevisionListenable;
  final bool Function()? isAllWatched;
  final Future<CupertinoSeasonBatchWatchedResult> Function(
    CupertinoSeasonWatchedProgress onProgress,
  )?
  onToggleAllWatched;

  @override
  State<CupertinoSeasonEpisodesPage> createState() =>
      _CupertinoSeasonEpisodesPageState();
}

class _CupertinoSeasonEpisodesPageState
    extends State<CupertinoSeasonEpisodesPage> {
  late bool _grid = widget.initialGrid;
  final ScrollController _scrollController = ScrollController();
  bool _scrolledPastHero = false;
  bool _isUpdatingWatched = false;
  String? _bannerText;
  bool _bannerError = false;
  bool _bannerVisible = false;
  Timer? _bannerTimer;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    final past = _scrollController.hasClients && _scrollController.offset > 180;
    if (past != _scrolledPastHero) {
      setState(() => _scrolledPastHero = past);
    }
  }

  Future<void> _handleToggleAllWatched() async {
    final callback = widget.onToggleAllWatched;
    if (callback == null || _isUpdatingWatched) return;
    HapticFeedback.lightImpact();
    _bannerTimer?.cancel();
    setState(() => _isUpdatingWatched = true);

    String formatProgress(int done, int total, bool targetPlayed) => targetPlayed
        ? context.l10n.format('标记为已观看: {done}/{total}', {
            'done': done,
            'total': total,
          })
        : context.l10n.format('标记为未观看: {done}/{total}', {
            'done': done,
            'total': total,
          });

    try {
      final result = await callback((done, total, targetPlayed) {
        if (!mounted) return;
        setState(() {
          _bannerVisible = true;
          _bannerError = false;
          _bannerText = formatProgress(done, total, targetPlayed);
        });
      });
      if (!mounted) return;
      setState(() {
        _isUpdatingWatched = false;
        _bannerVisible = true;
        _bannerError = result.hasFailure;
        _bannerText = formatProgress(
          result.completed,
          result.total,
          result.targetPlayed,
        );
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _isUpdatingWatched = false;
        _bannerVisible = true;
        _bannerError = true;
        _bannerText = context.l10n.text('操作失败，请重试');
      });
    }
    _bannerTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) {
        setState(() => _bannerVisible = false);
      }
    });
  }

  Widget _buildWatchedToggleButton(BuildContext context) {
    Widget buildButton(bool allWatched) => CoveCupertinoFloatingSurface(
      shape: BoxShape.circle,
      child: SizedBox.square(
        dimension: CoveCupertinoTokens.controlSize,
        child: Material(
          color: const Color(0x00000000),
          child: IconButton(
            tooltip: context.l10n.text(
              allWatched ? '标记为未观看' : '标记为已观看',
            ),
            padding: EdgeInsets.zero,
            onPressed: _isUpdatingWatched ? null : _handleToggleAllWatched,
            icon: _isUpdatingWatched
                ? const cupertino.CupertinoActivityIndicator(radius: 9)
                : Icon(
                    allWatched
                        ? cupertino.CupertinoIcons.check_mark_circled_solid
                        : cupertino.CupertinoIcons.check_mark_circled,
                    size: CoveCupertinoTokens.controlIconSize,
                    color: allWatched
                        ? const Color(0xFF34C759)
                        : cupertino.CupertinoColors.label.resolveFrom(context),
                  ),
          ),
        ),
      ),
    );

    final listenable = widget.watchedRevisionListenable;
    if (listenable == null) {
      return buildButton(widget.isAllWatched?.call() ?? false);
    }
    return ValueListenableBuilder<int>(
      valueListenable: listenable,
      builder: (context, _, _) =>
          buildButton(widget.isAllWatched?.call() ?? false),
    );
  }

  Widget _buildProgressPill(BuildContext context, double topInset) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fillColor = _bannerError
        ? (dark ? const Color(0xE62E1416) : const Color(0xE8FDECEC))
        : (dark ? const Color(0xE6142820) : const Color(0xE8EAF7F1));
    final borderColor = _bannerError
        ? (dark ? const Color(0x40F87171) : const Color(0x33B42318))
        : (dark ? const Color(0x3834D399) : const Color(0x22000000));
    final accentColor = _bannerError
        ? (dark ? const Color(0xFFFCA5A5) : const Color(0xFFB42318))
        : (dark ? const Color(0xFF34D399) : const Color(0xFF108A54));
    final textColor = _bannerError
        ? (dark ? const Color(0xFFFEE2E2) : const Color(0xFFB42318))
        : (dark ? const Color(0xFFD1FAE5) : const Color(0xFF108A54));

    return Positioned(
      left: 16,
      right: 16,
      top: topInset + 6,
      child: IgnorePointer(
        child: AnimatedSlide(
          offset: _bannerVisible ? Offset.zero : const Offset(0, -1.3),
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: _bannerVisible && _bannerText != null ? 1 : 0,
            duration: const Duration(milliseconds: 180),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: fillColor,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: borderColor, width: 0.6),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: dark ? 0.28 : 0.1),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _bannerError
                              ? cupertino.CupertinoIcons.exclamationmark_circle
                              : cupertino.CupertinoIcons.check_mark,
                          size: 17,
                          color: accentColor,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _bannerText ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: textColor,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final lightStatusIcons =
        dark || (widget.summary != null && !_scrolledPastHero);
    final listenable = widget.watchedRevisionListenable;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (lightStatusIcons
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark)
          .copyWith(statusBarColor: Colors.transparent),
      child: CoveCupertinoImmersivePage(
        scrollController: _scrollController,
        backgroundColor: widget.backgroundColor,
        overlays: [
          if (widget.summary != null && !_scrolledPastHero)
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
                      colors: [Color(0x99000000), Colors.transparent],
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 14,
            top: topInset + 8,
            child: CoveCupertinoGlassIconButton(
              icon: cupertino.CupertinoIcons.back,
              label: context.l10n.text('返回'),
              onPressed: () => Navigator.maybePop(context),
            ),
          ),
          Positioned(
            right: 14,
            top: topInset + 8,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CoveCupertinoGlassIconButton(
                  icon: _grid
                      ? cupertino.CupertinoIcons.list_bullet
                      : cupertino.CupertinoIcons.square_grid_2x2,
                  label: context.l10n.text(_grid ? '切换为列表视图' : '切换为网格视图'),
                  onPressed: () {
                    setState(() => _grid = !_grid);
                    widget.onLayoutChanged?.call(_grid);
                  },
                ),
                if (widget.onToggleAllWatched != null) ...[
                  const SizedBox(width: 8),
                  _buildWatchedToggleButton(context),
                ],
              ],
            ),
          ),
          _buildProgressPill(context, topInset),
        ],
        slivers: [
          if (widget.summary != null)
            SliverToBoxAdapter(child: widget.summary!)
          else
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  CoveCupertinoTokens.pageHorizontalInset,
                  topInset + 64,
                  CoveCupertinoTokens.pageHorizontalInset,
                  16,
                ),
                child: Text(
                  widget.title,
                  style: CoveCupertinoTypography.rootTitle(context),
                ),
              ),
            ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              CoveCupertinoTokens.pageHorizontalInset,
              0,
              CoveCupertinoTokens.pageHorizontalInset,
              CoveCupertinoTokens.pageBottomInset +
                  MediaQuery.paddingOf(context).bottom,
            ),
            sliver: SliverToBoxAdapter(
              child: listenable == null
                  ? widget.collectionBuilder(context, _grid)
                  : ValueListenableBuilder<int>(
                      valueListenable: listenable,
                      builder: (context, _, _) =>
                          widget.collectionBuilder(context, _grid),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
