import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../home/server_library_summary_controller.dart';
import '../library/media_server_repository.dart';
import 'server.dart';
import 'server_icon_cache.dart';

Future<void> showServerLibraryStatisticsDialog(
  BuildContext context,
  Server server,
) {
  if (CoveDesignSystemScope.of(context) != CoveInterfaceStyle.cupertino) {
    return showCoveAdaptiveSheet<void>(
      context,
      builder: (_) => _ServerLibraryStatisticsSheet(server: server),
    );
  }
  return showCupertinoModalPopup<void>(
    context: context,
    barrierColor: const Color(0x24000000),
    builder: (sheetContext) => SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 640,
              maxHeight: MediaQuery.sizeOf(sheetContext).height * .72,
            ),
            child: _CupertinoStatisticsSurface(
              child: _ServerLibraryStatisticsSheet(server: server),
            ),
          ),
        ),
      ),
    ),
  );
}

class _CupertinoStatisticsSurface extends StatelessWidget {
  const _CupertinoStatisticsSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(32));
    // 统一走共享玻璃材质适配器；非 shader 路径为同色磨砂/实底。
    return CoveCupertinoMaterialSurface(
      borderRadius: radius,
      fallbackColor: CoveCupertinoColors.floatingSurface.resolveFrom(context),
      borderColor: CoveCupertinoColors.floatingBorder.resolveFrom(context),
      frostedFallback: true,
      elevated: true,
      child: ClipRSuperellipse(borderRadius: radius, child: child),
    );
  }
}

class _ServerLibraryStatisticsSheet extends StatefulWidget {
  const _ServerLibraryStatisticsSheet({required this.server});

  final Server server;

  @override
  State<_ServerLibraryStatisticsSheet> createState() =>
      _ServerLibraryStatisticsSheetState();
}

class _ServerLibraryStatisticsSheetState
    extends State<_ServerLibraryStatisticsSheet> {
  late final MediaServerRepository _repository;
  late final ServerLibrarySummaryController _summary;
  late final Future<ServerLibrarySummary> _withoutVersions;

  @override
  void initState() {
    super.initState();
    _repository = MediaServerRepository();
    _summary = ServerLibrarySummaryController(
      widget.server,
      () => _repository.librarySummary(widget.server),
      abortableFetch: (abortTrigger) =>
          _repository.librarySummary(widget.server, abortTrigger: abortTrigger),
    )..load();
    _withoutVersions = _repository.librarySummaryWithoutVersions(widget.server);
  }

  @override
  void dispose() {
    _summary.dispose();
    _repository.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _summary,
    builder: (context, _) => FutureBuilder<ServerLibrarySummary>(
      future: _withoutVersions,
      builder: (context, snapshot) {
        final withVersions = _reachable(_summary.data);
        final withoutVersions = _reachable(snapshot.data);
        final statusColor = _statusColor(context, withVersions);
        final isUnavailable = withVersions == null && _summary.error != null;
        return SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ServerIdentity(server: widget.server, statusColor: statusColor),
              const SizedBox(height: 16),
              _StatisticsTable(
                withoutVersions: withoutVersions,
                withVersions: withVersions,
              ),
              if (isUnavailable) ...[
                const SizedBox(height: 14),
                Text(
                  context.l10n.text('暂时无法读取'),
                  style: CoveCupertinoTypography.metadata(context),
                ),
              ],
            ],
          ),
        );
      },
    ),
  );

  ServerLibrarySummary? _reachable(ServerLibrarySummary? summary) =>
      summary?.isReachable == true ? summary : null;

  Color _statusColor(BuildContext context, ServerLibrarySummary? summary) {
    if (summary != null) {
      return CupertinoColors.systemGreen.resolveFrom(context);
    }
    if (_summary.error != null) {
      return CupertinoColors.systemRed.resolveFrom(context);
    }
    return CupertinoColors.systemOrange.resolveFrom(context);
  }
}

class _ServerIdentity extends StatelessWidget {
  const _ServerIdentity({required this.server, required this.statusColor});

  final Server server;
  final Color statusColor;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      _ServerAvatar(server: server),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    server.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: CupertinoColors.label.resolveFrom(context),
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              server.routeName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: CoveCupertinoTypography.metadata(context)
                  .copyWith(fontSize: 13.5),
            ),
          ],
        ),
      ),
    ],
  );
}

class _ServerAvatar extends StatelessWidget {
  const _ServerAvatar({required this.server});

  final Server server;

  @override
  Widget build(BuildContext context) =>
      ClipOval(child: SizedBox.square(dimension: 46, child: _icon(context)));

  Widget _icon(BuildContext context) {
    final icon = server.icon;
    if (icon == null || icon.isEmpty) return _fallback(context);
    if (icon.startsWith('asset:')) {
      return Image.asset(
        icon.substring('asset:'.length),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _fallback(context),
      );
    }
    return CachedNetworkImage(
      imageUrl: icon,
      httpHeaders: ServerIconCache.headersFor(server, icon),
      cacheKey: ServerIconCache.keyFor(icon),
      cacheManager: CoveImageCacheManager.instance,
      fit: BoxFit.cover,
      placeholder: (_, _) => _fallback(context),
      errorWidget: (_, _, _) => _fallback(context),
    );
  }

  Widget _fallback(BuildContext context) => ColoredBox(
    color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
    child: Padding(
      padding: const EdgeInsets.all(10),
      child: Image.asset(
        server.kind == ServerKind.emby
            ? 'assets/images/servers/emby.png'
            : 'assets/images/servers/jellyfin.png',
        fit: BoxFit.contain,
      ),
    ),
  );
}

class _StatisticsTable extends StatelessWidget {
  const _StatisticsTable({
    required this.withoutVersions,
    required this.withVersions,
  });

  final ServerLibrarySummary? withoutVersions;
  final ServerLibrarySummary? withVersions;

  @override
  Widget build(BuildContext context) {
    final rows = [
      (context.l10n.text('电影'), withoutVersions?.movies, withVersions?.movies),
      (context.l10n.text('剧集'), withoutVersions?.series, withVersions?.series),
      (
        context.l10n.text('集'),
        withoutVersions?.episodes,
        withVersions?.episodes,
      ),
    ];
    return Table(
      columnWidths: const {
        0: FlexColumnWidth(.9),
        1: FlexColumnWidth(1.05),
        2: FlexColumnWidth(1.05),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          children: [
            const SizedBox(height: 36),
            _header(context, '不含多版本'),
            _header(context, '包含多版本'),
          ],
        ),
        for (final row in rows)
          TableRow(
            children: [
              _label(context, row.$1),
              _value(context, row.$2),
              _value(context, row.$3),
            ],
          ),
      ],
    );
  }

  Widget _header(BuildContext context, String value) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
    child: Text(
      context.l10n.text(value),
      maxLines: 2,
      textAlign: TextAlign.end,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: CupertinoColors.secondaryLabel.resolveFrom(context),
      ),
    ),
  );

  Widget _label(BuildContext context, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 11),
    child: Text(
      value,
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: CupertinoColors.label.resolveFrom(context),
      ),
    ),
  );

  Widget _value(BuildContext context, int? value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 11),
    child: Text(
      value?.toString() ?? '—',
      textAlign: TextAlign.end,
      style: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: CupertinoColors.label.resolveFrom(context),
      ),
    ),
  );
}
