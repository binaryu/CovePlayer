import 'dart:async';

import 'package:flutter/cupertino.dart' as cupertino;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/router.dart';
import '../../core/platform/safe_stream_cancel.dart';
import '../../core/storage/app_preferences.dart';
import '../../player/player_engine.dart';
import '../home/cupertino_home_components.dart';
import '../servers/server.dart';
import '../servers/session_controller.dart';
import 'offline_download.dart';
import 'offline_download_manifest.dart';
import 'offline_playback_policy.dart';
import 'offline_playback_progress.dart';
import 'playback_target.dart';

class OfflineDownloadsPage extends StatefulWidget {
  const OfflineDownloadsPage({
    super.key,
    required this.sessionController,
    required this.preferences,
    this.readManifest,
  });

  final SessionController sessionController;
  final AppPreferences preferences;
  final Future<OfflineDownloadManifestSnapshot> Function()? readManifest;

  @override
  State<OfflineDownloadsPage> createState() => _OfflineDownloadsPageState();
}

class _OfflineDownloadsPageState extends State<OfflineDownloadsPage> {
  late Future<_OfflineDownloadsData> _downloads;
  StreamSubscription<OfflineDownload>? _downloadChanges;
  final Set<String> _busyDownloads = {};

  @override
  void initState() {
    super.initState();
    _reload();
    if (OfflineDownloads.isSupported) {
      _downloadChanges = OfflineDownloads.changes.listen((_) {
        if (mounted) setState(_reload);
      });
    }
  }

  @override
  void dispose() {
    unawaited(cancelPlatformStream(_downloadChanges));
    _downloadChanges = null;
    super.dispose();
  }

  void _reload() {
    _downloads = _loadDownloads();
  }

  Future<_OfflineDownloadsData> _loadDownloads() async {
    late final List<OfflineDownload> downloads;
    try {
      downloads = (await OfflineDownloads.list())
          .where((item) => !OfflineDownloads.isMusicCacheId(item.id))
          .toList();
    } on Object catch (error) {
      if (error is MissingPluginException || error is PlatformException) {
        throw const _OfflineDownloadsUnavailable();
      }
      rethrow;
    }
    final readManifest = widget.readManifest ?? OfflineDownloadManifestStore.shared.read;
    final manifest = await readManifest();
    return _OfflineDownloadsData(downloads: downloads, manifest: manifest);
  }

  Future<void> _refresh() async {
    setState(_reload);
    await _downloads;
  }

