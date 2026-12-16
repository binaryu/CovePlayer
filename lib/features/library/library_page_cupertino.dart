part of 'library_page.dart';

extension _LibraryPageCupertino on _LibraryPageState {
  static const _pageHorizontalPadding = CoveCupertinoTokens.pageHorizontalInset;
  static const _gridSpacing = CoveCupertinoTokens.posterCardSpacing;

  Widget _cupertinoViewTabs(BuildContext context) {
    return CoveSegmentedControl<_LibraryView>(
      value: _view,
      expanded: true,
      items: [
        CoveSegmentedItem(
          value: _LibraryView.programs,
          label: context.l10n.text('节目'),
        ),
        CoveSegmentedItem(
          value: _LibraryView.genres,
          label: context.l10n.text('类型'),
        ),
        CoveSegmentedItem(
          value: _LibraryView.folders,
          label: context.l10n.text('文件夹'),
        ),
      ],
      onChanged: _selectView,
    );
  }

  String _cupertinoLoadFailureMessage() {
    final error = _error;
    if (error is MediaServerException) {
      if (error.statusCode == 401 || error.statusCode == 403) {
        return '服务器登录状态已失效，请重新登录';
      }
      if (error.isTransportFailure) {
        return '无法连接服务器，请检查网络后重试';
      }
    }
    return '无法加载媒体库';
  }

  Widget _cupertinoBodySliver(
    BuildContext context,
    MediaItemPage? page,
    List<MediaItem> items,
  ) {
    if (_view == _LibraryView.genres && page != null) {
      if (_facets.genres.isEmpty) {
        return _cupertinoStateSliver(
          context,
          icon: cupertino.CupertinoIcons.square_grid_2x2,
          message: context.l10n.text('这个媒体库没有类型信息'),
        );
      }
      return _cupertinoGenresSliver(context);
    }
    if (page == null && _isLoading) {
      return _cupertinoStateSliver(
        context,
        message: context.l10n.text('正在加载媒体库'),
        loading: true,
      );
    }
    if (page == null && _error != null) {
      return _cupertinoStateSliver(
        context,
        icon: cupertino.CupertinoIcons.exclamationmark_triangle,
        message: _cupertinoLoadFailureMessage(),
        onRetry: _reload,
      );
    }
    if (items.isEmpty) {
      return _cupertinoStateSliver(
        context,
        icon: _view == _LibraryView.folders
            ? cupertino.CupertinoIcons.folder
            : _activeFilterCount > 0
            ? cupertino.CupertinoIcons.line_horizontal_3_decrease
            : cupertino.CupertinoIcons.film,
        message: context.l10n.text(
          _view == _LibraryView.folders
              ? '这个媒体库没有文件夹'
              : _activeFilterCount > 0
              ? '没有符合筛选条件的内容'
              : '这个媒体库还没有内容',
        ),
      );
    }
    return _cupertinoProgramsSliver(context, items);
  }

