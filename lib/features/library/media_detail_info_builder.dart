import 'media_item.dart';
import 'playback_media_source.dart';

class MediaDetailLinkItem {
  const MediaDetailLinkItem({
    required this.label,
    required this.uri,
    required this.providerKey,
  });

  final String label;
  final Uri uri;
  final String providerKey;
}

enum MediaDetailInfoCardKind { video, audio, subtitle }

class MediaDetailInfoCard {
  const MediaDetailInfoCard({
    required this.kind,
    required this.title,
    required this.fields,
  });

  final MediaDetailInfoCardKind kind;
  final String title;
  final List<(String, String)> fields;
}

class MediaDetailInfoModel {
  const MediaDetailInfoModel({
    required this.cards,
    required this.footerLines,
  });

  final List<MediaDetailInfoCard> cards;
  final List<String> footerLines;

  bool get isEmpty => cards.isEmpty && footerLines.isEmpty;
}

List<MediaDetailLinkItem> buildMediaDetailLinks(
  MediaDetail stageDetail, {
  MediaDetail? playbackDetail,
}) {
  final isTv =
      stageDetail.isSeries ||
      stageDetail.isSeason ||
      stageDetail.type == 'Episode';

  final mergedProviders = <String, String>{};
  void putProviders(Map<String, String> source) {
    for (final entry in source.entries) {
      final key = entry.key.trim().toLowerCase();
      final value = entry.value.trim();
      if (key.isEmpty || value.isEmpty) continue;
      mergedProviders.putIfAbsent(key, () => value);
    }
  }

  putProviders(stageDetail.providerIds);
  if (playbackDetail != null) {
    putProviders(playbackDetail.providerIds);
  }

  final allExternalUrls = <MediaExternalUrl>[
    ...stageDetail.externalUrls,
    if (playbackDetail != null) ...playbackDetail.externalUrls,
  ];

  final matchedExternalByKey = <String, Uri>{};
  final extraLinks = <MediaDetailLinkItem>[];
  final seenExtraUris = <String>{};

  for (final external in allExternalUrls) {
    final uri = _parseHttpUri(external.url);
    if (uri == null) continue;
    final key = _classifyExternalUrl(external.name, uri);
    if (key != null) {
      matchedExternalByKey.putIfAbsent(key, () => uri);
      continue;
    }
    final normalizedUri = uri.toString().toLowerCase();
    if (!seenExtraUris.add(normalizedUri)) continue;
    final label = external.name.trim().isNotEmpty ? external.name.trim() : uri.host;
    extraLinks.add(
      MediaDetailLinkItem(
        label: label,
        uri: uri,
        providerKey: 'extra:$normalizedUri',
      ),
    );
  }

  final links = <MediaDetailLinkItem>[];
  final seenKeys = <String>{};

  void addLink(String key, String label, Uri? uri) {
    if (uri == null || !seenKeys.add(key)) return;
    links.add(MediaDetailLinkItem(label: label, uri: uri, providerKey: key));
  }

  final doubanId = mergedProviders['douban'];
  final displayTitle = stageDetail.name.trim().isNotEmpty
      ? stageDetail.name.trim()
      : stageDetail.seriesName?.trim() ?? '';
  final doubanUri = doubanId != null
      ? Uri.tryParse('https://movie.douban.com/subject/$doubanId/')
      : matchedExternalByKey['douban'] ??
            (displayTitle.isNotEmpty
                ? Uri.tryParse(
                    'https://m.douban.com/search/?query=${Uri.encodeComponent(displayTitle)}',
                  )
                : null);
  addLink('douban', '豆瓣', doubanUri);

  final imdbId = mergedProviders['imdb'];
  addLink(
    'imdb',
    'IMDb',
    matchedExternalByKey['imdb'] ??
        (imdbId != null ? Uri.tryParse('https://www.imdb.com/title/$imdbId/') : null),
  );

  final tmdbId = mergedProviders['tmdb'];
  addLink(
    'tmdb',
    'MovieDb',
    matchedExternalByKey['tmdb'] ??
        (tmdbId != null
            ? Uri.tryParse(
                'https://www.themoviedb.org/${isTv ? 'tv' : 'movie'}/$tmdbId',
              )
            : null),
  );

  final tvdbId = mergedProviders['tvdb'];
  addLink(
    'tvdb',
    'TheTVDB',
    matchedExternalByKey['tvdb'] ??
        (tvdbId != null
            ? Uri.tryParse(
                'https://thetvdb.com/dereferrer/${isTv ? 'series' : 'movie'}/$tvdbId',
              )
            : null),
  );

  final traktId = mergedProviders['trakt'];
  final traktUri =
      matchedExternalByKey['trakt'] ??
      (traktId != null
          ? Uri.tryParse('https://trakt.tv/${isTv ? 'shows' : 'movies'}/$traktId')
          : imdbId != null
          ? Uri.tryParse('https://trakt.tv/search/imdb/$imdbId')
          : tmdbId != null
          ? Uri.tryParse(
              'https://trakt.tv/search/tmdb/$tmdbId?id_type=${isTv ? 'show' : 'movie'}',
            )
          : null);
  addLink('trakt', 'Trakt', traktUri);

  if (!isTv) {
    final letterboxdUri =
        matchedExternalByKey['letterboxd'] ??
        (tmdbId != null
            ? Uri.tryParse('https://letterboxd.com/tmdb/$tmdbId')
            : null);
    addLink('letterboxd', 'Letterboxd', letterboxdUri);
  }

  for (final extra in extraLinks) {
    if (seenKeys.add(extra.providerKey)) {
      links.add(extra);
    }
  }

  return List<MediaDetailLinkItem>.unmodifiable(links);
}

