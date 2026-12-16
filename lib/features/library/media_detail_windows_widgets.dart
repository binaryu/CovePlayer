part of 'media_detail_page.dart';

class _WindowsDetailHeroSkeleton extends StatelessWidget {
  const _WindowsDetailHeroSkeleton({required this.fallbackColor});

  final Color fallbackColor;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final block = CoveWindowsFluentTokens.contentSurfaceSecondary(brightness);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Container(
          width: 180,
          height: 270,
          decoration: BoxDecoration(
            color: block,
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        const SizedBox(width: 24),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 260,
                height: 36,
                decoration: BoxDecoration(
                  color: block,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: 320,
                height: 18,
                decoration: BoxDecoration(
                  color: block,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: 480,
                height: 44,
                decoration: BoxDecoration(
                  color: block,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    width: 196,
                    height: 52,
                    decoration: BoxDecoration(
                      color: block,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 180,
                    height: 52,
                    decoration: BoxDecoration(
                      color: block,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

List<String> _sourceTechnicalBadges(PlaybackMediaSource? source) {
  if (source == null) return const [];
  final badges = <String>[];

  final width = source.width ?? 0;
  final height = source.height ?? 0;
  if (width >= 3800 || height >= 2000) {
    badges.add('4K');
  } else if (width >= 2400 || height >= 1400) {
    badges.add('2K');
  } else if (width >= 1800 || height >= 1000) {
    badges.add('1080P');
  } else if (width >= 1200 || height >= 700) {
    badges.add('720P');
  }

  final hdrRaw = '${source.videoRangeType ?? ''} ${source.videoRange ?? ''}'
      .trim()
      .toLowerCase();
  if (hdrRaw.contains('dovi') || hdrRaw.contains('dolby')) {
    badges.add('Dolby Vision');
  } else if (hdrRaw.contains('hdr10+')) {
    badges.add('HDR10+');
  } else if (hdrRaw.contains('hdr10')) {
    badges.add('HDR10');
  } else if (hdrRaw.contains('hlg')) {
    badges.add('HLG');
  } else if (hdrRaw.contains('hdr')) {
    badges.add('HDR');
  }

  final codec = source.videoCodec?.trim().toUpperCase();
  if (codec != null && codec.isNotEmpty) {
    badges.add(codec == 'H265' ? 'HEVC' : codec);
  }
  return badges;
}

class _WindowsDetailMetadata extends StatelessWidget {
  const _WindowsDetailMetadata({required this.detail, this.selectedSource});

  final MediaDetail detail;
  final PlaybackMediaSource? selectedSource;

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final secondary = fluentTheme.resources.textFillColorSecondary;
    final duration = _mediaDurationLabel(detail);
    final infoParts = <String>[
      ?detail.year?.toString(),
      ?duration,
      if (detail.genres.isNotEmpty) detail.genres.take(3).join(' / '),
    ];
    final techBadges = _sourceTechnicalBadges(selectedSource);
    return DefaultTextStyle.merge(
      style: fluentTheme.typography.body?.copyWith(
        color: secondary,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (detail.rating != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.star_rounded,
                      size: 16,
                      color: Color(0xFFF5B742),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      detail.rating!.toStringAsFixed(1),
                      style: fluentTheme.typography.bodyStrong?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              if (detail.officialRating?.trim().isNotEmpty == true)
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.22)
                          : Colors.black.withValues(alpha: 0.18),
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1.5,
                    ),
                    child: Text(
                      detail.officialRating!.trim(),
                      style: fluentTheme.typography.caption?.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              if (infoParts.isNotEmpty) Text(infoParts.join(' · ')),
            ],
          ),
          if (techBadges.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              key: const ValueKey('windows-detail-tech-badges'),
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final badge in techBadges)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.12)
                            : Colors.black.withValues(alpha: 0.08),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2.5,
                      ),
                      child: Text(
                        badge,
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.1,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.2,
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.88)
                              : const Color(0xFF262626),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _WindowsDetailPlaybackControls extends StatelessWidget {
  const _WindowsDetailPlaybackControls({
    required this.sources,
    required this.selectedSource,
    required this.selectedAudioStreamIndex,
    required this.selectedSubtitleStreamIndex,
    required this.selectedSecondarySubtitleStreamIndex,
    required this.subtitleSelectionDisabled,
    required this.isStartingPlayback,
    required this.hasResume,
    required this.onPlay,
    required this.onSelectSource,
    required this.onSelectAudioTrack,
    required this.onSelectSubtitleTrack,
    required this.onUseServerDefaultSubtitle,
    required this.onDisableSubtitle,
    required this.onSelectSecondarySubtitleTrack,
  });

  final List<PlaybackMediaSource> sources;
  final PlaybackMediaSource? selectedSource;
  final int? selectedAudioStreamIndex;
  final int? selectedSubtitleStreamIndex;
  final int? selectedSecondarySubtitleStreamIndex;
  final bool subtitleSelectionDisabled;
  final bool isStartingPlayback;
  final bool hasResume;
  final ValueChanged<bool>? onPlay;
  final ValueChanged<PlaybackMediaSource>? onSelectSource;
  final ValueChanged<PlaybackMediaStream?> onSelectAudioTrack;
  final ValueChanged<PlaybackMediaStream?> onSelectSubtitleTrack;
  final VoidCallback onUseServerDefaultSubtitle;
  final VoidCallback onDisableSubtitle;
  final ValueChanged<PlaybackMediaStream?> onSelectSecondarySubtitleTrack;

  PlaybackMediaStream? _trackAt(List<PlaybackMediaStream> tracks, int? index) =>
      tracks.where((track) => track.index == index).firstOrNull;

  PlaybackMediaStream? _defaultTrack(List<PlaybackMediaStream> tracks) =>
      tracks.where((track) => track.isDefault).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final source = selectedSource;
    final audioTracks = source?.selectableAudioTracks ?? const [];
    final subtitleTracks = source?.selectableSubtitleTracks ?? const [];
    final audio = source == null
        ? null
        : _trackAt(audioTracks, selectedAudioStreamIndex) ??
              _defaultTrack(audioTracks);
    final subtitle = source == null || subtitleSelectionDisabled
        ? null
        : _trackAt(subtitleTracks, selectedSubtitleStreamIndex) ??
              _defaultTrack(subtitleTracks);
    final secondarySubtitle = source == null
        ? null
        : _trackAt(subtitleTracks, selectedSecondarySubtitleStreamIndex);
    final hasSecondarySubtitle = subtitleTracks.length > 1;
    final menuMaximumHeight = (MediaQuery.heightOf(context) * .6)
        .clamp(240.0, 520.0)
        .toDouble();
    final sourceLabel = source?.label ?? text.text('自动选择');
    final sourceDetail = source == null
        ? text.text('播放时协商')
        : source.description ?? _sourceVideoSubtitle(source);

    final fluentTheme = fluent.FluentTheme.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryFill = isDark
        ? const Color(0xFFF3F3F3)
        : const Color(0xFF1F1F1F);
    final primaryHoverFill = isDark
        ? const Color(0xFFFFFFFF)
        : const Color(0xFF333333);
    final primarySecondaryFill = isDark
        ? const Color(0xFFE4E4E4)
        : const Color(0xFF2B2B2B);
    final primaryForeground = isDark
        ? const Color(0xFF141414)
        : Colors.white;
    final primarySecondary = isDark
        ? const Color(0xFF4A4A4A)
        : Colors.white.withValues(alpha: 0.78);

    return Wrap(
      key: const ValueKey('windows-detail-playback-controls'),
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        fluent.SplitButton(
          key: const ValueKey('playback-source-choice'),
          enabled: onPlay != null && !isStartingPlayback,
          onInvoked: onPlay == null || isStartingPlayback
              ? null
              : () => onPlay!(false),
          secondaryBuilder: (context, showFlyout, flyoutController) =>
              fluent.HoverButton(
                onPressed: onPlay == null || isStartingPlayback
                    ? null
                    : showFlyout,
                builder: (context, states) => fluent.FlyoutTarget(
                  controller: flyoutController,
                  child: Container(
                    color: states.isHovered || flyoutController.isOpen
                        ? primaryHoverFill
                        : primarySecondaryFill,
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 10,
                    ),
                    alignment: Alignment.center,
                    child: AnimatedOpacity(
                      duration: fluentTheme.fastAnimationDuration,
                      opacity: flyoutController.isOpen ? 0.5 : 1,
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: primaryForeground,
                      ),
                    ),
                  ),
                ),
              ),
          flyout: CoveWindowsFluentTheme(
            child: fluent.MenuFlyout(
              items: sources.isEmpty
                  ? [
                      fluent.MenuFlyoutItem(
                        text: Text(text.text('自动选择')),
                        onPressed: null,
                      ),
                    ]
                  : [
                      for (final option in sources)
                        fluent.MenuFlyoutItem(
                          key: ValueKey('playback-source-choice-${option.id}'),
                          leading: const Icon(Icons.movie_outlined, size: 17),
                          text: Text(option.label),
                          selected: option.id == source?.id,
                          onPressed: onSelectSource == null
                              ? null
                              : () => onSelectSource!(option),
                        ),
                    ],
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(color: primaryFill),
            child: SizedBox(
              width: 196,
              height: 48,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Row(
                  children: [
                    if (isStartingPlayback)
                      SizedBox.square(
                        dimension: 16,
                        child: fluent.ProgressRing(
                          strokeWidth: 2,
                          activeColor: primaryForeground,
                        ),
                      )
                    else
                      Icon(
                        Icons.play_arrow_rounded,
                        size: 20,
                        color: primaryForeground,
                      ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            text.text(hasResume ? '继续播放' : '开始播放'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: fluentTheme.typography.bodyStrong?.copyWith(
                              color: primaryForeground,
                            ),
                          ),
                          Text(
                            sourceDetail.isEmpty
                                ? sourceLabel
                                : '$sourceLabel · $sourceDetail',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: fluentTheme.typography.caption?.copyWith(
                              color: primarySecondary,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (audioTracks.length > 1)
          _WindowsPlaybackSelector(
            selectorKey: const ValueKey('playback-audio-choice'),
            icon: Icons.headphones_rounded,
            label: audio?.label ?? text.text('服务端默认'),
            detail: audio?.description ?? text.text('音轨'),
            enabled: true,
            menuMaximumHeight: menuMaximumHeight,
            actions: [
              CoveMenuAction(
                label: text.text('服务端默认'),
                selected: selectedAudioStreamIndex == null,
                onPressed: () => onSelectAudioTrack(null),
              ),
              for (final option in audioTracks)
                CoveMenuAction(
                  key: ValueKey('playback-audio-choice-${option.index}'),
                  label: option.label,
                  selected: option.index == selectedAudioStreamIndex,
                  onPressed: () => onSelectAudioTrack(option),
                ),
            ],
          ),
        _WindowsPlaybackSelector(
          selectorKey: const ValueKey('playback-subtitle-choice'),
          icon: Icons.closed_caption_outlined,
          label: subtitleSelectionDisabled
              ? text.text('关闭')
              : subtitle?.label ??
                    (subtitleTracks.isEmpty
                        ? text.text('无字幕')
                        : text.text('服务端默认')),
          detail: subtitle?.description ?? text.text('字幕'),
          enabled: subtitleTracks.isNotEmpty,
          menuMaximumHeight: menuMaximumHeight,
          actions: [
            CoveMenuAction(
              label: text.text('服务端默认'),
              selected:
                  !subtitleSelectionDisabled &&
                  selectedSubtitleStreamIndex == null,
              onPressed: onUseServerDefaultSubtitle,
            ),
            CoveMenuAction(
              label: text.text('关闭'),
              selected: subtitleSelectionDisabled,
              onPressed: onDisableSubtitle,
            ),
            for (final option in subtitleTracks)
              CoveMenuAction(
                key: ValueKey('playback-subtitle-choice-${option.index}'),
                label: option.label,
                selected: option.index == selectedSubtitleStreamIndex,
                onPressed: () => onSelectSubtitleTrack(option),
              ),
          ],
        ),
        if (hasSecondarySubtitle)
          _WindowsPlaybackSelector(
            selectorKey: const ValueKey('playback-secondary-subtitle-choice'),
            icon: Icons.subtitles_outlined,
            label: secondarySubtitle?.label ?? text.text('不启用副字幕'),
            detail: text.text('副字幕'),
            enabled: true,
            menuMaximumHeight: menuMaximumHeight,
            actions: [
              CoveMenuAction(
                label: text.text('不启用副字幕'),
                selected: selectedSecondarySubtitleStreamIndex == null,
                onPressed: () => onSelectSecondarySubtitleTrack(null),
              ),
              for (final option in subtitleTracks)
                CoveMenuAction(
                  key: ValueKey(
                    'playback-secondary-subtitle-choice-${option.index}',
                  ),
                  label: option.label,
                  selected:
                      option.index == selectedSecondarySubtitleStreamIndex,
                  onPressed: option.index == subtitle?.index
                      ? null
                      : () => onSelectSecondarySubtitleTrack(option),
                ),
            ],
          ),
      ],
    );
  }
}

class _WindowsPlaybackSelector extends StatelessWidget {
  const _WindowsPlaybackSelector({
    required this.selectorKey,
    required this.icon,
    required this.label,
    required this.detail,
    required this.enabled,
    required this.menuMaximumHeight,
    required this.actions,
  });

  final Key selectorKey;
  final IconData icon;
  final String label;
  final String detail;
  final bool enabled;
  final double menuMaximumHeight;
  final List<CoveMenuAction> actions;

  @override
  Widget build(BuildContext context) => CoveMenuButton(
    key: selectorKey,
    minimumWidth: 280,
    maximumHeight: menuMaximumHeight,
    actions: actions,
    builder: (context, onPressed, isOpen) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final fluentTheme = fluent.FluentTheme.of(context);
      return SizedBox(
        width: 204,
        height: 48,
        child: fluent.Button(
          onPressed: enabled ? onPressed : null,
          style: fluent.ButtonStyle(
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.black.withValues(alpha: 0.09),
                ),
              ),
            ),
            backgroundColor: WidgetStateProperty.resolveWith((states) {
              if (states.isDisabled) {
                return isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.black.withValues(alpha: 0.03);
              }
              if (states.isPressed) {
                return isDark
                    ? Colors.white.withValues(alpha: 0.14)
                    : Colors.black.withValues(alpha: 0.09);
              }
              if (states.isHovered || isOpen) {
                return isDark
                    ? Colors.white.withValues(alpha: 0.11)
                    : Colors.black.withValues(alpha: 0.06);
              }
              return isDark
                  ? Colors.white.withValues(alpha: 0.07)
                  : Colors.white.withValues(alpha: 0.84);
            }),
          ),
          child: Row(
            children: [
              Icon(icon, size: 17),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: fluentTheme.typography.body?.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: fluentTheme.typography.caption?.copyWith(
                        color: fluentTheme.resources.textFillColorSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                isOpen
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                size: 16,
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _DetailBreadcrumbs extends StatelessWidget {
  const _DetailBreadcrumbs({required this.items, required this.onOpen});

  final List<MediaItem> items;
  final _OpenMediaChild? onOpen;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < items.length; index++) ...[
          if (index > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
          CoveButton(
            tone: CoveButtonTone.text,
            onPressed: onOpen == null ? null : () => onOpen!(items[index]),
            child: Text(
              items[index].name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ],
    ),
  );
}

class _WindowsDetailPosterCard extends StatelessWidget {
  const _WindowsDetailPosterCard({
    required this.server,
    required this.detail,
  });

  final Server server;
  final MediaDetail detail;

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    final isSquare = detail.isMusicAlbum;
    final width = MediaQuery.heightOf(context) < 760 ? 144.0 : 180.0;
    final height = isSquare ? width : width * 1.5;
    final imageServer = detail.imageBaseUrl == null
        ? server
        : server.copyWith(url: detail.imageBaseUrl);
    final placeholder = ColoredBox(
      color: fluentTheme.resources.cardBackgroundFillColorSecondary,
      child: Center(
        child: Icon(
          isSquare ? Icons.album_outlined : Icons.movie_outlined,
          size: 42,
          color: fluentTheme.resources.textFillColorTertiary,
        ),
      ),
    );
    final image = MediaImageRequest.bestAvailable(
      imageServer,
      detail,
      landscape: false,
      role: MediaImageRole.poster,
      quality: AppDisplayLayoutScope.imageQualityOf(context),
    );
    return Container(
      key: const ValueKey('windows-detail-poster'),
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.16),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.48),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: CachedNetworkImage(
                imageUrl: image.uri.toString(),
                httpHeaders: image.headers,
                cacheKey: image.cacheKey,
                cacheManager: CoveImageCacheManager.instance,
                fit: BoxFit.cover,
                fadeInDuration: const Duration(milliseconds: 220),
                fadeInCurve: Curves.easeOut,
                placeholder: (_, _) => ColoredBox(
                  color: fluentTheme.resources.cardBackgroundFillColorSecondary,
                ),
                errorWidget: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}

class _WindowsDetailLogoOrTitle extends StatefulWidget {
  const _WindowsDetailLogoOrTitle({
    required this.server,
    required this.detail,
  });

  final Server server;
  final MediaDetail detail;

  @override
  State<_WindowsDetailLogoOrTitle> createState() =>
      _WindowsDetailLogoOrTitleState();
}

class _WindowsDetailLogoOrTitleState extends State<_WindowsDetailLogoOrTitle> {
  var _logoFailed = false;

  @override
  void didUpdateWidget(covariant _WindowsDetailLogoOrTitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.detail.id != widget.detail.id ||
        oldWidget.detail.logoImageTag != widget.detail.logoImageTag) {
      _logoFailed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    final hasLogo =
        !_logoFailed &&
        widget.detail.logoImageTag != null &&
        widget.detail.logoImageTag!.trim().isNotEmpty;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (!hasLogo) {
      return Text(
        widget.detail.name,
        key: const ValueKey('windows-detail-title'),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: fluentTheme.typography.titleLarge?.copyWith(
          fontSize: 34,
          height: 1.12,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.6,
          shadows: isDark
              ? const [
                  Shadow(
                    color: Color(0x70000000),
                    blurRadius: 14,
                    offset: Offset(0, 2),
                  ),
                ]
              : null,
        ),
      );
    }
    final imageServer = widget.detail.imageBaseUrl == null
        ? widget.server
        : widget.server.copyWith(url: widget.detail.imageBaseUrl);
    final logo = MediaImageRequest.logo(
      imageServer,
      widget.detail,
      quality: AppDisplayLayoutScope.imageQualityOf(context),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 74, maxWidth: 380),
          child: CachedNetworkImage(
            key: const ValueKey('windows-detail-logo'),
            imageUrl: logo.uri.toString(),
            httpHeaders: logo.headers,
            cacheKey: logo.cacheKey,
            cacheManager: CoveImageCacheManager.instance,
            fit: BoxFit.contain,
            alignment: Alignment.centerLeft,
            fadeInDuration: const Duration(milliseconds: 220),
            fadeInCurve: Curves.easeOut,
            errorWidget: (_, _, _) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && !_logoFailed) {
                  setState(() => _logoFailed = true);
                }
              });
              return const SizedBox.shrink();
            },
          ),
        ),
        const SizedBox(height: 6),
        Text(
          widget.detail.name,
          key: const ValueKey('windows-detail-title'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: fluentTheme.typography.subtitle?.copyWith(
            color: fluentTheme.resources.textFillColorSecondary,
          ),
        ),
      ],
    );
  }
}

class _WindowsDetailRatingsRow extends StatelessWidget {
  const _WindowsDetailRatingsRow({required this.badges});

  final List<CupertinoDetailRatingBadge> badges;

  String _providerKey(CupertinoRatingSource source) => switch (source) {
    CupertinoRatingSource.tmdb => 'tmdb',
    CupertinoRatingSource.imdb => 'imdb',
    CupertinoRatingSource.rottenTomatoes => 'rottentomatoes',
    CupertinoRatingSource.douban => 'douban',
    CupertinoRatingSource.tvdb => 'tvdb',
    CupertinoRatingSource.trakt => 'trakt',
    CupertinoRatingSource.letterboxd => 'letterboxd',
  };

  @override
  Widget build(BuildContext context) {
    if (badges.isEmpty) return const SizedBox.shrink();
    final fluentTheme = fluent.FluentTheme.of(context);
    return Wrap(
      key: const ValueKey('windows-detail-ratings'),
      spacing: 12,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final badge in badges)
          _WindowsDetailRatingChip(
            providerKey: _providerKey(badge.source),
            value: badge.value,
            onTap: badge.onTap,
            textStyle: fluentTheme.typography.bodyStrong?.copyWith(
              fontSize: 13,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
      ],
    );
  }
}

class _WindowsDetailRatingChip extends StatelessWidget {
  const _WindowsDetailRatingChip({
    required this.providerKey,
    required this.value,
    required this.onTap,
    required this.textStyle,
  });

  final String providerKey;
  final String? value;
  final VoidCallback? onTap;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    final inner = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        MediaBrandIcon(providerKey: providerKey, size: 16),
        if (value?.trim().isNotEmpty == true) ...[
          const SizedBox(width: 6),
          Text(value!.trim(), style: textStyle),
        ],
      ],
    );
    if (onTap == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: inner,
      );
    }
    return fluent.HoverButton(
      onPressed: onTap,
      builder: (context, states) => DecoratedBox(
        decoration: BoxDecoration(
          color: states.isHovered
              ? fluentTheme.resources.subtleFillColorSecondary
              : Colors.transparent,
          borderRadius: BorderRadius.circular(
            CoveWindowsFluentTokens.controlRadius,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          child: inner,
        ),
      ),
    );
  }
}

class _WindowsDetailEngineMenuButton extends StatelessWidget {
  const _WindowsDetailEngineMenuButton({
    required this.selectedEngine,
    required this.onSelectEngine,
  });

  final PlayerEnginePreference selectedEngine;
  final Future<void> Function(PlayerEnginePreference engine) onSelectEngine;

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final label = switch (selectedEngine) {
      PlayerEnginePreference.automatic => text.text('自动'),
      PlayerEnginePreference.mpv => 'MPV',
      PlayerEnginePreference.mdk => 'MDK',
      PlayerEnginePreference.exoPlayer => 'EXO',
    };
    return CoveMenuButton(
      key: const ValueKey('windows-detail-player-engine'),
      minimumWidth: 168,
      actions: [
        CoveMenuAction(
          label: text.text('自动'),
          selected: selectedEngine == PlayerEnginePreference.automatic,
          onPressed: () =>
              unawaited(onSelectEngine(PlayerEnginePreference.automatic)),
        ),
        CoveMenuAction(
          label: 'MPV',
          selected: selectedEngine == PlayerEnginePreference.mpv,
          onPressed: () => unawaited(onSelectEngine(PlayerEnginePreference.mpv)),
        ),
        CoveMenuAction(
          label: 'MDK',
          selected: selectedEngine == PlayerEnginePreference.mdk,
          onPressed: () => unawaited(onSelectEngine(PlayerEnginePreference.mdk)),
        ),
      ],
      builder: (context, open, _) => _HeroActionButton(
        tooltip: '${text.text('播放引擎')}：$label',
        onPressed: open,
        icon: const Icon(Icons.tune_rounded),
      ),
    );
  }
}

class _WindowsDetailLinksSection extends StatelessWidget {
  const _WindowsDetailLinksSection({required this.links});

  final List<MediaDetailLinkItem> links;

  @override
  Widget build(BuildContext context) {
    if (links.isEmpty) return const SizedBox.shrink();
    final fluentTheme = fluent.FluentTheme.of(context);
    return Column(
      key: const ValueKey('windows-detail-links'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.text('外部链接'),
          style: fluentTheme.typography.subtitle,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final link in links)
              fluent.Button(
                key: ValueKey('windows-detail-link-${link.providerKey}'),
                onPressed: () => unawaited(
                  launchUrl(link.uri, mode: LaunchMode.externalApplication),
                ),
                child: Text(
                  link.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _WindowsDetailMediaInfoSection extends StatelessWidget {
  const _WindowsDetailMediaInfoSection({required this.info});

  final MediaDetailInfoModel info;

  @override
  Widget build(BuildContext context) {
    if (info.isEmpty) return const SizedBox.shrink();
    final fluentTheme = fluent.FluentTheme.of(context);
    final isDark = fluentTheme.brightness == Brightness.dark;
    final cardBg = CoveWindowsFluentTokens.contentSurface(
      fluentTheme.brightness,
    );
    final borderColor = CoveWindowsFluentTokens.subtleBorder(
      fluentTheme.brightness,
    );
    return Column(
      key: const ValueKey('windows-detail-media-info'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.text('媒体信息'),
          style: fluentTheme.typography.subtitle,
        ),
        if (info.cards.isNotEmpty) ...[
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 900
                  ? 3
                  : constraints.maxWidth >= 580
                  ? 2
                  : 1;
              const spacing = 12.0;
              final cardWidth =
                  (constraints.maxWidth - spacing * (columns - 1)) / columns;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final card in info.cards)
                    Container(
                      width: cardWidth,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(
                          CoveWindowsFluentTokens.cardRadius,
                        ),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                switch (card.kind) {
                                  MediaDetailInfoCardKind.video =>
                                    Icons.videocam_outlined,
                                  MediaDetailInfoCardKind.audio =>
                                    Icons.audiotrack_outlined,
                                  MediaDetailInfoCardKind.subtitle =>
                                    Icons.subtitles_outlined,
                                },
                                size: 16,
                                color: fluentTheme.accentColor.defaultBrushFor(
                                  fluentTheme.brightness,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  card.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: fluentTheme.typography.bodyStrong,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          for (var i = 0; i < card.fields.length; i++) ...[
                            if (i > 0)
                              Divider(
                                height: 10,
                                thickness: 0.6,
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.06)
                                    : Colors.black.withValues(alpha: 0.06),
                              ),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 72,
                                  child: Text(
                                    card.fields[i].$1,
                                    style: fluentTheme.typography.caption
                                        ?.copyWith(
                                          color: fluentTheme
                                              .resources
                                              .textFillColorSecondary,
                                        ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    card.fields[i].$2,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: fluentTheme.typography.caption
                                        ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
        if (info.footerLines.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(
                CoveWindowsFluentTokens.controlRadius,
              ),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final line in info.footerLines)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: SelectableText(
                      line,
                      style: fluentTheme.typography.caption?.copyWith(
                        color: fluentTheme.resources.textFillColorSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _WindowsSeasonEpisodeBrowser extends StatefulWidget {
  const _WindowsSeasonEpisodeBrowser({
    required this.server,
    required this.seasons,
    required this.initialEpisodes,
    required this.isSingleSeason,
    required this.layout,
    required this.onLoadSeasonEpisodes,
    required this.onOpenEpisode,
    required this.onPlayEpisode,
    required this.onBatchSetPlayed,
  });

  final Server server;
  final List<MediaItem> seasons;
  final List<MediaItem> initialEpisodes;
  final bool isSingleSeason;
  final _SeasonEpisodeLayout layout;
  final Future<List<MediaItem>> Function(MediaItem season) onLoadSeasonEpisodes;
  final _OpenMediaChild onOpenEpisode;
  final ValueChanged<MediaItem>? onPlayEpisode;
  final Future<({int succeeded, int failed, Set<String> failedIds})> Function(
    List<MediaItem> episodes,
    bool played, {
    required void Function(int completed, int total) onProgress,
  })?
  onBatchSetPlayed;

  @override
  State<_WindowsSeasonEpisodeBrowser> createState() =>
      _WindowsSeasonEpisodeBrowserState();
}

class _WindowsSeasonEpisodeBrowserState
    extends State<_WindowsSeasonEpisodeBrowser> {
  String? _selectedSeasonId;
  final Map<String, List<MediaItem>> _seasonCache = {};
  final Map<String, bool> _playedOverrides = {};
  var _loadingSeason = false;
  String? _seasonError;
  var _batchUpdating = false;
  var _batchCompleted = 0;
  var _batchTotal = 0;
  var _immersiveCards = true;

  @override
  void initState() {
    super.initState();
    _initSelectedSeason();
  }

  @override
  void didUpdateWidget(covariant _WindowsSeasonEpisodeBrowser oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isSingleSeason &&
        widget.seasons.isNotEmpty &&
        !widget.seasons.any((s) => s.id == _selectedSeasonId)) {
      _initSelectedSeason();
    }
  }

  void _initSelectedSeason() {
    if (widget.isSingleSeason || widget.seasons.isEmpty) {
      _selectedSeasonId = null;
      return;
    }
    final lastWatched = MediaDetail.lastWatchedEpisodeFor(
      widget.initialEpisodes,
    );
    final preferred =
        widget.seasons
            .where((s) => s.id == lastWatched?.seasonId)
            .firstOrNull ??
        widget.seasons.first;
    _selectedSeasonId = preferred.id;
    final inlineForSeason = widget.initialEpisodes
        .where((ep) => ep.seasonId == preferred.id)
        .toList(growable: false);
    if (inlineForSeason.isNotEmpty) {
      _seasonCache[preferred.id] = inlineForSeason;
    } else {
      unawaited(_loadSeason(preferred));
    }
  }

  MediaItem? get _activeSeason => widget.isSingleSeason
      ? null
      : widget.seasons
            .where((season) => season.id == _selectedSeasonId)
            .firstOrNull;

  List<MediaItem> get _activeEpisodes {
    if (widget.isSingleSeason) return widget.initialEpisodes;
    final seasonId = _selectedSeasonId;
    if (seasonId == null) return widget.initialEpisodes;
    return _seasonCache[seasonId] ??
        widget.initialEpisodes
            .where((ep) => ep.seasonId == seasonId)
            .toList(growable: false);
  }

  Future<void> _loadSeason(MediaItem season) async {
    setState(() {
      _selectedSeasonId = season.id;
      _loadingSeason = true;
      _seasonError = null;
    });
    try {
      final loaded = await widget.onLoadSeasonEpisodes(season);
      if (!mounted) return;
      setState(() {
        _seasonCache[season.id] = loaded;
        _loadingSeason = false;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _loadingSeason = false;
        _seasonError = '分集加载失败';
      });
    }
  }

  bool _isEpisodePlayed(MediaItem episode) =>
      _playedOverrides[episode.id] ?? episode.isPlayed;

  Future<void> _toggleSeasonPlayed(List<MediaItem> episodes) async {
    final handler = widget.onBatchSetPlayed;
    if (handler == null || _batchUpdating || episodes.isEmpty) return;
    final allPlayed = episodes.every(_isEpisodePlayed);
    final targetPlayed = !allPlayed;
    setState(() {
      _batchUpdating = true;
      _batchCompleted = 0;
      _batchTotal = episodes.length;
    });
    final result = await handler(
      episodes,
      targetPlayed,
      onProgress: (completed, total) {
        if (!mounted) return;
        setState(() {
          _batchCompleted = completed;
          _batchTotal = total;
        });
      },
    );
    if (!mounted) return;
    setState(() {
      _batchUpdating = false;
      for (final ep in episodes) {
        if (!result.failedIds.contains(ep.id)) {
          _playedOverrides[ep.id] = targetPlayed;
        }
      }
      final seasonId = _selectedSeasonId;
      if (seasonId != null && _seasonCache.containsKey(seasonId)) {
        _seasonCache[seasonId] = [
          for (final cached in _seasonCache[seasonId]!)
            _playedOverrides.containsKey(cached.id)
                ? _mediaItemWithPlayed(cached, _playedOverrides[cached.id]!)
                : cached,
        ];
      }
    });
    final text = context.l10n;
    showCoveFeedback(
      context,
      result.failed == 0
          ? text.format(
              targetPlayed ? '已标记整季为已观看（{count} 集）' : '已取消整季已观看（{count} 集）',
              {'count': result.succeeded},
            )
          : text.format('已更新 {ok} 集，{fail} 集失败', {
              'ok': result.succeeded,
              'fail': result.failed,
            }),
      severity: result.failed == 0
          ? CoveFeedbackSeverity.success
          : CoveFeedbackSeverity.warning,
    );
  }

  Future<void> _jumpToEpisode(List<MediaItem> episodes) async {
    if (episodes.length < 2) return;
    final controller = TextEditingController(text: '1');
    final target = await showCoveDialog<int>(
      context,
      builder: (context) => CoveDialog(
        title: Text(context.l10n.text('快速选集')),
        content: CoveTextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          label: context.l10n.format('输入集数 (1-{total})', {
            'total': episodes.length,
          }),
          onSubmitted: (_) {
            final value = int.tryParse(controller.text);
            if (value != null && value >= 1 && value <= episodes.length) {
              Navigator.of(context).pop(value - 1);
            }
          },
        ),
        actions: [
          CoveDialogAction(
            label: context.l10n.text('取消'),
            onPressed: () => Navigator.of(context).pop(),
          ),
          CoveDialogAction(
            label: context.l10n.text('打开'),
            tone: CoveButtonTone.filled,
            onPressed: () {
              final value = int.tryParse(controller.text);
              if (value != null && value >= 1 && value <= episodes.length) {
                Navigator.of(context).pop(value - 1);
              }
            },
          ),
        ],
      ),
    );
    controller.dispose();
    if (target == null || !mounted) return;
    widget.onOpenEpisode(episodes[target], playbackQueue: episodes);
  }

  String _seasonLabel(BuildContext context, MediaItem season) {
    final name = season.name.trim();
    if (name.isNotEmpty) return name;
    return context.l10n.format('第 {season} 季', {
      'season': season.indexNumber ?? '—',
    });
  }

  MediaItem _mediaItemWithPlayed(MediaItem item, bool isPlayed) => MediaItem(
    id: item.id,
    name: item.name,
    type: item.type,
    isFolder: item.isFolder,
    year: item.year,
    premiereDate: item.premiereDate,
    overview: item.overview,
    runtimeTicks: item.runtimeTicks,
    resumeTicks: item.resumeTicks,
    lastPlayedAt: item.lastPlayedAt,
    seriesName: item.seriesName,
    seriesId: item.seriesId,
    seasonId: item.seasonId,
    indexNumber: item.indexNumber,
    indexNumberEnd: item.indexNumberEnd,
    parentIndexNumber: item.parentIndexNumber,
    isFavorite: item.isFavorite,
    isPlayed: isPlayed,
    isMissing: item.isMissing,
    isVirtual: item.isVirtual,
    canDownload: item.canDownload,
    primaryImageTag: item.primaryImageTag,
    seriesPrimaryImageTag: item.seriesPrimaryImageTag,
    backdropImageTag: item.backdropImageTag,
    parentBackdropItemId: item.parentBackdropItemId,
    parentBackdropImageTag: item.parentBackdropImageTag,
    logoImageTag: item.logoImageTag,
    collectionType: item.collectionType,
    album: item.album,
    albumArtist: item.albumArtist,
    path: item.path,
    imageBaseUrl: item.imageBaseUrl,
    primaryImageAspectRatio: item.primaryImageAspectRatio,
    genres: item.genres,
    rating: item.rating,
    criticRating: item.criticRating,
    officialRating: item.officialRating,
    recursiveItemCount: item.recursiveItemCount,
    unplayedItemCount: item.unplayedItemCount,
    providerIds: item.providerIds,
    technicalTags: item.technicalTags,
  );

  @override
  Widget build(BuildContext context) {
    final fluentTheme = fluent.FluentTheme.of(context);
    final text = context.l10n;
    final episodes = _activeEpisodes;
    final allPlayed =
        episodes.isNotEmpty && episodes.every(_isEpisodePlayed);
    final displayEpisodes = [
      for (final ep in episodes)
        _playedOverrides.containsKey(ep.id)
            ? _mediaItemWithPlayed(ep, _playedOverrides[ep.id]!)
            : ep,
    ];

    return Column(
      key: const ValueKey('windows-season-episode-browser'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (!widget.isSingleSeason && widget.seasons.isNotEmpty)
              fluent.ComboBox<String>(
                key: const ValueKey('windows-season-dropdown'),
                value: _selectedSeasonId,
                items: [
                  for (final season in widget.seasons)
                    fluent.ComboBoxItem<String>(
                      value: season.id,
                      child: Text(_seasonLabel(context, season)),
                    ),
                ],
                onChanged: (seasonId) {
                  if (seasonId == null || seasonId == _selectedSeasonId) return;
                  final target = widget.seasons
                      .where((s) => s.id == seasonId)
                      .firstOrNull;
                  if (target == null) return;
                  if (_seasonCache.containsKey(seasonId)) {
                    setState(() {
                      _selectedSeasonId = seasonId;
                      _seasonError = null;
                    });
                  } else {
                    unawaited(_loadSeason(target));
                  }
                },
              )
            else
              Text(text.text('剧集'), style: fluentTheme.typography.subtitle),
            if (episodes.isNotEmpty)
              Text(
                text.format('共 {count} 集', {'count': episodes.length}),
                style: fluentTheme.typography.caption?.copyWith(
                  color: fluentTheme.resources.textFillColorSecondary,
                ),
              ),
            if (episodes.length > 1)
              fluent.Button(
                key: const ValueKey('windows-season-quick-jump'),
                onPressed: () => unawaited(_jumpToEpisode(displayEpisodes)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.pin_outlined, size: 15),
                    const SizedBox(width: 6),
                    Text(text.text('快捷选集')),
                  ],
                ),
              ),
            if (widget.onBatchSetPlayed != null && episodes.isNotEmpty)
              fluent.Button(
                key: const ValueKey('windows-season-batch-played'),
                onPressed: _batchUpdating
                    ? null
                    : () => unawaited(_toggleSeasonPlayed(displayEpisodes)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_batchUpdating) ...[
                      const SizedBox.square(
                        dimension: 14,
                        child: fluent.ProgressRing(strokeWidth: 2),
                      ),
                      const SizedBox(width: 6),
                      Text('$_batchCompleted/$_batchTotal'),
                    ] else ...[
                      Icon(
                        allPlayed
                            ? Icons.check_circle_rounded
                            : Icons.check_circle_outline_rounded,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        text.text(allPlayed ? '取消整季已观看' : '整季标记已观看'),
                      ),
                    ],
                  ],
                ),
              ),
            if (displayEpisodes.isNotEmpty)
              fluent.Tooltip(
                message: text.text(_immersiveCards ? '切换为紧凑列表' : '切换为剧照卡片'),
                child: fluent.Button(
                  key: const ValueKey('windows-season-density-toggle'),
                  onPressed: () =>
                      setState(() => _immersiveCards = !_immersiveCards),
                  child: Icon(
                    _immersiveCards
                        ? Icons.view_list_rounded
                        : Icons.grid_view_rounded,
                    size: 16,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (_loadingSeason)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: fluent.ProgressRing()),
          )
        else if (_seasonError != null)
          Row(
            children: [
              Text(text.text(_seasonError!)),
              const SizedBox(width: 10),
              fluent.Button(
                onPressed: _activeSeason == null
                    ? null
                    : () => unawaited(_loadSeason(_activeSeason!)),
                child: Text(text.text('重试')),
              ),
            ],
          )
        else if (displayEpisodes.isNotEmpty &&
            _immersiveCards &&
            widget.layout != _SeasonEpisodeLayout.grid)
          _WindowsImmersiveEpisodeGrid(
            server: widget.server,
            episodes: displayEpisodes,
            onOpen: (ep) =>
                widget.onOpenEpisode(ep, playbackQueue: displayEpisodes),
            onPlay: widget.onPlayEpisode,
          )
        else if (displayEpisodes.isNotEmpty)
          _SeasonEpisodeList(
            server: widget.server,
            episodes: displayEpisodes,
            onOpen: widget.onOpenEpisode,
            onPlay: widget.onPlayEpisode,
            layout: widget.layout,
          )
        else
          Text(
            text.text('该季暂无剧集'),
            style: fluentTheme.typography.body?.copyWith(
              color: fluentTheme.resources.textFillColorSecondary,
            ),
          ),
      ],
    );
  }
}

class _WindowsImmersiveEpisodeGrid extends StatelessWidget {
  const _WindowsImmersiveEpisodeGrid({
    required this.server,
    required this.episodes,
    required this.onOpen,
    this.onPlay,
  });

  final Server server;
  final List<MediaItem> episodes;
  final ValueChanged<MediaItem> onOpen;
  final ValueChanged<MediaItem>? onPlay;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final columns = width >= 1060
          ? 4
          : width >= 740
          ? 3
          : width >= 440
          ? 2
          : 1;
      const spacing = 14.0;
      final cardWidth = (width - (columns - 1) * spacing) / columns;
      final thumbHeight = cardWidth * 9 / 16;
      final cardHeight = thumbHeight + 74;

      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: episodes.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisSpacing: 14,
          crossAxisSpacing: spacing,
          childAspectRatio: cardWidth / cardHeight,
        ),
        itemBuilder: (context, index) => _WindowsImmersiveEpisodeCard(
          server: server,
          episode: episodes[index],
          onOpen: () => onOpen(episodes[index]),
          onPlay: onPlay == null ? null : () => onPlay!(episodes[index]),
        ),
      );
    },
  );
}

class _WindowsImmersiveEpisodeCard extends StatefulWidget {
  const _WindowsImmersiveEpisodeCard({
    required this.server,
    required this.episode,
    required this.onOpen,
    this.onPlay,
  });

  final Server server;
  final MediaItem episode;
  final VoidCallback onOpen;
  final VoidCallback? onPlay;

  @override
  State<_WindowsImmersiveEpisodeCard> createState() =>
      _WindowsImmersiveEpisodeCardState();
}

class _WindowsImmersiveEpisodeCardState
    extends State<_WindowsImmersiveEpisodeCard> {
  var _hovered = false;

  String? _durationText() {
    final ticks = widget.episode.runtimeTicks;
    if (ticks == null || ticks <= 0) return null;
    final minutes = (ticks / 600000000).round();
    if (minutes <= 0) return null;
    return '${minutes}m';
  }

  @override
  Widget build(BuildContext context) {
    final ep = widget.episode;
    final fluentTheme = fluent.FluentTheme.of(context);
    final brightness = fluentTheme.brightness;
    final accent = fluentTheme.accentColor.defaultBrushFor(brightness);
    final duration = ep.runtimeTicks ?? 0;
    final progress = duration > 0
        ? ((ep.resumeTicks ?? 0) / duration).clamp(0.0, 1.0)
        : 0.0;
    final image = MediaImageRequest.bestAvailable(
      widget.server,
      ep,
      landscape: true,
      role: MediaImageRole.episode,
      quality: AppDisplayLayoutScope.imageQualityOf(context),
    );
    final epTag = ep.indexNumber == null
        ? null
        : 'E${ep.indexNumber!.toString().padLeft(2, '0')}';
    final durationText = _durationText();
    final overview = ep.overview?.trim();

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onPlay ?? widget.onOpen,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: _hovered
                ? CoveWindowsFluentTokens.elevatedHoverSurface(brightness)
                : CoveWindowsFluentTokens.contentSurface(brightness),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _hovered
                  ? accent.withValues(alpha: 0.65)
                  : CoveWindowsFluentTokens.subtleBorder(brightness),
            ),
            boxShadow: _hovered
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.34),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AnimatedScale(
                        scale: _hovered ? 1.04 : 1.0,
                        duration: const Duration(milliseconds: 220),
                        child: CachedNetworkImage(
                          imageUrl: image.uri.toString(),
                          httpHeaders: image.headers,
                          cacheKey: image.cacheKey,
                          cacheManager: CoveImageCacheManager.instance,
                          fit: BoxFit.cover,
                          placeholder: (_, _) => ColoredBox(
                            color:
                                CoveWindowsFluentTokens.contentSurfaceSecondary(
                                  brightness,
                                ),
                          ),
                          errorWidget: (_, _, _) => ColoredBox(
                            color:
                                CoveWindowsFluentTokens.contentSurfaceSecondary(
                                  brightness,
                                ),
                            child: const Center(
                              child: Icon(Icons.play_circle_outline, size: 28),
                            ),
                          ),
                        ),
                      ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: [0.45, 1.0],
                            colors: [Color(0x00000000), Color(0x9A000000)],
                          ),
                        ),
                      ),
                      if (epTag != null)
                        PositionedDirectional(
                          top: 8,
                          start: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.68),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.14),
                              ),
                            ),
                            child: Text(
                              epTag,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ),
                      if (ep.isPlayed)
                        PositionedDirectional(
                          top: 8,
                          end: 8,
                          child: Container(
                            width: 20,
                            height: 20,
                            decoration: const BoxDecoration(
                              color: Color(0xFF37B24D),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.check_rounded,
                              size: 13,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      if (durationText != null)
                        PositionedDirectional(
                          bottom: progress > 0 ? 8 : 6,
                          end: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.64),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              durationText,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ),
                      Center(
                        child: AnimatedOpacity(
                          opacity: _hovered ? 1.0 : 0.0,
                          duration: const Duration(milliseconds: 140),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.92),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.4),
                                  blurRadius: 10,
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                        ),
                      ),
                      if (progress > 0)
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 3,
                            backgroundColor: Colors.white24,
                            color: accent,
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          ep.name.trim().isEmpty ? (epTag ?? '') : ep.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: fluentTheme.typography.bodyStrong?.copyWith(
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          (overview != null && overview.isNotEmpty)
                              ? overview
                              : (epTag ?? ''),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: fluentTheme.typography.caption?.copyWith(
                            fontSize: 11.5,
                            color: fluentTheme.resources.textFillColorSecondary,
                            height: 1.32,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
