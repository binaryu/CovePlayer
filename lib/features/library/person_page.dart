import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart' as cupertino;
import 'package:flutter/material.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_interactive.dart';
import '../../app/cove_localizations.dart';
import '../../app/display_layout.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../home/cupertino_home_components.dart';
import '../home/media_rail.dart';
import '../servers/server.dart';
import 'media_swr_controller.dart';
import 'media_image_request.dart';
import 'media_item.dart';
import 'media_server_repository.dart';
import 'tmdb_api.dart';
import 'tmdb_widgets.dart';

/// A server-scoped filmography. Works are addressed by the opaque person ID
/// returned in a media detail response; profile enrichment uses an exact-name
/// lookup against the server's dedicated persons endpoint.
class PersonPage extends StatefulWidget {
  const PersonPage({
    super.key,
    required this.server,
    required this.person,
    required this.onOpen,
    this.repository,
    this.tmdbClient,
  });

  final Server server;
  final MediaPerson person;
  final ValueChanged<MediaItem> onOpen;
  final MediaServerRepository? repository;
  final TmdbClient? tmdbClient;

  @override
  State<PersonPage> createState() => _PersonPageState();
}

class _PersonPageState extends State<PersonPage> {
  late final MediaServerRepository _repository;
  late final bool _ownsRepository;
  late Future<MediaPerson?> _serverPerson;
  late final MediaSwrController<List<MediaItem>> _works;
  final ValueNotifier<CoveCupertinoArtwork> _cupertinoArtwork = ValueNotifier(
    const CoveCupertinoArtwork(null, null),
  );

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? MediaServerRepository();
    _ownsRepository = widget.repository == null;
    _serverPerson = _loadServerPerson();
    _works = MediaSwrController<List<MediaItem>>(
      widget.server,
      'person-works-${widget.person.id ?? widget.person.name}',
      () => _repository.personItems(widget.server, widget.person.id ?? ''),
      (items) => {'items': items.map((item) => item.toSnapshotJson()).toList()},
      (json) => (json['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MediaItem.fromSnapshotJson)
          .toList(),
    )..load();
  }

  @override
  void dispose() {
    if (_ownsRepository) _repository.dispose();
    _works.dispose();
    _cupertinoArtwork.dispose();
    super.dispose();
  }

  Future<MediaPerson?> _loadServerPerson() async {
    try {
      return await _repository.personDetails(widget.server, widget.person.name);
    } on Object {
      // Full profile data is optional; the compact media-detail person remains
      // usable when a server does not expose the persons endpoint.
      return null;
    }
  }

  void _reload() => setState(() {
    _serverPerson = _loadServerPerson();
    _works.refresh();
  });

  void _openWorks(
    BuildContext context, {
    required String title,
    required List<MediaItem> items,
    required bool landscape,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PersonWorksPage(
          title: title,
          server: widget.server,
          items: items,
          onOpen: widget.onOpen,
          landscape: landscape,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
      final preferences = CoveCupertinoGeneralScope.maybeOf(context);
      final page = _buildCupertino(context);
      return preferences == null
          ? page
          : CoveCupertinoGeneralScope(
              preferences: preferences,
              notifier: _cupertinoArtwork,
              child: page,
            );
    }
    final theme = Theme.of(context);
    final backgroundColor = theme.colorScheme.surface;
    return Scaffold(
      backgroundColor: backgroundColor,
      body: FutureBuilder<MediaPerson?>(
        future: _serverPerson,
        builder: (context, personSnapshot) {
          final serverPerson = personSnapshot.data;
          final person = serverPerson == null
              ? widget.person
              : widget.person.merge(serverPerson);
          return AnimatedBuilder(
            animation: _works,
            builder: (context, _) {
              final works = _works.data ?? const <MediaItem>[];
              return CustomScrollView(
                slivers: [
                  _PersonHero(
                    server: widget.server,
                    person: person,
                    backgroundColor: backgroundColor,
                  ),
                  SliverToBoxAdapter(
                    child: TmdbPersonSection(
                      person: person,
                      client: widget.tmdbClient,
                      showProfileImage: false,
                      showCredits: false,
                      showExternalLinks: false,
                      compact: true,
                    ),
                  ),
                  if (_works.data == null && _works.isLoading)
                    const SliverToBoxAdapter(child: _PersonLoading())
                  else if (_works.data == null && _works.error != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: MediaContentState(
                          title: context.l10n.text('作品'),
                          icon: Icons.cloud_off_outlined,
                          message: context.l10n.text('暂时无法加载'),
                          onRetry: _reload,
                        ),
                      ),
                    )
                  else ...[
                    for (final section in _personWorkSections(context, works))
                      SliverToBoxAdapter(child: section),
                    if (works.isEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: MediaContentState(
                            title: context.l10n.text('作品'),
                            icon: Icons.inbox_outlined,
                            message: context.l10n.text('暂无内容'),
                          ),
                        ),
                      ),
                    SliverToBoxAdapter(
                      child: TmdbPersonLinks(
                        person: person,
                        client: widget.tmdbClient,
                      ),
                    ),
                  ],
                  const SliverToBoxAdapter(child: SizedBox(height: 32)),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildCupertino(BuildContext context) => FutureBuilder<MediaPerson?>(
    future: _serverPerson,
    builder: (context, personSnapshot) {
      final extra = personSnapshot.data;
      final person = extra == null ? widget.person : widget.person.merge(extra);
      return AnimatedBuilder(
        animation: _works,
        builder: (context, _) {
          final works = _works.data ?? const <MediaItem>[];
          final titles = works
              .where((item) => item.type == 'Movie' || item.type == 'Series')
              .toList(growable: false);
          final episodes = works
              .where((item) => item.type == 'Episode')
              .toList(growable: false);
          final other = works
              .where(
                (item) =>
                    item.type != 'Movie' &&
                    item.type != 'Series' &&
                    item.type != 'Episode',
              )
              .toList(growable: false);
          return CoveCupertinoImmersivePage(
            overlays: [
              Positioned(
                left: 14,
                top: MediaQuery.paddingOf(context).top + 8,
                child: CoveCupertinoGlassIconButton(
                  icon: cupertino.CupertinoIcons.back,
                  label: context.l10n.text('返回'),
                  onPressed: () => Navigator.maybePop(context),
                ),
              ),
            ],
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    CoveCupertinoTokens.pageHorizontalInset,
                    MediaQuery.paddingOf(context).top + 72,
                    CoveCupertinoTokens.pageHorizontalInset,
                    24,
                  ),
                  child: Row(
                    children: [
                      _CupertinoPersonPortrait(
                        server: widget.server,
                        person: person,
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              person.name,
                              style: CoveCupertinoTypography.rootTitle(context),
                            ),
                            if (person.role?.trim().isNotEmpty == true) ...[
                              const SizedBox(height: 8),
                              Text(
                                person.role!.trim(),
                                style: CoveCupertinoTypography.metadata(
                                  context,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_works.data == null && _works.isLoading)
                const SliverToBoxAdapter(
                  child: CoveCupertinoStatus(message: '正在加载作品'),
                )
              else if (_works.data == null && _works.error != null)
                SliverToBoxAdapter(
                  child: CoveCupertinoStatus(
                    message: '作品加载失败',
                    onRetry: _reload,
                  ),
                )
              else if (works.isEmpty)
                const SliverToBoxAdapter(
                  child: CoveCupertinoStatus(message: '暂无作品'),
                )
              else ...[
                if (titles.isNotEmpty)
                  ..._cupertinoWorkGrid(context, '影片', titles),
                if (episodes.isNotEmpty)
                  ..._cupertinoWorkGrid(
                    context,
                    '集',
                    episodes,
                    landscape: true,
                  ),
                if (other.isNotEmpty)
                  ..._cupertinoWorkGrid(context, '其他作品', other),
                if (_works.refreshError != null)
                  SliverToBoxAdapter(
                    child: CoveCupertinoStatus(
                      message: '作品更新失败，显示已有内容',
                      onRetry: _reload,
                    ),
                  ),
              ],
              SliverToBoxAdapter(
                child: TmdbPersonSection(
                  person: person,
                  client: widget.tmdbClient,
                  showProfileImage: false,
                  showCredits: false,
                  showExternalLinks: false,
                  compact: true,
                ),
              ),
              SliverToBoxAdapter(
                child: TmdbPersonLinks(
                  person: person,
                  client: widget.tmdbClient,
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 32 + MediaQuery.paddingOf(context).bottom,
                ),
              ),
            ],
          );
        },
      );
    },
  );

  List<Widget> _cupertinoWorkGrid(
    BuildContext context,
    String title,
    List<MediaItem> items, {
    bool landscape = false,
  }) => [
    SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      sliver: SliverToBoxAdapter(
        child: Text(
          context.l10n.text(title),
          style: CoveCupertinoTypography.sectionTitle(context),
        ),
      ),
    ),
    SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          const spacing = 10.0;
          final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final targetWidth = (landscape ? 160.0 : 105.0) * textScale;
          final columns =
              ((constraints.crossAxisExtent + spacing) /
                      (targetWidth + spacing))
                  .floor()
                  .clamp(1, landscape ? 5 : 7);
          final width =
              (constraints.crossAxisExtent - (columns - 1) * spacing) / columns;
          final imageHeight = landscape ? width * 9 / 16 : width * 1.5;
          return SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: spacing,
              mainAxisSpacing: 16,
              mainAxisExtent: imageHeight + mediaPosterCardTextHeight(context),
            ),
            itemCount: items.length,
            itemBuilder: (context, index) => MediaPosterCard(
              server: widget.server,
              item: items[index],
              width: width,
              landscape: landscape,
              showProgress: false,
              showMediaType: false,
              onTap: () => widget.onOpen(items[index]),
            ),
          );
        },
      ),
    ),
  ];

  List<Widget> _personWorkSections(
    BuildContext context,
    List<MediaItem> works,
  ) {
    final movies = works.where((item) => item.type == 'Movie').toList();
    final series = works.where((item) => item.type == 'Series').toList();
    final episodes = works.where((item) => item.type == 'Episode').toList();
    return [
      if (movies.isNotEmpty)
        _PersonWorkRail(
          title: context.l10n.text('电影'),
          items: movies,
          server: widget.server,
          onOpen: widget.onOpen,
          onSeeAll: () => _openWorks(
            context,
            title: context.l10n.text('电影'),
            items: movies,
            landscape: false,
          ),
        ),
      if (series.isNotEmpty)
        _PersonWorkRail(
          title: context.l10n.text('剧集'),
          items: series,
          server: widget.server,
          onOpen: widget.onOpen,
          onSeeAll: () => _openWorks(
            context,
            title: context.l10n.text('剧集'),
            items: series,
            landscape: false,
          ),
        ),
      if (episodes.isNotEmpty)
        _PersonWorkRail(
          title: context.l10n.text('集'),
          items: episodes,
          server: widget.server,
          onOpen: widget.onOpen,
          landscape: true,
          onSeeAll: () => _openWorks(
            context,
            title: context.l10n.text('集'),
            items: episodes,
            landscape: true,
          ),
        ),
    ];
  }
}

class _CupertinoPersonPortrait extends StatelessWidget {
  const _CupertinoPersonPortrait({required this.server, required this.person});

  final Server server;
  final MediaPerson person;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: cupertino.CupertinoColors.tertiarySystemGroupedBackground
          .resolveFrom(context),
      child: Center(
        child: Icon(
          cupertino.CupertinoIcons.person_fill,
          size: 36,
          color: cupertino.CupertinoColors.tertiaryLabel.resolveFrom(context),
        ),
      ),
    );
    final id = person.id?.trim();
    final tag = person.primaryImageTag?.trim();
    final image = id == null || id.isEmpty || tag == null || tag.isEmpty
        ? null
        : MediaImageRequest.primaryForId(
            server,
            itemId: id,
            primaryImageTag: tag,
            imageBaseUrl: person.imageBaseUrl,
            role: MediaImageRole.poster,
            quality: AppDisplayLayoutScope.imageQualityOf(context),
          );
    return ExcludeSemantics(
      child: ClipOval(
        child: SizedBox.square(
          dimension: 100,
          child: image == null
              ? placeholder
              : CachedNetworkImage(
                  imageUrl: image.uri.toString(),
                  httpHeaders: image.headers,
                  cacheKey: image.cacheKey,
                  cacheManager: CoveImageCacheManager.instance,
                  fit: BoxFit.cover,
                  placeholder: (_, _) => placeholder,
                  errorWidget: (_, _, _) => placeholder,
                ),
        ),
      ),
    );
  }
}

class _PersonHero extends StatelessWidget {
  const _PersonHero({
    required this.server,
    required this.person,
    required this.backgroundColor,
  });

  final Server server;
  final MediaPerson person;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final height = (width * 1.08).clamp(390.0, 640.0).toDouble();
    final image = person.hasId && person.primaryImageTag != null
        ? MediaImageRequest.primaryForId(
            server,
            itemId: person.id!,
            primaryImageTag: person.primaryImageTag,
            imageBaseUrl: person.imageBaseUrl,
            role: MediaImageRole.poster,
            quality: AppDisplayLayoutScope.imageQualityOf(context),
          )
        : null;
    return SliverAppBar(
      pinned: true,
      expandedHeight: height,
      backgroundColor: backgroundColor,
      surfaceTintColor: Colors.transparent,
      foregroundColor: theme.colorScheme.onSurface,
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.parallax,
        title: Text(person.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        titlePadding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 22),
        expandedTitleScale: 1.28,
        background: _PersonHeroImage(
          image: image,
          backgroundColor: backgroundColor,
        ),
      ),
    );
  }
}

