part of 'media_detail_page.dart';

class _DetailInformation extends StatelessWidget {
  const _DetailInformation({
    required this.detail,
    this.source,
    required this.groupMediaSources,
  });

  final MediaDetail detail;
  final PlaybackMediaSource? source;
  final bool groupMediaSources;

  @override
  Widget build(BuildContext context) {
    final selectedSource = groupMediaSources ? null : source;
    final entries = <(String, String)>[
      if (detail.officialRating?.trim().isNotEmpty == true)
        (context.l10n.text('分级'), detail.officialRating!.trim()),
      if (detail.criticRating != null)
        (
          context.l10n.text('媒体评分'),
          detail.criticRating!.toStringAsFixed(
            detail.criticRating! % 1 == 0 ? 0 : 1,
          ),
        ),
      if (detail.studios.isNotEmpty)
        (context.l10n.text('工作室'), detail.studios.take(4).join(' · ')),
      if (detail.productionLocations.isNotEmpty)
        (
          context.l10n.text('制作地区'),
          detail.productionLocations.take(4).join(' · '),
        ),
      if (selectedSource != null &&
          selectedSource.width != null &&
          selectedSource.height != null)
        (
          context.l10n.text('分辨率'),
          '${selectedSource.width} × ${selectedSource.height}',
        ),
      if (selectedSource?.videoCodec?.trim().isNotEmpty == true)
        (context.l10n.text('视频编码'), selectedSource!.videoCodec!.toUpperCase()),
      if (selectedSource?.container?.trim().isNotEmpty == true)
        (context.l10n.text('容器'), selectedSource!.container!.toUpperCase()),
      if (selectedSource?.videoFrameRate != null)
        (
          context.l10n.text('帧率'),
          _technicalFrameRateLabel(selectedSource!.videoFrameRate!),
        ),
      if (selectedSource?.bitrate != null && selectedSource!.bitrate! > 0)
        (
          context.l10n.text('码率'),
          _technicalBitrateLabel(selectedSource.bitrate!),
        ),
      if (_technicalDynamicRangeLabel(selectedSource) case final dynamicRange?)
        (context.l10n.text('动态范围'), dynamicRange),
      if (_technicalAudioLabel(selectedSource) case final audio?)
        (context.l10n.text('音频'), audio),
      if (selectedSource?.videoProfile?.trim().isNotEmpty == true)
        (context.l10n.text('配置'), selectedSource!.videoProfile!),
      if (selectedSource?.videoColorSpace?.trim().isNotEmpty == true)
        (context.l10n.text('色彩空间'), selectedSource!.videoColorSpace!),
      if (selectedSource?.videoBitDepth != null &&
          selectedSource!.videoBitDepth! > 0)
        (context.l10n.text('位深'), '${selectedSource.videoBitDepth}-bit'),
      if (selectedSource?.videoPixelFormat?.trim().isNotEmpty == true)
        (context.l10n.text('像素格式'), selectedSource!.videoPixelFormat!),
    ];
    if (entries.isEmpty && !groupMediaSources) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final itemSummary = groupMediaSources
        ? [
            if (detail.dateCreated case final createdAt?)
              MaterialLocalizations.of(
                context,
              ).formatCompactDate(createdAt.toLocal()),
            ?_mediaDurationLabel(detail),
          ]
        : const <String>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.text('媒体信息'),
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        if (groupMediaSources) ...[
          if (itemSummary.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                itemSummary.join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          for (final mediaSource in detail.mediaVersions)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: _MaterialMediaSourceInformation(
                detail: detail,
                source: mediaSource,
              ),
            ),
          if (entries.isNotEmpty) const SizedBox(height: 12),
          for (final entry in entries)
            Text(
              '${entry.$1}  ${entry.$2}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ] else if (entries.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in entries)
                _DetailInformationPill(label: entry.$1, value: entry.$2),
            ],
          ),
        ],
      ],
    );
  }
}

