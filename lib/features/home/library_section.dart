import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../app/cove_localizations.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_fluent.dart';
import '../../app/display_layout.dart';
import '../../app/platform_interactions.dart';
import '../../app/router.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../library/media_image_request.dart';
import '../library/media_item.dart';
import '../library/media_server_repository.dart';
import '../library/media_swr_controller.dart';
import '../servers/server.dart';
import 'media_rail.dart';

void _openLibraryRoute(BuildContext context, Server server, MediaItem library) {
  Navigator.of(context).pushNamed(
    AppRoutes.library,
    arguments: ServerLibraryArguments(server: server, library: library),
  );
}

class WindowsLoginRequested extends Notification {
  WindowsLoginRequested(this.server);

  final Server server;
}

class WindowsLibrariesLoaded extends Notification {
  WindowsLibrariesLoaded(this.server, this.items, this.authorized);

  final Server server;
  final List<MediaItem>? items;
  final bool? authorized;
}

class LibrarySections extends StatefulWidget {
  const LibrarySections({
    super.key,
    required this.server,
    this.repository,
    this.horizontalPadding = 20,
    this.landscape = false,
    this.overviewOnly = false,
    this.publishWindowsLibraries = false,
    this.landscapeCardWidthScale = 1.55,
  });
  final Server server;
  final MediaServerRepository? repository;
  final double horizontalPadding;
  final bool landscape;
  final bool overviewOnly;
  final bool publishWindowsLibraries;
  final double landscapeCardWidthScale;

  @override
  State<LibrarySections> createState() => _LibrarySectionsState();
}

class _LibrarySectionsState extends State<LibrarySections> {
  late final MediaServerRepository _repository;
  late final bool _ownsRepository;
  late MediaSwrController<List<MediaItem>> _libraries;

  @override
  void initState() {
    super.initState();
    _ownsRepository = widget.repository == null;
    _repository = widget.repository ?? MediaServerRepository();
    _loadLibraries();
  }

  void _loadLibraries() {
    _libraries = _createLibrariesController();
    _libraries.load();
  }

  Future<List<MediaItem>> _fetchLibraries(Future<void> abortTrigger) async {
    final server = widget.server;
    final controller = _libraries;
    try {
      final items = await _repository.libraries(server, abortTrigger: abortTrigger);
      if (mounted && controller == _libraries && widget.publishWindowsLibraries) {
        WindowsLibrariesLoaded(server, items, true).dispatch(context);
      }
      return items;
    } catch (error) {
      if (mounted && controller == _libraries && widget.publishWindowsLibraries) {
        final expired = error is MediaServerException && error.statusCode == 401;
        WindowsLibrariesLoaded(server, controller.data, expired ? false : null)
            .dispatch(context);
      }
      rethrow;
    }
  }

  MediaSwrController<List<MediaItem>> _createLibrariesController() =>
      MediaSwrController(
        widget.server,
        'home/views',
        () => _repository.libraries(widget.server),
        (items) => {
          'items': items.map((item) => item.toSnapshotJson()).toList(),
        },
        (payload) => (payload['items'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(MediaItem.fromSnapshotJson)
            .toList(),
        abortableFetch: _fetchLibraries,
      );

  @override
  void didUpdateWidget(covariant LibrarySections oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.server.id == widget.server.id &&
        oldWidget.server.url == widget.server.url &&
        oldWidget.server.userId == widget.server.userId) {
      return;
    }
    _libraries.dispose();
    _loadLibraries();
  }

  @override
  void dispose() {
    if (_ownsRepository) _repository.dispose();
    _libraries.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _libraries,
    builder: (context, _) {
      final libraries = _libraries.data;
      if (libraries == null && _libraries.isLoading) {
        return _LibrarySectionSkeleton(overviewOnly: widget.overviewOnly);
      }
      if (libraries == null && _libraries.error != null) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: CoveButton(
            tone: CoveButtonTone.outlined,
            onPressed: _libraries.refresh,
            icon: const Icon(Icons.refresh),
            child: Text(context.l10n.text('媒体库加载失败，点击重试')),
          ),
        );
      }
      final arrangedLibraries = widget.server.arrangeLibraries(
        libraries ?? const <MediaItem>[],
        (library) => library.id,
      );
      return Column(
        children: [
          if (arrangedLibraries.isNotEmpty)
            _LibraryOverviewRail(
              server: widget.server,
              libraries: arrangedLibraries,
              horizontalPadding: widget.horizontalPadding,
              showHeader: !widget.overviewOnly,
              onRefresh: _libraries.refreshError == null
                  ? null
                  : _libraries.refresh,
              landscapeCardWidthScale: widget.landscapeCardWidthScale,
            ),
          if (!widget.overviewOnly)
            for (final library in arrangedLibraries)
              _LibraryRail(
                key: ValueKey('${widget.server.url}/${library.id}'),
                server: widget.server,
                library: library,
                repository: _repository,
                horizontalPadding: widget.horizontalPadding,
                landscape: widget.landscape,
              ),
        ],
      );
    },
  );
}