  Future<void> _runRowAction(
    OfflineDownload download,
    Future<void> Function() action, {
    String failureMessage = '无法更新下载任务',
  }) async {
    if (_busyDownloads.contains(download.id)) return;
    setState(() => _busyDownloads.add(download.id));
    try {
      await action();
      if (mounted) setState(_reload);
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text(failureMessage),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busyDownloads.remove(download.id));
    }
  }

  Future<void> _remove(OfflineDownload download) async {
    if (_busyDownloads.contains(download.id)) return;
    setState(() => _busyDownloads.add(download.id));
    final text = context.l10n;
    final active = _isPendingDownload(download);
    final completed = download.state == OfflineDownloadState.completed;
    final action = active
        ? '取消下载'
        : completed
        ? '删除离线媒体'
        : '移除下载';
    final message = active
        ? '取消后会删除已经下载的部分。'
        : completed
        ? '删除后离线文件将从设备移除。'
        : '移除后会删除这个任务保留的下载数据。';
    var removed = false;
    try {
      await showCoveDialog<void>(
        context,
        barrierDismissible: false,
        builder: (dialogContext) {
          var removing = false;
          String? error;
          return StatefulBuilder(
            builder: (context, setDialogState) => CoveDialog(
              title: Text(text.text(action)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text.text(message)),
                  if (error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      text.text(error!),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                CoveDialogAction(
                  label: text.text('取消'),
                  onPressed: removing
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                ),
                CoveDialogAction(
                  label: text.text(removing ? '正在处理…' : action),
                  tone: CoveButtonTone.destructive,
                  onPressed: removing
                      ? null
                      : () async {
                          setDialogState(() {
                            removing = true;
                            error = null;
                          });
                          try {
                            await OfflineDownloads.remove(download.id);
                            await OfflineDownloadManifestStore.shared.remove(
                              download.id,
                            );
                            removed = true;
                            if (dialogContext.mounted) {
                              Navigator.of(dialogContext).pop();
                            }
                          } on Object {
                            if (dialogContext.mounted) {
                              setDialogState(() {
                                removing = false;
                                error = '无法移除下载';
                              });
                            }
                          }
                        },
                ),
              ],
            ),
          );
        },
      );
      if (removed && mounted) setState(_reload);
    } finally {
      if (mounted) setState(() => _busyDownloads.remove(download.id));
    }
  }

  Future<void> _pause(OfflineDownload download) async {
    await _runRowAction(
      download,
      () => OfflineDownloads.pause(download.id),
      failureMessage: '无法暂停下载',
    );
  }

  Future<void> _resume(OfflineDownload download) async {
    await _runRowAction(
      download,
      () => OfflineDownloads.resume(download.id),
      failureMessage: '无法恢复下载',
    );
  }

  Future<void> _retry(OfflineDownload download) async {
    await _runRowAction(
      download,
      () => OfflineDownloads.retry(download.id),
      failureMessage: '无法重试下载',
    );
  }

  Server? _serverFor(OfflineDownloadManifestEntry entry) => widget
      .sessionController
      .servers
      .where(
        (server) =>
            server.id == entry.serverId && server.userId == entry.userId,
      )
      .firstOrNull;

  Future<void> _play(
    OfflineDownload download,
    OfflineDownloadManifestEntry entry,
  ) async {
    final server = _serverFor(entry);
    if (server == null) {
      showCoveFeedback(context, context.l10n.text('原媒体来源当前不可用'));
      return;
    }
    await _runRowAction(download, () async {
      final source = await OfflineDownloads.completedSource(download.id);
      if (source == null) {
        throw const _OfflinePlaybackUnavailable();
      }
      final item = entry.item;
      final resumeTicks = item.resumeTicks ?? 0;
      final resumePosition =
          await OfflinePlaybackProgress.shared.resumePosition(server, item) ??
          (resumeTicks <= 0
              ? Duration.zero
              : Duration(microseconds: resumeTicks ~/ 10));
      final target = PlaybackTarget(
        itemId: item.id,
        mediaSourceId: '',
        playSessionId: 'offline-${download.id}',
        playMethod: 'DirectPlay',
        source: source,
        externalSubtitles: const [],
        mediaDuration: item.runtimeTicks == null
            ? null
            : Duration(microseconds: item.runtimeTicks! ~/ 10),
        resumePosition: resumePosition,
      );
      if (!mounted) return;
      await Navigator.of(context, rootNavigator: true).pushNamed(
        AppRoutes.player,
        arguments: PlayerRouteArguments(
          source: PlayerSource(
            url: source,
            title: item.title,
            offlineCacheKey: download.id,
            offlineOnly: true,
          ),
          server: server,
          target: target,
          engine: OfflinePlaybackFallback.engine,
          requestedEngine: widget.preferences.playerEngine,
          initialEngineReason: 'offline_playback',
          playbackPreferences: widget.preferences.playbackPreferences(),
          queue: [item],
          mediaItem: item,
          danmuApiEndpoints: widget.preferences.danmuApiEndpoints,
        ),
      );
    }, failureMessage: '无法播放离线媒体');
  }

  VoidCallback? _playAction(
    OfflineDownload download,
    OfflineDownloadManifestSnapshot manifest,
  ) {
    if (download.state != OfflineDownloadState.completed) return null;
    final entry = manifest.entries[download.id];
    if (entry == null || _serverFor(entry) == null) return null;
    return () => _play(download, entry);
  }

  String? _playbackUnavailableReason(
    OfflineDownload download,
    OfflineDownloadManifestSnapshot manifest,
  ) {
    if (download.state != OfflineDownloadState.completed) return null;
    final entry = manifest.entries[download.id];
    if (manifest.isCorrupted || entry == null) {
      return '此任务缺少有效的离线播放信息';
    }
    if (_serverFor(entry) == null) return '原媒体来源当前不可用';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final interfaceStyle = CoveDesignSystemScope.of(context);
    final isCupertino = interfaceStyle == CoveInterfaceStyle.cupertino;
    return FutureBuilder<_OfflineDownloadsData>(
      future: _downloads,
      builder: (context, snapshot) {
        final children = <Widget>[];
        if (snapshot.connectionState != ConnectionState.done &&
            !snapshot.hasData) {
          children.addAll([
            const SizedBox(height: 240),
            Center(
              child: isCupertino
                  ? const cupertino.CupertinoActivityIndicator()
                  : const CircularProgressIndicator(),
            ),
          ]);
        } else if (snapshot.hasError) {
          final unavailable = snapshot.error is _OfflineDownloadsUnavailable;
          children.addAll([
            const SizedBox(height: 120),
            Icon(
              unavailable ? Icons.phone_android_outlined : Icons.cloud_off,
              size: 48,
            ),
            const SizedBox(height: 16),
            Center(
              child: Text(
                text.text(unavailable ? '当前平台暂不支持离线下载' : '无法读取离线下载'),
                textAlign: TextAlign.center,
                style: isCupertino
                    ? CoveCupertinoTypography.status(context)
                    : null,
              ),
            ),
            if (!unavailable) ...[
              const SizedBox(height: 12),
              Center(
                child: CoveButton(
                  onPressed: () => setState(_reload),
                  icon: const Icon(Icons.refresh),
                  child: Text(text.text('重试')),
                ),
              ),
            ],
          ]);
        } else {
          final data = snapshot.data!;
          final downloads = data.downloads;
          if (downloads.isEmpty) {
            children.addAll([
              const SizedBox(height: 180),
              const Icon(Icons.download_outlined, size: 48),
              const SizedBox(height: 16),
              Center(
                child: Text(
                  text.text('还没有离线媒体'),
                  style: isCupertino
                      ? CoveCupertinoTypography.status(context)
                      : null,
                ),
              ),
            ]);
          } else {
            final activeDownloads = downloads
                .where(_isPendingDownload)
                .toList(growable: false);
            final historyDownloads = downloads
                .where((download) => !_isPendingDownload(download))
                .toList(growable: false);
            children.addAll([
              if (activeDownloads.isNotEmpty) ...[
                _DownloadSectionTitle(
                  label: text.text('进行中'),
                  count: activeDownloads.length,
                ),
                for (final download in activeDownloads) ...[
                  _DownloadTile(
                    download: download,
                    busy: _busyDownloads.contains(download.id),
                    onPause: download.isActive ? () => _pause(download) : null,
                    onResume: download.state == OfflineDownloadState.paused
                        ? () => _resume(download)
                        : null,
                    onRetry: download.state == OfflineDownloadState.failed
                        ? () => _retry(download)
                        : null,
                    onPlay: null,
                    onRemove: () => _remove(download),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
              if (historyDownloads.isNotEmpty) ...[
                if (activeDownloads.isNotEmpty) const SizedBox(height: 8),
                _DownloadSectionTitle(
                  label: text.text('历史记录'),
                  count: historyDownloads.length,
                ),
                for (final download in historyDownloads) ...[
                  _DownloadTile(
                    download: download,
                    busy: _busyDownloads.contains(download.id),
                    onPause: null,
                    onResume: null,
                    onRetry: download.state == OfflineDownloadState.failed
                        ? () => _retry(download)
                        : null,
                    onPlay: _playAction(download, data.manifest),
                    playbackUnavailableReason: _playbackUnavailableReason(
                      download,
                      data.manifest,
                    ),
                    onRemove: () => _remove(download),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ]);
          }
        }

        if (isCupertino) {
          return CoveCupertinoPage(
            title: '离线下载',
            role: CoveCupertinoPageRole.standard,
            onRefresh: _refresh,
            trailing: CoveCupertinoGlassIconButton(
              icon: cupertino.CupertinoIcons.refresh,
              label: text.text('刷新下载状态'),
              onPressed: _refresh,
            ),
            children: children,
          );
        }

        final content = ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: children,
        );
        if (interfaceStyle == CoveInterfaceStyle.fluent) {
          return CovePageScaffold(
            title: text.text('离线下载'),
            actions: [
              CoveIconButton(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded),
                tooltip: text.text('刷新下载状态'),
              ),
            ],
            body: content,
          );
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(text.text('离线下载')),
            actions: [
              IconButton(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded),
                tooltip: text.text('刷新下载状态'),
              ),
            ],
          ),
          body: RefreshIndicator(onRefresh: _refresh, child: content),
        );
      },
    );
  }
}

bool _isPendingDownload(OfflineDownload download) =>
    download.isActive ||
    download.state == OfflineDownloadState.paused ||
    download.state == OfflineDownloadState.failed;

class _DownloadSectionTitle extends StatelessWidget {
  const _DownloadSectionTitle({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
    child: Text(
      '$label ($count)',
      style: CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino
          ? CoveCupertinoTypography.sectionTitle(context)
          : Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
    ),
  );
}

class _DownloadTile extends StatelessWidget {
  const _DownloadTile({
    required this.download,
    required this.busy,
    required this.onPause,
    required this.onResume,
    required this.onRetry,
    required this.onPlay,
    this.playbackUnavailableReason,
    required this.onRemove,
  });

  final OfflineDownload download;
  final bool busy;
  final VoidCallback? onPause;
  final VoidCallback? onResume;
  final VoidCallback? onRetry;
  final VoidCallback? onPlay;
  final String? playbackUnavailableReason;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final progress = download.contentLength > 0
        ? download.bytesDownloaded / download.contentLength
        : null;
    final failureReason = _failureReasonLabel(text, download);
    final isCupertino =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    final hasRecoverableProgress =
        download.bytesDownloaded > 0 &&
        (download.state == OfflineDownloadState.queued ||
            download.state == OfflineDownloadState.waitingForWifi ||
            download.state == OfflineDownloadState.paused);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.movie_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                download.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: isCupertino
                    ? CoveCupertinoTypography.body(context)
                    : Theme.of(context).textTheme.titleMedium,
              ),
            ),
            CoveMenuButton(
              // Android keeps the anchored Material MenuAnchor(...) backend;
              // Windows resolves the same commands to a Fluent flyout.
              actions: [
                if (onPlay != null)
                  CoveMenuAction(onPressed: onPlay, label: text.text('播放')),
                if (onPause != null)
                  CoveMenuAction(
                    onPressed: onPause,
                    label: text.text('暂停下载'),
                  ),
                if (onResume != null)
                  CoveMenuAction(
                    onPressed: onResume,
                    label: text.text('恢复下载'),
                  ),
                if (onRetry != null)
                  CoveMenuAction(
                    onPressed: onRetry,
                    label: text.text('重试下载'),
                  ),
                CoveMenuAction(
                  onPressed: onRemove,
                  label: text.text('移除下载'),
                  destructive: true,
                ),
              ],
              builder: (context, onPressed, isOpen) {
                final button = CoveIconButton(
                  onPressed: busy ? null : onPressed,
                  icon: busy
                      ? SizedBox.square(
                          dimension: 18,
                          child: isCupertino
                              ? const cupertino.CupertinoActivityIndicator(
                                  radius: 9,
                                )
                              : const CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          isCupertino
                              ? cupertino.CupertinoIcons.ellipsis
                              : Icons.more_vert,
                        ),
                  tooltip: text.text('更多选项'),
                );
                return isCupertino
                    ? Semantics(
                        button: true,
                        label: text.text('更多选项'),
                        child: button,
                      )
                    : button;
              },
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          _stateLabel(text, download.state),
          style: isCupertino
              ? CoveCupertinoTypography.settingsDescription(context)
              : null,
        ),
        if (playbackUnavailableReason != null) ...[
          const SizedBox(height: 4),
          Text(
            text.text(playbackUnavailableReason!),
            style: (isCupertino
                    ? CoveCupertinoTypography.settingsDescription(context)
                    : Theme.of(context).textTheme.bodySmall)
                ?.copyWith(color: Theme.of(context).colorScheme.error),
          ),
        ],
        if (failureReason != null) ...[
          const SizedBox(height: 4),
          Text(
            failureReason,
            style: (isCupertino
                    ? CoveCupertinoTypography.settingsDescription(context)
                    : Theme.of(context).textTheme.bodySmall)
                ?.copyWith(color: Theme.of(context).colorScheme.error),
          ),
        ],
        if (hasRecoverableProgress) ...[
          const SizedBox(height: 4),
          Text(
            text.format('已保留 {size}，将从此处继续下载', {
              'size': _sizeLabel(download.bytesDownloaded),
            }),
            style: isCupertino
                ? CoveCupertinoTypography.settingsDescription(context)
                : Theme.of(context).textTheme.bodySmall,
          ),
        ],
        if (progress != null) ...[
          const SizedBox(height: 8),
          if (isCupertino)
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: progress.clamp(0, 1).toDouble(),
                minHeight: 4,
                color: CoveCupertinoColors.selectionAccent(context),
                backgroundColor: cupertino.CupertinoColors.tertiarySystemFill
                    .resolveFrom(context),
              ),
            )
          else
            LinearProgressIndicator(value: progress.clamp(0, 1).toDouble()),
          const SizedBox(height: 4),
          Text(
            '${_sizeLabel(download.bytesDownloaded)} / ${_sizeLabel(download.contentLength)}',
            style: isCupertino
                ? CoveCupertinoTypography.metadata(context)
                : null,
          ),
        ],
      ],
    );
    const padding = EdgeInsets.fromLTRB(16, 12, 8, 12);
    return isCupertino
        ? CoveCupertinoGroupedSurface(
            child: Padding(padding: padding, child: content),
          )
        : CoveCard(padding: padding, child: content);
  }
}