MediaDetailInfoModel buildMediaDetailInfo(
  MediaDetail playbackDetail,
  PlaybackMediaSource? source, {
  MediaDetail? stageDetail,
  String? serverName,
}) {
  final cards = <MediaDetailInfoCard>[];

  if (source != null) {
    final videoFields = <(String, String)>[];
    void addVideo(String key, String? value) {
      final trimmed = value?.trim();
      if (trimmed != null && trimmed.isNotEmpty) {
        videoFields.add((key, trimmed));
      }
    }

    final fallbackVideoTitle =
        source.height != null &&
            source.height! > 0 &&
            source.videoCodec?.trim().isNotEmpty == true
        ? '${source.height}p ${source.videoCodec!.trim().toUpperCase()}'
        : null;
    addVideo('标题', source.videoDisplayTitle ?? fallbackVideoTitle);
    addVideo('编码', source.videoCodec);
    if (source.width != null &&
        source.width! > 0 &&
        source.height != null &&
        source.height! > 0) {
      addVideo('分辨率', '${source.width}x${source.height}');
    }
    if (source.videoFrameRate != null && source.videoFrameRate! > 0) {
      addVideo('帧率', _formatFrameRate(source.videoFrameRate!));
    }
    final effectiveVideoBitrate =
        source.videoBitrate ??
        (source.audioTracks.isEmpty ? source.bitrate : null);
    if (effectiveVideoBitrate != null && effectiveVideoBitrate > 0) {
      addVideo('比特率', '${(effectiveVideoBitrate / 1000).round()}kbps');
    }
    addVideo('动态范围', _formatDynamicRange(source));
    addVideo('配置', source.videoProfile);
    if (source.videoLevel != null) {
      addVideo('等级', source.videoLevel!.toStringAsFixed(1));
    }
    addVideo('长宽比', source.videoAspectRatio);
    if (source.videoIsInterlaced != null) {
      addVideo('交错', source.videoIsInterlaced! ? '是' : '否');
    }
    if (source.videoBitDepth != null && source.videoBitDepth! > 0) {
      addVideo('位深', '${source.videoBitDepth}');
    }
    addVideo('像素格式', source.videoPixelFormat);
    addVideo('色彩空间', source.videoColorSpace);
    addVideo('色彩原色', source.videoColorPrimaries);
    addVideo('传递特性', source.videoColorTransfer);

    if (videoFields.isNotEmpty) {
      cards.add(
        MediaDetailInfoCard(
          kind: MediaDetailInfoCardKind.video,
          title: '视频',
          fields: List.unmodifiable(videoFields),
        ),
      );
    }

    final audioTracks = source.audioTracks;
    for (var i = 0; i < audioTracks.length; i++) {
      final track = audioTracks[i];
      final fields = <(String, String)>[];
      void addAudio(String key, String? value) {
        final trimmed = value?.trim();
        if (trimmed != null && trimmed.isNotEmpty) {
          fields.add((key, trimmed));
        }
      }

      addAudio('标题', track.label);
      addAudio('语言', track.displayLanguage ?? track.language);
      final layout =
          track.rawChannelLayout ??
          (track.channelLayout != null &&
                  !track.channelLayout!.endsWith(' channels')
              ? track.channelLayout
              : null);
      addAudio('布局', layout);
      if (track.channels != null && track.channels! > 0) {
        addAudio('声道', '${track.channels}');
      }
      addAudio('编码', track.codec);
      addAudio('配置', track.profile);
      if (track.bitrate != null && track.bitrate! > 0) {
        addAudio('比特率', '${(track.bitrate! / 1000).round()}kbps');
      }
      if (track.sampleRate != null && track.sampleRate! > 0) {
        addAudio('采样率', '${track.sampleRate}Hz');
      }
      if (track.bitDepth != null && track.bitDepth! > 0) {
        addAudio('位深', '${track.bitDepth}');
      }
      addAudio('外部', track.isExternal ? '是' : '否');
      addAudio('默认', track.isDefault ? '是' : '否');

      cards.add(
        MediaDetailInfoCard(
          kind: MediaDetailInfoCardKind.audio,
          title: audioTracks.length > 1 ? '音频 ${i + 1}' : '音频',
          fields: List.unmodifiable(fields),
        ),
      );
    }

    final subtitleTracks = source.subtitleTracks.take(12).toList(growable: false);
    for (var i = 0; i < subtitleTracks.length; i++) {
      final track = subtitleTracks[i];
      final fields = <(String, String)>[];
      void addSub(String key, String? value) {
        final trimmed = value?.trim();
        if (trimmed != null && trimmed.isNotEmpty) {
          fields.add((key, trimmed));
        }
      }

      addSub('标题', track.label);
      addSub('语言', track.displayLanguage ?? track.language);
      addSub('编码', track.codec);
      addSub('外部', track.isExternal ? '是' : '否');
      addSub('默认', track.isDefault ? '是' : '否');
      addSub('强制', track.isForced ? '是' : '否');
      if (track.isHearingImpaired) {
        addSub('听障', '是');
      }

      cards.add(
        MediaDetailInfoCard(
          kind: MediaDetailInfoCardKind.subtitle,
          title: subtitleTracks.length > 1 ? '字幕 ${i + 1}' : '字幕',
          fields: List.unmodifiable(fields),
        ),
      );
    }
  }

  final footerLines = <String>[];
  final studios = (stageDetail?.studios.isNotEmpty == true
          ? stageDetail!.studios
          : playbackDetail.studios)
      .where((entry) => entry.trim().isNotEmpty)
      .take(3)
      .toList(growable: false);
  if (studios.isNotEmpty) {
    footerLines.add(studios.join(' · '));
  }

  final fileName =
      source?.fileName ??
      _basename(playbackDetail.path) ??
      source?.label;
  if (fileName != null && fileName.trim().isNotEmpty) {
    footerLines.add(fileName.trim());
  }

  final techSummary = <String>[
    if (source?.container?.trim().isNotEmpty == true)
      source!.container!.trim().toUpperCase(),
    if ((source?.sizeBytes ?? 0) > 0) _formatFileSize(source!.sizeBytes!),
    if ((source?.bitrate ?? 0) > 0) _formatTotalBitrate(source!.bitrate!),
  ];
  final createdAt = playbackDetail.dateCreated ?? stageDetail?.dateCreated;
  final summaryParts = <String>[
    if (serverName != null && serverName.trim().isNotEmpty) serverName.trim(),
    if (createdAt != null) _formatDateTime(createdAt.toLocal()),
    if (techSummary.isNotEmpty) techSummary.join(' · '),
  ];
  if (summaryParts.isNotEmpty) {
    footerLines.add(summaryParts.join(' '));
  }

  return MediaDetailInfoModel(
    cards: List.unmodifiable(cards),
    footerLines: List.unmodifiable(footerLines),
  );
}

