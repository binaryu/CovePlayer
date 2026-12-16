part of 'player_page.dart';

class _PlayerControlSurface extends StatelessWidget {
  const _PlayerControlSurface({
    required this.child,
    this.radius = 18,
    this.surfaceColor,
  });

  final Widget child;
  final double radius;
  final Color? surfaceColor;

  @override
  Widget build(BuildContext context) {
    final cupertino =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    if (cupertino) {
      return CoveCupertinoMaterialSurface(
        borderRadius: BorderRadius.circular(radius),
        fallbackColor:
            surfaceColor ?? const Color(0xCC202124),
        borderColor: Colors.white.withValues(alpha: .14),
        liquid: true,
        frostedFallback: true,
        elevated: true,
        blur: 8,
        child: child,
      );
    }
    if (isWindowsDesktop) {
      return CoveWindowsGlassSurface(
        borderRadius: BorderRadius.circular(radius),
        color: surfaceColor ?? const Color(0xC810141D),
        borderColor: Colors.white.withValues(alpha: .14),
        blur: 18,
        shadows: const [
          BoxShadow(
            color: Color(0x80000000),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
        child: child,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: surfaceColor ?? const Color(0xCC202124),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: Colors.white.withValues(alpha: .14)),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 18)],
      ),
      child: child,
    );
  }
}

class _WindowsPlayerVolumeButton extends StatefulWidget {
  const _WindowsPlayerVolumeButton({
    required this.volume,
    required this.onChanged,
    required this.onToggleMute,
    required this.onOpenChanged,
  });

  final double volume;
  final ValueChanged<double> onChanged;
  final VoidCallback onToggleMute;
  final ValueChanged<bool> onOpenChanged;

  @override
  State<_WindowsPlayerVolumeButton> createState() =>
      _WindowsPlayerVolumeButtonState();
}

