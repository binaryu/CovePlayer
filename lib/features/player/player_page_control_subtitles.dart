part of 'player_page.dart';

extension _PlayerControlLayerSubtitles on _PlayerControlLayer {
  Future<void> _showTouchSubtitleMenu(BuildContext anchorContext) =>
      CoveCupertinoLayout.usesAndroidPhoneLayout(anchorContext) &&
          _isCupertinoAndroidPlayer(anchorContext)
      ? _showTrackPicker(
          anchorContext,
          icon: CupertinoIcons.captions_bubble,
          title: anchorContext.l10n.text('字幕轨道'),
          currentTracks: currentSubtitleTracks,
          allowNone: true,
          onSelect: onSelectSubtitle,
          includeSubtitleActions: true,
        )
      : _withControlPanel(() async {
        final position = _playerMenuPosition(anchorContext);
        if (position == null) return;
        final text = anchorContext.l10n;
        final appleTouch = _isCupertinoAndroidPlayer(anchorContext);
        final maxMenuHeight = MediaQuery.sizeOf(anchorContext).height * .75;
        var expanded = appleTouch;
        while (anchorContext.mounted) {
          final tracks = currentSubtitleTracks()
              .where((track) => !track.secondaryOnly)
              .toList(growable: false);
          final current = tracks.where((track) => track.selected).firstOrNull;
          if (!anchorContext.mounted) return;
          final selected = await _showPlayerTouchMenu<int>(
            context: anchorContext,
            position: position,
            constraints: BoxConstraints(
              minWidth: 220,
              maxWidth: appleTouch ? 250 : 290,
              maxHeight: maxMenuHeight,
            ),
            builder: (menuContext) => SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (appleTouch)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          text.text('字幕轨道'),
                          style: CoveTextStyle.footnote
                              .of(menuContext, emphasized: true)
                              .copyWith(color: Colors.white70),
                        ),
                      ),
                    ),
                  if (tracks.isNotEmpty && !appleTouch)
                    CoveCupertinoGlassMenuRow(
                      onPressed: () => Navigator.of(menuContext).pop(-4),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                current?.label ?? text.text('选择字幕'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                            Icon(
                              expanded
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              color: Colors.white70,
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (expanded)
                    for (var index = 0; index < tracks.length; index++)
                      CoveCupertinoGlassMenuRow(
                        enabled: tracks[index].selectable,
                        onPressed: () => Navigator.of(menuContext).pop(index),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: appleTouch ? 8 : 10,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      tracks[index].label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: appleTouch
                                          ? _playerTouchMenuLabel(menuContext)
                                          : TextStyle(
                                              color: !tracks[index].selectable
                                                  ? Colors.white54
                                                  : tracks[index].selected
                                                  ? const Color(0xFF53A4FF)
                                                  : Colors.white,
                                            ),
                                    ),
                                    if (appleTouch &&
                                        tracks[index].language
                                                ?.trim()
                                                .isNotEmpty ==
                                            true)
                                      Text(
                                        tracks[index].language!
                                            .trim()
                                            .toUpperCase(),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: CoveTextStyle.caption2
                                            .of(menuContext)
                                            .copyWith(color: Colors.white54),
                                      ),
                                  ],
                                ),
                              ),
                              if (tracks[index].selected)
                                const Icon(
                                  Icons.check_rounded,
                                  size: 20,
                                  color: Color(0xFF53A4FF),
                                ),
                            ],
                          ),
                        ),
                      ),
                  if (tracks.isNotEmpty) const CoveCupertinoMenuDivider(),
                  CoveCupertinoGlassMenuRow(
                    onPressed: () => Navigator.of(menuContext).pop(-1),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.visibility_off_outlined,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              text.text('关闭'),
                              style: appleTouch
                                  ? _playerTouchMenuLabel(menuContext)
                                  : const TextStyle(color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (!isLocalPlayback || !kIsWeb)
                    CoveCupertinoGlassMenuRow(
                      enabled: !subtitleOperationInProgress(),
                      onPressed: () => Navigator.of(menuContext).pop(-2),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.search_rounded,
                              color: subtitleOperationInProgress()
                                  ? Colors.white54
                                  : Colors.white,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                text.text('在线搜索字幕'),
                                style: appleTouch
                                    ? _playerTouchMenuLabel(menuContext)
                                    : TextStyle(
                                        color: subtitleOperationInProgress()
                                            ? Colors.white54
                                            : Colors.white,
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  CoveCupertinoGlassMenuRow(
                    onPressed: () => Navigator.of(menuContext).pop(-3),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.settings_outlined,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              text.text('字幕设置'),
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
          if (selected == -4) {
            expanded = !expanded;
            continue;
          }
          if (selected >= 0) {
            final chosen = tracks[selected];
            final available = currentSubtitleTracks()
                .where(
                  (track) =>
                      !track.secondaryOnly &&
                      track.groupIndex == chosen.groupIndex &&
                      track.trackIndex == chosen.trackIndex &&
                      track.id == chosen.id &&
                      track.streamIndex == chosen.streamIndex &&
                      track.label == chosen.label &&
                      track.language == chosen.language,
                )
                .firstOrNull;
            if (available == null || !available.selectable) {
              showCoveFeedback(
                anchorContext,
                text.text('轨道列表已更新，请重新选择'),
                severity: CoveFeedbackSeverity.warning,
              );
              return;
            }
            onSelectSubtitle(available);
          } else if (selected == -1) {
            onSelectSubtitle(null);
          } else if (selected == -2) {
            await onSearchRemoteSubtitles();
          } else {
            await _showSubtitlePanel(anchorContext);
          }
          return;
        }
      });

  Future<void> _showSubtitleColorPicker(
    BuildContext context, {
    bool secondary = false,
  }) async {
    final text = context.l10n;
    final value = await _withControlPanel(
      () => showCoveChoiceDialog<int>(
        context,
        title: text.text(secondary ? '副字幕颜色' : '字幕颜色'),
        value: secondary
            ? mediaDisplayPreference().secondarySubtitleColor ??
                  preferences.subtitleColor
            : preferences.subtitleColor,
        presentation: CoveChoicePresentation.adaptiveSheet,
        choices: [
          CoveChoiceOption(
            value: 0xFFFFFFFF,
            label: text.text('白色'),
            swatch: const Color(0xFFFFFFFF),
          ),
          CoveChoiceOption(
            value: 0xFFFFFF00,
            label: text.text('黄色'),
            swatch: const Color(0xFFFFFF00),
          ),
          CoveChoiceOption(
            value: 0xFF00FFFF,
            label: text.text('青色'),
            swatch: const Color(0xFF00FFFF),
          ),
          CoveChoiceOption(
            value: 0xFF00FF00,
            label: text.text('绿色'),
            swatch: const Color(0xFF00FF00),
          ),
          CoveChoiceOption(
            value: 0xFFFF80AB,
            label: text.text('粉色'),
            swatch: const Color(0xFFFF80AB),
          ),
        ],
      ),
    );
    if (value != null) {
      if (secondary) {
        onSetSecondarySubtitleColor(value);
      } else {
        await preferences.setSubtitleColor(value);
      }
    }
  }

  Future<void> _showSubtitlePanel(BuildContext context) {
    final text = context.l10n;
    if (defaultTargetPlatform == TargetPlatform.android &&
        !DeviceLayout.isTv(context)) {
      return _showTouchSubtitleSettings(context);
    }
    return _withControlPanel(
      () => _showPlayerPanel<void>(
        context,
        builder: (sheetContext) => AnimatedBuilder(
          animation: Listenable.merge([preferences, trackRevision]),
          builder: (sheetContext, _) {
            final audioTracks = currentAudioTracks();
            final subtitleTracks = currentSubtitleTracks();
            final media = mediaDisplayPreference();
            final defaults = preferences.playbackPreferences();
            final primaryInherited =
                media.subtitleScale == null &&
                media.subtitleBottomPadding == null &&
                media.subtitleBold == null &&
                media.subtitleDelayMilliseconds == null;
            final secondaryInherited =
                media.secondarySubtitleScale == null &&
                media.secondarySubtitlePosition == null &&
                (!supportsSecondarySubtitleDelay ||
                    (media.secondarySubtitleDelayMilliseconds == null &&
                        media.secondarySubtitleBold == null &&
                        media.secondarySubtitleColor == null));
            return _PlayerOverlayPanel(
              title:
                  defaultTargetPlatform == TargetPlatform.android &&
                      !DeviceLayout.isTv(sheetContext)
                  ? text.text('音轨与字幕')
                  : text.text('字幕'),
              children: [
                if (defaultTargetPlatform == TargetPlatform.android &&
                    !DeviceLayout.isTv(sheetContext))
                  _PlayerOverlayPanelAction(
                    icon: Icons.audiotrack_rounded,
                    label: text.text('音轨'),
                    detail: audioTracks.isEmpty
                        ? text.text('暂无可用音轨')
                        : audioTracks
                              .where((track) => track.selected)
                              .map((track) => track.label)
                              .firstOrNull,
                    onTap: () => unawaited(
                      _showTrackPicker(
                        sheetContext,
                        icon: Icons.audiotrack_rounded,
                        title: text.text('音轨'),
                        currentTracks: currentAudioTracks,
                        allowNone: false,
                        onSelect: onSelectAudio,
                      ),
                    ),
                  ),
                _PlayerOverlayPanelAction(
                  icon: Icons.subtitles_outlined,
                  label: text.text('主字幕'),
                  detail:
                      subtitleTracks
                          .where((track) => track.selected)
                          .map((track) => track.label)
                          .firstOrNull ??
                      text.text('关闭'),
                  onTap: () {
                    final nested =
                        _PlayerPanelNavigatorScope.maybeOf(sheetContext) !=
                        null;
                    if (!nested) _popPlayerPanel(sheetContext);
                    unawaited(
                      _showTrackPicker(
                        nested ? sheetContext : context,
                        icon: Icons.subtitles_outlined,
                        title: text.text('字幕'),
                        currentTracks: currentSubtitleTracks,
                        allowNone: true,
                        onSelect: onSelectSubtitle,
                      ),
                    );
                  },
                ),
                if (supportsSecondarySubtitle)
                  _PlayerOverlayPanelAction(
                    icon: Icons.translate_rounded,
                    label: text.text('副字幕'),
                    detail:
                        subtitleTracks
                            .where((track) => track.secondarySelected)
                            .map((track) => track.label)
                            .firstOrNull ??
                        text.text('关闭'),
                    onTap: () {
                      final nested =
                          _PlayerPanelNavigatorScope.maybeOf(sheetContext) !=
                          null;
                      if (!nested) _popPlayerPanel(sheetContext);
                      unawaited(
                        _showTrackPicker(
                          nested ? sheetContext : context,
                          icon: Icons.translate_rounded,
                          title: text.text('副字幕'),
                          currentTracks: currentSubtitleTracks,
                          allowNone: true,
                          secondary: true,
                          onSelect: onSelectSecondarySubtitle,
                        ),
                      );
                    },
                  ),
                _PlayerOverlayPanelAction(
                  icon: Icons.add_to_photos_outlined,
                  label: text.text('添加本地字幕'),
                  detail: subtitleOperationInProgress()
                      ? text.text('处理中')
                      : null,
                  onTap: subtitleOperationInProgress()
                      ? null
                      : () {
                          _popPlayerPanel(sheetContext);
                          unawaited(onAddExternalSubtitle());
                        },
                ),
                if (!isLocalPlayback || !kIsWeb)
                  _PlayerOverlayPanelAction(
                    icon: Icons.travel_explore_rounded,
                    label: text.text('在线搜索字幕'),
                    detail: subtitleOperationInProgress()
                        ? text.text('处理中')
                        : null,
                    onTap: subtitleOperationInProgress()
                        ? null
                        : () {
                            _popPlayerPanel(sheetContext);
                            unawaited(onSearchRemoteSubtitles());
                          },
                  ),
                if (!kIsWeb)
                  _PlayerOverlayPanelAction(
                    icon: Icons.manage_search_rounded,
                    label: text.text('搜索字幕对白'),
                    onTap: () {
                      _popPlayerPanel(sheetContext);
                      unawaited(onSearchSubtitleDialogue());
                    },
                  ),
                if (isLocalPlayback)
                  _PlayerOverlayPanelAction(
                    icon: Icons.refresh_rounded,
                    label: text.text('重新扫描同目录字幕'),
                    detail: subtitleOperationInProgress()
                        ? text.text('处理中')
                        : null,
                    onTap: subtitleOperationInProgress()
                        ? null
                        : () {
                            _popPlayerPanel(sheetContext);
                            unawaited(onRescanExternalSubtitles());
                          },
                  ),
                if (!kIsWeb)
                  _PlayerOverlayPanelAction(
                    icon: Icons.translate_outlined,
                    label: aiTranslationActive()
                        ? '关闭 AI 翻译'
                        : text.text('AI 翻译字幕'),
                    detail: subtitleOperationInProgress()
                        ? text.text('处理中')
                        : null,
                    onTap: subtitleOperationInProgress()
                        ? null
                        : () {
                            _popPlayerPanel(sheetContext);
                            unawaited(onTranslateSubtitle());
                          },
                  ),
                if (!kIsWeb)
                  _PlayerOverlayPanelAction(
                    icon: Icons.translate_rounded,
                    label: text.text('整轨翻译并保存'),
                    onTap: subtitleOperationInProgress()
                        ? null
                        : () {
                            _popPlayerPanel(sheetContext);
                            unawaited(onTranslateWholeSubtitle());
                          },
                  ),
                if (!kIsWeb)
                  _PlayerOverlayPanelAction(
                    icon: Icons.translate,
                    label: text.text('字幕简繁转换'),
                    onTap: subtitleOperationInProgress()
                        ? null
                        : () {
                            _popPlayerPanel(sheetContext);
                            unawaited(onConvertChineseSubtitle());
                          },
                  ),
                if (!kIsWeb)
                  _PlayerOverlayPanelAction(
                    icon: Icons.folder_open_outlined,
                    label: text.text('已保存的字幕'),
                    onTap: subtitleOperationInProgress()
                        ? null
                        : () {
                            _popPlayerPanel(sheetContext);
                            unawaited(onShowSavedTranslatedSubtitles());
                          },
                  ),
                if (!kIsWeb)
                  _PlayerOverlayPanelAction(
                    icon: Icons.record_voice_over_outlined,
                    label: 'AI 识别对白',
                    detail: subtitleOperationInProgress()
                        ? text.text('处理中')
                        : null,
                    onTap: subtitleOperationInProgress()
                        ? null
                        : () {
                            _popPlayerPanel(sheetContext);
                            unawaited(onRecognizeSpeech());
                          },
                  ),
                _PlayerOverlayPanelAction(
                  icon: Icons.settings_backup_restore_rounded,
                  label: text.text('主字幕样式继承全局'),
                  detail: primaryInherited
                      ? text.text('已开启')
                      : text.text('当前媒体独立'),
                  selected: primaryInherited,
                  onTap: () =>
                      onSetPrimarySubtitleInheritance(!primaryInherited),
                ),
                _PlayerOverlaySlider(
                  icon: Icons.format_size_outlined,
                  label: text.text('字幕大小'),
                  detail:
                      '${((media.subtitleScale ?? defaults.subtitleScale) * 100).round()}%',
                  value: media.subtitleScale ?? defaults.subtitleScale,
                  min: .5,
                  max: 2,
                  divisions: 30,
                  onChanged: onSetSubtitleScale,
                ),
                if (supportsSecondarySubtitleScale) ...[
                  _PlayerOverlayPanelAction(
                    icon: Icons.settings_backup_restore_rounded,
                    label: text.text(
                      supportsSecondarySubtitleDelay
                          ? '副字幕样式继承全局'
                          : '副字幕大小和位置继承全局',
                    ),
                    detail: secondaryInherited
                        ? text.text('已开启')
                        : text.text('当前媒体独立'),
                    selected: secondaryInherited,
                    onTap: () =>
                        onSetSecondarySubtitleInheritance(!secondaryInherited),
                  ),
                  _PlayerOverlaySlider(
                    icon: Icons.format_size_rounded,
                    label: text.text('副字幕大小'),
                    detail:
                        '${((media.secondarySubtitleScale ?? defaults.secondarySubtitleScale) * 100).round()}%',
                    value:
                        media.secondarySubtitleScale ??
                        defaults.secondarySubtitleScale,
                    min: .5,
                    max: 2,
                    divisions: 30,
                    onChanged: onSetSecondarySubtitleScale,
                  ),
                  _PlayerOverlaySlider(
                    icon: Icons.vertical_align_center_rounded,
                    label: text.text('副字幕位置'),
                    detail:
                        '${media.secondarySubtitlePosition ?? defaults.secondarySubtitlePosition}%',
                    value:
                        (media.secondarySubtitlePosition ??
                                defaults.secondarySubtitlePosition)
                            .toDouble(),
                    min: 0,
                    max: 150,
                    divisions: 150,
                    onChanged: (value) =>
                        onSetSecondarySubtitlePosition(value.round()),
                  ),
                  if (supportsSecondarySubtitleDelay)
                    _PlayerOverlaySlider(
                      icon: Icons.sync_alt_outlined,
                      label: text.text('副字幕延迟'),
                      detail: _subtitleDelayLabel(
                        text,
                        secondarySubtitleDelayMilliseconds(),
                      ),
                      value: secondarySubtitleDelayMilliseconds().toDouble(),
                      min: -10000,
                      max: 10000,
                      divisions: 400,
                      onChanged: (value) =>
                          onSetSecondarySubtitleDelay(value.round()),
                    ),
                  if (supportsSecondarySubtitleDelay) ...[
                    _PlayerOverlayPanelAction(
                      icon: Icons.format_bold_rounded,
                      label: text.text('文本副字幕粗体'),
                      selected: media.secondarySubtitleBold ?? false,
                      trailing: Switch.adaptive(
                        value: media.secondarySubtitleBold ?? false,
                        onChanged: onSetSecondarySubtitleBold,
                      ),
                      onTap: () => onSetSecondarySubtitleBold(
                        !(media.secondarySubtitleBold ?? false),
                      ),
                    ),
                    _PlayerOverlayPanelAction(
                      icon: Icons.color_lens_outlined,
                      label: text.text('文本副字幕颜色'),
                      detail: _subtitleColorLabel(
                        media.secondarySubtitleColor ??
                            preferences.subtitleColor,
                      ),
                      onTap: () => unawaited(
                        _showSubtitleColorPicker(sheetContext, secondary: true),
                      ),
                    ),
                  ],
                ],
                _PlayerOverlaySlider(
                  icon: Icons.vertical_align_bottom_outlined,
                  label: text.text('字幕位置'),
                  detail: _percentLabel(
                    media.subtitleBottomPadding ??
                        defaults.subtitleBottomPadding,
                  ),
                  value:
                      media.subtitleBottomPadding ??
                      defaults.subtitleBottomPadding,
                  min: 0,
                  max: 1,
                  divisions: 100,
                  onChanged: onSetSubtitleBottomPadding,
                ),
                _PlayerOverlayPanelAction(
                  icon: Icons.color_lens_outlined,
                  label: text.text('字幕颜色'),
                  detail: _subtitleColorLabel(preferences.subtitleColor),
                  onTap: () {
                    _popPlayerPanel(sheetContext);
                    unawaited(_showSubtitleColorPicker(context));
                  },
                ),
                _PlayerOverlaySlider(
                  icon: Icons.opacity_outlined,
                  label: text.text('字幕透明度'),
                  detail: '${(preferences.subtitleOpacity * 100).round()}%',
                  value: preferences.subtitleOpacity,
                  min: .2,
                  max: 1,
                  divisions: 80,
                  onChanged: preferences.setSubtitleOpacity,
                ),
                _PlayerOverlaySlider(
                  icon: Icons.border_style_outlined,
                  label: text.text('字幕描边'),
                  detail: preferences.subtitleOutlineSize.toStringAsFixed(1),
                  value: preferences.subtitleOutlineSize,
                  min: 0,
                  max: 8,
                  divisions: 32,
                  onChanged: preferences.setSubtitleOutlineSize,
                ),
                _PlayerOverlaySlider(
                  icon: Icons.blur_on_outlined,
                  label: text.text('字幕阴影'),
                  detail: preferences.subtitleShadowOffset.toStringAsFixed(1),
                  value: preferences.subtitleShadowOffset,
                  min: 0,
                  max: 8,
                  divisions: 32,
                  onChanged: preferences.setSubtitleShadowOffset,
                ),
                if (supportsAudioDelay)
                  _PlayerOverlaySlider(
                    icon: Icons.spatial_audio_off_outlined,
                    label: text.text('音频延迟'),
                    detail: _subtitleDelayLabel(text, audioDelayMilliseconds()),
                    value: audioDelayMilliseconds().toDouble(),
                    min: -10000,
                    max: 10000,
                    divisions: 400,
                    onChanged: (value) => onSetAudioDelay(value.round()),
                  ),
                if (supportsSubtitleDelay)
                  _PlayerOverlaySlider(
                    icon: Icons.sync_alt_outlined,
                    label: text.text('字幕延迟'),
                    detail: _subtitleDelayLabel(
                      text,
                      subtitleDelayMilliseconds(),
                    ),
                    value: subtitleDelayMilliseconds().toDouble(),
                    min: -10000,
                    max: 10000,
                    divisions: 400,
                    onChanged: (value) => onSetSubtitleDelay(value.round()),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _showTouchSubtitleSettings(
    BuildContext context,
  ) => _withControlPanel(
    () => _showPlayerPanel<void>(
      context,
      builder: (sheetContext) => AnimatedBuilder(
        animation: Listenable.merge([preferences, trackRevision]),
        builder: (sheetContext, _) {
          final text = sheetContext.l10n;
          final media = mediaDisplayPreference();
          final defaults = preferences.playbackPreferences();
          return _PlayerOverlayPanel(
            title: text.text('字幕设置'),
            children: [
              _PlayerOverlaySlider(
                icon: Icons.vertical_align_bottom_outlined,
                referenceStyle: true,
                label: text.text('垂直位置'),
                detail:
                    '${(100 - (media.subtitleBottomPadding ?? defaults.subtitleBottomPadding) * 100).round()}',
                value:
                    100 -
                    (media.subtitleBottomPadding ??
                            defaults.subtitleBottomPadding) *
                        100,
                min: 0,
                max: 100,
                divisions: 100,
                onChanged: (value) =>
                    onSetSubtitleBottomPadding((100 - value) / 100),
              ),
              if (supportsSubtitleDelay)
                _PlayerOverlaySlider(
                  icon: Icons.sync_alt_outlined,
                  referenceStyle: true,
                  label: text.text('字幕延迟（秒）'),
                  detail: _subtitleDelayLabel(
                    text,
                    subtitleDelayMilliseconds(),
                  ),
                  value: subtitleDelayMilliseconds().toDouble(),
                  min: -10000,
                  max: 10000,
                  divisions: 400,
                  onChanged: (value) => onSetSubtitleDelay(value.round()),
                ),
              _PlayerOverlaySlider(
                icon: Icons.format_size_outlined,
                referenceStyle: true,
                label: text.text('字幕缩放'),
                detail:
                    '${((media.subtitleScale ?? defaults.subtitleScale) * 100).round()}%',
                value: media.subtitleScale ?? defaults.subtitleScale,
                min: .5,
                max: 2,
                divisions: 30,
                onChanged: onSetSubtitleScale,
              ),
              _PlayerOverlaySlider(
                icon: Icons.blur_on_outlined,
                referenceStyle: true,
                label: text.text('阴影偏移'),
                detail: preferences.subtitleShadowOffset.toStringAsFixed(1),
                value: preferences.subtitleShadowOffset,
                min: 0,
                max: 8,
                divisions: 32,
                onChanged: preferences.setSubtitleShadowOffset,
              ),
              _PlayerOverlayPanelAction(
                icon: Icons.format_bold_rounded,
                label: text.text('粗体'),
                referenceStyle: true,
                selected: media.subtitleBold ?? false,
                trailing: _isCupertinoAndroidPlayer(sheetContext)
                    ? CoveCupertinoSwitch(
                        value: media.subtitleBold ?? false,
                        label: text.text('粗体'),
                        onChanged: onSetSubtitleBold,
                      )
                    : Switch.adaptive(
                        value: media.subtitleBold ?? false,
                        activeTrackColor: const Color(0xFF32D05C),
                        onChanged: onSetSubtitleBold,
                      ),
                onTap: () => onSetSubtitleBold(!(media.subtitleBold ?? false)),
              ),
              _PlayerOverlayPanelAction(
                icon: Icons.font_download_outlined,
                label: text.text('字体'),
                referenceStyle: true,
                detail: preferences.subtitleFontFileName ?? text.text('系统默认'),
                onTap: () =>
                    unawaited(_showPlaybackSubtitleFontPicker(sheetContext)),
              ),
              _PlayerOverlayPanelAction(
                icon: Icons.add_to_photos_outlined,
                label: text.text('添加本地字幕'),
                referenceStyle: true,
                onTap: subtitleOperationInProgress()
                    ? null
                    : () => unawaited(onAddExternalSubtitle()),
              ),
              if (!kIsWeb)
                _PlayerOverlayPanelAction(
                  icon: Icons.manage_search_rounded,
                  label: text.text('搜索字幕对白'),
                  referenceStyle: true,
                  onTap: () {
                    _popPlayerPanel(sheetContext);
                    unawaited(onSearchSubtitleDialogue());
                  },
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 14, 22, 18),
                child: Tooltip(
                  message: text.text('清除当前媒体字幕覆盖，保留全局阴影与字体'),
                  child: OutlinedButton(
                    onPressed: () =>
                        unawaited(_resetPlaybackSubtitleStyle(sheetContext)),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white24),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(text.text('重置为默认')),
                  ),
                ),
              ),
              _PlayerOverlayPanelAction(
                icon: Icons.tune_rounded,
                label: text.text('音轨与更多字幕选项'),
                onTap: () =>
                    unawaited(_showExtendedSubtitlePanel(sheetContext)),
              ),
            ],
          );
        },
      ),
    ),
  );

  Future<void> _showExtendedSubtitlePanel(
    BuildContext context,
  ) => _withControlPanel(
    () => _showPlayerPanel<void>(
      context,
      builder: (sheetContext) => AnimatedBuilder(
        animation: Listenable.merge([preferences, trackRevision]),
        builder: (sheetContext, _) {
          final audioTracks = currentAudioTracks();
          final subtitleTracks = currentSubtitleTracks();
          final media = mediaDisplayPreference();
          final primaryInherited =
              media.subtitleScale == null &&
              media.subtitleBottomPadding == null &&
              media.subtitleBold == null &&
              media.subtitleDelayMilliseconds == null;
          return _PlayerOverlayPanel(
            title: sheetContext.l10n.text('音轨与更多字幕选项'),
            children: [
              if (audioTracks.isNotEmpty)
                _PlayerOverlayPanelAction(
                  icon: Icons.audiotrack_rounded,
                  label: sheetContext.l10n.text('音轨'),
                  detail: audioTracks
                      .where((track) => track.selected)
                      .map((track) => track.label)
                      .firstOrNull,
                  onTap: () => unawaited(
                    _showTrackPicker(
                      sheetContext,
                      icon: Icons.audiotrack_rounded,
                      title: sheetContext.l10n.text('音轨'),
                      currentTracks: currentAudioTracks,
                      allowNone: false,
                      onSelect: onSelectAudio,
                    ),
                  ),
                ),
              if (supportsSecondarySubtitle)
                _PlayerOverlayPanelAction(
                  icon: Icons.translate_rounded,
                  label: sheetContext.l10n.text('副字幕'),
                  detail:
                      subtitleTracks
                          .where((track) => track.secondarySelected)
                          .map((track) => track.label)
                          .firstOrNull ??
                      sheetContext.l10n.text('关闭'),
                  onTap: () => unawaited(
                    _showTrackPicker(
                      sheetContext,
                      icon: Icons.translate_rounded,
                      title: sheetContext.l10n.text('副字幕'),
                      currentTracks: currentSubtitleTracks,
                      allowNone: true,
                      secondary: true,
                      onSelect: onSelectSecondarySubtitle,
                    ),
                  ),
                ),
              if (supportsSecondarySubtitleScale)
                _PlayerOverlaySlider(
                  icon: Icons.format_size_rounded,
                  label: sheetContext.l10n.text('副字幕大小'),
                  detail:
                      '${((mediaDisplayPreference().secondarySubtitleScale ?? preferences.secondarySubtitleScale) * 100).round()}%',
                  value:
                      mediaDisplayPreference().secondarySubtitleScale ??
                      preferences.secondarySubtitleScale,
                  min: .5,
                  max: 2,
                  divisions: 30,
                  onChanged: onSetSecondarySubtitleScale,
                ),
              if (supportsSecondarySubtitleScale)
                _PlayerOverlaySlider(
                  icon: Icons.vertical_align_center_rounded,
                  label: sheetContext.l10n.text('副字幕位置'),
                  detail:
                      '${mediaDisplayPreference().secondarySubtitlePosition ?? preferences.secondarySubtitlePosition}%',
                  value:
                      (mediaDisplayPreference().secondarySubtitlePosition ??
                              preferences.secondarySubtitlePosition)
                          .toDouble(),
                  min: 0,
                  max: 150,
                  divisions: 150,
                  onChanged: (value) =>
                      onSetSecondarySubtitlePosition(value.round()),
                ),
              if (supportsSecondarySubtitleDelay)
                _PlayerOverlaySlider(
                  icon: Icons.sync_alt_outlined,
                  label: sheetContext.l10n.text('副字幕延迟'),
                  detail: _subtitleDelayLabel(
                    sheetContext.l10n,
                    secondarySubtitleDelayMilliseconds(),
                  ),
                  value: secondarySubtitleDelayMilliseconds().toDouble(),
                  min: -10000,
                  max: 10000,
                  divisions: 400,
                  onChanged: (value) =>
                      onSetSecondarySubtitleDelay(value.round()),
                ),
              if (supportsSecondarySubtitleDelay) ...[
                _PlayerOverlayPanelAction(
                  icon: Icons.format_bold_rounded,
                  label: sheetContext.l10n.text('文本副字幕粗体'),
                  selected:
                      mediaDisplayPreference().secondarySubtitleBold ?? false,
                  trailing: Switch.adaptive(
                    value:
                        mediaDisplayPreference().secondarySubtitleBold ?? false,
                    onChanged: onSetSecondarySubtitleBold,
                  ),
                  onTap: () => onSetSecondarySubtitleBold(
                    !(mediaDisplayPreference().secondarySubtitleBold ?? false),
                  ),
                ),
                _PlayerOverlayPanelAction(
                  icon: Icons.color_lens_outlined,
                  label: sheetContext.l10n.text('文本副字幕颜色'),
                  detail: _subtitleColorLabel(
                    mediaDisplayPreference().secondarySubtitleColor ??
                        preferences.subtitleColor,
                  ),
                  onTap: () => unawaited(
                    _showSubtitleColorPicker(sheetContext, secondary: true),
                  ),
                ),
              ],
              _PlayerOverlayPanelAction(
                icon: Icons.settings_backup_restore_rounded,
                label: sheetContext.l10n.text('主字幕样式继承全局'),
                selected: primaryInherited,
                onTap: () => onSetPrimarySubtitleInheritance(!primaryInherited),
              ),
              if (supportsSecondarySubtitleScale)
                _PlayerOverlayPanelAction(
                  icon: Icons.settings_backup_restore_rounded,
                  label: sheetContext.l10n.text(
                    supportsSecondarySubtitleDelay
                        ? '副字幕样式继承全局'
                        : '副字幕大小和位置继承全局',
                  ),
                  selected:
                      mediaDisplayPreference().secondarySubtitleScale == null &&
                      mediaDisplayPreference().secondarySubtitlePosition ==
                          null &&
                      (!supportsSecondarySubtitleDelay ||
                          (mediaDisplayPreference()
                                      .secondarySubtitleDelayMilliseconds ==
                                  null &&
                              mediaDisplayPreference().secondarySubtitleBold ==
                                  null &&
                              mediaDisplayPreference().secondarySubtitleColor ==
                                  null)),
                  onTap: () => onSetSecondarySubtitleInheritance(
                    mediaDisplayPreference().secondarySubtitleScale != null ||
                        mediaDisplayPreference().secondarySubtitlePosition !=
                            null ||
                        (supportsSecondarySubtitleDelay &&
                            (mediaDisplayPreference()
                                        .secondarySubtitleDelayMilliseconds !=
                                    null ||
                                mediaDisplayPreference()
                                        .secondarySubtitleBold !=
                                    null ||
                                mediaDisplayPreference()
                                        .secondarySubtitleColor !=
                                    null)),
                  ),
                ),
              if (supportsAudioDelay)
                _PlayerOverlaySlider(
                  icon: Icons.spatial_audio_off_outlined,
                  label: sheetContext.l10n.text('音频延迟'),
                  detail: _subtitleDelayLabel(
                    sheetContext.l10n,
                    audioDelayMilliseconds(),
                  ),
                  value: audioDelayMilliseconds().toDouble(),
                  min: -10000,
                  max: 10000,
                  divisions: 400,
                  onChanged: (value) => onSetAudioDelay(value.round()),
                ),
              _PlayerOverlayPanelAction(
                icon: Icons.color_lens_outlined,
                label: sheetContext.l10n.text('全局字幕颜色'),
                detail: _subtitleColorLabel(preferences.subtitleColor),
                onTap: () => unawaited(_showSubtitleColorPicker(sheetContext)),
              ),
              _PlayerOverlaySlider(
                icon: Icons.opacity_outlined,
                label: sheetContext.l10n.text('全局字幕透明度'),
                detail: '${(preferences.subtitleOpacity * 100).round()}%',
                value: preferences.subtitleOpacity,
                min: .2,
                max: 1,
                divisions: 80,
                onChanged: preferences.setSubtitleOpacity,
              ),
              _PlayerOverlaySlider(
                icon: Icons.border_style_outlined,
                label: sheetContext.l10n.text('全局字幕描边'),
                detail: preferences.subtitleOutlineSize.toStringAsFixed(1),
                value: preferences.subtitleOutlineSize,
                min: 0,
                max: 8,
                divisions: 32,
                onChanged: preferences.setSubtitleOutlineSize,
              ),
              if (isLocalPlayback)
                _PlayerOverlayPanelAction(
                  icon: Icons.refresh_rounded,
                  label: sheetContext.l10n.text('重新扫描同目录字幕'),
                  onTap: subtitleOperationInProgress()
                      ? null
                      : () => unawaited(onRescanExternalSubtitles()),
                ),
              if (!isLocalPlayback || !kIsWeb)
                _PlayerOverlayPanelAction(
                  icon: Icons.travel_explore_rounded,
                  label: sheetContext.l10n.text('在线搜索字幕'),
                  onTap: subtitleOperationInProgress()
                      ? null
                      : () => unawaited(onSearchRemoteSubtitles()),
                ),
              if (!kIsWeb)
                _PlayerOverlayPanelAction(
                  icon: Icons.translate_outlined,
                  label: aiTranslationActive()
                      ? '关闭 AI 翻译'
                      : sheetContext.l10n.text('AI 翻译字幕'),
                  onTap: subtitleOperationInProgress()
                      ? null
                      : () => unawaited(onTranslateSubtitle()),
                ),
              if (!kIsWeb)
                _PlayerOverlayPanelAction(
                  icon: Icons.translate_rounded,
                  label: sheetContext.l10n.text('整轨翻译并保存'),
                  onTap: subtitleOperationInProgress()
                      ? null
                      : () => unawaited(onTranslateWholeSubtitle()),
                ),
              if (!kIsWeb)
                _PlayerOverlayPanelAction(
                  icon: Icons.translate,
                  label: sheetContext.l10n.text('字幕简繁转换'),
                  onTap: subtitleOperationInProgress()
                      ? null
                      : () => unawaited(onConvertChineseSubtitle()),
                ),
              if (!kIsWeb)
                _PlayerOverlayPanelAction(
                  icon: Icons.folder_open_outlined,
                  label: sheetContext.l10n.text('已保存的字幕'),
                  onTap: subtitleOperationInProgress()
                      ? null
                      : () => unawaited(onShowSavedTranslatedSubtitles()),
                ),
              if (!kIsWeb)
                _PlayerOverlayPanelAction(
                  icon: Icons.record_voice_over_outlined,
                  label: 'AI 识别对白',
                  onTap: subtitleOperationInProgress()
                      ? null
                      : () => unawaited(onRecognizeSpeech()),
                ),
            ],
          );
        },
      ),
    ),
  );

  Future<void> _showPlaybackSubtitleFontPicker(BuildContext context) =>
      _withControlPanel(
        () => _showPlayerPanel<void>(
          context,
          builder: (panelContext) => AnimatedBuilder(
            animation: preferences,
            builder: (panelContext, _) => _PlayerOverlayPanel(
              title: panelContext.l10n.text('字体'),
              children: [
                _PlayerOverlayPanelAction(
                  label: panelContext.l10n.text('系统默认'),
                  selected: preferences.subtitleFontPath == null,
                  onTap: () =>
                      unawaited(_clearPlaybackSubtitleFont(panelContext)),
                ),
                if (preferences.subtitleFontFileName != null)
                  _PlayerOverlayPanelAction(
                    label: preferences.subtitleFontFileName!,
                    selected: true,
                    onTap: () => _popPlayerPanel(panelContext),
                  ),
                _PlayerOverlayPanelAction(
                  icon: Icons.file_open_outlined,
                  label: panelContext.l10n.text('导入本地字体'),
                  onTap: () =>
                      unawaited(_selectPlaybackSubtitleFont(panelContext)),
                ),
              ],
            ),
          ),
        ),
      );

  Future<void> _clearPlaybackSubtitleFont(BuildContext context) async {
    final path = preferences.subtitleFontPath;
    final family = preferences.subtitleFontFamily;
    final fileName = preferences.subtitleFontFileName;
    try {
      await preferences.clearSubtitleFont();
      if (context.mounted) _popPlayerPanel(context);
    } on Object {
      if (path != null && family != null && fileName != null) {
        try {
          await preferences.setSubtitleFont(
            path: path,
            family: family,
            fileName: fileName,
          );
        } on Object {
          // 写入失败时仍恢复内存中的当前字体，保留可见的失败反馈。
        }
      }
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('无法恢复系统默认字体'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _selectPlaybackSubtitleFont(BuildContext context) async {
    try {
      final selected = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: '字体', extensions: ['ttf', 'otf']),
        ],
      );
      if (selected == null) return;
      final font = await const SubtitleFontStore().import(selected);
      await preferences.setSubtitleFont(
        path: font.path,
        family: font.family,
        fileName: font.fileName,
      );
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.format('已应用字体：{name}', {'name': font.family}),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on FormatException catch (error) {
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.text(error.message),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } on Object {
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('无法导入字幕字体'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _resetPlaybackSubtitleStyle(BuildContext context) async {
    try {
      await onResetSubtitleStyle();
    } on Object {
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('无法重置字幕样式'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  String _subtitleDelayLabel(CoveLocalizations text, int value) => value == 0
      ? '0 s'
      : text.format('{sign}{seconds} s', {
          'sign': value > 0 ? '+' : '-',
          'seconds': (value.abs() / 1000).toString(),
        });
}
