part of 'media_detail_page.dart';

class _PlaybackDropdownConfigurationCard extends StatefulWidget {
  const _PlaybackDropdownConfigurationCard({
    required this.sources,
    required this.selectedSource,
    required this.selectedAudioStreamIndex,
    required this.selectedSubtitleStreamIndex,
    required this.selectedSecondarySubtitleStreamIndex,
    required this.subtitleSelectionDisabled,
    required this.onSelectSource,
    required this.onSelectAudioTrack,
    required this.onSelectSubtitleTrack,
    required this.onUseServerDefaultSubtitle,
    required this.onDisableSubtitle,
    required this.onSelectSecondarySubtitleTrack,
  });

  final List<PlaybackMediaSource> sources;
  final PlaybackMediaSource selectedSource;
  final int? selectedAudioStreamIndex;
  final int? selectedSubtitleStreamIndex;
  final int? selectedSecondarySubtitleStreamIndex;
  final bool subtitleSelectionDisabled;
  final ValueChanged<PlaybackMediaSource>? onSelectSource;
  final ValueChanged<PlaybackMediaStream?> onSelectAudioTrack;
  final ValueChanged<PlaybackMediaStream?> onSelectSubtitleTrack;
  final VoidCallback onUseServerDefaultSubtitle;
  final VoidCallback onDisableSubtitle;
  final ValueChanged<PlaybackMediaStream?> onSelectSecondarySubtitleTrack;

  @override
  State<_PlaybackDropdownConfigurationCard> createState() =>
      _PlaybackDropdownConfigurationCardState();
}