class _LibraryOverviewRail extends StatelessWidget {
  const _LibraryOverviewRail({
    required this.server,
    required this.libraries,
    required this.horizontalPadding,
    required this.showHeader,
    this.onRefresh,
    required this.landscapeCardWidthScale,
  });

  final Server server;
  final List<MediaItem> libraries;
  final double horizontalPadding;
  final bool showHeader;
  final VoidCallback? onRefresh;
  final double landscapeCardWidthScale;

  @override
  Widget build(BuildContext context) {
    final fluentWindows =
        isWindowsDesktop &&
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.fluent;
    if (fluentWindows) {
      return _WindowsLibraryOverviewStrip(
        server: server,
        libraries: libraries,
        horizontalPadding: horizontalPadding,
        showHeader: showHeader,
        onRefresh: onRefresh,
        onOpen: (library) => _openLibraryRoute(context, server, library),
      );
    }
    return MediaRail(
      title: context.l10n.text('媒体库'),
      server: server,
      items: libraries,
      showHeader: showHeader,
      landscape: true,
      landscapeCardWidthScale: landscapeCardWidthScale,
      horizontalPadding: horizontalPadding,
      onRefresh: onRefresh,
      onOpen: (library) => _openLibraryRoute(context, server, library),
    );
  }
}

class _WindowsLibraryOverviewStrip extends StatelessWidget {
  const _WindowsLibraryOverviewStrip({
    required this.server,
    required this.libraries,
    required this.horizontalPadding,
    required this.showHeader,
    required this.onOpen,
    this.onRefresh,
  });