  Widget _cupertinoProgramsSliver(BuildContext context, List<MediaItem> items) {
    final padding = EdgeInsets.fromLTRB(
      _pageHorizontalPadding,
      8,
      _pageHorizontalPadding,
      44 + CoveFloatingNavigationInsets.bottomOf(context),
    );
    if (_layout == _LibraryLayout.list) {
      return SliverPadding(
        padding: padding,
        sliver: SliverList.builder(
          itemCount: items.length + (_isLoadingMore ? 1 : 0),
          itemBuilder: (context, index) {
            if (index == items.length) {
              return const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: cupertino.CupertinoActivityIndicator()),
              );
            }
            final item = items[index];
            return _withContextMenu(item, _cupertinoListTile(context, item));
          },
        ),
      );
    }
    return SliverPadding(
      padding: padding,
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final landscape =
              _cardOrientation == _LibraryCardOrientation.landscape;
          final textScaler = MediaQuery.textScalerOf(context);
          final titleStyle = CoveTextStyle.footnote;
          final metadataStyle = CoveTextStyle.caption1;
          final minimumWidth = landscape
              ? 172 * textScaler.scale(titleStyle.size) / titleStyle.size
              : 108 * textScaler.scale(titleStyle.size) / titleStyle.size;
          final minimumColumns =
              landscape || textScaler.scale(titleStyle.size) > titleStyle.size
              ? 2
              : 3;
          final columns =
              ((constraints.crossAxisExtent + _gridSpacing) /
                      (minimumWidth + _gridSpacing))
                  .floor()
                  .clamp(minimumColumns, landscape ? 5 : 7);
          final itemWidth =
              (constraints.crossAxisExtent - (columns - 1) * _gridSpacing) /
              columns;
          final captionHeight =
              10 +
              textScaler.scale(titleStyle.size) *
                  titleStyle.leading /
                  titleStyle.size +
              textScaler.scale(metadataStyle.size) *
                  metadataStyle.leading /
                  metadataStyle.size;
          final itemHeight =
              itemWidth /
                  (landscape
                      ? CoveCupertinoTokens.landscapeAspectRatio
                      : CoveCupertinoTokens.posterAspectRatio) +
              captionHeight;
          return SliverGrid.builder(
            itemCount: items.length + (_isLoadingMore ? 1 : 0),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: 15,
              crossAxisSpacing: _gridSpacing,
              childAspectRatio: itemWidth / itemHeight,
            ),
            itemBuilder: (context, index) {
              if (index == items.length) {
                return const Center(
                  child: cupertino.CupertinoActivityIndicator(),
                );
              }
              final item = items[index];
              return _withContextMenu(
                item,
                _cupertinoPosterCard(context, item, landscape: landscape),
              );
            },
          );
        },
      ),
    );
  }

  Widget _cupertinoListTile(BuildContext context, MediaItem item) {
    final landscape = _cardOrientation == _LibraryCardOrientation.landscape;
    final rating = item.rating;
    final overview = item.overview?.trim();
    return cupertino.CupertinoButton(
      minimumSize: Size.zero,
      padding: const EdgeInsets.symmetric(vertical: 8),
      pressedOpacity: .72,
      onPressed: () => _open(item),
      child: Row(
        children: [
          SizedBox(
            width: landscape ? 142 : 78,
            height: landscape ? 80 : 117,
            child: ClipRSuperellipse(
              borderRadius: BorderRadius.circular(
                landscape
                    ? CoveCupertinoTokens.thumbnailRadius
                    : CoveCupertinoTokens.posterRadius,
              ),
              child: _cupertinoMediaImage(context, item, landscape: landscape),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: CoveTextStyle.callout.of(context, emphasized: true)
                      .copyWith(color: CoveCupertinoColors.primaryText(context)),
                ),
                if (item.year != null || rating != null) ...[
                  const SizedBox(height: 5),
                  DefaultTextStyle(
                    style: CoveTextStyle.footnote.of(context).copyWith(
                      color: CoveCupertinoColors.secondaryText(context),
                    ),
                    child: Row(
                      children: [
                        if (item.year != null) Text('${item.year}'),
                        if (item.year != null && rating != null)
                          const Text('  ·  '),
                        if (rating != null) ...[
                          const Icon(
                            cupertino.CupertinoIcons.star,
                            size: 14,
                            color: cupertino.CupertinoColors.systemYellow,
                          ),
                          const SizedBox(width: 3),
                          Text(rating.toStringAsFixed(1)),
                        ],
                      ],
                    ),
                  ),
                ],
                if (item.genres.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    item.genres.take(2).join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CoveTextStyle.footnote.of(context).copyWith(
                      color: CoveCupertinoColors.secondaryText(context),
                    ),
                  ),
                ],
                if (overview?.isNotEmpty == true) ...[
                  const SizedBox(height: 5),
                  Text(
                    overview!,
                    maxLines: landscape ? 2 : 3,
                    overflow: TextOverflow.ellipsis,
                    style: CoveTextStyle.footnote.of(context).copyWith(
                      color: CoveCupertinoColors.secondaryText(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _cupertinoPosterCard(
    BuildContext context,
    MediaItem item, {
    required bool landscape,
  }) {
    final duration = item.runtimeTicks ?? 0;
    final progress = duration > 0
        ? ((item.resumeTicks ?? 0) / duration).clamp(0, 1).toDouble()
        : 0.0;
    final unplayedCount =
        item.isSeries && AppDisplayLayoutScope.showSeriesEpisodeCountsOf(context)
        ? item.unplayedItemCount
        : null;
    final playedSeries =
        item.isSeries &&
        AppDisplayLayoutScope.showSeriesEpisodeCountsOf(context) &&
        item.isPlayed &&
        (unplayedCount == null || unplayedCount == 0);
    final rating = !landscape && AppDisplayLayoutScope.showPosterRatingsOf(context)
        ? item.rating
        : null;
    return cupertino.CupertinoButton(
      minimumSize: Size.zero,
      pressedOpacity: .72,
      padding: EdgeInsets.zero,
      alignment: Alignment.topLeft,
      onPressed: () => _open(item),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: landscape
                ? CoveCupertinoTokens.landscapeAspectRatio
                : CoveCupertinoTokens.posterAspectRatio,
            child: ClipRSuperellipse(
              borderRadius: BorderRadius.circular(
                landscape
                    ? CoveCupertinoTokens.thumbnailRadius
                    : CoveCupertinoTokens.posterRadius,
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _cupertinoMediaImage(context, item, landscape: landscape),
                  if (item.hasResume && progress > 0)
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        widthFactor: progress,
                        alignment: Alignment.centerLeft,
                        child: ColoredBox(
                          color: CoveCupertinoColors.selectionAccent(context),
                          child: const SizedBox(height: 3),
                        ),
                      ),
                    ),
                  if (!landscape && unplayedCount != null && unplayedCount > 0)
                    PositionedDirectional(
                      top: 6,
                      end: 6,
                      child: _cupertinoGridBadge(
                        context,
                        label: '未看 $unplayedCount 集',
                        value: '$unplayedCount',
                      ),
                    )
                  else if (!landscape && playedSeries)
                    PositionedDirectional(
                      top: 6,
                      end: 6,
                      child: _cupertinoGridBadge(
                        context,
                        label: '已看',
                        value: '✓',
                      ),
                    ),
                  if (rating != null)
                    PositionedDirectional(
                      bottom: 7,
                      end: 6,
                      child: _cupertinoGridBadge(
                        context,
                        label: '评分 ${rating.toStringAsFixed(1)}',
                        value: rating.toStringAsFixed(1),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CoveTextStyle.footnote.of(context, emphasized: true).copyWith(
              color: CoveCupertinoColors.primaryText(context),
            ),
          ),
          if (item.year != null) ...[
            const SizedBox(height: 3),
            Text(
              '${item.year}',
              maxLines: 1,
              style: CoveTextStyle.caption1.of(context).copyWith(
                color: CoveCupertinoColors.secondaryText(context),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _cupertinoGridBadge(
    BuildContext context, {
    required String label,
    required String value,
  }) => Semantics(
    label: context.l10n.text(label),
    child: ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0x9E141518),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0x2EFFFFFF), width: 0.5),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Text(
            value,
            style: CoveTextStyle.caption2.of(context, emphasized: true).copyWith(
              color: cupertino.CupertinoColors.white,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _cupertinoMediaImage(
    BuildContext context,
    MediaItem item, {
    bool landscape = false,
  }) {
    final image = MediaImageRequest.bestAvailable(
      widget.server,
      item,
      landscape: landscape,
      role: landscape ? MediaImageRole.episode : MediaImageRole.poster,
      quality: AppDisplayLayoutScope.imageQualityOf(context),
    );
    final radius = BorderRadius.circular(
      landscape
          ? CoveCupertinoTokens.thumbnailRadius
          : CoveCupertinoTokens.posterRadius,
    );
    final placeholder = DecoratedBox(
      decoration: BoxDecoration(
        color: cupertino.CupertinoColors.secondarySystemFill.resolveFrom(context),
        borderRadius: radius,
        border: Border.all(
          color: cupertino.CupertinoColors.separator
              .resolveFrom(context)
              .withValues(alpha: 0.35),
          width: 0.5,
        ),
      ),
      child: Center(
        child: Icon(
          item.isFolder
              ? cupertino.CupertinoIcons.folder_fill
              : cupertino.CupertinoIcons.film,
          size: 28,
          color: cupertino.CupertinoColors.tertiaryLabel.resolveFrom(context),
        ),
      ),
    );
    return CachedNetworkImage(
      imageUrl: image.uri.toString(),
      httpHeaders: image.headers,
      cacheKey: image.cacheKey,
      cacheManager: CoveImageCacheManager.instance,
      fit: BoxFit.cover,
      placeholder: (_, _) => placeholder,
      errorWidget: (_, _, _) => placeholder,
    );
  }

  Widget _cupertinoStateSliver(
    BuildContext context, {
    IconData? icon,
    required String message,
    bool loading = false,
    VoidCallback? onRetry,
  }) => SliverFillRemaining(
    hasScrollBody: false,
    child: Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 96),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (loading)
              const cupertino.CupertinoActivityIndicator(radius: 14)
            else if (icon != null)
              Icon(
                icon,
                size: 36,
                color: cupertino.CupertinoColors.tertiaryLabel.resolveFrom(
                  context,
                ),
              ),
            const SizedBox(height: 13),
            Text(
              message,
              textAlign: TextAlign.center,
              style: CoveTextStyle.subheadline.of(context).copyWith(
                color: CoveCupertinoColors.secondaryText(context),
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 10),
              cupertino.CupertinoButton(
                onPressed: onRetry,
                child: Text(context.l10n.text('重试')),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  Widget _cupertinoGenresSliver(BuildContext context) => SliverPadding(
    padding: EdgeInsets.fromLTRB(
      _pageHorizontalPadding,
      8,
      _pageHorizontalPadding,
      44 + CoveFloatingNavigationInsets.bottomOf(context),
    ),
    sliver: SliverLayoutBuilder(
      builder: (context, constraints) {
        final landscape = _cardOrientation == _LibraryCardOrientation.landscape;
        final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final columns = landscape
            ? 2
            : textScale > 1
            ? 2
            : 3;
        final itemWidth =
            (constraints.crossAxisExtent - (columns - 1) * _gridSpacing) /
            columns;
        final imageHeight = itemWidth / (landscape ? 16 / 9 : 2 / 3);
        final captionHeight =
            8 +
            MediaQuery.textScalerOf(context).scale(CoveTextStyle.callout.size) *
                CoveTextStyle.callout.leading /
                CoveTextStyle.callout.size;
        return SliverGrid.builder(
          itemCount: _facets.genres.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: 18,
            crossAxisSpacing: _gridSpacing,
            childAspectRatio: itemWidth / (imageHeight + captionHeight),
          ),
          itemBuilder: (context, index) {
            final genre = _facets.genres[index];
            final samples = _programItems
                .where((item) => item.genres.contains(genre))
                .take(4)
                .toList(growable: false);
            return cupertino.CupertinoButton(
              minimumSize: Size.zero,
              pressedOpacity: .72,
              padding: EdgeInsets.zero,
              onPressed: () => _openGenre(genre),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: ClipRSuperellipse(
                      borderRadius: BorderRadius.circular(9),
                      child: _cupertinoGenreMosaic(
                        context,
                        samples,
                        landscape: landscape,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    genre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CoveTextStyle.callout.of(context, emphasized: true)
                        .copyWith(color: CoveCupertinoColors.primaryText(context)),
                  ),
                ],
              ),
            );
          },
        );
      },
    ),
  );

  Widget _cupertinoGenreMosaic(
    BuildContext context,
    List<MediaItem> samples, {
    required bool landscape,
  }) {
    final placeholder = ColoredBox(
      color: cupertino.CupertinoColors.tertiarySystemGroupedBackground
          .resolveFrom(context),
      child: Center(
        child: Icon(
          cupertino.CupertinoIcons.square_grid_2x2,
          color: cupertino.CupertinoColors.tertiaryLabel.resolveFrom(context),
        ),
      ),
    );
    return ColoredBox(
      color: cupertino.CupertinoColors.tertiarySystemGroupedBackground
          .resolveFrom(context),
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: 4,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 1,
          crossAxisSpacing: 1,
        ),
        itemBuilder: (context, index) => index < samples.length
            ? _cupertinoMediaImage(
                context,
                samples[index],
                landscape: landscape,
              )
            : placeholder,
      ),
    );
  }

  Widget _cupertinoPage(Widget content) => cupertino.CupertinoPageScaffold(
    backgroundColor: CoveCupertinoColors.background(context),
    child: Stack(
      fit: StackFit.expand,
      children: [const CoveCupertinoBackdrop(), content],
    ),
  );

  Widget _cupertinoHeaderButton(
    BuildContext context,
    IconData icon,
    String label,
    VoidCallback onPressed, {
    int badge = 0,
  }) => Semantics(
    button: true,
    label: label,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        cupertino.CupertinoButton(
          minimumSize: Size.square(CoveCupertinoTokens.controlSize),
          padding: EdgeInsets.zero,
          onPressed: onPressed,
          child: Icon(
            icon,
            size: 25,
            color: cupertino.CupertinoColors.label.resolveFrom(context),
          ),
        ),
        if (badge > 0)
          Positioned(
            top: -3,
            right: -3,
            child: Container(
              constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: const BoxDecoration(
                color: cupertino.CupertinoColors.systemRed,
                shape: BoxShape.circle,
              ),
              child: Text(
                '$badge',
                style: const TextStyle(
                  color: cupertino.CupertinoColors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _cupertinoSortMenu(BuildContext context) {
    return Builder(
      builder: (buttonContext) => _cupertinoHeaderButton(
        context,
        cupertino.CupertinoIcons.line_horizontal_3,
        context.l10n.text('显示选项'),
        () => unawaited(_showCupertinoOptionsMenu(buttonContext)),
      ),
    );
  }

  Future<void> _showCupertinoOptionsMenu(BuildContext anchorContext) async {
    if (CoveCupertinoLayout.usesAndroidStyle(context)) {
      final strings = context.l10n;
      final choice = await showCoveCupertinoAnchoredMenu<Object>(
        context,
        anchorContext: anchorContext,
        barrierLabel: strings.text('关闭显示选项'),
        items: [
          if (_view == _LibraryView.programs)
            CoveCupertinoAnchoredMenuItem<Object>(
              value: _sort,
              label: '${strings.text('排序')} · ${_sortLabel(context, _sort)}',
              icon: _descending ? cupertino.CupertinoIcons.arrow_down : cupertino.CupertinoIcons.arrow_up,
              submenuTitle: strings.text('排序顺序'),
              children: [
                for (final sort in _LibrarySort.values)
                  CoveCupertinoAnchoredMenuItem<Object>(
                    value: sort,
                    label: _sortLabel(context, sort),
                    selected: sort == _sort,
                    icon: (sort == _sort ? _descending : sort != _LibrarySort.name)
                        ? cupertino.CupertinoIcons.arrow_down
                        : cupertino.CupertinoIcons.arrow_up,
                  ),
              ],
            ),
          if (_view != _LibraryView.genres)
            for (final layout in _LibraryLayout.values)
              CoveCupertinoAnchoredMenuItem<Object>(
                value: layout,
                selected: layout == _layout,
                separatorBefore: layout == _LibraryLayout.values.first && _view == _LibraryView.programs,
                icon: layout == _LibraryLayout.grid
                    ? cupertino.CupertinoIcons.square_grid_2x2
                    : cupertino.CupertinoIcons.list_bullet,
                label: strings.text(layout == _LibraryLayout.grid ? '网格视图' : '列表视图'),
              ),
          CoveCupertinoAnchoredMenuItem<Object>(
            value: _cardOrientation,
            icon: cupertino.CupertinoIcons.photo,
            label: strings.text('卡片样式'),
            children: [
              for (final orientation in _LibraryCardOrientation.values)
                CoveCupertinoAnchoredMenuItem<Object>(
                  value: orientation,
                  selected: orientation == _cardOrientation,
                  label: orientation == _LibraryCardOrientation.portrait
                      ? '${strings.text('竖屏')}  2:3' : '${strings.text('横屏')}  16:9',
                ),
            ],
          ),
          if (_view == _LibraryView.programs)
            CoveCupertinoAnchoredMenuItem<Object>(
              value: _CupertinoLibraryMenuAction.filters,
              separatorBefore: true,
              icon: cupertino.CupertinoIcons.slider_horizontal_3,
              label: [strings.text('筛选'), if (_activeFilterCount > 0) '$_activeFilterCount'].join(' · '),
            ),
        ],
      );
      if (!mounted) return;
      if (choice is _LibrarySort) await _selectSort(choice, toggle: true);
      if (choice is _LibraryLayout && choice != _layout) _toggleLayout();
      if (choice is _LibraryCardOrientation) _selectCardOrientation(choice);
      if (choice == _CupertinoLibraryMenuAction.filters) await _showFilters();
      return;
    }
    final anchorBox = anchorContext.findRenderObject() as RenderBox?;
    if (anchorBox == null || !anchorBox.hasSize) return;

    final anchor = anchorBox.localToGlobal(Offset.zero) & anchorBox.size;
    final media = MediaQuery.of(context);
    final menuWidth = (media.size.width - 24)
        .clamp(0.0, CoveCupertinoTokens.anchoredMenuWidth)
        .toDouble();
    final right = (media.size.width - anchor.right)
        .clamp(12.0, media.size.width - menuWidth - 12)
        .toDouble();
    final top = anchor.bottom + 6;
    final maxHeight = media.size.height - top - media.padding.bottom - 8;
    final duration = CoveMotion.duration(
      context,
      standard: CoveCupertinoTokens.stateDuration,
      reduced: const Duration(milliseconds: 80),
    );

    final selected = await showGeneralDialog<_CupertinoLibraryMenuAction>(
      context: context,
      barrierDismissible: true,
      barrierLabel: context.l10n.text('关闭显示选项'),
      barrierColor: Colors.transparent,
      transitionDuration: duration,
      pageBuilder: (dialogContext, _, _) => StatefulBuilder(
        builder: (context, refreshMenu) => Stack(
          children: [
            Positioned(
              top: top,
              right: right,
              width: menuWidth,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxHeight),
                child: _cupertinoOptionsMenu(
                  dialogContext,
                  refreshMenu: refreshMenu,
                ),
              ),
            ),
          ],
        ),
      ),
      transitionBuilder: (context, animation, _, child) {
        if (duration == Duration.zero) return child;
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            alignment: Alignment.topRight,
            scale: Tween<double>(begin: .96, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    );
    if (!mounted || selected != _CupertinoLibraryMenuAction.filters) return;
    await _showFilters();
  }

  Widget _cupertinoOptionsMenu(
    BuildContext context, {
    required StateSetter refreshMenu,
  }) => CoveCupertinoFloatingSurface(
    borderRadius: BorderRadius.circular(20),
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_view == _LibraryView.programs) ...[
            _cupertinoMenuSectionLabel(context, '排序顺序'),
            for (final sort in _LibrarySort.values)
              _cupertinoMenuRow(
                context,
                label: _sortLabel(context, sort),
                selected: _sort == sort,
                onPressed: () {
                  if (_sort == sort) return;
                  unawaited(_selectSort(sort));
                  refreshMenu(() {});
                },
              ),
            _cupertinoMenuDivider(context),
          ],
          if (_view != _LibraryView.genres) ...[
            _cupertinoMenuSectionLabel(context, '展示样式'),
            for (final layout in _LibraryLayout.values)
              _cupertinoMenuRow(
                context,
                icon: layout == _LibraryLayout.grid
                    ? cupertino.CupertinoIcons.square_grid_2x2
                    : cupertino.CupertinoIcons.list_bullet,
                label: context.l10n.text(
                  layout == _LibraryLayout.grid ? '网格视图' : '列表视图',
                ),
                selected: _layout == layout,
                onPressed: () {
                  if (_layout == layout) return;
                  _toggleLayout();
                  refreshMenu(() {});
                },
              ),
            _cupertinoMenuDivider(context),
          ],
          _cupertinoMenuSectionLabel(context, '卡片样式'),
          for (final orientation in _LibraryCardOrientation.values)
            _cupertinoMenuRow(
              context,
              icon: orientation == _LibraryCardOrientation.portrait
                  ? cupertino.CupertinoIcons.device_phone_portrait
                  : cupertino.CupertinoIcons.device_phone_landscape,
              label: context.l10n.text(
                orientation == _LibraryCardOrientation.portrait ? '竖屏' : '横屏',
              ),
              selected: _cardOrientation == orientation,
              onPressed: () {
                if (_cardOrientation == orientation) return;
                _selectCardOrientation(orientation);
                refreshMenu(() {});
              },
            ),
          if (_view == _LibraryView.programs) ...[
            _cupertinoMenuDivider(context),
            _cupertinoMenuRow(
              context,
              icon: cupertino.CupertinoIcons.slider_horizontal_3,
              badge: _activeFilterCount,
              label: context.l10n.text('筛选'),
              onPressed: () =>
                  Navigator.of(context)
                      .pop(_CupertinoLibraryMenuAction.filters),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _cupertinoMenuRow(
    BuildContext context, {
    IconData? icon,
    int badge = 0,
    required String label,
    bool selected = false,
    required VoidCallback onPressed,
  }) => cupertino.CupertinoButton(
    minimumSize: const Size(0, 44),
    padding: const EdgeInsets.symmetric(horizontal: 14),
    onPressed: onPressed,
    child: Row(
      children: [
        if (icon != null) ...[
          SizedBox.square(
            dimension: 22,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Center(
                  child: Icon(
                    icon,
                    size: 20,
                    color: cupertino.CupertinoColors.label.resolveFrom(context),
                  ),
                ),
                if (badge > 0)
                  Positioned(
                    top: -4,
                    right: -7,
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 15,
                        minHeight: 15,
                      ),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: const BoxDecoration(
                        color: cupertino.CupertinoColors.systemRed,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '$badge',
                        style: const TextStyle(
                          color: cupertino.CupertinoColors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Text(
            label,
            style: CoveTextStyle.callout.of(context).copyWith(
              color: CoveCupertinoColors.primaryText(context),
            ),
          ),
        ),
        SizedBox(
          width: 22,
          child: selected
              ? Icon(
                  cupertino.CupertinoIcons.check_mark,
                  size: 18,
                  color: CoveCupertinoColors.selectionAccent(context),
                )
              : null,
        ),
      ],
    ),
  );

  Widget _cupertinoMenuDivider(BuildContext context) => Container(
    height: .5,
    margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    color: cupertino.CupertinoColors.separator.resolveFrom(context),
  );

  Widget _cupertinoMenuSectionLabel(BuildContext context, String label) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Text(
          context.l10n.text(label),
          style: CoveTextStyle.footnote.of(context, emphasized: true).copyWith(
            color: CoveCupertinoColors.secondaryText(context),
          ),
        ),
      );
}

enum _CupertinoLibraryMenuAction { filters }

_LibraryCardOrientation? _libraryCardOrientationFromValue(String? value) =>
    switch (value) {
      'portrait' => _LibraryCardOrientation.portrait,
      'landscape' => _LibraryCardOrientation.landscape,
      _ => null,
    };
