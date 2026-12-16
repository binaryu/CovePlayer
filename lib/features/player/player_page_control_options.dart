part of 'player_page.dart';

const _referenceSpeedPresets = <double>[
  0.25,
  0.5,
  0.75,
  1.0,
  1.25,
  1.5,
  1.75,
  2.0,
  2.5,
  3.0,
  4.0,
  6.0,
  8.0,
];

extension _PlayerControlLayerOptions on _PlayerControlLayer {
  Future<void> _showTouchSkipMenu(
    BuildContext anchorContext,
  ) => _withControlPanel(() async {
    final anchor = _playerMenuPosition(anchorContext);
    if (anchor == null) return;
    final choice = _isCupertinoAndroidPlayer(anchorContext)
        ? await _showCupertinoTouchSkipMenu(anchorContext, anchor)
        : await showCoveCupertinoGlassMenu<String>(
            context: anchorContext,
            position: anchor,
            constraints: BoxConstraints(
              minWidth: 150,
              maxWidth: 170,
              maxHeight: MediaQuery.sizeOf(anchorContext).height * .8,
            ),
            builder: (menuContext) => SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CoveCupertinoGlassMenuRow(
                    onPressed: () => Navigator.of(menuContext).pop('policies'),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '片头/片尾跳过方式',
                              style: TextStyle(color: Colors.white, fontSize: 12),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: Colors.white70,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const CoveCupertinoMenuDivider(),
                  CoveCupertinoGlassMenuRow(
                    enabled: maximum > 0 && position >= 0 && position < maximum,
                    onPressed: () => Navigator.of(menuContext).pop('introStart'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            menuContext.l10n.text('标记片头起点'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _introStartDetail(menuContext.l10n),
                            style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  CoveCupertinoGlassMenuRow(
                    enabled:
                        manualIntroEnd != null ||
                        position > 0 && position < maximum,
                    onPressed: () => Navigator.of(menuContext).pop('introEnd'),
                    onLongPress: manualIntroEnd == null
                        ? null
                        : () => Navigator.of(menuContext).pop('clearIntro'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            menuContext.l10n.text('标记片头结束'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _introEndDetail(menuContext.l10n),
                            style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (manualIntroDraftStart != null)
                    CoveCupertinoGlassMenuRow(
                      onPressed: () =>
                          Navigator.of(menuContext).pop('cancelIntroDraft'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Text(
                          menuContext.l10n.text('取消片头起点'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  CoveCupertinoGlassMenuRow(
                    enabled:
                        manualOutroStart != null ||
                        position > 0 && position < maximum,
                    onPressed: () => Navigator.of(menuContext).pop('outro'),
                    onLongPress: manualOutroStart == null
                        ? null
                        : () => Navigator.of(menuContext).pop('clearOutro'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '标记片尾',
                            style: TextStyle(color: Colors.white, fontSize: 12),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            manualOutroStart == null
                                ? '将当前时间标记为片尾开始'
                                : '标记于 ${clock(manualOutroStart!)} · 长按清除片尾标记',
                            style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (chapters.isNotEmpty) ...[
                    const CoveCupertinoMenuDivider(),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '章节',
                          style: TextStyle(color: Colors.white60, fontSize: 12),
                        ),
                      ),
                    ),
                    CoveCupertinoGlassMenuRow(
                      onPressed: () => Navigator.of(menuContext).pop('chapters'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '章节 (${chapters.length})',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
    if (!anchorContext.mounted) return;
    switch (choice) {
      case 'policies':
        await _showTouchSkipPolicies(anchorContext);
      case 'introStart':
        await onMarkIntroStart();
      case 'introEnd':
        await onMarkIntro();
      case 'cancelIntroDraft':
        await onCancelIntroDraft();
      case 'outro':
        await onMarkOutro();
      case 'clearIntro':
        await onClearIntro();
      case 'clearOutro':
        await onClearOutro();
      case 'chapters':
        await onShowChapters();
    }
  });

  Future<String?> _showCupertinoTouchSkipMenu(
    BuildContext anchorContext,
    RelativeRect anchor,
  ) {
    final text = anchorContext.l10n;
    final viewport = MediaQuery.sizeOf(anchorContext);
    final width = _playerTouchMenuWidth(anchorContext);
    final center = (anchor.left + viewport.width - anchor.right) / 2;
    final left = (center - width / 2)
        .clamp(12.0, math.max(12.0, viewport.width - width - 12))
        .toDouble();
    final menuPosition = RelativeRect.fromLTRB(
      left,
      anchor.top,
      viewport.width - left - width,
      anchor.bottom,
    );
    String policyLabel(SegmentSkipPolicy policy) => text.text(switch (policy) {
      SegmentSkipPolicy.off => '关闭',
      SegmentSkipPolicy.showButton => '显示跳过按钮',
      SegmentSkipPolicy.automatic => '自动跳过',
    });

    return _showPlayerTouchMenu<String>(
      context: anchorContext,
      position: menuPosition,
      constraints: BoxConstraints(
        minWidth: width,
        maxWidth: width,
        maxHeight: viewport.height * .76,
      ),
      builder: (menuContext) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Text(
                text.text('跳过片头/片尾'),
                style: CoveTextStyle.footnote
                    .of(menuContext, emphasized: true)
                    .copyWith(color: Colors.white70),
              ),
            ),
            CoveCupertinoGlassMenuRow(
              onPressed: () => Navigator.of(menuContext).pop('policies'),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            text.text('片头/片尾跳过方式'),
                            style: _playerTouchMenuLabel(menuContext),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${text.text('片头')} · ${policyLabel(preferences.introSkipPolicy)}\n'
                            '${text.text('片尾')} · ${policyLabel(preferences.outroSkipPolicy)}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: CoveTextStyle.footnote
                                .of(menuContext)
                                .copyWith(color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: Colors.white60,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
            const CoveCupertinoMenuDivider(inset: 16),
            _cupertinoSkipMarkerRow(
              menuContext,
              label: text.text('标记片头起点'),
              detail: _introStartDetail(text),
              enabled: maximum > 0 && position >= 0 && position < maximum,
              choice: 'introStart',
              clearChoice: null,
            ),
            _cupertinoSkipMarkerRow(
              menuContext,
              label: text.text('标记片头结束'),
              detail: _introEndDetail(text),
              enabled: manualIntroEnd != null || _positionIsMarkable,
              choice: 'introEnd',
              clearChoice: manualIntroEnd == null ? null : 'clearIntro',
            ),
            if (manualIntroDraftStart != null)
              _cupertinoSkipMarkerRow(
                menuContext,
                label: text.text('取消片头起点'),
                detail: text.text('放弃待完成的起点，保留已保存的片头标记'),
                enabled: true,
                choice: 'cancelIntroDraft',
                clearChoice: null,
              ),
            _cupertinoSkipMarkerRow(
              menuContext,
              label: text.text('标记片尾'),
              detail: manualOutroStart == null
                  ? text.text('将当前时间标记为片尾开始')
                  : '${clock(manualOutroStart!)} · ${text.text('长按清除片尾标记')}',
              enabled: manualOutroStart != null || _positionIsMarkable,
              choice: 'outro',
              clearChoice: manualOutroStart == null ? null : 'clearOutro',
            ),
            if (chapters.isNotEmpty) ...[
              const CoveCupertinoMenuDivider(inset: 16),
              CoveCupertinoGlassMenuRow(
                onPressed: () => Navigator.of(menuContext).pop('chapters'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Text(
                    '${text.text('章节')} (${chapters.length})',
                    style: _playerTouchMenuLabel(menuContext),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool get _positionIsMarkable => position > 0 && position < maximum;

  String _introStartDetail(CoveLocalizations text) {
    final draft = manualIntroDraftStart;
    if (draft != null) {
      return text.format('起点 {time} · 等待标记结束', {'time': clock(draft)});
    }
    return text.text('将当前时间设为片头起点');
  }

  String _introEndDetail(CoveLocalizations text) {
    if (manualIntroDraftStart != null) return text.text('将当前时间设为片头结束');
    final end = manualIntroEnd;
    if (end == null) return text.text('未设置起点时从 00:00 开始');
    return text.format('片头 {start}–{end} · 长按清除', {
      'start': clock(manualIntroStart ?? Duration.zero),
      'end': clock(end),
    });
  }

  Widget _cupertinoSkipMarkerRow(
    BuildContext context, {
    required String label,
    required String detail,
    required bool enabled,
    required String choice,
    required String? clearChoice,
  }) => CoveCupertinoGlassMenuRow(
    enabled: enabled,
    onPressed: () => Navigator.of(context).pop(choice),
    onLongPress: clearChoice == null
        ? null
        : () => Navigator.of(context).pop(clearChoice),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: _playerTouchMenuLabel(context),
          ),
          const SizedBox(height: 4),
          Text(
            detail,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: CoveTextStyle.footnote
                .of(context)
                .copyWith(color: Colors.white70),
          ),
        ],
      ),
    ),
  );

  Future<void> _showTouchSkipPolicies(BuildContext context) =>
      _withControlPanel(
        () => _showPlayerPanel<void>(
          context,
          builder: (panelContext) => AnimatedBuilder(
            animation: preferences,
            builder: (panelContext, _) => _PlayerOverlayPanel(
              title: panelContext.l10n.text('片头/片尾跳过方式'),
              children: [
                for (final intro in [true, false]) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        panelContext.l10n.text(intro ? '片头' : '片尾'),
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ),
                  ),
                  for (final policy in SegmentSkipPolicy.values)
                    _PlayerOverlayPanelAction(
                      label: panelContext.l10n.text(switch (policy) {
                        SegmentSkipPolicy.off => '关闭',
                        SegmentSkipPolicy.showButton => '显示跳过按钮',
                        SegmentSkipPolicy.automatic => '自动跳过',
                      }),
                      selected:
                          (intro
                              ? preferences.introSkipPolicy
                              : preferences.outroSkipPolicy) ==
                          policy,
                      onTap: () => unawaited(() async {
                        try {
                          if (intro) {
                            await preferences.setIntroSkipPolicy(policy);
                          } else {
                            await preferences.setOutroSkipPolicy(policy);
                          }
                        } on Object {
                          if (panelContext.mounted) {
                            showCoveFeedback(
                              panelContext,
                              panelContext.l10n.text('跳过方式保存失败'),
                              severity: CoveFeedbackSeverity.error,
                            );
                          }
                        }
                      }()),
                    ),
                ],
              ],
            ),
          ),
        ),
      );

  Future<void> _showTouchPlaybackMenu(
    BuildContext anchorContext, {
    bool includeMediaActions = false,
  }) => _withControlPanel(() async {
    final position = _playerMenuPosition(anchorContext);
    if (position == null) return;
    final appleTouch = _isCupertinoAndroidPlayer(anchorContext);
    final selected = await _showPlayerTouchMenu<String>(
      context: anchorContext,
      position: position,
      constraints: appleTouch
          ? BoxConstraints(
              minWidth: 170,
              maxWidth: 220,
              maxHeight: MediaQuery.sizeOf(anchorContext).height * .76,
            )
          : const BoxConstraints(minWidth: 140, maxWidth: 190),
      builder: (menuContext) {
        final contents = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (includeMediaActions)
              for (final action in [
                if (!isLocalPlayback &&
                    (supportsOtherSources || mediaSources.length > 1))
                  ('sources', CupertinoIcons.square_stack_3d_up, '版本与其他服务器资源'),
                ('skip', CupertinoIcons.forward_end, '跳过片头/片尾'),
              ])
                CoveCupertinoGlassMenuRow(
                  onPressed: () => Navigator.of(menuContext).pop(action.$1),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        Icon(action.$2, color: Colors.white, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            anchorContext.l10n.text(action.$3),
                            style: _playerTouchMenuLabel(menuContext),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            if (supportsEngineSwitch) ...[
              CoveCupertinoGlassMenuRow(
                onPressed: () => Navigator.of(menuContext).pop('engine'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.settings_outlined,
                        color: Colors.white,
                        size: appleTouch ? 20 : 16,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              anchorContext.l10n.text('播放内核'),
                              style: appleTouch
                                  ? _playerTouchMenuLabel(menuContext)
                                  : const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                    ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              '当前：${inspectorSnapshot.engine}',
                              style: appleTouch
                                  ? CoveTextStyle.footnote
                                        .of(menuContext)
                                        .copyWith(color: Colors.white70)
                                  : const TextStyle(
                                      color: Colors.white60,
                                      fontSize: 10,
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const CoveCupertinoMenuDivider(),
            ],
            CoveCupertinoGlassMenuRow(
              onPressed: () => Navigator.of(menuContext).pop('osd'),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      color: Colors.white,
                      size: appleTouch ? 20 : 16,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        anchorContext.l10n.text('OSD 信息'),
                        style: appleTouch
                            ? _playerTouchMenuLabel(menuContext)
                            : const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            CoveCupertinoGlassMenuRow(
              onPressed: () => Navigator.of(menuContext).pop('settings'),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      color: Colors.white,
                      size: appleTouch ? 20 : 16,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        anchorContext.l10n.text('播放设置'),
                        style: appleTouch
                            ? _playerTouchMenuLabel(menuContext)
                            : const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            CoveCupertinoGlassMenuRow(
              onPressed: () => Navigator.of(menuContext).pop('advanced'),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      color: Colors.white,
                      size: appleTouch ? 20 : 16,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        anchorContext.l10n.text('更多播放选项'),
                        style: appleTouch
                            ? _playerTouchMenuLabel(menuContext)
                            : const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
        return appleTouch ? SingleChildScrollView(child: contents) : contents;
      },
    );
    if (!anchorContext.mounted) return;
    switch (selected) {
      case 'sources':
        onShowOtherSources();
      case 'skip':
        await _showTouchSkipMenu(anchorContext);
      case 'engine':
        await onTogglePlaybackEngine(anchorContext);
      case 'osd':
        await onShowPlaybackInformation(anchorContext);
      case 'settings':
        await _showTouchPlaybackSettings(anchorContext);
      case 'advanced':
        await _showTouchAdvancedMenu(anchorContext);
    }
  });

  Future<void> _updateTouchPlaybackSettings(
    BuildContext context,
    PlayerUiPreferences Function(PlayerUiPreferences) update,
  ) async {
    try {
      await preferences.setPlayerUiPreferences(
        update(preferences.playerUiPreferences),
      );
    } on Object {
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('播放设置保存失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _showTouchPlaybackSettings(BuildContext context) {
    var currentBehavior = completionBehavior;
    return _withControlPanel(
      () => _showPlayerPanel<void>(
        context,
        builder: (panelContext) => StatefulBuilder(
          builder: (panelContext, updatePanel) => AnimatedBuilder(
            animation: preferences,
            builder: (panelContext, _) {
              final ui = preferences.playerUiPreferences;
              Widget toggle(
                String label,
                IconData icon,
                bool value,
                PlayerUiPreferences Function(PlayerUiPreferences) update,
              ) {
                void change() => unawaited(
                  _updateTouchPlaybackSettings(panelContext, update),
                );
                return _PlayerOverlayPanelAction(
                  icon: icon,
                  label: panelContext.l10n.text(label),
                  onTap: change,
                  trailing: _isCupertinoAndroidPlayer(panelContext)
                      ? CoveCupertinoSwitch(
                          value: value,
                          label: panelContext.l10n.text(label),
                          onChanged: (_) => change(),
                        )
                      : Switch(value: value, onChanged: (_) => change()),
                );
              }

              final chapterLabel = switch (ui.chapterDisplayMode) {
                PlayerChapterDisplayMode.full => '完整章节',
                PlayerChapterDisplayMode.markersOnly => '仅时间轴标记',
                PlayerChapterDisplayMode.hidden => '隐藏',
              };
              return _PlayerOverlayPanel(
                title: panelContext.l10n.text('播放设置'),
                children: [
                  _PlayerOverlayPanelAction(
                    icon: Icons.repeat_rounded,
                    label: panelContext.l10n.text('播放完成后'),
                    detail: _completionLabel(
                      panelContext.l10n,
                      currentBehavior,
                    ),
                    onTap: () => unawaited(
                      _showCompletionPicker(
                        panelContext,
                        currentBehavior: currentBehavior,
                        onSelected: (value) =>
                            updatePanel(() => currentBehavior = value),
                      ),
                    ),
                  ),
                  toggle(
                    '显示中央播放按钮',
                    Icons.play_circle_outline_rounded,
                    ui.showCenterPlayButton,
                    (value) => value.copyWith(
                      showCenterPlayButton: !value.showCenterPlayButton,
                    ),
                  ),
                  toggle(
                    '显示快退和快进按钮',
                    Icons.replay_rounded,
                    ui.showSeekButtons,
                    (value) =>
                        value.copyWith(showSeekButtons: !value.showSeekButtons),
                  ),
                  if (ui.showSeekButtons) ...[
                    _PlayerOverlayPanelAction(
                      icon: Icons.replay_rounded,
                      label: panelContext.l10n.text('快退秒数'),
                      detail:
                          '${ui.rewindSeconds} ${panelContext.l10n.text('秒')}',
                      onTap: () => unawaited(
                        _showTouchSeekStepPicker(panelContext, backward: true),
                      ),
                    ),
                    _PlayerOverlayPanelAction(
                      icon: Icons.forward_rounded,
                      label: panelContext.l10n.text('快进秒数'),
                      detail:
                          '${ui.forwardSeconds} ${panelContext.l10n.text('秒')}',
                      onTap: () => unawaited(
                        _showTouchSeekStepPicker(panelContext, backward: false),
                      ),
                    ),
                  ],
                  toggle(
                    '显示时间',
                    Icons.schedule_outlined,
                    ui.showClock,
                    (value) => value.copyWith(showClock: !value.showClock),
                  ),
                  toggle(
                    '显示缓冲速度',
                    Icons.network_check_outlined,
                    ui.showNetworkSpeed,
                    (value) => value.copyWith(
                      showNetworkSpeed: !value.showNetworkSpeed,
                    ),
                  ),
                  toggle(
                    '显示电量',
                    Icons.battery_std_outlined,
                    ui.showBattery,
                    (value) => value.copyWith(showBattery: !value.showBattery),
                  ),
                  toggle(
                    '忽略安全区域',
                    Icons.fullscreen_outlined,
                    ui.ignoreSafeArea,
                    (value) =>
                        value.copyWith(ignoreSafeArea: !value.ignoreSafeArea),
                  ),
                  toggle(
                    '进度缩略图',
                    Icons.image_search_outlined,
                    ui.showSeekThumbnail,
                    (value) => value.copyWith(
                      showSeekThumbnail: !value.showSeekThumbnail,
                    ),
                  ),
                  _PlayerOverlayPanelAction(
                    icon: Icons.bookmarks_outlined,
                    label: panelContext.l10n.text('章节显示'),
                    detail: panelContext.l10n.text(chapterLabel),
                    onTap: () =>
                        unawaited(_showTouchChapterDisplayPicker(panelContext)),
                  ),
                  _PlayerOverlayPanelAction(
                    icon: Icons.restart_alt_rounded,
                    label: panelContext.l10n.text('重置播放界面显示'),
                    detail: panelContext.l10n.text('仅恢复本页的显示开关与章节显示'),
                    onTap: () => unawaited(
                      _updateTouchPlaybackSettings(panelContext, (value) {
                        const defaults = PlayerUiPreferences();
                        return value.copyWith(
                          showCenterPlayButton: defaults.showCenterPlayButton,
                          showSeekButtons: defaults.showSeekButtons,
                          showClock: defaults.showClock,
                          showNetworkSpeed: defaults.showNetworkSpeed,
                          showBattery: defaults.showBattery,
                          ignoreSafeArea: defaults.ignoreSafeArea,
                          showSeekThumbnail: defaults.showSeekThumbnail,
                          chapterDisplayMode: defaults.chapterDisplayMode,
                        );
                      }),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _showTouchChapterDisplayPicker(BuildContext context) =>
      _withControlPanel(
        () => _showPlayerPanel<void>(
          context,
          builder: (panelContext) => AnimatedBuilder(
            animation: preferences,
            builder: (panelContext, _) => _PlayerOverlayPanel(
              title: panelContext.l10n.text('章节显示'),
              children: [
                for (final mode in PlayerChapterDisplayMode.values)
                  _PlayerOverlayPanelAction(
                    label: panelContext.l10n.text(switch (mode) {
                      PlayerChapterDisplayMode.full => '完整章节',
                      PlayerChapterDisplayMode.markersOnly => '仅时间轴标记',
                      PlayerChapterDisplayMode.hidden => '隐藏',
                    }),
                    selected:
                        preferences.playerUiPreferences.chapterDisplayMode ==
                        mode,
                    onTap: () => unawaited(
                      _updateTouchPlaybackSettings(
                        panelContext,
                        (value) => value.copyWith(chapterDisplayMode: mode),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );

  Future<void> _showTouchSeekStepPicker(
    BuildContext context, {
    required bool backward,
  }) async {
    final seconds = await showSeekStepPicker(
      context,
      title: context.l10n.text(backward ? '快退秒数' : '快进秒数'),
      value: backward
          ? preferences.playerUiPreferences.rewindSeconds
          : preferences.playerUiPreferences.forwardSeconds,
    );
    if (seconds == null || !context.mounted) return;
    await _updateTouchPlaybackSettings(
      context,
      (value) => backward
          ? value.copyWith(rewindSeconds: seconds)
          : value.copyWith(forwardSeconds: seconds),
    );
  }

  Future<void> _showTouchAdvancedMenu(BuildContext context) async {
    final appleTouch = _isCupertinoAndroidPlayer(context);
    final actions = _moreActions(
      context,
      supportsAnime4k: supportsAnime4k,
      anime4kPlan: anime4kPlan,
      onApplyAnime4kPlan: onApplyAnime4kPlan,
      onRuntimeAnime4kFailure: onRuntimeAnime4kFailure,
      includeEpisodeNavigation: true,
      includeAudio: false,
      includeSpeed: false,
      includeResizeMode: false,
      includeControlsLock: false,
      includeFrameExport: supportsFrameExport,
      includeOrientationLock: true,
      supportsCast: supportsCast,
      onCast: onCast,
    );
    final selected = await _showPlayerTouchMenu<CoveMenuAction>(
      context: context,
      position:
          _playerMenuPosition(context) ??
          RelativeRect.fromLTRB(
            MediaQuery.sizeOf(context).width - 200,
            64,
            12,
            0,
          ),
      constraints: BoxConstraints(
        minWidth: 180,
        maxWidth: 260,
        maxHeight: MediaQuery.sizeOf(context).height * .75,
      ),
      builder: (menuContext) {
        final contents = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final action in actions)
              CoveCupertinoGlassMenuRow(
                enabled: action.onPressed != null,
                onPressed: action.onPressed == null
                    ? null
                    : () => Navigator.of(menuContext).pop(action),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      if (action.icon != null) ...[
                        Icon(
                          action.icon,
                          color: appleTouch ? Colors.white : Colors.white70,
                          size: appleTouch ? 20 : 18,
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Text(
                          action.label,
                          style: appleTouch
                              ? _playerTouchMenuLabel(menuContext)
                              : const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
        return appleTouch ? SingleChildScrollView(child: contents) : contents;
      },
    );
    if (context.mounted) selected?.onPressed?.call();
  }

  Future<void> _showTouchSpeedMenu(BuildContext anchorContext) =>
      CoveCupertinoLayout.usesAndroidPhoneLayout(anchorContext) &&
          _isCupertinoAndroidPlayer(anchorContext)
      ? _showSpeedPicker(anchorContext, presets: _referenceSpeedPresets)
      : _withControlPanel(() async {
        final position = _playerMenuPosition(anchorContext);
        if (position == null) return;
        final appleTouch = _isCupertinoAndroidPlayer(anchorContext);
        final selected = await _showPlayerTouchMenu<String>(
          context: anchorContext,
          position: position,
          constraints: BoxConstraints(
            minWidth: 156,
            maxWidth: 200,
            maxHeight: MediaQuery.sizeOf(anchorContext).height * .68,
          ),
          builder: (menuContext) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final value in _referenceSpeedPresets)
                  CoveCupertinoGlassMenuRow(
                    onPressed: () =>
                        Navigator.of(menuContext).pop(value.toString()),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _speedLabel(value),
                              style: appleTouch
                                  ? _playerTouchMenuLabel(menuContext)
                                  : TextStyle(
                                      color: value == speed
                                          ? const Color(0xFF53A4FF)
                                          : Colors.white,
                                    ),
                            ),
                          ),
                          if (value == speed)
                            const Icon(
                              Icons.check_rounded,
                              color: Color(0xFF53A4FF),
                              size: 20,
                            ),
                        ],
                      ),
                    ),
                  ),
                const CoveCupertinoMenuDivider(),
                CoveCupertinoGlassMenuRow(
                  onPressed: () => Navigator.of(menuContext).pop('precise'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        anchorContext.l10n.text('精确输入'),
                        style: appleTouch
                            ? _playerTouchMenuLabel(menuContext)
                            : const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        if (selected == null || !anchorContext.mounted) return;
        if (selected == 'precise') {
          await _showPlayerPanel<void>(
            anchorContext,
            builder: (context) =>
                _PreciseSpeedEditor(initialSpeed: speed, onSaved: onSetSpeed),
          );
        } else {
          onSetSpeed(double.parse(selected));
        }
      });

  Future<void> _showSpeedPicker(
    BuildContext context, {
    List<double> presets = playerSpeedPresets,
  }) => _withControlPanel(
    () => _showPlayerPanel<void>(
      context,
      builder: (sheetContext) => _PlayerOverlayPanel(
        title: sheetContext.l10n.text('播放速度'),
        children: [
          for (final value in presets)
            _PlayerOverlayPanelAction(
              label: _speedLabel(value),
              selected: value == speed,
              onTap: () {
                onSetSpeed(value);
                _popPlayerPanel(sheetContext);
              },
            ),
          _PlayerOverlayPanelAction(
            icon: Icons.tune_rounded,
            label: sheetContext.l10n.text('精确输入'),
            detail: _speedLabel(speed),
            onTap: () {
              final nested =
                  _PlayerPanelNavigatorScope.maybeOf(sheetContext) != null;
              if (!nested) _popPlayerPanel(sheetContext);
              unawaited(
                _withControlPanel(
                  () => _showPlayerPanel<void>(
                    nested ? sheetContext : context,
                    builder: (context) => _PreciseSpeedEditor(
                      initialSpeed: speed,
                      onSaved: onSetSpeed,
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    ),
  );

  Future<void> _showResizeModePicker(BuildContext context) {
    final text = context.l10n;
    return _withControlPanel(
      () => _showPlayerPanel<void>(
        context,
        builder: (context) => _PlayerOverlayPanel(
          title: text.text('画面比例'),
          children: [
            for (final mode in const ['fit', 'fill', 'stretch', 'original'])
              _PlayerOverlayPanelAction(
                label: switch (mode) {
                  'fill' => text.text('填充'),
                  'original' => text.text('原始比例'),
                  'stretch' => text.text('拉伸'),
                  _ => text.text('适应'),
                },
                selected: mode == resizeMode,
                onTap: () {
                  unawaited(onSetResizeMode(mode).then((_) {}));
                  _popPlayerPanel(context);
                },
              ),
            if (supportsDynamicBlackBarCrop &&
                onToggleDynamicBlackBarCrop != null)
              _PlayerOverlayPanelAction(
                label: text.text('动态去黑边（兼容硬解）'),
                detail: text.text(
                  dynamicBlackBarCropEnabled
                      ? '已启用，自动裁切上下或左右黑边'
                      : '自动检测并裁切黑边',
                ),
                selected: dynamicBlackBarCropEnabled,
                onTap: () {
                  unawaited(onToggleDynamicBlackBarCrop!());
                  _popPlayerPanel(context);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _showTouchAspectOverlay(BuildContext context) async {
    if (MediaQuery.orientationOf(context) != Orientation.landscape) {
      return _showResizeModePicker(context);
    }
    double zoomForSlider(double progress) =>
        progress <= 1 / 3 ? .5 + progress * 1.5 : 1 + (progress - 1 / 3) * 3;

    var selectedMode = resizeMode;
    var selectedZoom = videoZoom;
    final accent = _isCupertinoAndroidPlayer(context)
        ? _playerDarkColorScheme(context).primary
        : const Color(0xFF2995F5);
    await _withControlPanel(
      () => showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: context.l10n.text('关闭'),
        barrierColor: Colors.transparent,
        transitionDuration: const Duration(milliseconds: 160),
        pageBuilder: (overlayContext, _, _) => Stack(
          children: [
            const Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.transparent, Color(0xB9000000)],
                      stops: [.35, 1],
                    ),
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 20),
                child: SizedBox(
                  width: (MediaQuery.sizeOf(overlayContext).width * .36).clamp(
                    220.0,
                    480.0,
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: StatefulBuilder(
                      builder: (overlayContext, update) => Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              for (final mode in const [
                                'fit',
                                'fill',
                                'stretch',
                              ])
                                TextButton(
                                  onPressed: () async {
                                    final applied = await onSetResizeMode(mode);
                                    if (!overlayContext.mounted || !applied) {
                                      return;
                                    }
                                    update(() {
                                      selectedMode = mode;
                                      selectedZoom = 1;
                                    });
                                  },
                                  style: TextButton.styleFrom(
                                    foregroundColor: selectedMode == mode
                                        ? accent
                                        : Colors.white,
                                  ),
                                  child: Text(switch (mode) {
                                    'fill' => overlayContext.l10n.text('填充'),
                                    'stretch' => overlayContext.l10n.text('拉伸'),
                                    _ => overlayContext.l10n.text('适应'),
                                  }),
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Text(
                                overlayContext.l10n.text('画面比例'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '${selectedZoom.toStringAsFixed(2)}x',
                                style: TextStyle(color: accent),
                              ),
                              TextButton(
                                onPressed: () async {
                                  final applied = await onSetResizeMode('fit');
                                  if (!overlayContext.mounted || !applied) {
                                    return;
                                  }
                                  update(() {
                                    selectedMode = 'fit';
                                    selectedZoom = 1;
                                  });
                                },
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.white,
                                ),
                                child: Text(overlayContext.l10n.text('重置为默认')),
                              ),
                            ],
                          ),
                          SliderTheme(
                            data: SliderTheme.of(overlayContext).copyWith(
                              trackHeight: 12,
                              activeTrackColor: accent,
                              inactiveTrackColor: Colors.white38,
                              thumbColor: accent,
                              thumbShape: const _PlayerAspectSliderThumb(),
                              overlayShape: SliderComponentShape.noOverlay,
                            ),
                            child: Slider(
                              value: selectedZoom <= 1
                                  ? (selectedZoom - .5) / 1.5
                                  : 1 / 3 + (selectedZoom - 1) / 3,
                              min: 0,
                              max: 1,
                              onChanged: (value) {
                                final zoom =
                                    (zoomForSlider(value) * 100).round() / 100;
                                onPreviewVideoZoom(zoom);
                                update(() => selectedZoom = zoom);
                              },
                              onChangeEnd: (value) => onSetVideoZoom(
                                (zoomForSlider(value) * 100).round() / 100,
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
          ],
        ),
      ),
    );
  }

  Future<void> _showMediaSourcePicker(BuildContext context) =>
      _withControlPanel(
        () => _showPlayerPanel<void>(
          context,
          builder: (sheetContext) => _PlayerOverlayPanel(
            title: context.l10n.text('媒体源'),
            subtitle: context.l10n.text('只显示本次协商返回的版本'),
            children: [
              for (final source in mediaSources)
                KeyedSubtree(
                  key: ValueKey('player-media-source-${source.id}'),
                  child: _PlayerOverlayPanelAction(
                    icon: source.id == selectedMediaSourceId
                        ? Icons.check_circle_outline
                        : Icons.video_library_outlined,
                    label: source.label,
                    detail: source.description,
                    selected: source.id == selectedMediaSourceId,
                    onTap: () {
                      _popPlayerPanel(sheetContext);
                      onSelectMediaSource(source);
                    },
                  ),
                ),
            ],
          ),
        ),
      );

  Future<void> _showTouchMediaSources(
    BuildContext context,
  ) => _withControlPanel(
    () => showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x66000000),
      pageBuilder: (dialogContext, _, _) {
        final viewport = MediaQuery.sizeOf(dialogContext);
        final appleTouch = _isCupertinoAndroidPlayer(context);
        final textScaler = MediaQuery.textScalerOf(dialogContext);
        final textScale = textScaler.scale(CoveTextStyle.caption1.size) /
            CoveTextStyle.caption1.size;
        final cardWidth = (viewport.width * .205 +
                (appleTouch ? math.max(0.0, textScale - 1) * 40 : 0))
            .clamp(130.0, appleTouch ? 250.0 : 210.0);
        final cardHeight = appleTouch
            ? math.max(
                116.0,
                50 +
                    textScaler.scale(CoveTextStyle.caption1.size) *
                        CoveTextStyle.caption1.leading /
                        CoveTextStyle.caption1.size +
                    3 *
                        textScaler.scale(CoveTextStyle.caption2.size) *
                        CoveTextStyle.caption2.leading /
                        CoveTextStyle.caption2.size,
              )
            : 116.0;
        final titleStyle = appleTouch
            ? CoveTextStyle.caption1.of(context, emphasized: true).copyWith(
                color: Colors.white,
              )
            : const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              );
        final metadataStyle = appleTouch
            ? CoveTextStyle.caption2.of(context).copyWith(color: Colors.white70)
            : const TextStyle(color: Colors.white70, fontSize: 10);
        return Align(
          alignment: Alignment.bottomCenter,
          child: Material(
            color: Colors.transparent,
            child: SafeArea(
              top: false,
              child: SizedBox(
                height: cardHeight,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(
                    horizontal: (viewport.width * .055).clamp(12.0, 48.0),
                    vertical: 8,
                  ),
                  itemCount: mediaSources.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (cardContext, index) {
                    final source = mediaSources[index];
                    final selected = source.id == selectedMediaSourceId;
                    return SizedBox(
                      width: cardWidth,
                      child: Material(
                        color: const Color(0xFF151517),
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () {
                            Navigator.of(dialogContext).pop();
                            if (!selected) onSelectMediaSource(source);
                          },
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: selected
                                    ? Colors.white
                                    : Colors.transparent,
                                width: 1.5,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  source.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: titleStyle,
                                ),
                                const Spacer(),
                                Text(
                                  source.description ??
                                      source.container?.toUpperCase() ??
                                      '',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: metadataStyle,
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.graphic_eq_rounded,
                                      size: 11,
                                      color: Colors.white60,
                                    ),
                                    Text(
                                      ' ${source.audioTracks.length}',
                                      style: metadataStyle,
                                    ),
                                    const SizedBox(width: 8),
                                    const Icon(
                                      Icons.closed_caption_outlined,
                                      size: 11,
                                      color: Colors.white60,
                                    ),
                                    Text(
                                      ' ${source.subtitleTracks.length}',
                                      style: metadataStyle,
                                    ),
                                    const Spacer(),
                                    if (source.bitrate != null)
                                      Flexible(
                                        child: Text(
                                          '${(source.bitrate! / 1000000).toStringAsFixed(1)} Mbps',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: metadataStyle,
                                        ),
                                      ),
                                  ],
                                ),
                                if (source.sizeBytes != null)
                                  Text(
                                    '${(source.sizeBytes! / 1073741824).toStringAsFixed(1)} GB',
                                    maxLines: appleTouch ? 1 : null,
                                    overflow: appleTouch
                                        ? TextOverflow.ellipsis
                                        : null,
                                    style: metadataStyle.copyWith(
                                      color: Colors.white60,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    ),
  );

  Future<void> _showBitratePicker(BuildContext context) => _withControlPanel(
    () => _showPlayerPanel<void>(
      context,
      builder: (sheetContext) {
        final choices = <({int? value, String label})>[
          (value: null, label: context.l10n.text('自动')),
          (value: 2, label: '2 Mbps'),
          (value: 5, label: '5 Mbps'),
          (value: 10, label: '10 Mbps'),
          (value: 20, label: '20 Mbps'),
          (value: 40, label: '40 Mbps'),
          (value: 80, label: '80 Mbps'),
          (value: 120, label: '120 Mbps'),
        ];
        return _PlayerOverlayPanel(
          title: context.l10n.text('码率上限'),
          subtitle: context.l10n.text('可在播放设置中启用画质记忆'),
          children: [
            for (final choice in choices)
              KeyedSubtree(
                key: ValueKey(
                  'player-bitrate-choice-${choice.value ?? 'auto'}',
                ),
                child: _PlayerOverlayPanelAction(
                  icon: Icons.speed_outlined,
                  label: choice.label,
                  selected: choice.value == sessionMaxStreamingBitrateMbps,
                  onTap: () {
                    _popPlayerPanel(sheetContext);
                    onSelectBitrate(choice.value);
                  },
                ),
              ),
          ],
        );
      },
    ),
  );

  Future<void> _showSubtitleModePicker(
    BuildContext context,
  ) => _withControlPanel(
    () => _showPlayerPanel<void>(
      context,
      builder: (sheetContext) => _PlayerOverlayPanel(
        title: context.l10n.text('字幕烧录'),
        subtitle: context.l10n.text('切换会重新协商媒体流'),
        children: [
          for (final mode in PlaybackSubtitleMode.values)
            _PlayerOverlayPanelAction(
              icon: switch (mode) {
                PlaybackSubtitleMode.automatic => Icons.auto_awesome_outlined,
                PlaybackSubtitleMode.external => Icons.subtitles_outlined,
                PlaybackSubtitleMode.burn =>
                  Icons.local_fire_department_outlined,
              },
              label: switch (mode) {
                PlaybackSubtitleMode.automatic => context.l10n.text('自动'),
                PlaybackSubtitleMode.external => context.l10n.text('外挂字幕'),
                PlaybackSubtitleMode.burn => context.l10n.text('烧录到视频'),
              },
              detail: switch (mode) {
                PlaybackSubtitleMode.automatic => context.l10n.text(
                  '由服务器和内核协商',
                ),
                PlaybackSubtitleMode.external => context.l10n.text(
                  '字幕作为独立轨道传递',
                ),
                PlaybackSubtitleMode.burn => context.l10n.text('需要服务器提供转码目标'),
              },
              selected: mode == subtitleMode,
              onTap: () {
                _popPlayerPanel(sheetContext);
                onSelectSubtitleMode(mode);
              },
            ),
        ],
      ),
    ),
  );

  Future<void> _showRuntimeAnime4kPicker(BuildContext context) =>
      _withControlPanel(
        () => _showPlayerPanel<void>(
          context,
          builder: (panelContext) {
            final localizations = panelContext.l10n;
            final modeName = anime4kPlan?.effectiveMode.name ?? '未知';
            return _PlayerOverlayPanel(
              title: localizations.text('Anime4K 会话预设'),
              subtitle: localizations.format(
                '当前有效：{mode}；仅修改当前 MPV 会话，不切换视频渲染后端',
                {'mode': modeName},
              ),
              children: [
                for (final mode in Anime4kMode.values)
                  _PlayerOverlayPanelAction(
                    label: _anime4kModeLabel(panelContext, mode),
                    selected: anime4kPlan?.effectiveMode == mode,
                    detail: anime4kPlan?.fallbackReason?.name,
                    onTap: onApplyAnime4kPlan == null
                        ? null
                        : () async {
                            try {
                              await onApplyAnime4kPlan!(
                                Anime4kPolicy.resolve(mode),
                              );
                              if (panelContext.mounted) {
                                _popPlayerPanel(panelContext);
                              }
                            } on Object {
                              if (context.mounted) {
                                onRuntimeAnime4kFailure?.call();
                              }
                            }
                          },
                  ),
              ],
            );
          },
        ),
      );

  String _anime4kModeLabel(BuildContext context, Anime4kMode mode) =>
      switch (mode) {
        Anime4kMode.off => context.l10n.text('关闭'),
        Anime4kMode.adaptiveSharpen => context.l10n.text('自适应锐化'),
        Anime4kMode.fast => context.l10n.text('快速（高光钳制）'),
        Anime4kMode.balanced => context.l10n.text('均衡'),
        Anime4kMode.highQuality => context.l10n.text('高质量'),
        Anime4kMode.modeA => context.l10n.text('Anime4K 模式 A（标准）'),
        Anime4kMode.modeAHq => context.l10n.text('Anime4K 模式 A+A（高画质）'),
        Anime4kMode.modeB => context.l10n.text('Anime4K 模式 B（柔化）'),
        Anime4kMode.modeBHq => context.l10n.text('Anime4K 模式 B+B（高画质柔化）'),
        Anime4kMode.modeCHq => context.l10n.text('Anime4K 模式 C+A（原盘超分）'),
      };

  List<CoveMenuAction> _moreActions(
    BuildContext context, {
    bool supportsAnime4k = false,
    Anime4kPlan? anime4kPlan,
    Future<void> Function(Anime4kPlan)? onApplyAnime4kPlan,
    VoidCallback? onRuntimeAnime4kFailure,
    required bool includeEpisodeNavigation,
    required bool includeAudio,
    required bool includeSpeed,
    required bool includeResizeMode,
    required bool includeControlsLock,
    required bool includeFrameExport,
    required bool includeOrientationLock,
    required bool supportsCast,
    required Future<void> Function() onCast,
  }) {
    final text = context.l10n;
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final selectedSource = mediaSources
        .where((source) => source.id == selectedMediaSourceId)
        .map((source) => source.label)
        .firstOrNull;
    final subtitleModeLabel = switch (subtitleMode) {
      PlaybackSubtitleMode.automatic => text.text('自动'),
      PlaybackSubtitleMode.external => text.text('外挂字幕'),
      PlaybackSubtitleMode.burn => text.text('烧录到视频'),
    };
    final resizeModeLabel = switch (resizeMode) {
      'fill' => text.text('填充'),
      'stretch' => text.text('拉伸'),
      'original' => text.text('原始比例'),
      _ => text.text('适应'),
    };
    return [
      if (supportsAnime4k)
        CoveMenuAction(
          label:
              '${text.text('Anime4K 会话预设')}: ${_anime4kModeLabel(context, anime4kPlan?.effectiveMode ?? Anime4kMode.off)}',
          icon: Icons.auto_fix_high_outlined,
          selected: anime4kPlan?.isEnabled == true,
          separatorBefore: true,
          onPressed: onApplyAnime4kPlan == null
              ? null
              : () => unawaited(_showRuntimeAnime4kPicker(context)),
        ),
      if (includeEpisodeNavigation && hasPrevious)
        CoveMenuAction(
          label: text.text('上一集'),
          icon: Icons.skip_previous_rounded,
          onPressed: () => unawaited(onPrevious()),
        ),
      if (includeEpisodeNavigation && hasNext)
        CoveMenuAction(
          label: text.text('下一集'),
          icon: Icons.skip_next_rounded,
          onPressed: () => unawaited(onNext()),
        ),
      if (includeAudio && audioTracks.isNotEmpty)
        CoveMenuAction(
          label: text.text('音轨'),
          icon: Icons.audiotrack_rounded,
          onPressed: () => _showTrackPicker(
            context,
            icon: Icons.audiotrack_rounded,
            title: text.text('音轨'),
            currentTracks: currentAudioTracks,
            allowNone: false,
            onSelect: onSelectAudio,
          ),
        ),
      if (!isLocalPlayback && mediaSources.length > 1)
        CoveMenuAction(
          label: selectedSource == null
              ? text.text('媒体源')
              : '${text.text('媒体源')}: $selectedSource',
          icon: Icons.video_library_outlined,
          onPressed: () => unawaited(_showMediaSourcePicker(context)),
        ),
      if (supportsOtherSources)
        CoveMenuAction(
          label: text.text('其他服务器版本'),
          icon: Icons.video_library_outlined,
          onPressed: onShowOtherSources,
        ),
      if (onShowPlaybackRoutes != null)
        CoveMenuAction(
          label: text.text('播放线路'),
          icon: Icons.alt_route_rounded,
          onPressed: onShowPlaybackRoutes,
        ),
      if (!isLocalPlayback)
        CoveMenuAction(
          label:
              '${text.text('码率上限')}: ${sessionMaxStreamingBitrateMbps == null ? text.text('自动') : '$sessionMaxStreamingBitrateMbps Mbps'}',
          icon: Icons.speed_outlined,
          onPressed: () => unawaited(_showBitratePicker(context)),
        ),
      if (supportsSubtitleBurn)
        CoveMenuAction(
          label: '${text.text('字幕烧录')}: $subtitleModeLabel',
          icon: Icons.local_fire_department_outlined,
          onPressed: () => unawaited(_showSubtitleModePicker(context)),
        ),
      if (includeSpeed)
        CoveMenuAction(
          label: '${text.text('播放速度')}: ${_speedLabel(speed)}',
          icon: Icons.speed_rounded,
          onPressed: () => unawaited(_showSpeedPicker(context)),
        ),
      if (includeResizeMode)
        CoveMenuAction(
          label: '${text.text('画面比例')}: $resizeModeLabel',
          icon: Icons.aspect_ratio_rounded,
          onPressed: () => unawaited(_showResizeModePicker(context)),
        ),
      if (supportsDynamicBlackBarCrop && onToggleDynamicBlackBarCrop != null)
        CoveMenuAction(
          label: text.text('动态去黑边'),
          icon: Icons.crop_rounded,
          selected: dynamicBlackBarCropEnabled,
          onPressed: () => unawaited(onToggleDynamicBlackBarCrop!()),
        ),
      if (supportsFrameStep) ...[
        CoveMenuAction(
          label: text.text('后退一帧'),
          icon: Icons.keyboard_double_arrow_left_rounded,
          onPressed: () => unawaited(onFrameStepBackward()),
        ),
        CoveMenuAction(
          label: text.text('前进一帧'),
          icon: Icons.keyboard_double_arrow_right_rounded,
          onPressed: () => unawaited(onFrameStepForward()),
        ),
      ],
      if (chapters.isNotEmpty)
        CoveMenuAction(
          label: text.format('{count} 个章节', {'count': chapters.length}),
          icon: Icons.format_list_numbered_rounded,
          onPressed: () => unawaited(onShowChapters()),
        ),
      if (hasTimeline)
        CoveMenuAction(
          label: text.text('时间轴'),
          icon: Icons.manage_search_outlined,
          onPressed: () => unawaited(onShowTimeline()),
        ),
      CoveMenuAction(
        label: '${text.text('播放完成后')}: ${_completionLabel(text)}',
        icon: switch (completionBehavior) {
          _CompletionBehavior.stop => Icons.stop_circle_outlined,
          _CompletionBehavior.next => Icons.skip_next_rounded,
          _CompletionBehavior.repeatOne => Icons.repeat_one_rounded,
          _CompletionBehavior.repeatAll => Icons.repeat_rounded,
        },
        onPressed: () => unawaited(_showCompletionPicker(context)),
      ),
      if (includeControlsLock)
        CoveMenuAction(
          label: text.text('锁定触控'),
          icon: controlsLocked ? Icons.lock_rounded : Icons.lock_open_rounded,
          selected: controlsLocked,
          separatorBefore: true,
          onPressed: onToggleControlsLock,
        ),
      if (supportsCast)
        CoveMenuAction(
          label: text.text('投屏'),
          icon: Icons.cast_rounded,
          separatorBefore: true,
          onPressed: () => unawaited(onCast()),
        ),
      if (supportsPip)
        CoveMenuAction(
          label: text.text('画中画'),
          icon: Icons.picture_in_picture_alt_outlined,
          selected: desktopPictureInPicture,
          onPressed: onPip,
        ),
      if (supportsDetachedWindow)
        CoveMenuAction(
          label: text.text(detachedWindow ? '返回主窗口' : '独立播放窗口'),
          icon: detachedWindow
              ? Icons.call_merge_rounded
              : Icons.open_in_new_rounded,
          selected: detachedWindow,
          onPressed: onToggleDetachedWindow,
        ),
      if (isWindowsDesktop && onToggleDimSecondaryDisplays != null)
        CoveMenuAction(
          label: text.text('全屏时遮黑副屏'),
          icon: Icons.contrast_rounded,
          selected: dimSecondaryDisplays,
          onPressed: () => unawaited(onToggleDimSecondaryDisplays!()),
        ),
      if (supportsOrientationLock)
        CoveMenuAction(
          label: text.text(isLandscape ? '切换竖屏' : '切换横屏'),
          icon: isLandscape
              ? Icons.stay_current_portrait_outlined
              : Icons.stay_current_landscape_outlined,
          onPressed: () => onOrientationAction(
            isLandscape
                ? PlayerScreenOrientation.portrait
                : PlayerScreenOrientation.landscape,
          ),
        ),
      if (includeOrientationLock && supportsOrientationLock)
        CoveMenuAction(
          label: text.text('锁定横屏'),
          icon: orientationLocked
              ? Icons.screen_lock_rotation
              : Icons.screen_rotation_outlined,
          selected: orientationLocked,
          onPressed: () => onOrientationAction(null),
        ),
      if (supportsEngineSwitch)
        CoveMenuAction(
          label: engineLabel.isEmpty
              ? text.text('播放内核')
              : '${text.text('播放内核')}: $engineLabel',
          icon: Icons.swap_horiz_rounded,
          separatorBefore: true,
          onPressed: () => unawaited(
            _withControlPanel(() => onTogglePlaybackEngine(context)),
          ),
        ),
      CoveMenuAction(
        label: text.text('播放信息'),
        icon: Icons.memory_outlined,
        separatorBefore: !supportsEngineSwitch,
        selected: playbackStatisticsVisible,
        onPressed: onTogglePlaybackStatistics,
      ),
      if (includeFrameExport && supportsFrameExport)
        CoveMenuAction(
          label: text.text('导出当前帧'),
          icon: Icons.photo_camera_outlined,
          onPressed: () => unawaited(onExportFrame()),
        ),
      if (supportsExternalMpv)
        CoveMenuAction(
          label: text.text('在 mpv 中继续播放'),
          icon: Icons.open_in_new_rounded,
          onPressed: () => unawaited(onContinueInExternalMpv()),
        ),
      CoveMenuAction(
        label: text.text('睡眠定时'),
        icon: Icons.timer_outlined,
        onPressed: () => unawaited(onShowSleepTimer()),
      ),
      CoveMenuAction(
        label: text.text('快捷键'),
        icon: Icons.keyboard_outlined,
        onPressed: () => unawaited(onShowShortcuts()),
      ),
    ];
  }
}

class _PlayerAspectSliderThumb extends SliderComponentShape {
  const _PlayerAspectSliderThumb();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(4, 32);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final bar = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: 4, height: 32),
      const Radius.circular(2),
    );
    context.canvas.drawRRect(
      bar,
      Paint()..color = sliderTheme.thumbColor ?? const Color(0xFF2995F5),
    );
  }
}