class _PlaybackDropdownConfigurationCardState
    extends State<_PlaybackDropdownConfigurationCard> {
  PlaybackMediaStream? _selectedTrack(
    List<PlaybackMediaStream> tracks,
    int? index,
  ) => tracks.where((track) => track.index == index).firstOrNull;

  void _selectSource(PlaybackMediaSource source) {
    widget.onSelectSource?.call(source);
  }

  void _selectAudio(PlaybackMediaStream? track) {
    widget.onSelectAudioTrack(track);
  }

  void _selectSubtitle(PlaybackMediaStream? track) {
    widget.onSelectSubtitleTrack(track);
  }

  PlaybackMediaStream? _defaultTrack(List<PlaybackMediaStream> tracks) =>
      tracks.where((track) => track.isDefault).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final source = widget.selectedSource;
    final audioTracks = source.selectableAudioTracks;
    final subtitleTracks = source.selectableSubtitleTracks;
    final audio =
        _selectedTrack(audioTracks, widget.selectedAudioStreamIndex) ??
        _defaultTrack(audioTracks);
    final subtitle =
        _selectedTrack(subtitleTracks, widget.selectedSubtitleStreamIndex) ??
        (widget.subtitleSelectionDisabled
            ? null
            : _defaultTrack(subtitleTracks));
    final primarySubtitleIndex = subtitle?.index;
    final hasSecondarySubtitle = subtitleTracks.length > 1;
    final secondarySubtitle = _selectedTrack(
      subtitleTracks,
      widget.selectedSecondarySubtitleStreamIndex,
    );
    final menuWidth = MediaQuery.sizeOf(context).width
        .clamp(280.0, 560.0)
        .toDouble();
    final menuMaximumHeight = (MediaQuery.sizeOf(context).height * .6)
        .clamp(240.0, 520.0)
        .toDouble();
    return _DetailSurface(
      key: const ValueKey('episode-media-summary'),
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        children: [
          _PlaybackDropdownMenu(
            rowKey: const ValueKey('playback-source-choice'),
            icon: Icons.movie_outlined,
            label: source.label,
            detail: source.description ?? _sourceVideoSubtitle(source),
            menuWidth: menuWidth,
            menuMaximumHeight: menuMaximumHeight,
            enabled: widget.sources.length > 1 && widget.onSelectSource != null,
            actions: [
              for (final option in widget.sources)
                CoveMenuAction(
                  key: ValueKey('playback-source-choice-${option.id}'),
                  label: option.label,
                  onPressed: () => _selectSource(option),
                  selected: option.id == source.id,
                  icon: Icons.movie_outlined,
                ),
            ],
          ),
          if (audioTracks.length > 1) ...[
            const Divider(height: 1, indent: 56, endIndent: 12),
            _PlaybackDropdownMenu(
              rowKey: const ValueKey('playback-audio-choice'),
              icon: Icons.music_note_rounded,
              label: audio?.label ?? context.l10n.text('服务端默认'),
              detail: audio?.description ?? context.l10n.text('音轨'),
              menuWidth: menuWidth,
              menuMaximumHeight: menuMaximumHeight,
              enabled: true,
              actions: [
                CoveMenuAction(
                  label: context.l10n.text('服务端默认'),
                  selected: widget.selectedAudioStreamIndex == null,
                  onPressed: () => _selectAudio(null),
                ),
                for (final option in audioTracks)
                  CoveMenuAction(
                    key: ValueKey('playback-audio-choice-${option.index}'),
                    label: option.label,
                    selected: option.index == widget.selectedAudioStreamIndex,
                    onPressed: () => _selectAudio(option),
                  ),
              ],
            ),
          ],
          if (subtitleTracks.isNotEmpty) ...[
            const Divider(height: 1, indent: 56, endIndent: 12),
            _PlaybackDropdownMenu(
              rowKey: const ValueKey('playback-subtitle-choice'),
              icon: Icons.closed_caption_outlined,
              label: subtitle?.label ?? context.l10n.text('关闭'),
              detail: subtitle?.description ?? context.l10n.text('字幕'),
              menuWidth: menuWidth,
              menuMaximumHeight: menuMaximumHeight,
              enabled: true,
              actions: [
                CoveMenuAction(
                  label: context.l10n.text('服务端默认'),
                  selected:
                      !widget.subtitleSelectionDisabled &&
                      widget.selectedSubtitleStreamIndex == null,
                  onPressed: widget.onUseServerDefaultSubtitle,
                ),
                CoveMenuAction(
                  label: context.l10n.text('关闭'),
                  selected: widget.subtitleSelectionDisabled,
                  onPressed: widget.onDisableSubtitle,
                ),
                for (final option in subtitleTracks)
                  CoveMenuAction(
                    key: ValueKey('playback-subtitle-choice-${option.index}'),
                    label: option.label,
                    selected:
                        option.index == widget.selectedSubtitleStreamIndex,
                    onPressed: () => _selectSubtitle(option),
                  ),
              ],
            ),
            if (hasSecondarySubtitle) ...[
              const Divider(height: 1, indent: 56, endIndent: 12),
              _PlaybackDropdownMenu(
                rowKey: const ValueKey('playback-secondary-subtitle-choice'),
                icon: Icons.subtitles_outlined,
                label: secondarySubtitle?.label ?? context.l10n.text('不启用副字幕'),
                detail: context.l10n.text('副字幕'),
                menuWidth: menuWidth,
                menuMaximumHeight: menuMaximumHeight,
                enabled: true,
                actions: [
                  CoveMenuAction(
                    label: context.l10n.text('不启用副字幕'),
                    selected:
                        widget.selectedSecondarySubtitleStreamIndex == null,
                    onPressed: () =>
                        widget.onSelectSecondarySubtitleTrack(null),
                  ),
                  for (final option in subtitleTracks)
                    CoveMenuAction(
                      key: ValueKey(
                        'playback-secondary-subtitle-choice-${option.index}',
                      ),
                      label: option.label,
                      selected:
                          option.index ==
                          widget.selectedSecondarySubtitleStreamIndex,
                      onPressed: option.index == primarySubtitleIndex
                          ? null
                          : () => widget.onSelectSecondarySubtitleTrack(option),
                    ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _PlaybackDropdownMenu extends StatelessWidget {
  const _PlaybackDropdownMenu({
    required this.rowKey,
    required this.icon,
    required this.label,
    required this.detail,
    required this.menuWidth,
    required this.menuMaximumHeight,
    required this.enabled,
    required this.actions,
  });

  final Key rowKey;
  final IconData icon;
  final String label;
  final String detail;
  final double menuWidth;
  final double menuMaximumHeight;
  final bool enabled;
  final List<CoveMenuAction> actions;

  // CoveMenuButton keeps an anchored Material MenuAnchor(...) backend on
  // Android Material while selecting Fluent Flyout or Cupertino actions elsewhere.
  @override
  Widget build(BuildContext context) => CoveMenuButton(
    minimumWidth: menuWidth,
    maximumHeight: menuMaximumHeight,
    actions: actions,
    builder: (context, onPressed, isOpen) => _PlaybackDropdownRow(
      key: rowKey,
      icon: icon,
      label: label,
      detail: detail,
      expanded: isOpen,
      onTap: enabled ? onPressed : null,
    ),
  );
}

class _PlaybackDropdownRow extends StatelessWidget {
  const _PlaybackDropdownRow({
    super.key,
    required this.icon,
    required this.label,
    required this.detail,
    required this.expanded,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String detail;
  final bool expanded;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fluentWindows =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.fluent;
    final content = ConstrainedBox(
      constraints: BoxConstraints(minHeight: fluentWindows ? 52 : 56),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Icon(icon, color: scheme.onSurfaceVariant),
            SizedBox(width: fluentWindows ? 12 : 16),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (detail.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (onTap != null)
              Icon(
                expanded
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
              ),
          ],
        ),
      ),
    );
    return Semantics(
      button: onTap != null,
      expanded: onTap == null ? null : expanded,
      label: '$label${detail.isEmpty ? '' : '，$detail'}',
      child: fluentWindows
          ? SizedBox(
              width: double.infinity,
              child: CoveButton(
                tone: CoveButtonTone.outlined,
                onPressed: onTap,
                child: content,
              ),
            )
          : CoveInteractiveSurface(
              onTap: onTap,
              semanticLabel: detail.isEmpty ? label : '$label, $detail',
              child: content,
            ),
    );
  }
}

String _sourceVideoSubtitle(PlaybackMediaSource source) {
  final bitrate = _bitrateLabel(source.bitrate);
  final values = <String>[
    if (source.width != null && source.height != null)
      '${source.width} × ${source.height}',
    if (source.videoCodec?.trim().isNotEmpty ?? false)
      source.videoCodec!.toUpperCase(),
    if (source.videoRange?.trim().isNotEmpty ?? false) source.videoRange!,
  ];
  if (source.videoFrameRate != null) {
    final frameRate = source.videoFrameRate!;
    values.add('${frameRate.toStringAsFixed(frameRate % 1 == 0 ? 0 : 3)} fps');
  }
  if (bitrate != null) values.add(bitrate);
  return values.isEmpty ? source.description ?? '' : values.join(' · ');
}