class _WindowsPlayerVolumeButtonState
    extends State<_WindowsPlayerVolumeButton> {
  final _controller = fluent.FlyoutController();
  late final ValueNotifier<double> _volume = ValueNotifier(widget.volume);
  bool _reportedOpen = false;

  void _syncOpenState(bool open) {
    if (_reportedOpen == open) return;
    _reportedOpen = open;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _reportedOpen == open) widget.onOpenChanged(open);
    });
  }

  @override
  void didUpdateWidget(covariant _WindowsPlayerVolumeButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_volume.value != widget.volume) _volume.value = widget.volume;
  }

  @override
  void dispose() {
    if (_reportedOpen) {
      _reportedOpen = false;
      final onOpenChanged = widget.onOpenChanged;
      WidgetsBinding.instance.addPostFrameCallback((_) => onOpenChanged(false));
    }
    _volume.dispose();
    _controller.dispose();
    super.dispose();
  }

  IconData _icon(double volume) => volume <= 0
      ? Icons.volume_off_rounded
      : volume < 34
      ? Icons.volume_mute_rounded
      : volume < 67
      ? Icons.volume_down_rounded
      : Icons.volume_up_rounded;

  void _showFlyout() {
    if (_controller.isOpen) {
      _controller.close();
      return;
    }
    final inheritedTheme = Theme.of(context);
    unawaited(
      _controller.showFlyout<void>(
        builder: (_) => Theme(
          data: inheritedTheme,
          child: CoveWindowsFluentTheme(
            child: fluent.FlyoutContent(
              color: const Color(0xEB222222),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
              ),
              constraints: const BoxConstraints.tightFor(width: 276, height: 54),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: ValueListenableBuilder<double>(
                valueListenable: _volume,
                builder: (context, volume, _) => Row(
                  children: [
                    fluent.Tooltip(
                      message: context.l10n.text(volume <= 0 ? '取消静音' : '静音'),
                      child: fluent.IconButton(
                        icon: Icon(_icon(volume), size: 18),
                        onPressed: widget.onToggleMute,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: fluent.Slider(
                        value: volume,
                        onChanged: (value) {
                          _volume.value = value;
                          widget.onChanged(value);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 34,
                      child: Text(
                        '${volume.round()}%',
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          fontSize: 12,
                          fontFeatures: [FontFeature.tabularFigures()],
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
    );
  }

  @override
  Widget build(BuildContext context) => CoveWindowsFluentTheme(
    child: AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        _syncOpenState(_controller.isOpen);
        return fluent.FlyoutTarget(
          controller: _controller,
          child: _PlayerOverlayIconButton(
            tooltip: context.l10n.text('音量'),
            icon: _icon(widget.volume),
            selected: _controller.isOpen,
            onPressed: _showFlyout,
          ),
        );
      },
    ),
  );
}

class _WindowsPlayerSpeedButton extends StatefulWidget {
  const _WindowsPlayerSpeedButton({
    required this.speed,
    required this.onChanged,
    required this.onOpenChanged,
  });

  final double speed;
  final ValueChanged<double> onChanged;
  final ValueChanged<bool> onOpenChanged;

  @override
  State<_WindowsPlayerSpeedButton> createState() =>
      _WindowsPlayerSpeedButtonState();
}

class _WindowsPlayerSpeedButtonState extends State<_WindowsPlayerSpeedButton> {
  static const _presets = <double>[
    0.5,
    0.75,
    1.0,
    1.25,
    1.5,
    2.0,
    2.5,
    3.0,
  ];

  final _controller = fluent.FlyoutController();
  late final ValueNotifier<double> _speed = ValueNotifier(widget.speed);
  bool _reportedOpen = false;

  void _syncOpenState(bool open) {
    if (_reportedOpen == open) return;
    _reportedOpen = open;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _reportedOpen == open) widget.onOpenChanged(open);
    });
  }

  @override
  void didUpdateWidget(covariant _WindowsPlayerSpeedButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_speed.value != widget.speed) _speed.value = widget.speed;
  }

  @override
  void dispose() {
    if (_reportedOpen) {
      _reportedOpen = false;
      final onOpenChanged = widget.onOpenChanged;
      WidgetsBinding.instance.addPostFrameCallback((_) => onOpenChanged(false));
    }
    _speed.dispose();
    _controller.dispose();
    super.dispose();
  }

  String _formatSpeed(double value) =>
      '${value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}×';

  void _applySpeed(double next) {
    final clamped = (next.clamp(playerMinimumSpeed, playerMaximumSpeed))
        .toDouble();
    final rounded = (clamped * 100).round() / 100;
    _speed.value = rounded;
    widget.onChanged(rounded);
  }

  void _showFlyout() {
    if (_controller.isOpen) {
      _controller.close();
      return;
    }
    final inheritedTheme = Theme.of(context);
    unawaited(
      _controller.showFlyout<void>(
        builder: (_) => Theme(
          data: inheritedTheme,
          child: CoveWindowsFluentTheme(
            child: Builder(
              builder: (context) {
                final fluentTheme = fluent.FluentTheme.of(context);
                final text = context.l10n;
                return fluent.FlyoutContent(
                color: const Color(0xEB222222),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
                ),
                constraints: const BoxConstraints(maxWidth: 314),
                padding: const EdgeInsets.all(14),
                child: ValueListenableBuilder<double>(
                  valueListenable: _speed,
                  builder: (context, currentSpeed, _) => Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text(
                            text.text('播放速度'),
                            style: fluentTheme.typography.bodyStrong,
                          ),
                          const Spacer(),
                          Text(
                            _formatSpeed(currentSpeed),
                            style: fluentTheme.typography.bodyStrong?.copyWith(
                              color: fluentTheme.accentColor.defaultBrushFor(
                                fluentTheme.brightness,
                              ),
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final preset in _presets)
                            (currentSpeed - preset).abs() < 0.01
                                ? fluent.FilledButton(
                                    onPressed: () => _applySpeed(preset),
                                    child: Text(_formatSpeed(preset)),
                                  )
                                : fluent.Button(
                                    onPressed: () => _applySpeed(preset),
                                    child: Text(_formatSpeed(preset)),
                                  ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      fluent.Slider(
                        min: playerMinimumSpeed,
                        max: playerMaximumSpeed,
                        value: currentSpeed.clamp(
                          playerMinimumSpeed,
                          playerMaximumSpeed,
                        ),
                        onChanged: _applySpeed,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          fluent.Button(
                            onPressed: () => _applySpeed(currentSpeed - 0.1),
                            child: const Text('-0.1×'),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: fluent.Button(
                              onPressed: () => _applySpeed(1.0),
                              child: Text(text.text('重置 1×')),
                            ),
                          ),
                          const SizedBox(width: 6),
                          fluent.Button(
                            onPressed: () => _applySpeed(currentSpeed + 0.1),
                            child: const Text('+0.1×'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => CoveWindowsFluentTheme(
    child: AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        _syncOpenState(_controller.isOpen);
        return fluent.FlyoutTarget(
          controller: _controller,
          child: _PlayerOverlayIconButton(
            key: const ValueKey('windows-player-speed-button'),
            tooltip: context.l10n.text('倍速'),
            label: _formatSpeed(widget.speed),
            labelFontSize: 11,
            selected: _controller.isOpen || (widget.speed - 1.0).abs() >= 0.01,
            onPressed: _showFlyout,
          ),
        );
      },
    ),
  );
}

class _WindowsPlayerTracksButton extends StatefulWidget {
  const _WindowsPlayerTracksButton({
    required this.trackRevision,
    required this.currentAudioTracks,
    required this.currentSubtitleTracks,
    required this.onSelectAudio,
    required this.onSelectSubtitle,
    required this.onOpenFullSubtitleSettings,
    required this.onOpenChanged,
  });

  final ValueListenable<int> trackRevision;
  final List<_Track> Function() currentAudioTracks;
  final List<_Track> Function() currentSubtitleTracks;
  final ValueChanged<_Track?> onSelectAudio;
  final ValueChanged<_Track?> onSelectSubtitle;
  final VoidCallback onOpenFullSubtitleSettings;
  final ValueChanged<bool> onOpenChanged;

  @override
  State<_WindowsPlayerTracksButton> createState() =>
      _WindowsPlayerTracksButtonState();
}

class _WindowsPlayerTracksButtonState
    extends State<_WindowsPlayerTracksButton> {
  final _controller = fluent.FlyoutController();
  bool _reportedOpen = false;

  void _syncOpenState(bool open) {
    if (_reportedOpen == open) return;
    _reportedOpen = open;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _reportedOpen == open) widget.onOpenChanged(open);
    });
  }

  @override
  void dispose() {
    if (_reportedOpen) {
      _reportedOpen = false;
      final onOpenChanged = widget.onOpenChanged;
      WidgetsBinding.instance.addPostFrameCallback((_) => onOpenChanged(false));
    }
    _controller.dispose();
    super.dispose();
  }

  void _showFlyout() {
    if (_controller.isOpen) {
      _controller.close();
      return;
    }
    final inheritedTheme = Theme.of(context);
    unawaited(
      _controller.showFlyout<void>(
        builder: (flyoutContext) => Theme(
          data: inheritedTheme,
          child: CoveWindowsFluentTheme(
            child: Builder(
              builder: (context) {
                final fluentTheme = fluent.FluentTheme.of(context);
                final text = context.l10n;
                return fluent.FlyoutContent(
                color: const Color(0xEB222222),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
                ),
                constraints: const BoxConstraints(
                  maxWidth: 344,
                  maxHeight: 420,
                ),
                padding: const EdgeInsets.all(12),
                child: ValueListenableBuilder<int>(
                  valueListenable: widget.trackRevision,
                  builder: (context, _, _) {
                    final audios = widget.currentAudioTracks();
                    final subtitles = widget.currentSubtitleTracks();
                    final anySubSelected = subtitles.any((t) => t.selected);
                    return SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (audios.isNotEmpty) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(6, 2, 6, 6),
                              child: Text(
                                text.text('音轨'),
                                style: fluentTheme.typography.bodyStrong,
                              ),
                            ),
                            for (final track in audios)
                              _WindowsFlyoutTrackRow(
                                label: track.label,
                                subtitle: track.language,
                                selected: track.selected,
                                onPressed: () => widget.onSelectAudio(track),
                              ),
                            const SizedBox(height: 10),
                          ],
                          Padding(
                            padding: const EdgeInsets.fromLTRB(6, 2, 6, 6),
                            child: Text(
                              text.text('字幕'),
                              style: fluentTheme.typography.bodyStrong,
                            ),
                          ),
                          _WindowsFlyoutTrackRow(
                            label: text.text('关闭字幕'),
                            subtitle: null,
                            selected: !anySubSelected,
                            onPressed: () => widget.onSelectSubtitle(null),
                          ),
                          for (final track in subtitles)
                            _WindowsFlyoutTrackRow(
                              label: track.label,
                              subtitle: track.language,
                              selected: track.selected,
                              onPressed: () => widget.onSelectSubtitle(track),
                            ),
                          const SizedBox(height: 8),
                          fluent.Button(
                            onPressed: () {
                              _controller.close();
                              widget.onOpenFullSubtitleSettings();
                            },
                            child: Text(text.text('更多字幕与双语设置')),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => CoveWindowsFluentTheme(
    child: AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        _syncOpenState(_controller.isOpen);
        final hasSub = widget.currentSubtitleTracks().any((t) => t.selected);
        return fluent.FlyoutTarget(
          controller: _controller,
          child: _PlayerOverlayIconButton(
            key: const ValueKey('windows-player-tracks-button'),
            tooltip: context.l10n.text('音轨与字幕'),
            icon: hasSub
                ? Icons.closed_caption_rounded
                : Icons.closed_caption_outlined,
            selected: _controller.isOpen || hasSub,
            onPressed: _showFlyout,
          ),
        );
      },
    ),
  );
}

class _WindowsFlyoutTrackRow extends StatelessWidget {
  const _WindowsFlyoutTrackRow({
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final String? subtitle;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    return fluent.HoverButton(
      onPressed: onPressed,
      builder: (context, states) => Container(
        margin: const EdgeInsets.symmetric(vertical: 1),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? fluentTheme.accentColor
                    .defaultBrushFor(fluentTheme.brightness)
                    .withValues(alpha: 0.14)
              : states.isHovered
              ? fluentTheme.resources.subtleFillColorSecondary
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 18,
              child: selected
                  ? Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: fluentTheme.accentColor.defaultBrushFor(
                        fluentTheme.brightness,
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: fluentTheme.typography.body,
              ),
            ),
            if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
              const SizedBox(width: 8),
              Text(
                subtitle!,
                style: fluentTheme.typography.caption?.copyWith(
                  color: fluentTheme.resources.textFillColorSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WindowsPlayerMediaInfoButton extends StatefulWidget {
  const _WindowsPlayerMediaInfoButton({
    required this.currentSnapshot,
    required this.currentSpeed,
    required this.clock,
    required this.statisticsVisible,
    required this.onToggleStatisticsOverlay,
    required this.onOpenChanged,
  });

  final PlaybackInspectorSnapshot Function() currentSnapshot;
  final double Function() currentSpeed;
  final String Function(Duration) clock;
  final bool Function() statisticsVisible;
  final VoidCallback onToggleStatisticsOverlay;
  final ValueChanged<bool> onOpenChanged;

  @override
  State<_WindowsPlayerMediaInfoButton> createState() =>
      _WindowsPlayerMediaInfoButtonState();
}

class _WindowsPlayerMediaInfoButtonState
    extends State<_WindowsPlayerMediaInfoButton> {
  final _controller = fluent.FlyoutController();
  bool _reportedOpen = false;

  void _syncOpenState(bool open) {
    if (_reportedOpen == open) return;
    _reportedOpen = open;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _reportedOpen == open) widget.onOpenChanged(open);
    });
  }

  @override
  void dispose() {
    if (_reportedOpen) {
      _reportedOpen = false;
      final onOpenChanged = widget.onOpenChanged;
      WidgetsBinding.instance.addPostFrameCallback((_) => onOpenChanged(false));
    }
    _controller.dispose();
    super.dispose();
  }

  void _showFlyout() {
    if (_controller.isOpen) {
      _controller.close();
      return;
    }
    final inheritedTheme = Theme.of(context);
    unawaited(
      _controller.showFlyout<void>(
        builder: (flyoutContext) => Theme(
          data: inheritedTheme,
          child: CoveWindowsFluentTheme(
            child: _WindowsMediaInfoFlyoutBody(
              currentSnapshot: widget.currentSnapshot,
              currentSpeed: widget.currentSpeed,
              clock: widget.clock,
              statisticsVisible: widget.statisticsVisible,
              onToggleStatisticsOverlay: () {
                _controller.close();
                widget.onToggleStatisticsOverlay();
              },
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => CoveWindowsFluentTheme(
    child: AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        _syncOpenState(_controller.isOpen);
        return fluent.FlyoutTarget(
          controller: _controller,
          child: _PlayerOverlayIconButton(
            key: const ValueKey('windows-player-media-info-button'),
            tooltip: context.l10n.text('媒体信息'),
            icon: Icons.info_outline_rounded,
            selected: _controller.isOpen || widget.statisticsVisible(),
            onPressed: _showFlyout,
          ),
        );
      },
    ),
  );
}

class _WindowsMediaInfoFlyoutBody extends StatefulWidget {
  const _WindowsMediaInfoFlyoutBody({
    required this.currentSnapshot,
    required this.currentSpeed,
    required this.clock,
    required this.statisticsVisible,
    required this.onToggleStatisticsOverlay,
  });

  final PlaybackInspectorSnapshot Function() currentSnapshot;
  final double Function() currentSpeed;
  final String Function(Duration) clock;
  final bool Function() statisticsVisible;
  final VoidCallback onToggleStatisticsOverlay;

  @override
  State<_WindowsMediaInfoFlyoutBody> createState() =>
      _WindowsMediaInfoFlyoutBodyState();
}

class _WindowsMediaInfoFlyoutBodyState
    extends State<_WindowsMediaInfoFlyoutBody> {
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _refreshTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  String _formatBitrate(int? bitrate) {
    if (bitrate == null || bitrate <= 0) return '—';
    if (bitrate >= 1000000) {
      return '${(bitrate / 1000000).toStringAsFixed(1)} Mbps';
    }
    return '${(bitrate / 1000).round()} kbps';
  }

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    final text = context.l10n;
    final snap = widget.currentSnapshot();
    final rows = <(String, String)>[
      (text.text('播放内核'), '${snap.engine} · ${snap.playMethod}'),
      if (snap.videoResolution != null || snap.videoCodec != null)
        (
          text.text('视频'),
          [
            if (snap.videoResolution != null) snap.videoResolution!,
            if (snap.videoCodec != null) snap.videoCodec!.toUpperCase(),
            if (snap.videoFrameRate != null)
              '${snap.videoFrameRate!.toStringAsFixed(snap.videoFrameRate! == snap.videoFrameRate!.roundToDouble() ? 0 : 2)} fps',
            if (snap.videoHdrFormat != null && snap.videoHdrFormat!.isNotEmpty)
              snap.videoHdrFormat!,
          ].join(' · '),
        ),
      if (snap.videoDecoder != null || snap.videoBitrate != null)
        (
          text.text('解码与码率'),
          [
            if (snap.videoDecoder != null) snap.videoDecoder!,
            if (snap.videoBitrate != null) _formatBitrate(snap.videoBitrate),
          ].join(' · '),
        ),
      if (snap.audioCodec != null || snap.audioOutput != null)
        (
          text.text('音频'),
          [
            if (snap.audioCodec != null) snap.audioCodec!.toUpperCase(),
            if (snap.audioOutput != null) snap.audioOutput!,
          ].join(' · '),
        ),
      (
        text.text('进度与缓冲'),
        '${widget.clock(snap.position)} / ${widget.clock(snap.duration)} · 缓冲 ${widget.clock(snap.bufferAhead)}',
      ),
      if (snap.droppedFrames != null)
        (text.text('丢帧'), '${snap.droppedFrames}'),
    ];
    return fluent.FlyoutContent(
      color: const Color(0xEB222222),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
      ),
      constraints: const BoxConstraints(maxWidth: 364),
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                text.text('实时媒体信息'),
                style: fluentTheme.typography.bodyStrong,
              ),
              const Spacer(),
              Text(
                '${widget.currentSpeed().toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}×',
                style: fluentTheme.typography.caption?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 82,
                    child: Text(
                      row.$1,
                      style: fluentTheme.typography.caption?.copyWith(
                        color: fluentTheme.resources.textFillColorSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      row.$2,
                      style: fluentTheme.typography.caption?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          fluent.Button(
            onPressed: widget.onToggleStatisticsOverlay,
            child: Text(
              text.text(
                widget.statisticsVisible() ? '隐藏常驻播放信息' : '固定显示播放信息',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WindowsPlayerEngineBadgeButton extends StatefulWidget {
  const _WindowsPlayerEngineBadgeButton({
    required this.engineLabel,
    required this.onPressed,
  });

  final String engineLabel;
  final VoidCallback onPressed;

  @override
  State<_WindowsPlayerEngineBadgeButton> createState() =>
      _WindowsPlayerEngineBadgeButtonState();
}

class _WindowsPlayerEngineBadgeButtonState
    extends State<_WindowsPlayerEngineBadgeButton> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: context.l10n.text('切换播放内核'),
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        key: const ValueKey('windows-player-engine-switch'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration: BoxDecoration(
            color: _hovered
                ? Colors.white.withValues(alpha: 0.18)
                : Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: Colors.white.withValues(alpha: _hovered ? 0.28 : 0.14),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.engineLabel,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(width: 2),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 14,
                color: Colors.white70,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _WindowsPlayerBottomInfoCard extends StatefulWidget {
  const _WindowsPlayerBottomInfoCard({
    required this.title,
    required this.subtitle,
    required this.currentSnapshot,
    required this.currentSpeed,
    required this.clock,
    required this.statisticsVisible,
    required this.onToggleStatisticsOverlay,
    required this.onOpenChanged,
  });

  final String title;
  final String subtitle;
  final PlaybackInspectorSnapshot Function() currentSnapshot;
  final double Function() currentSpeed;
  final String Function(Duration) clock;
  final bool Function() statisticsVisible;
  final VoidCallback onToggleStatisticsOverlay;
  final ValueChanged<bool> onOpenChanged;

  @override
  State<_WindowsPlayerBottomInfoCard> createState() =>
      _WindowsPlayerBottomInfoCardState();
}

class _WindowsPlayerBottomInfoCardState
    extends State<_WindowsPlayerBottomInfoCard> {
  final _controller = fluent.FlyoutController();
  var _hovered = false;
  var _reportedOpen = false;

  void _syncOpenState(bool open) {
    if (_reportedOpen == open) return;
    _reportedOpen = open;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _reportedOpen == open) widget.onOpenChanged(open);
    });
  }

  @override
  void dispose() {
    if (_reportedOpen) {
      _reportedOpen = false;
      final onOpenChanged = widget.onOpenChanged;
      WidgetsBinding.instance.addPostFrameCallback((_) => onOpenChanged(false));
    }
    _controller.dispose();
    super.dispose();
  }

  void _showFlyout() {
    if (_controller.isOpen) {
      _controller.close();
      return;
    }
    final inheritedTheme = Theme.of(context);
    unawaited(
      _controller.showFlyout<void>(
        builder: (_) => Theme(
          data: inheritedTheme,
          child: CoveWindowsFluentTheme(
            child: _WindowsMediaInfoFlyoutBody(
              currentSnapshot: widget.currentSnapshot,
              currentSpeed: widget.currentSpeed,
              clock: widget.clock,
              statisticsVisible: widget.statisticsVisible,
              onToggleStatisticsOverlay: () {
                _controller.close();
                widget.onToggleStatisticsOverlay();
              },
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => CoveWindowsFluentTheme(
    child: AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        _syncOpenState(_controller.isOpen);
        return fluent.FlyoutTarget(
          controller: _controller,
          child: Tooltip(
            message: context.l10n.text('播放信息'),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              child: GestureDetector(
                key: const ValueKey('windows-player-bottom-info-card'),
                behavior: HitTestBehavior.opaque,
                onTap: _showFlyout,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  decoration: BoxDecoration(
                    color: _hovered || _controller.isOpen
                        ? const Color(0xB8202020)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.white.withValues(
                        alpha: _hovered || _controller.isOpen ? 0.22 : 0,
                      ),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (widget.subtitle.trim().isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          widget.subtitle.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: 13,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _WindowsPlayerOsdPill extends StatelessWidget {
  const _WindowsPlayerOsdPill({
    required this.message,
    required this.severity,
    this.action,
    required this.onDismiss,
  });

  final String message;
  final CoveFeedbackSeverity severity;
  final CoveFeedbackAction? action;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final (icon, accent) = switch (severity) {
      CoveFeedbackSeverity.error => (
        Icons.error_outline_rounded,
        const Color(0xFFFF6B6B),
      ),
      CoveFeedbackSeverity.warning => (
        Icons.warning_amber_rounded,
        const Color(0xFFF5B742),
      ),
      CoveFeedbackSeverity.success => (
        Icons.check_circle_outline_rounded,
        const Color(0xFF51CF66),
      ),
      CoveFeedbackSeverity.info => (
        Icons.info_outline_rounded,
        Colors.white,
      ),
    };
    return CoveWindowsGlassSurface(
      key: const ValueKey('windows-player-osd-pill'),
      color: const Color(0xE618181B),
      borderColor: Colors.white.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(999),
      blur: 20,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      shadows: const [
        BoxShadow(
          color: Color(0x88000000),
          blurRadius: 20,
          offset: Offset(0, 6),
        ),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: accent),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (action != null) ...[
              const SizedBox(width: 10),
              fluent.Button(
                onPressed: () {
                  onDismiss();
                  action!.onPressed();
                },
                style: fluent.ButtonStyle(
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  ),
                  backgroundColor: WidgetStatePropertyAll(
                    Colors.white.withValues(alpha: 0.14),
                  ),
                ),
                child: Text(
                  action!.label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            if (severity == CoveFeedbackSeverity.error || action != null) ...[
              const SizedBox(width: 6),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: onDismiss,
                  child: const Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: Colors.white70,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WindowsPlayerInteractiveTimeline extends StatefulWidget {
  const _WindowsPlayerInteractiveTimeline({
    required this.position,
    required this.maximum,
    required this.bufferedPosition,
    required this.canSeek,
    required this.clock,
    required this.danmakuHeatmap,
    required this.danmakuHeatmapStyle,
    required this.timelineChapters,
    required this.onSeekStart,
    required this.onSeekChanged,
    required this.onSeekEnd,
    required this.onSelectTimelinePosition,
    this.onLoadHoverThumbnail,
  });

  final double position;
  final double maximum;
  final double bufferedPosition;
  final bool canSeek;
  final String Function(Duration) clock;
  final List<double> danmakuHeatmap;
  final DanmakuHeatmapStyle danmakuHeatmapStyle;
  final List<PlayerTimelineChapter> timelineChapters;
  final VoidCallback onSeekStart;
  final ValueChanged<double> onSeekChanged;
  final ValueChanged<double> onSeekEnd;
  final ValueChanged<Duration> onSelectTimelinePosition;
  final Future<Uint8List?> Function(Duration, bool Function())?
      onLoadHoverThumbnail;

  @override
  State<_WindowsPlayerInteractiveTimeline> createState() =>
      _WindowsPlayerInteractiveTimelineState();
}

class _WindowsPlayerInteractiveTimelineState
    extends State<_WindowsPlayerInteractiveTimeline> {
  double? _hoverLocalX;
  Timer? _thumbnailTimer;
  Uint8List? _hoverThumbnail;
  int _hoverGeneration = 0;

  @override
  void didUpdateWidget(covariant _WindowsPlayerInteractiveTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onLoadHoverThumbnail == null) {
      _cancelHoverThumbnail();
      _hoverThumbnail = null;
    }
  }

  @override
  void dispose() {
    _cancelHoverThumbnail();
    super.dispose();
  }

  void _cancelHoverThumbnail() {
    _thumbnailTimer?.cancel();
    _thumbnailTimer = null;
    _hoverGeneration++;
  }

  void _scheduleHoverThumbnail(Duration hoverDuration) {
    final loader = widget.onLoadHoverThumbnail;
    _cancelHoverThumbnail();
    if (loader == null) return;
    final generation = _hoverGeneration;
    bool isCurrent() =>
        mounted && _hoverLocalX != null && generation == _hoverGeneration;
    _thumbnailTimer = Timer(const Duration(milliseconds: 80), () async {
      try {
        final bytes = await loader(hoverDuration, isCurrent);
        if (!isCurrent()) return;
        setState(() => _hoverThumbnail = bytes);
      } on Object {
        // Hover preview frames are optional enhancements.
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final hovered = _hoverLocalX != null && widget.maximum > 0;
    final trackHeight = hovered ? 5.5 : 3.5;
    final thumbRadius = hovered ? 7.0 : 5.5;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        const inset = 12.0;
        final usable = (width - inset * 2).clamp(1.0, double.infinity);
        Duration durationForLocalX(double localX) {
          final ratio = ((localX - inset) / usable).clamp(0.0, 1.0);
          return Duration(milliseconds: (widget.maximum * ratio).round());
        }

        final hoverDuration = _hoverLocalX == null
            ? Duration.zero
            : durationForLocalX(_hoverLocalX!);
        final hoverChapter = hovered
            ? activePlayerTimelineChapter(
                widget.timelineChapters,
                hoverDuration,
              )
            : null;
        final hasThumbnail = _hoverThumbnail != null;
        final halfWidth = hasThumbnail ? 90.0 : 72.0;
        final previewWidth = halfWidth * 2;
        final previewX = _hoverLocalX == null
            ? 0.0
            : (_hoverLocalX! - halfWidth).clamp(
                0.0,
                (width - previewWidth).clamp(0.0, width),
              );

        return MouseRegion(
          onHover: (event) {
            final localX = event.localPosition.dx;
            setState(() => _hoverLocalX = localX);
            if (widget.maximum > 0 && widget.onLoadHoverThumbnail != null) {
              _scheduleHoverThumbnail(durationForLocalX(localX));
            }
          },
          onExit: (_) {
            _cancelHoverThumbnail();
            setState(() {
              _hoverLocalX = null;
              _hoverThumbnail = null;
            });
          },
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: trackHeight,
              activeTrackColor: Colors.white,
              inactiveTrackColor: Colors.white.withValues(alpha: 0.22),
              secondaryActiveTrackColor: Colors.white.withValues(alpha: 0.36),
              thumbColor: Colors.white,
              thumbShape: RoundSliderThumbShape(enabledThumbRadius: thumbRadius),
              overlayColor: Colors.white24,
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 13),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                if (hovered)
                  Positioned(
                    left: previewX,
                    top: hasThumbnail ? -142 : -42,
                    child: IgnorePointer(
                      child: CoveWindowsGlassSurface(
                        key: const ValueKey(
                          'windows-player-timeline-hover-preview',
                        ),
                        color: const Color(0xE818181B),
                        borderColor: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                        blur: 14,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_hoverThumbnail != null) ...[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: Image.memory(
                                  _hoverThumbnail!,
                                  width: 160,
                                  height: 90,
                                  fit: BoxFit.cover,
                                  gaplessPlayback: true,
                                ),
                              ),
                              const SizedBox(height: 6),
                            ],
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (hoverChapter != null) ...[
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 160,
                                    ),
                                    child: Text(
                                      hoverChapter.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                Text(
                                  widget.clock(hoverDuration),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (widget.danmakuHeatmap.isNotEmpty)
                  Positioned.fill(
                    left: 12,
                    right: 12,
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: _DanmakuHeatmapPainter(
                          values: widget.danmakuHeatmap,
                          trackHeight: trackHeight,
                          style: widget.danmakuHeatmapStyle,
                        ),
                      ),
                    ),
                  ),
                Slider(
                  value: widget.position,
                  max: widget.maximum,
                  secondaryTrackValue: widget.bufferedPosition,
                  onChangeStart: widget.canSeek ? (_) => widget.onSeekStart() : null,
                  onChanged: widget.canSeek ? widget.onSeekChanged : null,
                  onChangeEnd: widget.canSeek ? widget.onSeekEnd : null,
                ),
                if (widget.timelineChapters.isNotEmpty)
                  Positioned.fill(
                    child: _TimelineChapterMarkers(
                      chapters: widget.timelineChapters,
                      position: widget.position,
                      maximum: widget.maximum,
                      onSelect: widget.onSelectTimelinePosition,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