class _MaterialMediaSourceInformation extends StatelessWidget {
  const _MaterialMediaSourceInformation({
    required this.detail,
    required this.source,
  });

  final MediaDetail detail;
  final PlaybackMediaSource source;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cards = buildMediaDetailInfo(detail, source).cards;
    final summary = [
      if (source.container case final container? when container.isNotEmpty)
        container.toUpperCase(),
      if (source.sizeBytes case final bytes? when bytes > 0)
        _mediaSourceSizeLabel(bytes),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(source.label, style: theme.textTheme.titleSmall),
        if (summary.isNotEmpty)
          Text(
            summary.join(' · '),
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        if (cards.isNotEmpty) ...[
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            primary: false,
            child: IntrinsicHeight(
              child: Row(
                spacing: 12,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final card in cards)
                    Container(
                      width: 224,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        spacing: 4,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            spacing: 8,
                            children: [
                              Icon(
                                switch (card.kind) {
                                  MediaDetailInfoCardKind.video =>
                                    Icons.videocam_outlined,
                                  MediaDetailInfoCardKind.audio =>
                                    Icons.audiotrack_outlined,
                                  MediaDetailInfoCardKind.subtitle =>
                                    Icons.closed_caption_outlined,
                                },
                                size: 20,
                                color: scheme.onSurface,
                              ),
                              Flexible(
                                child: Text(
                                  context.l10n.text(card.title),
                                  style: theme.textTheme.titleSmall,
                                ),
                              ),
                            ],
                          ),
                          for (final (label, value) in card.fields)
                            Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: '${context.l10n.text(label)}  ',
                                    style: TextStyle(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  TextSpan(text: context.l10n.text(value)),
                                ],
                              ),
                              style: theme.textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

bool _hasDetailInformation(MediaDetail detail, PlaybackMediaSource? source) =>
    detail.officialRating?.trim().isNotEmpty == true ||
    detail.criticRating != null ||
    detail.studios.isNotEmpty ||
    detail.productionLocations.isNotEmpty ||
    (source != null &&
        (source.width != null ||
            source.height != null ||
            source.videoCodec?.trim().isNotEmpty == true ||
            source.container?.trim().isNotEmpty == true ||
            source.videoFrameRate != null ||
            (source.bitrate ?? 0) > 0 ||
            _technicalDynamicRangeLabel(source) != null ||
            _technicalAudioLabel(source) != null ||
            source.videoProfile?.trim().isNotEmpty == true ||
            source.videoColorSpace?.trim().isNotEmpty == true ||
            (source.videoBitDepth ?? 0) > 0 ||
            source.videoPixelFormat?.trim().isNotEmpty == true));

String _technicalFrameRateLabel(double value) {
  final digits = value == value.roundToDouble() ? 0 : 3;
  return '${value.toStringAsFixed(digits)} fps';
}

String _technicalBitrateLabel(int bitrate) {
  if (bitrate >= 1000000) {
    final megabits = bitrate / 1000000;
    final digits = megabits == megabits.roundToDouble() ? 0 : 1;
    return '${megabits.toStringAsFixed(digits)} Mbps';
  }
  return '${(bitrate / 1000).round()} kbps';
}

String? _technicalDynamicRangeLabel(PlaybackMediaSource? source) {
  final value = source?.videoRange?.trim();
  if (value == null || value.isEmpty) return null;
  final normalized = value.toLowerCase();
  if (normalized.contains('dolby') || normalized.contains('dovi')) {
    return 'Dolby Vision';
  }
  if (normalized.contains('hdr10+') || normalized.contains('hdr10plus')) {
    return 'HDR10+';
  }
  if (normalized.contains('hdr')) return 'HDR10';
  return value;
}

String? _technicalAudioLabel(PlaybackMediaSource? source) {
  if (source == null) return null;
  final labels = <String>[];
  for (final track in source.selectableAudioTracks.take(2)) {
    final values = [
      if (track.codec?.trim().isNotEmpty == true) track.codec!.toUpperCase(),
      if (track.channelLayout?.trim().isNotEmpty == true) track.channelLayout!,
    ];
    if (values.isEmpty) continue;
    final label = values.join(' ');
    if (!labels.any((value) => value.toLowerCase() == label.toLowerCase())) {
      labels.add(label);
    }
  }
  return labels.isEmpty ? null : labels.join(' · ');
}

class _DetailInformationPill extends StatelessWidget {
  const _DetailInformationPill({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      constraints: const BoxConstraints(maxWidth: 360),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: .5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: RichText(
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        text: TextSpan(
          style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurface),
          children: [
            TextSpan(
              text: '$label  ',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            TextSpan(
              text: value,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

String? _bitrateLabel(int? bitrate) {
  if (bitrate == null || bitrate <= 0) return null;
  if (bitrate >= 1000000) {
    final value = bitrate / 1000000;
    return '${value.toStringAsFixed(value == value.roundToDouble() ? 0 : 1)} Mbps';
  }
  return '${(bitrate / 1000).round()} kbps';
}

class _PeopleStrip extends StatelessWidget {
  const _PeopleStrip({
    required this.server,
    required this.people,
    required this.onOpen,
  });

  final Server server;
  final List<MediaPerson> people;
  final ValueChanged<MediaPerson> onOpen;

  @override
  Widget build(BuildContext context) {
    final visiblePeople = people
        .where((person) => person.hasId)
        .take(12)
        .toList(growable: false);
    if (visiblePeople.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.l10n.text('演职员'), style: theme.textTheme.titleLarge),
        const SizedBox(height: 12),
        SizedBox(
          height: 146,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: visiblePeople.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) => _PersonTile(
              server: server,
              person: visiblePeople[index],
              onTap: () => onOpen(visiblePeople[index]),
            ),
          ),
        ),
      ],
    );
  }
}

class _PersonTile extends StatelessWidget {
  const _PersonTile({
    required this.server,
    required this.person,
    required this.onTap,
  });

  final Server server;
  final MediaPerson person;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final image = person.primaryImageTag == null
        ? null
        : MediaImageRequest.primaryForId(
            server,
            itemId: person.id!,
            primaryImageTag: person.primaryImageTag,
            imageBaseUrl: person.imageBaseUrl,
            role: MediaImageRole.poster,
            quality: AppDisplayLayoutScope.imageQualityOf(context),
          );
    final subtitle = person.role?.trim().isNotEmpty == true
        ? person.role!.trim()
        : _creditTypeLabel(context, person.type);
    return SizedBox(
      width: 82,
      child: _DetailFocusable(
        onActivate: onTap,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Column(
              children: [
                SizedBox.square(
                  dimension: 76,
                  child: ClipOval(
                    child: image == null
                        ? ColoredBox(
                            color: theme.colorScheme.surfaceContainerHighest,
                            child: Icon(
                              Icons.person_outline_rounded,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          )
                        : CachedNetworkImage(
                            imageUrl: image.uri.toString(),
                            httpHeaders: image.headers,
                            cacheKey: image.cacheKey,
                            cacheManager: CoveImageCacheManager.instance,
                            fit: BoxFit.cover,
                            placeholder: (_, _) => ColoredBox(
                              color: theme.colorScheme.surfaceContainerHighest,
                            ),
                            errorWidget: (_, _, _) => ColoredBox(
                              color: theme.colorScheme.surfaceContainerHighest,
                              child: Icon(
                                Icons.person_outline_rounded,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  person.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelLarge,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String? _creditTypeLabel(BuildContext context, String? type) => switch (type) {
  'Actor' => context.l10n.text('演员'),
  'Director' => context.l10n.text('导演'),
  'Writer' || 'Screenwriter' => context.l10n.text('编剧'),
  _ => type?.trim().isEmpty == false ? type!.trim() : null,
};