Uri? _parseHttpUri(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || uri.host.isEmpty) return null;
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'http' && scheme != 'https') return null;
  return uri;
}

String? _classifyExternalUrl(String name, Uri uri) {
  final host = uri.host.toLowerCase();
  final lowerName = name.trim().toLowerCase();
  if (host.contains('douban.com') ||
      lowerName.contains('douban') ||
      lowerName.contains('豆瓣')) {
    return 'douban';
  }
  if (host.contains('imdb.com') || lowerName.contains('imdb')) {
    return 'imdb';
  }
  if (host.contains('themoviedb.org') ||
      lowerName == 'tmdb' ||
      lowerName.contains('moviedb')) {
    return 'tmdb';
  }
  if (host.contains('thetvdb.com') || lowerName.contains('tvdb')) {
    return 'tvdb';
  }
  if (host.contains('trakt.tv') || lowerName.contains('trakt')) {
    return 'trakt';
  }
  if (host.contains('letterboxd.com') || lowerName.contains('letterboxd')) {
    return 'letterboxd';
  }
  return null;
}

String _formatFrameRate(double value) {
  final fixed = value.toStringAsFixed(6);
  final trimmed = fixed.replaceFirst(RegExp(r'0+$'), '');
  return trimmed.endsWith('.') ? trimmed.substring(0, trimmed.length - 1) : trimmed;
}

