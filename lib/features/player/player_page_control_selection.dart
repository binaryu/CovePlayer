part of 'player_page.dart';

extension _PlayerControlLayerSelection on _PlayerControlLayer {
  String _completionLabel(
    CoveLocalizations text, [
    _CompletionBehavior? current,
  ]) => switch (current ?? completionBehavior) {
    _CompletionBehavior.stop => text.text('停止播放'),
    _CompletionBehavior.next => text.text('播放下一集'),
    _CompletionBehavior.repeatOne => text.text('单集循环'),
    _CompletionBehavior.repeatAll => text.text('列表循环'),
  };

  Future<void> _showCompletionPicker(
    BuildContext context, {
    _CompletionBehavior? currentBehavior,
    ValueChanged<_CompletionBehavior>? onSelected,
  }) {
    final text = context.l10n;
    return _withControlPanel(
      () => _showPlayerPanel<void>(
        context,
        builder: (context) => _PlayerOverlayPanel(
          title: text.text('播放完成后'),
          children: [
            for (final behavior in _CompletionBehavior.values)
              _PlayerOverlayPanelAction(
                label: switch (behavior) {
                  _CompletionBehavior.stop => text.text('停止播放'),
                  _CompletionBehavior.next => text.text('播放下一集'),
                  _CompletionBehavior.repeatOne => text.text('单集循环'),
                  _CompletionBehavior.repeatAll => text.text('列表循环'),
                },
                selected: behavior == (currentBehavior ?? completionBehavior),
                autofocus:
                    behavior == (currentBehavior ?? completionBehavior) &&
                    DeviceLayout.isTv(context),
                onTap: () {
                  onSetCompletionBehavior(behavior);
                  onSelected?.call(behavior);
                  _popPlayerPanel(context);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _showCurrentItem(BuildContext context) async {
    if (currentProgramItem() == null) return;
    await _withControlPanel(
      () => _showPlayerPanel<void>(
        context,
        builder: (panelContext) => AnimatedBuilder(
          animation: trackRevision,
          builder: (panelContext, _) => _buildCurrentItemPanel(panelContext),
        ),
      ),
    );
  }

  Widget _buildCurrentItemPanel(BuildContext context) {
    final item = currentProgramItem();
    final appleTouch = _isCupertinoAndroidPlayer(context);
    if (item == null) {
      return _PlayerOverlayPanel(
        title: context.l10n.text('节目详情'),
        children: [
          Padding(
            padding: const EdgeInsets.all(18),
            child: Text(
              context.l10n.text('暂无节目资料'),
              style: appleTouch
                  ? CoveTextStyle.footnote.of(context).copyWith(
                      color: Colors.white54,
                    )
                  : const TextStyle(color: Colors.white54),
            ),
          ),
        ],
      );
    }
    final source = currentMediaSources()
        .where((candidate) => candidate.id == currentSelectedMediaSourceId())
        .firstOrNull;
    final fields = <MapEntry<String, String>>[
      MapEntry(
        context.l10n.text('媒体类型'),
        context.l10n.text(switch (item.type) {
          'Video' => '视频',
          'Movie' => '电影',
          'Episode' => '剧集',
          'Audio' => '音频',
          _ => item.type,
        }),
      ),
      if (item.runtimeTicks != null && item.runtimeTicks! > 0)
        MapEntry(
          context.l10n.text('时长'),
          clock(Duration(microseconds: item.runtimeTicks! ~/ 10)),
        ),
      if (item.year != null) MapEntry(context.l10n.text('年份'), '${item.year}'),
      if (item.genres.isNotEmpty)
        MapEntry(context.l10n.text('类型'), item.genres.join(' · ')),
      if (source != null) ...[
        MapEntry(context.l10n.text('媒体版本'), source.label),
        if (source.container?.isNotEmpty == true)
          MapEntry(context.l10n.text('封装格式'), source.container!),
        if (source.width != null &&
            source.height != null &&
            source.width! > 0 &&
            source.height! > 0)
          MapEntry(
            context.l10n.text('分辨率'),
            '${source.width} × ${source.height}',
          ),
        if (source.videoCodec?.isNotEmpty == true)
          MapEntry(context.l10n.text('视频编码'), source.videoCodec!),
        if (source.bitrate != null && source.bitrate! > 0)
          MapEntry(
            context.l10n.text('码率'),
            '${(source.bitrate! / 1000000).toStringAsFixed(1)} Mbps',
          ),
      ],
    ];
    return _PlayerOverlayPanel(
      title: item.title,
      subtitle: item.seriesName?.trim().isNotEmpty == true
          ? item.seriesName
          : null,
      children: [
        if (fields.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
            child: Column(
              children: [
                for (final field in fields)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 100,
                          child: Text(
                            field.key,
                            style: appleTouch
                                ? CoveTextStyle.subheadline.of(context).copyWith(
                                    color: Colors.white60,
                                  )
                                : const TextStyle(color: Colors.white60),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            field.value,
                            style: appleTouch
                                ? CoveTextStyle.subheadline.of(context).copyWith(
                                    color: Colors.white,
                                  )
                                : const TextStyle(color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        if (item.overview?.trim().isNotEmpty == true)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
            child: Text(
              item.overview!,
              style: appleTouch
                  ? CoveTextStyle.subheadline.of(context).copyWith(
                      color: Colors.white70,
                      height: 1.45,
                    )
                  : const TextStyle(color: Colors.white70, height: 1.45),
            ),
          ),
        if (item.overview?.trim().isNotEmpty != true)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                context.l10n.text('暂无节目简介'),
                style: appleTouch
                    ? CoveTextStyle.footnote.of(context).copyWith(
                        color: Colors.white54,
                      )
                    : const TextStyle(color: Colors.white54),
              ),
            ),
          ),
        if (defaultTargetPlatform == TargetPlatform.android &&
            !DeviceLayout.isTv(context))
          _PlayerOverlayPanelAction(
            icon: Icons.memory_outlined,
            label: context.l10n.text('OSD 信息'),
            onTap: () => unawaited(onShowPlaybackInformation(context)),
          ),
      ],
    );
  }

  Future<void> _showTrackPicker(
    BuildContext context, {
    required IconData icon,
    required String title,
    required List<_Track> Function() currentTracks,
    required bool allowNone,
    required ValueChanged<_Track?> onSelect,
    bool secondary = false,
    bool includeSubtitleActions = false,
    bool includeAudio = false,
  }) async {
    final text = context.l10n;
    final choice = await _withControlPanel(
      () => _showPlayerPanel<_TrackPickerChoice>(
        context,
        builder: (context) => AnimatedBuilder(
          animation: trackRevision,
          builder: (context, _) {
            final tracks = currentTracks()
                .where((track) => secondary || !track.secondaryOnly)
                .toList(growable: false);
            final phoneCupertino =
                _isCupertinoAndroidPlayer(context) &&
                !CoveCupertinoLayout.isTablet(context);
            final audios = includeAudio ? currentAudioTracks() : const <_Track>[];
            return _PlayerOverlayPanel(
              title: title,
              subtitle: tracks.isEmpty
                  ? text.text(allowNone ? '暂无可用字幕' : '暂无可用音轨')
                  : null,
              children: [
                if (audios.isNotEmpty) ...[
                  _PlayerOverlayPanelAction(
                    icon: CupertinoIcons.speaker_2,
                    label: text.text('音轨'),
                    detail: audios.where((track) => track.selected).firstOrNull?.label,
                    onTap: () => _showTrackPicker(
                      context,
                      icon: CupertinoIcons.speaker_2,
                      title: text.text('音轨'),
                      currentTracks: currentAudioTracks,
                      allowNone: false,
                      onSelect: onSelectAudio,
                    ),
                  ),
                  const Divider(height: 16, color: Colors.white12),
                ],
                if (allowNone)
                  _PlayerOverlayPanelAction(
                    icon: icon,
                    label: text.text(includeAudio ? '关闭字幕' : '关闭'),
                    selected: !tracks.any(
                      (track) =>
                          secondary ? track.secondarySelected : track.selected,
                    ),
                    autofocus:
                        !tracks.any(
                          (track) => secondary
                              ? track.secondarySelected
                              : track.selected,
                        ) &&
                        DeviceLayout.isTv(context),
                    onTap: () =>
                        _popPlayerPanel(context, _TrackPickerChoice.none()),
                  ),
                for (final track in tracks)
                  _PlayerOverlayPanelAction(
                    icon: phoneCupertino ? null : icon,
                    label: track.label,
                    detail: secondary && track.selected
                        ? text.text('正在用作主字幕')
                        : track.failureMessage ??
                              (phoneCupertino &&
                                      track.language?.trim().isNotEmpty == true
                                  ? track.language!.trim().toUpperCase()
                                  : null),
                    selected: secondary
                        ? track.secondarySelected
                        : track.selected,
                    autofocus:
                        (secondary
                            ? track.secondarySelected
                            : track.selected) &&
                        DeviceLayout.isTv(context),
                    onTap: track.selectable && !(secondary && track.selected)
                        ? () => _popPlayerPanel(
                            context,
                            _TrackPickerChoice.track(track),
                          )
                        : null,
                  ),
                if (includeSubtitleActions) ...[
                  const Divider(height: 16, color: Colors.white12),
                  _PlayerOverlayPanelAction(
                    icon: Icons.add_to_photos_outlined,
                    label: text.text('添加本地字幕'),
                    onTap: subtitleOperationInProgress()
                        ? null
                        : () => _popPlayerPanel(
                            context,
                            const _TrackPickerChoice.action(
                              _SubtitlePickerAction.importLocal,
                            ),
                          ),
                  ),
                  if (!isLocalPlayback)
                    _PlayerOverlayPanelAction(
                      icon: Icons.search_rounded,
                      label: text.text('在线搜索字幕'),
                      onTap: subtitleOperationInProgress()
                          ? null
                          : () => _popPlayerPanel(
                              context,
                              const _TrackPickerChoice.action(
                                _SubtitlePickerAction.searchOnline,
                              ),
                            ),
                    ),
                  _PlayerOverlayPanelAction(
                    icon: Icons.settings_outlined,
                    label: text.text('字幕设置'),
                    onTap: () => unawaited(_showTouchSubtitleSettings(context)),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    if (choice.action case final action?) {
      if (subtitleOperationInProgress()) return;
      return switch (action) {
        _SubtitlePickerAction.importLocal => onAddExternalSubtitle(),
        _SubtitlePickerAction.searchOnline => onSearchRemoteSubtitles(),
      };
    }
    final chosen = choice.track;
    if (chosen == null) {
      onSelect(null);
      return;
    }
    final current = currentTracks()
        .where(
          (track) =>
              track.groupIndex == chosen.groupIndex &&
              track.trackIndex == chosen.trackIndex &&
              track.id == chosen.id &&
              track.streamIndex == chosen.streamIndex &&
              track.label == chosen.label &&
              track.language == chosen.language,
        )
        .firstOrNull;
    if (current != null && current.selectable) {
      onSelect(current);
    } else if (context.mounted) {
      showCoveFeedback(
        context,
        context.l10n.text('轨道列表已更新，请重新选择'),
        severity: CoveFeedbackSeverity.warning,
      );
    }
  }
}