class _PersonHeroImage extends StatefulWidget {
  const _PersonHeroImage({required this.image, required this.backgroundColor});

  final MediaImageRequest? image;
  final Color backgroundColor;

  @override
  State<_PersonHeroImage> createState() => _PersonHeroImageState();
}

class _PersonHeroImageState extends State<_PersonHeroImage> {
  var _imageLoaded = false;

  @override
  void didUpdateWidget(covariant _PersonHeroImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image?.cacheKey != widget.image?.cacheKey) {
      _imageLoaded = false;
    }
  }

  void _markImageLoaded() {
    if (!mounted || _imageLoaded) return;
    setState(() => _imageLoaded = true);
  }

  @override
  Widget build(BuildContext context) {
    final image = widget.image;
    final gradient = _imageLoaded
        ? LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, .18, .40, .66, .84, 1],
            colors: [
              Colors.black.withValues(alpha: .10),
              Colors.transparent,
              Colors.transparent,
              widget.backgroundColor.withValues(alpha: .22),
              widget.backgroundColor.withValues(alpha: .82),
              widget.backgroundColor,
            ],
          )
        : const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0, .18, .40, .66, .84, 1],
            colors: [
              Colors.transparent,
              Colors.transparent,
              Colors.transparent,
              Colors.transparent,
              Colors.transparent,
              Colors.transparent,
            ],
          );
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: widget.backgroundColor),
        if (image == null)
          ColoredBox(
            color: Colors.transparent,
            child: const Center(
              child: Icon(Icons.person_outline_rounded, size: 72),
            ),
          )
        else
          AnimatedOpacity(
            opacity: _imageLoaded ? 1 : 0,
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
            child: CachedNetworkImage(
              imageUrl: image.uri.toString(),
              httpHeaders: image.headers,
              cacheKey: image.cacheKey,
              cacheManager: CoveImageCacheManager.instance,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              imageBuilder: (_, provider) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _markImageLoaded();
                });
                return Image(
                  image: provider,
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  filterQuality: FilterQuality.high,
                );
              },
              fadeInDuration: Duration.zero,
              placeholder: (_, _) => const SizedBox.expand(),
              errorWidget: (_, _, _) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _markImageLoaded();
                });
                return const ColoredBox(
                  color: Colors.transparent,
                  child: Center(
                    child: Icon(Icons.person_outline_rounded, size: 72),
                  ),
                );
              },
            ),
          ),
        DecoratedBox(
          decoration: BoxDecoration(gradient: gradient),
          child: const SizedBox.expand(),
        ),
      ],
    );
  }
}

