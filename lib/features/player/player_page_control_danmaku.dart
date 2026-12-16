part of 'player_page.dart';

extension _PlayerControlLayerDanmaku on _PlayerControlLayer {
  Future<void> _showTouchDanmakuMenu(
    BuildContext anchorContext,
  ) => _withControlPanel(() async {
    final position = _playerMenuPosition(anchorContext);
    if (position == null) return;
    final text = anchorContext.l10n;
    final appleTouch = _isCupertinoAndroidPlayer(anchorContext);
    final selected = await _showPlayerTouchMenu<int>(
      context: anchorContext,
      position: position,
      constraints: BoxConstraints(
        minWidth: 250,
        maxWidth: 300,
        maxHeight: MediaQuery.sizeOf(anchorContext).height * .75,
      ),
      builder: (menuContext) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CoveCupertinoGlassMenuRow(
              onPressed: () => Navigator.of(menuContext).pop(0),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        text.text('启用弹幕'),
                        style: appleTouch
                            ? _playerTouchMenuLabel(menuContext)
                            : const TextStyle(color: Colors.white),
                      ),
                    ),
                    if (appleTouch)
                      CoveCupertinoSwitch(
                        value: currentDanmakuVisible(),
                        label: text.text('启用弹幕'),
                        onChanged: (_) => Navigator.of(menuContext).pop(0),
                      )
                    else
                      Switch(
                        value: currentDanmakuVisible(),
                        onChanged: (_) => Navigator.of(menuContext).pop(0),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  currentDanmakuStatus(anchorContext) ??
                      text.text('未找到匹配，尝试手动搜索'),
                  maxLines: 2,
                  style: appleTouch
                      ? CoveTextStyle.footnote
                            .of(menuContext)
                            .copyWith(color: Colors.white70)
                      : const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
            ),
            CoveCupertinoGlassMenuRow(
              enabled: hasDanmuApiEndpoints,
              onPressed: () => Navigator.of(menuContext).pop(1),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.search_rounded,
                      color: Colors.white,
                      size: appleTouch ? 20 : 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        text.text('搜索弹幕'),
                        style: appleTouch
                            ? _playerTouchMenuLabel(menuContext)
                            : const TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const CoveCupertinoMenuDivider(),
            CoveCupertinoGlassMenuRow(
              onPressed: () => Navigator.of(menuContext).pop(2),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.settings_outlined,
                      color: Colors.white,
                      size: appleTouch ? 20 : 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        text.text('显示设置'),
                        style: appleTouch
                            ? _playerTouchMenuLabel(menuContext)
                            : const TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            CoveCupertinoGlassMenuRow(
              onPressed: () => Navigator.of(menuContext).pop(3),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.layers_outlined,
                      color: Colors.white,
                      size: appleTouch ? 20 : 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        text.text('弹幕来源'),
                        style: appleTouch
                            ? _playerTouchMenuLabel(menuContext)
                            : const TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (selected == null || !anchorContext.mounted) return;
    if (selected == 0) {
      onToggleDanmaku();
    } else if (selected == 1) {
      if (canRematchDanmaku) {
        await onManualSearchDanmaku();
      } else {
        await onLoadDanmakuFromApi();
      }
    } else if (selected == 2) {
      await _showDanmakuStylePanel(anchorContext);
    } else {
      await _showDanmakuPanel(anchorContext);
    }
  });

  Future<void> _showDanmakuPanel(BuildContext context) {
    final text = context.l10n;
    if (defaultTargetPlatform == TargetPlatform.android &&
        !DeviceLayout.isTv(context)) {
      return _withControlPanel(
        () => _showPlayerPanel<void>(
          context,
          builder: (sheetContext) => AnimatedBuilder(
            animation: Listenable.merge([preferences, trackRevision]),
            builder: (sheetContext, _) => _PlayerOverlayPanel(
              title: text.text('弹幕'),
              subtitle: currentDanmakuStatus(sheetContext),
              children: [
                _PlayerOverlayPanelAction(
                  icon: Icons.comment_outlined,
                  label: text.text('启用弹幕'),
                  selected: currentDanmakuVisible(),
                  onTap: onToggleDanmaku,
                ),
                _PlayerOverlayPanelAction(
                  icon: Icons.tune_rounded,
                  label: text.text('弹幕设置'),
                  onTap: () => unawaited(_showDanmakuStylePanel(sheetContext)),
                ),
                _PlayerOverlayPanelAction(
                  icon: Icons.av_timer_outlined,
                  label: text.text('弹幕同步'),
                  detail: _timeOffsetLabel(
                    preferences.danmakuTimeOffsetMilliseconds,
                  ),
                  onTap: () => _saveDanmakuPanelSetting(
                    sheetContext,
                    () => _withControlPanel(
                      () => showDanmakuTimeOffsetEditor(
                        sheetContext,
                        preferences,
                        onSaved: preferences.setDanmakuTimeOffsetMilliseconds,
                      ),
                    ),
                  ),
                ),
                _PlayerOverlayPanelAction(
                  icon: Icons.block_outlined,
                  label: text.text('屏蔽规则'),
                  detail: text.format('{count} 个', {
                    'count': preferences.danmakuFilterRules.length,
                  }),
                  onTap: () =>
                      unawaited(_editDanmakuBlockedWords(sheetContext)),
                ),
                const Divider(color: Colors.white24),
                if (canLoadEmbyDanmaku)
                  _PlayerOverlayPanelAction(
                    icon: Icons.cloud_download_outlined,
                    label: text.text('载入服务器弹幕'),
                    onTap: loadingEmbyDanmaku()
                        ? null
                        : () => unawaited(onLoadEmbyDanmaku()),
                  ),
                if (hasDanmuApiEndpoints)
                  _PlayerOverlayPanelAction(
                    icon: Icons.search_rounded,
                    label: text.text('关键词搜索弹幕'),
                    onTap: () {
                      _popPlayerPanel(sheetContext);
                      unawaited(
                        canRematchDanmaku
                            ? onManualSearchDanmaku()
                            : onLoadDanmakuFromApi(),
                      );
                    },
                  ),
                if (canRematchDanmaku)
                  _PlayerOverlayPanelAction(
                    icon: Icons.find_replace_rounded,
                    label: text.text('重新匹配弹幕'),
                    onTap: () {
                      _popPlayerPanel(sheetContext);
                      unawaited(onRematchDanmaku());
                    },
                  ),
                if (canRematchDanmaku && !isLocalPlayback)
                  _PlayerOverlayPanelAction(
                    icon: Icons.delete_outline,
                    label: text.text('清除本季弹幕偏移'),
                    onTap: () {
                      _popPlayerPanel(sheetContext);
                      unawaited(onClearDanmakuSeasonOffset());
                    },
                  ),
                _PlayerOverlayPanelAction(
                  icon: Icons.upload_file_outlined,
                  label: text.text('载入本地弹幕'),
                  onTap: () {
                    _popPlayerPanel(sheetContext);
                    unawaited(onImportDanmaku());
                  },
                ),
                _PlayerOverlayPanelAction(
                  icon: Icons.dns_outlined,
                  label: text.text('弹幕 API 设置'),
                  onTap: () {
                    _popPlayerPanel(sheetContext);
                    unawaited(onOpenDanmakuApiSettings());
                  },
                ),
                for (final track in currentDanmakuTracks())
                  _PlayerOverlayPanelAction(
                    icon: switch (track.source) {
                      DanmakuSource.explicit =>
                        Icons.playlist_add_check_rounded,
                      DanmakuSource.localFile =>
                        Icons.insert_drive_file_outlined,
                      DanmakuSource.provider => Icons.cloud_outlined,
                    },
                    label: track.label,
                    detail:
                        track.error ??
                        '${track.commentCount} · ${_timeOffsetLabel(track.timeOffsetMilliseconds)}',
                    selected: track.enabled,
                    onTap: track.commentCount == 0
                        ? null
                        : () => onToggleDanmakuTrack(track.id),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: text.text('校准时间'),
                          onPressed: () =>
                              unawaited(onSetDanmakuTrackOffset(track)),
                          icon: const Icon(Icons.av_timer_outlined),
                        ),
                        if (track.removable)
                          IconButton(
                            tooltip: text.text('移除'),
                            onPressed: () =>
                                unawaited(onRemoveDanmakuTrack(track.id)),
                            icon: const Icon(Icons.delete_outline),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    return _withControlPanel(
      () => _showPlayerPanel<void>(
        context,
        builder: (sheetContext) => AnimatedBuilder(
          animation: Listenable.merge([preferences, trackRevision]),
          builder: (sheetContext, _) => _PlayerOverlayPanel(
            title: text.text('弹幕'),
            subtitle: currentDanmakuStatus(sheetContext),
            children: [
              if (currentDanmakuTracks().any((track) => track.commentCount > 0))
                _PlayerOverlayPanelAction(
                  icon: currentDanmakuVisible()
                      ? Icons.subtitles_off_outlined
                      : Icons.subtitles_outlined,
                  label: text.text(currentDanmakuVisible() ? '隐藏弹幕' : '显示弹幕'),
                  selected: currentDanmakuVisible(),
                  onTap: () {
                    _popPlayerPanel(sheetContext);
                    onToggleDanmaku();
                  },
                ),
              if (hasDanmuApiEndpoints)
                _PlayerOverlayPanelAction(
                  icon: Icons.search_rounded,
                  label: text.text('关键词搜索弹幕'),
                  onTap: () {
                    _popPlayerPanel(sheetContext);
                    unawaited(
                      canRematchDanmaku
                          ? onManualSearchDanmaku()
                          : onLoadDanmakuFromApi(),
                    );
                  },
                ),
              if (hasDanmuApiEndpoints)
                _PlayerOverlayPanelAction(
                  icon: Icons.cloud_download_outlined,
                  label: text.text('从弹幕 API 载入'),
                  onTap: () {
                    _popPlayerPanel(sheetContext);
                    unawaited(onLoadDanmakuFromApi());
                  },
                ),
              if (canLoadEmbyDanmaku)
                _PlayerOverlayPanelAction(
                  icon: Icons.cloud_download_outlined,
                  label: text.text('载入服务器弹幕'),
                  onTap: loadingEmbyDanmaku()
                      ? null
                      : () => unawaited(onLoadEmbyDanmaku()),
                ),
              if (canRematchDanmaku)
                _PlayerOverlayPanelAction(
                  icon: Icons.find_replace_rounded,
                  label: text.text('重新匹配弹幕'),
                  onTap: () {
                    _popPlayerPanel(sheetContext);
                    unawaited(onRematchDanmaku());
                  },
                ),
              if (canRematchDanmaku && !isLocalPlayback)
                _PlayerOverlayPanelAction(
                  icon: Icons.delete_outline,
                  label: text.text('清除本季弹幕偏移'),
                  onTap: () {
                    _popPlayerPanel(sheetContext);
                    unawaited(onClearDanmakuSeasonOffset());
                  },
                ),
              _PlayerOverlayPanelAction(
                icon: Icons.upload_file_outlined,
                label: text.text('载入本地弹幕'),
                onTap: () {
                  _popPlayerPanel(sheetContext);
                  unawaited(onImportDanmaku());
                },
              ),
              _PlayerOverlayPanelAction(
                icon: Icons.dns_outlined,
                label: text.text('弹幕 API 设置'),
                onTap: () {
                  _popPlayerPanel(sheetContext);
                  unawaited(onOpenDanmakuApiSettings());
                },
              ),
              if (currentDanmakuTracks().isNotEmpty) ...[
                const Divider(color: Colors.white24),
                for (final track in currentDanmakuTracks())
                  _PlayerOverlayPanelAction(
                    icon: switch (track.source) {
                      DanmakuSource.explicit =>
                        Icons.playlist_add_check_rounded,
                      DanmakuSource.localFile =>
                        Icons.insert_drive_file_outlined,
                      DanmakuSource.provider => Icons.cloud_outlined,
                    },
                    label: track.label,
                    detail: track.error == null
                        ? '${text.format('{count} 条弹幕', {'count': track.commentCount})} · ${_timeOffsetLabel(track.timeOffsetMilliseconds)}'
                        : text.text(track.error!),
                    selected: track.enabled,
                    onTap: track.commentCount == 0
                        ? null
                        : () {
                            _popPlayerPanel(sheetContext);
                            onToggleDanmakuTrack(track.id);
                          },
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: text.text('校准时间'),
                          onPressed: () {
                            _popPlayerPanel(sheetContext);
                            unawaited(onSetDanmakuTrackOffset(track));
                          },
                          icon: const Icon(Icons.av_timer_outlined),
                        ),
                        if (track.removable)
                          IconButton(
                            tooltip: text.text('移除'),
                            onPressed: () {
                              _popPlayerPanel(sheetContext);
                              unawaited(onRemoveDanmakuTrack(track.id));
                            },
                            icon: const Icon(Icons.delete_outline),
                          ),
                      ],
                    ),
                  ),
              ],
              const Divider(color: Colors.white24),
              _PlayerOverlayPanelAction(
                icon: Icons.height_outlined,
                label: text.text('弹幕显示区域'),
                detail: _percentLabel(preferences.danmakuArea),
                onTap: () => unawaited(
                  _showDanmakuChoice<double>(
                    sheetContext,
                    title: text.text('弹幕显示区域'),
                    value: preferences.danmakuArea,
                    choices: {
                      .25: '25%',
                      .5: '50%',
                      .66: '66%',
                      .82: '82%',
                      1.0: '100%',
                    },
                    onSelected: preferences.setDanmakuArea,
                  ),
                ),
              ),
              _PlayerOverlayPanelAction(
                icon: Icons.view_stream_outlined,
                label: text.text('滚动弹幕最大行数'),
                detail: preferences.danmakuScrollMaxRows == 0
                    ? text.text('自动')
                    : text.format('{count} 行', {
                        'count': preferences.danmakuScrollMaxRows,
                      }),
                onTap: () => unawaited(
                  _showDanmakuChoice<int>(
                    sheetContext,
                    title: text.text('滚动弹幕最大行数'),
                    value: preferences.danmakuScrollMaxRows,
                    choices: const {
                      0: '自动',
                      4: '4 行',
                      6: '6 行',
                      8: '8 行',
                      10: '10 行',
                      12: '12 行',
                    },
                    onSelected: preferences.setDanmakuScrollMaxRows,
                  ),
                ),
              ),
              _PlayerOverlayPanelAction(
                icon: Icons.format_size_outlined,
                label: text.text('弹幕字号'),
                detail: preferences.danmakuFontSize.toStringAsFixed(0),
                onTap: () => unawaited(
                  _showDanmakuChoice<double>(
                    sheetContext,
                    title: text.text('弹幕字号'),
                    value: preferences.danmakuFontSize,
                    choices: {14.0: '14', 18.0: '18', 22.0: '22', 26.0: '26'},
                    onSelected: preferences.setDanmakuFontSize,
                  ),
                ),
              ),
              _PlayerOverlayPanelAction(
                icon: Icons.slow_motion_video_outlined,
                label: text.text('滚动时长'),
                detail: '${preferences.danmakuDuration.toStringAsFixed(0)} 秒',
                onTap: () => unawaited(
                  _showDanmakuChoice<double>(
                    sheetContext,
                    title: text.text('滚动时长'),
                    value: preferences.danmakuDuration,
                    choices: {
                      6.0: '6 秒',
                      8.0: '8 秒',
                      10.0: '10 秒',
                      12.0: '12 秒',
                    },
                    onSelected: preferences.setDanmakuDuration,
                  ),
                ),
              ),
              _PlayerOverlayPanelAction(
                icon: Icons.opacity_outlined,
                label: text.text('透明度'),
                detail: _percentLabel(preferences.danmakuOpacity),
                onTap: () => unawaited(
                  _showDanmakuChoice<double>(
                    sheetContext,
                    title: text.text('透明度'),
                    value: preferences.danmakuOpacity,
                    choices: {
                      .4: '40%',
                      .6: '60%',
                      .8: '80%',
                      .96: '96%',
                      1.0: '100%',
                    },
                    onSelected: preferences.setDanmakuOpacity,
                  ),
                ),
              ),
              _PlayerOverlayPanelAction(
                icon: preferences.danmakuShowScroll
                    ? Icons.sync_alt_outlined
                    : Icons.sync_alt,
                label: text.text('滚动弹幕'),
                selected: preferences.danmakuShowScroll,
                onTap: () => _saveDanmakuPanelSetting(
                  sheetContext,
                  () => preferences.setDanmakuShowScroll(
                    !preferences.danmakuShowScroll,
                  ),
                ),
              ),
              _PlayerOverlayPanelAction(
                icon: preferences.danmakuShowTop
                    ? Icons.vertical_align_top_outlined
                    : Icons.vertical_align_top,
                label: text.text('顶部弹幕'),
                selected: preferences.danmakuShowTop,
                onTap: () => _saveDanmakuPanelSetting(
                  sheetContext,
                  () => preferences.setDanmakuShowTop(
                    !preferences.danmakuShowTop,
                  ),
                ),
              ),
              _PlayerOverlayPanelAction(
                icon: preferences.danmakuShowBottom
                    ? Icons.vertical_align_bottom_outlined
                    : Icons.vertical_align_bottom,
                label: text.text('底部弹幕'),
                selected: preferences.danmakuShowBottom,
                onTap: () => _saveDanmakuPanelSetting(
                  sheetContext,
                  () => preferences.setDanmakuShowBottom(
                    !preferences.danmakuShowBottom,
                  ),
                ),
              ),
              _PlayerOverlayPanelAction(
                icon: Icons.tune_rounded,
                label: text.text('更多弹幕设置'),
                onTap: () {
                  final nested =
                      _PlayerPanelNavigatorScope.maybeOf(sheetContext) != null;
                  if (!nested) _popPlayerPanel(sheetContext);
                  unawaited(
                    _showAdvancedDanmakuPanel(nested ? sheetContext : context),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showDanmakuStylePanel(BuildContext context) {
    final revisions = <String, int>{};
    void save(String key, Future<void> Function() write) {
      final revision = (revisions[key] ?? 0) + 1;
      revisions[key] = revision;
      unawaited(
        write().catchError((Object _) {
          if (revisions[key] == revision && context.mounted) {
            showCoveFeedback(
              context,
              context.l10n.text('弹幕设置保存失败'),
              severity: CoveFeedbackSeverity.error,
            );
          }
        }),
      );
    }

    return _showPlayerPanel<void>(
      context,
      builder: (sheetContext) => AnimatedBuilder(
        animation: preferences,
        builder: (sheetContext, _) => _PlayerOverlayPanel(
          title: sheetContext.l10n.text('弹幕设置'),
          children: [
            _PlayerDanmakuSlider(
              label: sheetContext.l10n.text('弹幕同步'),
              value: preferences.danmakuTimeOffsetMilliseconds / 1000,
              min: -10,
              max: 10,
              divisions: 200,
              display:
                  '${(preferences.danmakuTimeOffsetMilliseconds / 1000).toStringAsFixed(1)}s',
              onChanged: (value) => save(
                'timeOffset',
                () => preferences.setDanmakuTimeOffsetMilliseconds(
                  (value * 1000).round(),
                ),
              ),
            ),
            _PlayerDanmakuSlider(
              label: sheetContext.l10n.text('垂直位置'),
              value: preferences.danmakuVerticalPosition,
              min: 0,
              max: .2,
              divisions: 20,
              display:
                  '${(preferences.danmakuVerticalPosition * 100).round()}%',
              onChanged: (value) => save(
                'position',
                () => preferences.setDanmakuVerticalPosition(value),
              ),
            ),
            _PlayerDanmakuSlider(
              label: sheetContext.l10n.text('行高'),
              value: preferences.danmakuLineHeight,
              min: 1,
              max: 2.5,
              divisions: 150,
              display: '${preferences.danmakuLineHeight.toStringAsFixed(2)}x',
              onChanged: (value) => save(
                'lineHeight',
                () => preferences.setDanmakuLineHeight(value),
              ),
            ),
            _PlayerDanmakuSlider(
              label: sheetContext.l10n.text('滚动弹幕最大行数'),
              value: preferences.danmakuScrollMaxRows.toDouble(),
              min: 0,
              max: 20,
              divisions: 20,
              display: preferences.danmakuScrollMaxRows == 0
                  ? sheetContext.l10n.text('自动')
                  : '${preferences.danmakuScrollMaxRows} ${sheetContext.l10n.text('行')}',
              onChanged: (value) => save(
                'scrollRows',
                () => preferences.setDanmakuScrollMaxRows(value.round()),
              ),
            ),
            _PlayerDanmakuSlider(
              label: sheetContext.l10n.text('弹幕字体大小'),
              value: preferences.danmakuFontSize,
              min: 10,
              max: 48,
              divisions: 38,
              display: '${preferences.danmakuFontSize.toStringAsFixed(0)}sp',
              onChanged: (value) =>
                  save('fontSize', () => preferences.setDanmakuFontSize(value)),
            ),
            _PlayerDanmakuSlider(
              label: sheetContext.l10n.text('弹幕透明度'),
              value: preferences.danmakuOpacity,
              min: 0,
              max: 1,
              divisions: 100,
              display: '${(preferences.danmakuOpacity * 100).round()}%',
              onChanged: (value) =>
                  save('opacity', () => preferences.setDanmakuOpacity(value)),
            ),
            _PlayerDanmakuSlider(
              label: sheetContext.l10n.text('弹幕滚动速度'),
              value: 8 / preferences.danmakuDuration,
              min: .5,
              max: 2,
              divisions: 150,
              display:
                  '${(8 / preferences.danmakuDuration).toStringAsFixed(2)}x',
              onChanged: (value) => save(
                'duration',
                () => preferences.setDanmakuDuration(8 / value),
              ),
            ),
            _PlayerOverlayPanelAction(
              icon: Icons.format_bold,
              label: sheetContext.l10n.text('粗体'),
              selected: preferences.danmakuBold,
              onTap: () => save(
                'bold',
                () => preferences.setDanmakuBold(!preferences.danmakuBold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAdvancedDanmakuPanel(BuildContext context) {
    final text = context.l10n;
    return _withControlPanel(
      () => _showPlayerPanel<void>(
        context,
        builder: (sheetContext) => AnimatedBuilder(
          animation: preferences,
          builder: (sheetContext, _) => _PlayerOverlayPanel(
            title: text.text('更多弹幕设置'),
            children: [
              _PlayerOverlayPanelAction(
                icon: Icons.show_chart_outlined,
                label: text.text('弹幕热力图'),
                selected: preferences.danmakuHeatmapEnabled,
                onTap: () => _saveDanmakuPanelSetting(
                  sheetContext,
                  () => preferences.setDanmakuHeatmapEnabled(
                    !preferences.danmakuHeatmapEnabled,
                  ),
                ),
              ),
              _PlayerOverlayPanelAction(
                icon: Icons.translate_outlined,
                label: text.text('繁体转简体'),
                selected: preferences.danmakuConvertToSimplified,
                onTap: () => _saveDanmakuPanelSetting(
                  sheetContext,
                  () => preferences.setDanmakuConvertToSimplified(
                    !preferences.danmakuConvertToSimplified,
                  ),
                ),
              ),
              _PlayerOverlayPanelAction(
                icon: preferences.danmakuBold
                    ? Icons.format_bold
                    : Icons.format_bold_outlined,
                label: text.text('粗体'),
                selected: preferences.danmakuBold,
                onTap: () => _saveDanmakuPanelSetting(
                  sheetContext,
                  () => preferences.setDanmakuBold(!preferences.danmakuBold),
                ),
              ),
              _PlayerOverlayPanelAction(
                icon: Icons.merge_type_outlined,
                label: text.text('合并重复弹幕'),
                detail: text.text('相同类型与文本在一秒内只显示一条，并附带计数。'),
                selected: preferences.danmakuMergeDuplicates,
                onTap: () => _saveDanmakuPanelSetting(
                  sheetContext,
                  () => preferences.setDanmakuMergeDuplicates(
                    !preferences.danmakuMergeDuplicates,
                  ),
                ),
              ),
              _PlayerOverlayPanelAction(
                icon: Icons.av_timer_outlined,
                label: text.text('时间偏移'),
                detail: _timeOffsetLabel(
                  preferences.danmakuTimeOffsetMilliseconds,
                ),
                onTap: () => _saveDanmakuPanelSetting(
                  sheetContext,
                  () => _withControlPanel(
                    () => showDanmakuTimeOffsetEditor(
                      sheetContext,
                      preferences,
                      onSaved: preferences.setDanmakuTimeOffsetMilliseconds,
                    ),
                  ),
                ),
              ),
              _PlayerOverlayPanelAction(
                icon: Icons.block_outlined,
                label: text.text('屏蔽规则'),
                detail: preferences.danmakuFilterRules.isEmpty
                    ? text.text('未设置')
                    : text.format('{count} 个', {
                        'count': preferences.danmakuFilterRules.length,
                      }),
                onTap: () => unawaited(_editDanmakuBlockedWords(sheetContext)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editDanmakuBlockedWords(BuildContext context) async {
    try {
      await _withControlPanel(
        () => showDanmakuFilterRulesEditor(context, preferences),
      );
    } on Object {
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('弹幕屏蔽规则保存失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  void _saveDanmakuPanelSetting(
    BuildContext context,
    Future<void> Function() write,
  ) {
    unawaited(
      write().catchError((Object _) {
        if (context.mounted) {
          showCoveFeedback(
            context,
            context.l10n.text('弹幕设置保存失败'),
            severity: CoveFeedbackSeverity.error,
          );
        }
      }),
    );
  }

  Future<void> _showDanmakuChoice<T>(
    BuildContext context, {
    required String title,
    required T value,
    required Map<T, String> choices,
    required Future<void> Function(T) onSelected,
  }) {
    var saving = false;
    return _withControlPanel(
      () => _showPlayerPanel<void>(
        context,
        builder: (choiceContext) => _PlayerOverlayPanel(
          title: title,
          children: [
            for (final choice in choices.entries)
              _PlayerOverlayPanelAction(
                label: choice.value,
                selected: choice.key == value,
                onTap: () async {
                  if (saving) return;
                  saving = true;
                  try {
                    await onSelected(choice.key);
                    if (choiceContext.mounted) _popPlayerPanel(choiceContext);
                  } on Object {
                    if (choiceContext.mounted) {
                      showCoveFeedback(
                        choiceContext,
                        choiceContext.l10n.text('弹幕设置保存失败'),
                        severity: CoveFeedbackSeverity.error,
                      );
                    }
                  } finally {
                    saving = false;
                  }
                },
              ),
          ],
        ),
      ),
    );
  }

  String _percentLabel(double value) => '${(value * 100).round()}%';

  String _timeOffsetLabel(int value) => value == 0
      ? '0 s'
      : '${value > 0 ? '+' : ''}${(value / 1000).toStringAsFixed(1)} s';
}

class _PlayerDanmakuSlider extends StatelessWidget {
  const _PlayerDanmakuSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.display,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String display;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final appleTouch = _isCupertinoAndroidPlayer(context);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(color: Colors.white, fontSize: 15),
                ),
              ),
              Text(display, style: const TextStyle(color: Colors.white70)),
            ],
          ),
          const SizedBox(height: 8),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: appleTouch
                  ? scheme.primary
                  : const Color(0xFF8066BC),
              inactiveTrackColor: appleTouch
                  ? scheme.surfaceContainerHighest
                  : const Color(0xFFE6DDF7),
              thumbColor: appleTouch ? scheme.primary : const Color(0xFFE6DDF7),
              overlayColor: appleTouch
                  ? scheme.primary.withValues(alpha: .12)
                  : const Color(0x338066BC),
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: divisions,
              label: display,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}