  final Server server;
  final List<MediaItem> libraries;
  final double horizontalPadding;
  final bool showHeader;
  final ValueChanged<MediaItem> onOpen;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showHeader)
          Padding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              22,
              horizontalPadding,
              12,
            ),
            child: Row(
              children: [
                Text(
                  context.l10n.text('我的媒体'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                  ),
                ),
                if (onRefresh != null) ...[
                  const SizedBox(width: 6),
                  CoveIconButton(
                    onPressed: onRefresh,
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    tooltip: context.l10n.text('刷新'),
                  ),
                ],
                const Spacer(),
              ],
            ),
          ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          child: LayoutBuilder(
            builder: (context, constraints) {
              const gap = 12.0;
              final available = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : 960.0;
              final columns = ((available + gap) / 220).floor().clamp(2, 6);
              final cardWidth = ((available - gap * (columns - 1)) / columns)
                  .clamp(150.0, 280.0)
                  .toDouble();
              final cardHeight = (cardWidth * 9 / 16)
                  .clamp(104.0, 144.0)
                  .toDouble();
              return Wrap(
                key: const ValueKey('windows-library-overview-grid'),
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final library in libraries)
                    _WindowsLibraryCoverCard(
                      server: server,
                      library: library,
                      width: cardWidth,
                      height: cardHeight,
                      onTap: () => onOpen(library),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _WindowsLibraryCoverCard extends StatefulWidget {
  const _WindowsLibraryCoverCard({
    required this.server,
    required this.library,
    required this.onTap,
    this.width = 228,
    this.height = 130,
  });

  final Server server;
  final MediaItem library;
  final VoidCallback onTap;
  final double width;
  final double height;

  @override
  State<_WindowsLibraryCoverCard> createState() =>
      _WindowsLibraryCoverCardState();
}

class _WindowsLibraryCoverCardState extends State<_WindowsLibraryCoverCard> {
  var _hovered = false;

  IconData _libraryIcon(MediaItem library) {
    final type = (library.collectionType ?? '').toLowerCase();
    return switch (type) {
      'movies' => Icons.movie_outlined,
      'tvshows' => Icons.tv_outlined,
      'music' => Icons.album_outlined,
      'boxsets' => Icons.collections_bookmark_outlined,
      'homevideos' || 'photos' => Icons.photo_library_outlined,
      _ => Icons.video_library_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final palette = switch (widget.library.collectionType?.toLowerCase()) {
      'movies' => const [Color(0xff764947), Color(0xff382f44)],
      'tvshows' => const [Color(0xff386269), Color(0xff223649)],
      'music' => const [Color(0xff725989), Color(0xff342e4b)],
      _ => const [Color(0xff536988), Color(0xff293747)],
    };
    final image = MediaImageRequest.bestAvailable(
      widget.server,
      widget.library,
      landscape: true,
      role: MediaImageRole.episode,
      quality: AppDisplayLayoutScope.imageQualityOf(context),
    );
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        key: ValueKey('windows-library-cover-${widget.library.id}'),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _hovered ? 1.02 : 1.0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              color: CoveWindowsFluentTokens.contentSurface(brightness),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _hovered
                    ? (isDark
                          ? Colors.white.withValues(alpha: 0.24)
                          : Colors.black.withValues(alpha: 0.16))
                    : CoveWindowsFluentTokens.cardBorderColor(brightness),
              ),
              boxShadow: _hovered
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isDark ? 0.34 : 0.10,
                        ),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : null,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CachedNetworkImage(
                    imageUrl: image.uri.toString(),
                    httpHeaders: image.headers,
                    cacheKey: image.cacheKey,
                    cacheManager: CoveImageCacheManager.instance,
                    fit: BoxFit.cover,
                    fadeInDuration: const Duration(milliseconds: 220),
                    fadeInCurve: Curves.easeOut,
                    placeholder: (_, _) => ColoredBox(
                      color: CoveWindowsFluentTokens.contentSurfaceSecondary(
                        brightness,
                      ),
                    ),
                    errorWidget: (_, _, _) => Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: palette,
                        ),
                      ),
                      alignment: const Alignment(.82, -.42),
                      child: Icon(
                        _libraryIcon(widget.library),
                        size: 64,
                        color: Colors.white24,
                      ),
                    ),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.58, 1.0],
                        colors: [Color(0x00000000), Color(0x9E000000)],
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    start: 12,
                    end: 12,
                    bottom: 9,
                    child: Text(
                      widget.library.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                        shadows: [
                          Shadow(
                            color: Color(0x80000000),
                            blurRadius: 6,
                            offset: Offset(0, 1),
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
      ),
    );
  }
}

class _LibraryRail extends StatefulWidget {
  const _LibraryRail({
    super.key,
    required this.server,
    required this.library,
    required this.repository,
    required this.horizontalPadding,
    required this.landscape,
  });
  final Server server;
  final MediaItem library;
  final MediaServerRepository repository;
  final double horizontalPadding;
  final bool landscape;

  @override
  State<_LibraryRail> createState() => _LibraryRailState();
}

class _LibraryRailState extends State<_LibraryRail> {
  late final MediaSwrController<MediaItemPage> _items;

  @override
  void initState() {
    super.initState();
    _items = MediaSwrController(
      widget.server,
      'library/${widget.library.id}/items',
      () => widget.library.isMusicLibrary
          ? widget.repository.musicAlbums(widget.server, widget.library.id)
          : widget.repository.items(widget.server, widget.library.id),
      (page) => page.toSnapshotJson(),
      MediaItemPage.fromSnapshotJson,
      abortableFetch: (abortTrigger) => widget.library.isMusicLibrary
          ? widget.repository.musicAlbums(
              widget.server,
              widget.library.id,
              abortTrigger: abortTrigger,
            )
          : widget.repository.items(
              widget.server,
              widget.library.id,
              abortTrigger: abortTrigger,
            ),
    )..load();
  }

