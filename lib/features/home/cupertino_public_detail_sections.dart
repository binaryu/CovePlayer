part of 'cupertino_public_detail.dart';

// 规格标签归类：technicalTags 是 MediaStreams 摘要，按已知编码/动态范围
// 词表识别；识别不了的标签直接丢弃，不猜语义。
final RegExp _audioCodecPattern = RegExp(
  r'AAC|EAC3|AC3|DTS|TRUEHD|FLAC|ALAC|OPUS|VORBIS|PCM|MP3|MP2|WMA',
);
final RegExp _videoRangePattern = RegExp(r'HDR|HLG|DOVI|DOLBY|SDR');
final RegExp _videoCodecPattern = RegExp(
  r'26[45]|AVC|HEVC|AV1|VP[89]|MPEG|VC-?1|DIVX|XVID|WMV',
);

extension _PublicDetailSections on _CupertinoPublicDetailState {
  Set<String> get _sourceTitles => {
    if (widget.item.title.trim().isNotEmpty) widget.item.title.trim(),
    if (_detail?.title.trim().isNotEmpty == true) _detail!.title.trim(),
    if (_detail?.originalTitle?.trim().isNotEmpty == true)
      _detail!.originalTitle!.trim(),
  };

  Widget _publicImage(
    String? path,
    String size, {
    IconData placeholderIcon = CupertinoIcons.photo,
  }) {
    final placeholder = ColoredBox(
      color: CupertinoColors.tertiarySystemGroupedBackground.resolveFrom(
        context,
      ),
      child: Center(
        child: Icon(
          placeholderIcon,
          color: CupertinoColors.tertiaryLabel.resolveFrom(context),
        ),
      ),
    );
    final url = tmdbImageUrl(path, size: size, preferences: widget.preferences);
    if (url == null) return placeholder;
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      placeholder: (_, _) => placeholder,
      errorWidget: (_, _, _) => placeholder,
    );
  }

  List<Widget> _additionalSections(BuildContext context) {
    final detail = _detail;
    if (detail == null) return const [];
    final useSenPlayerLayout =
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        !DeviceLayout.isTv(context);
    return [
      if (detail.cast.isNotEmpty) ...[
        const SizedBox(height: 26),
        const CoveCupertinoSectionTitle('演职员'),
        SizedBox(
          height: math.max(
            132,
            94 +
                MediaQuery.textScalerOf(context)
                        .scale(CoveTextStyle.caption1.size) *
                    CoveTextStyle.caption1.leading /
                    CoveTextStyle.caption1.size +
                MediaQuery.textScalerOf(context)
                        .scale(CoveTextStyle.caption2.size) *
                    CoveTextStyle.caption2.leading /
                    CoveTextStyle.caption2.size,
          ),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: detail.cast.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final person = detail.cast[index];
              return SizedBox(
                width: useSenPlayerLayout ? 72 : 74,
                child: CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: () => Navigator.of(context).push(
                    CupertinoPageRoute<void>(
                      builder: (_) => CupertinoPublicPersonDetail(
                        person: TmdbPersonSearchItem(
                          id: person.id,
                          name: person.name,
                          profilePath: person.profilePath,
                          knownFor: [widget.item.title],
                        ),
                        tmdbToken: widget.tmdbToken,
                        preferences: widget.preferences,
                        creditRole: person.role,
                      ),
                    ),
                  ),
                  child: Column(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(
                          useSenPlayerLayout ? 12 : 34,
                        ),
                        child: SizedBox.square(
                          dimension: useSenPlayerLayout ? 72 : 68,
                          child: _publicImage(
                            person.profilePath,
                            'w185',
                            placeholderIcon: CupertinoIcons.person_fill,
                          ),
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        person.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CoveTextStyle.caption1
                            .of(context, emphasized: true)
                            .copyWith(
                              color: CoveCupertinoColors.primaryText(context),
                            ),
                      ),
                      if (person.role?.isNotEmpty == true)
                        Text(
                          person.role!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CoveTextStyle.caption2
                              .of(context)
                              .copyWith(
                                color: CoveCupertinoColors.secondaryText(
                                  context,
                                ),
                              ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
      if (detail.artwork.isNotEmpty) ...[
        const SizedBox(height: 26),
        const CoveCupertinoSectionTitle('图片'),
        SizedBox(
          height: 120,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: detail.artwork.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) => CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: () => _openArtwork(index),
              child: ClipRSuperellipse(
                borderRadius: BorderRadius.circular(
                  CoveCupertinoTokens.thumbnailRadius,
                ),
                child: SizedBox(
                  width: 194,
                  height: 120,
                  child: _publicImage(detail.artwork[index], 'w500'),
                ),
              ),
            ),
          ),
        ),
      ],
      if (detail.recommendations.isNotEmpty) ...[
        const SizedBox(height: 26),
        const CoveCupertinoSectionTitle('类似作品'),
        CoveCupertinoContentRail(
          count: detail.recommendations.length,
          titleAt: (index) => detail.recommendations[index].title,
          metadataAt: (index) =>
              detail.recommendations[index].date?.split('-').first ?? '',
          imageAt: (index) => CupertinoPublicImage(
            item: detail.recommendations[index],
            preferences: widget.preferences,
          ),
          onOpen: (index) => Navigator.of(context).push(
            CupertinoPageRoute<void>(
              builder: (_) => CupertinoPublicDetail(
                item: detail.recommendations[index],
                session: widget.session,
                tmdbToken: widget.tmdbToken,
                preferences: widget.preferences,
              ),
            ),
          ),
        ),
      ],
      // PC5 媒体信息规格表：取首个匹配服务器条目的 MediaStreams 摘要
      // （MediaItem.technicalTags），无数据的行与整节一并省略；
      // 码率不在摘要字段内，不伪造。
      if (_mediaSpecRows.isNotEmpty) ...[
        const SizedBox(height: 26),
        CoveCupertinoSectionTitle(
          '媒体信息 · ${_sources.first.server.displayName}',
        ),
        for (final (label, value) in _mediaSpecRows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 88,
                  child: Text(
                    label,
                    style: CoveCupertinoTypography.metadata(context),
                  ),
                ),
                Expanded(
                  child: Text(
                    value,
                    style: CoveCupertinoTypography.body(context),
                  ),
                ),
              ],
            ),
          ),
      ],
      if (detail.videos.isNotEmpty) ...[
        const SizedBox(height: 26),
        const CoveCupertinoSectionTitle('预告与花絮'),
        for (final video in detail.videos)
          CupertinoButton(
            padding: const EdgeInsets.symmetric(vertical: 10),
            onPressed: () => _openExternal(video.url),
            child: Row(
              children: [
                const Icon(CupertinoIcons.play_circle),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    video.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(CupertinoIcons.arrow_up_right, size: 16),
              ],
            ),
          ),
      ],
      const SizedBox(height: 26),
      const CoveCupertinoSectionTitle('外部链接'),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final (label, uri) in <(String, Uri)>[
            (
              'TMDB',
              Uri.https(
                'www.themoviedb.org',
                '/${widget.item.isMovie ? 'movie' : 'tv'}/${widget.item.id}',
              ),
            ),
            if (detail.imdbId?.isNotEmpty == true)
              ('IMDb', Uri.https('www.imdb.com', '/title/${detail.imdbId}/')),
            if (detail.homepage?.isNotEmpty == true)
              ('官网', Uri.parse(detail.homepage!)),
          ])
            CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: () => _openExternal(uri),
              child: CoveCupertinoLiquidSurface(
                radius: 18,
                elevated: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        CupertinoIcons.arrow_up_right,
                        size: 16,
                        color: CupertinoColors.secondaryLabel.resolveFrom(
                          context,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        label,
                        style: CoveCupertinoTypography.sectionTitle(context),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 26),
      const CoveCupertinoSectionTitle('作品信息'),
      for (final entry in {
        if (detail.originalTitle?.isNotEmpty == true)
          '原名': detail.originalTitle!,
        if (detail.releaseDate?.isNotEmpty == true) '上映日期': detail.releaseDate!,
        if (detail.runtimeMinutes != null) '时长': '${detail.runtimeMinutes} 分钟',
        if (detail.countries.isNotEmpty) '地区': detail.countries.join('、'),
        if (detail.companies.isNotEmpty) '出品公司': detail.companies.join('、'),
      }.entries)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 88,
                child: Text(
                  entry.key,
                  style: CoveCupertinoTypography.metadata(context),
                ),
              ),
              Expanded(
                child: Text(
                  entry.value,
                  style: CoveCupertinoTypography.body(context),
                ),
              ),
            ],
          ),
        ),
    ];
  }

  /// 规格表数据：把 technicalTags（由 MediaStreams 的分辨率/编码/动态范围
  /// 归纳而来）逐个归类成行，识别不了的标签直接丢弃。
  List<(String, String)> get _mediaSpecRows {
    final tags = _sources.isEmpty
        ? const <String>[]
        : _sources.first.item.technicalTags;
    String? video;
    String? audio;
    String? resolution;
    String? range;
    for (final raw in tags) {
      final tag = raw.trim().toUpperCase();
      if (tag.isEmpty) continue;
      if (resolution == null && _looksLikeResolution(tag)) {
        resolution = tag;
      } else if (audio == null && _audioCodecPattern.hasMatch(tag)) {
        audio = tag;
      } else if (range == null &&
          (tag == 'DV' || _videoRangePattern.hasMatch(tag))) {
        range = tag;
      } else if (video == null && _videoCodecPattern.hasMatch(tag)) {
        video = tag;
      }
    }
    return [
      if (video != null) ('视频编码', video),
      if (audio != null) ('音频编码', audio),
      if (resolution != null) ('分辨率', resolution),
      if (range != null) ('动态范围', range),
    ];
  }

  bool _looksLikeResolution(String tag) =>
      RegExp(r'^\d{3,4}P$').hasMatch(tag) ||
      tag == '4K' ||
      RegExp(r'^\d+X\d+$').hasMatch(tag);

  void _openArtwork(int initialIndex) {
    var index = initialIndex;
    final images = _detail!.artwork;
    final controller = PageController(initialPage: initialIndex);
    Navigator.of(context)
        .push(
          CupertinoPageRoute<void>(
            builder: (_) => StatefulBuilder(
              builder: (context, update) => CupertinoPageScaffold(
                navigationBar: CupertinoNavigationBar(
                  middle: Text('${index + 1} / ${images.length}'),
                ),
                child: SafeArea(
                  child: PageView.builder(
                    controller: controller,
                    itemCount: images.length,
                    onPageChanged: (value) => update(() => index = value),
                    itemBuilder: (_, index) => InteractiveViewer(
                      minScale: 1,
                      maxScale: 4,
                      child: Center(
                        child: CachedNetworkImage(
                          imageUrl: tmdbImageUrl(
                            images[index],
                            size: 'original',
                            preferences: widget.preferences,
                          )!,
                          fit: BoxFit.contain,
                          errorWidget: (_, _, _) => const Text('图片加载失败'),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        )
        .whenComplete(controller.dispose);
  }

  Future<void> _openExternal(Uri uri) async {
    var opened = false;
    try {
      if (uri.scheme == 'https' || uri.scheme == 'http') {
        opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } on Object {
      opened = false;
    }
    if (opened || !mounted) return;
    await showCoveDialog<void>(
      context,
      builder: (context) => material.AlertDialog(
        title: const Text('无法打开外部链接'),
        actions: [
          material.FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('好'),
          ),
        ],
      ),
    );
  }
}