class _PersonLoading extends StatelessWidget {
  const _PersonLoading();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    final layout = AppDisplayLayoutScope.of(context);
    final cardWidth = layout.posterWidth;
    return Column(
      children: [
        for (var section = 0; section < 2; section++)
          Padding(
            padding: const EdgeInsets.only(top: 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: SizedBox(
                    width: 92,
                    height: 26,
                    child: ColoredBox(color: color),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: cardWidth * 1.5 + 42,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    scrollDirection: Axis.horizontal,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: 4,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (_, _) => SizedBox(
                      width: cardWidth,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            height: cardWidth * 1.5,
                            child: ColoredBox(color: color),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: cardWidth * .72,
                            height: 18,
                            child: ColoredBox(color: color),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PersonWorkRail extends StatelessWidget {
  const _PersonWorkRail({
    required this.title,
    required this.items,
    required this.server,
    required this.onOpen,
    required this.onSeeAll,
    this.landscape = false,
  });

  final String title;
  final List<MediaItem> items;
  final Server server;
  final ValueChanged<MediaItem> onOpen;
  final VoidCallback onSeeAll;
  final bool landscape;

  @override
  Widget build(BuildContext context) {
    final layout = AppDisplayLayoutScope.of(context);
    final cardWidth = landscape
        ? layout.posterWidth * 1.55
        : layout.posterWidth;
    final imageHeight = landscape ? cardWidth * 9 / 16 : cardWidth * 1.5;
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: CoveInteractiveSurface(
              onTap: onSeeAll,
              semanticLabel: context.l10n.format('{title}，查看全部', {
                'title': title,
              }),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(width: 4),
                    const Icon(Icons.chevron_right_rounded, size: 24),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: imageHeight + mediaPosterCardTextHeight(context),
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              scrollDirection: Axis.horizontal,
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final item = items[index];
                return MediaPosterCard(
                  server: server,
                  item: item,
                  showProgress: false,
                  landscape: landscape,
                  onTap: () => onOpen(item),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Full list page for one person-work category. The detail page keeps a
/// compact preview rail while this page provides predictable vertical browsing.
class PersonWorksPage extends StatelessWidget {
  const PersonWorksPage({
    super.key,
    required this.title,
    required this.server,
    required this.items,
    required this.onOpen,
    this.landscape = false,
  });

  final String title;
  final Server server;
  final List<MediaItem> items;
  final ValueChanged<MediaItem> onOpen;
  final bool landscape;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final layout = AppDisplayLayoutScope.of(context);
    final cardWidth = landscape
        ? layout.posterWidth * 1.55
        : layout.posterWidth;
    final imageHeight = landscape ? cardWidth * 9 / 16 : cardWidth * 1.5;
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(title: Text(title)),
      body: GridView.builder(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: cardWidth + 16,
          mainAxisExtent: imageHeight + mediaPosterCardTextHeight(context),
          mainAxisSpacing: 20,
          crossAxisSpacing: 12,
        ),
        itemCount: items.length,
        itemBuilder: (context, index) => Center(
          child: MediaPosterCard(
            server: server,
            item: items[index],
            showProgress: false,
            landscape: landscape,
            onTap: () => onOpen(items[index]),
          ),
        ),
      ),
    );
  }
}