  @override
  void dispose() {
    _items.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _items,
    builder: (context, _) {
      final page = _items.data;
      if (page == null && _items.isLoading) {
        return const _LibraryRailSkeleton();
      }
      if (page == null && _items.error != null) {
        return _LibraryRailMessage(
          title: widget.library.title,
          message: context.l10n.text('暂时无法加载'),
          onRetry: _items.refresh,
        );
      }
      if (page == null || page.items.isEmpty) {
        return _LibraryRailMessage(
          title: widget.library.title,
          message: context.l10n.text('暂无内容'),
        );
      }
      final items = page.items;
      final fluentWindows =
          isWindowsDesktop &&
          CoveDesignSystemScope.of(context) == CoveInterfaceStyle.fluent;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              widget.horizontalPadding,
              fluentWindows ? 20 : 22,
              widget.horizontalPadding,
              fluentWindows ? 10 : 10,
            ),
            child: Row(
              children: [
                if (fluentWindows)
                  Container(
                    width: 3.5,
                    height: 18,
                    margin: const EdgeInsetsDirectional.only(end: 9),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                Expanded(
                  child: Text(
                    widget.library.title,
                    style: fluentWindows
                        ? Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                          )
                        : Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                if (_items.refreshError != null)
                  CoveIconButton(
                    onPressed: _items.refresh,
                    icon: const Icon(Icons.refresh_rounded),
                    tooltip: context.l10n.text('刷新'),
                  ),
                CoveButton(
                  tone: CoveButtonTone.text,
                  onPressed: () =>
                      _openLibraryRoute(context, widget.server, widget.library),
                  child: Text(context.l10n.text('更多')),
                ),
              ],
            ),
          ),
          MediaRail(
            title: '',
            server: widget.server,
            items: items,
            showHeader: false,
            horizontalPadding: widget.horizontalPadding,
            landscape: widget.landscape,
            onOpen: (item) => Navigator.of(context).pushNamed(
              AppRoutes.detail,
              arguments: ServerMediaItemArguments(
                server: widget.server,
                item: item,
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _LibraryRailMessage extends StatelessWidget {
  const _LibraryRailMessage({
    required this.title,
    required this.message,
    this.onRetry,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 22, 20, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(
              onRetry == null ? Icons.inbox_outlined : Icons.cloud_off_outlined,
              size: 20,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Text(message),
            if (onRetry != null) ...[
              const Spacer(),
              CoveButton(
                tone: CoveButtonTone.text,
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 18),
                child: Text(context.l10n.text('重试')),
              ),
            ],
          ],
        ),
      ],
    ),
  );
}

class _LibrarySectionSkeleton extends StatelessWidget {
  const _LibrarySectionSkeleton({this.overviewOnly = false});

  final bool overviewOnly;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const _LibraryRailSkeleton(landscape: true),
      if (!overviewOnly) const _LibraryRailSkeleton(),
    ],
  );
}

class _LibraryRailSkeleton extends StatelessWidget {
  const _LibraryRailSkeleton({this.landscape = false});

  final bool landscape;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    final layout = AppDisplayLayoutScope.of(context);
    final windowsCover = isWindowsDesktop && landscape;
    final cardWidth = windowsCover
        ? 248.0
        : landscape
        ? layout.posterWidth * 1.55
        : layout.posterWidth;
    final imageHeight = windowsCover
        ? 126.0
        : landscape
        ? cardWidth * 9 / 16
        : layout.posterHeight;
    final radius = isWindowsDesktop ? 10.0 : 4.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(6),
            ),
            child: const SizedBox(width: 112, height: 22),
          ),
        ),
        SizedBox(
          height: windowsCover ? imageHeight + 8 : imageHeight + 58,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            itemCount: isWindowsDesktop ? 5 : 3,
            separatorBuilder: (_, _) => SizedBox(width: layout.railSpacing),
            itemBuilder: (_, _) => DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(radius),
              ),
              child: SizedBox(width: cardWidth, height: imageHeight),
            ),
          ),
        ),
      ],
    );
  }
}