String _stateLabel(CoveLocalizations text, OfflineDownloadState state) =>
    text.text(switch (state) {
      OfflineDownloadState.queued => '排队中',
      OfflineDownloadState.waitingForWifi => '等待 Wi-Fi',
      OfflineDownloadState.downloading => '下载中',
      OfflineDownloadState.paused => '已暂停',
      OfflineDownloadState.completed => '已完成',
      OfflineDownloadState.failed => '下载失败',
      OfflineDownloadState.none => '未下载',
    });

String? _failureReasonLabel(CoveLocalizations text, OfflineDownload download) {
  if (download.state != OfflineDownloadState.failed) return null;
  return switch (download.failureReason) {
    OfflineDownloadFailureReason.authentication => text.text(
      '登录凭据已失效，请重新登录后重试下载',
    ),
    OfflineDownloadFailureReason.forbidden => text.text('当前账户无权下载此媒体'),
    OfflineDownloadFailureReason.sourceExpired => text.text(
      '媒体地址已失效，请返回详情页重新发起下载',
    ),
    OfflineDownloadFailureReason.network => text.text('网络连接中断，请检查网络后重试下载'),
    OfflineDownloadFailureReason.server => text.text('服务器暂时无法下载，请稍后重试'),
    OfflineDownloadFailureReason.unknown => text.text('下载失败，请重试'),
    null => null,
  };
}

String _sizeLabel(int bytes) {
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

class _OfflineDownloadsUnavailable implements Exception {
  const _OfflineDownloadsUnavailable();
}

class _OfflinePlaybackUnavailable implements Exception {
  const _OfflinePlaybackUnavailable();
}

class _OfflineDownloadsData {
  const _OfflineDownloadsData({
    required this.downloads,
    required this.manifest,
  });

  final List<OfflineDownload> downloads;
  final OfflineDownloadManifestSnapshot manifest;
}