String? _formatDynamicRange(PlaybackMediaSource source) {
  final raw = (source.videoRangeType?.trim().isNotEmpty == true
          ? source.videoRangeType
          : source.videoRange)
      ?.trim();
  if (raw == null || raw.isEmpty) return null;
  final normalized = raw.toLowerCase();
  if (normalized.contains('dolby') || normalized.contains('dovi')) {
    return 'Dolby Vision';
  }
  if (normalized.contains('hdr10+') || normalized.contains('hdr10plus')) {
    return 'HDR10+';
  }
  if (normalized.contains('hlg')) {
    return 'HLG';
  }
  if (normalized.contains('hdr')) {
    return 'HDR10';
  }
  if (normalized == 'sdr') {
    return 'SDR';
  }
  return raw;
}

String? _basename(String? path) {
  final trimmed = path?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  final slash = trimmed.lastIndexOf('/');
  final backslash = trimmed.lastIndexOf('\\');
  final splitIndex = slash > backslash ? slash : backslash;
  final name = splitIndex >= 0
      ? trimmed.substring(splitIndex + 1).trim()
      : trimmed;
  return name.isEmpty ? null : name;
}

String _formatFileSize(int bytes) {
  const gb = 1024 * 1024 * 1024;
  const mb = 1024 * 1024;
  if (bytes >= gb) {
    return '${(bytes / gb).toStringAsFixed(2)} GB';
  }
  if (bytes >= mb) {
    return '${(bytes / mb).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1024).round()} KB';
}

String _formatTotalBitrate(int bitrate) {
  if (bitrate >= 1000000) {
    final megabits = bitrate / 1000000;
    final formatted = megabits.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
    return '$formatted Mbps';
  }
  return '${(bitrate / 1000).round()} kbps';
}

String _formatDateTime(DateTime dateTime) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${dateTime.year}-${two(dateTime.month)}-${two(dateTime.day)} '
      '${two(dateTime.hour)}:${two(dateTime.minute)}:${two(dateTime.second)}';
}

/// Orders higher-quality playback sources ahead of lower-quality ones by
/// bitrate, resolution pixels, frame rate, file size, and stable id.
int comparePlaybackMediaSourceQuality(
  PlaybackMediaSource left,
  PlaybackMediaSource right,
) {
  var result = (right.bitrate ?? 0).compareTo(left.bitrate ?? 0);
  if (result != 0) return result;
  final leftPixels = (left.width ?? 0) * (left.height ?? 0);
  final rightPixels = (right.width ?? 0) * (right.height ?? 0);
  result = rightPixels.compareTo(leftPixels);
  if (result != 0) return result;
  result = (right.videoFrameRate ?? 0).compareTo(left.videoFrameRate ?? 0);
  if (result != 0) return result;
  result = (right.sizeBytes ?? 0).compareTo(left.sizeBytes ?? 0);
  if (result != 0) return result;
  return left.id.compareTo(right.id);
}

/// Returns the index of the single highest-quality source when at least two
/// non-null sources carry comparable quality metrics.
int? findBestPlaybackSourceIndex(List<PlaybackMediaSource?> sources) {
  final nonNullIndices = <int>[
    for (var i = 0; i < sources.length; i++)
      if (sources[i] != null) i,
  ];
  if (nonNullIndices.length < 2) return null;
  final hasBitrate = nonNullIndices.any((i) => (sources[i]!.bitrate ?? 0) > 0);
  if (!hasBitrate) {
    final hasMetric = nonNullIndices.any((i) {
      final source = sources[i]!;
      return ((source.width ?? 0) * (source.height ?? 0) > 0) ||
          (source.sizeBytes ?? 0) > 0;
    });
    if (!hasMetric) return null;
  }
  var bestIdx = nonNullIndices.first;
  for (final index in nonNullIndices.skip(1)) {
    if (comparePlaybackMediaSourceQuality(sources[index]!, sources[bestIdx]!) <
        0) {
      bestIdx = index;
    }
  }
  return bestIdx;
}
