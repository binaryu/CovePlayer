import 'package:flutter/material.dart';

import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../core/simkl/simkl_service.dart';
import '../library/media_item.dart';
import '../library/media_server_repository.dart';
import '../servers/server.dart';

class SimklPlaybackSelection {
  const SimklPlaybackSelection({
    required this.position,
    this.media,
    this.syncRevision,
    this.preserveRemoteProgress = false,
  });

  final Duration? position;
  final Map<String, Object>? media;
  final int? syncRevision;
  final bool preserveRemoteProgress;
}

enum _SimklResumeChoice { server, simkl, cancel }

Future<SimklPlaybackSelection?> resolveSimklPlayback({
  required BuildContext context,
  required SimklService simkl,
  required MediaServerRepository repository,
  required Server server,
  required MediaItem item,
  MediaItem? series,
  Duration? serverPosition,
  bool fromBeginning = false,
  bool previousSyncFailed = false,
}) async {
  final fallback = SimklPlaybackSelection(
    position: fromBeginning ? Duration.zero : serverPosition,
  );
  final preserveRemote = SimklPlaybackSelection(
    position: fallback.position,
    preserveRemoteProgress: true,
  );
  if (item.type != 'Movie' && item.type != 'Episode') return fallback;
  try {
    await simkl.load();
    if (!simkl.playbackSyncEnabled) return fallback;
    if (previousSyncFailed) {
      throw const SimklException('上一集的 Simkl 进度未能保存');
    }
    final revision = simkl.playbackSyncRevision;
    var metadata = item;
    if (item.type == 'Episode' &&
        (item.parentIndexNumber == null || item.indexNumber == null)) {
      metadata = await repository.detail(server, item.id);
    }
    final media = await _resolveSimklMedia(
      repository: repository,
      server: server,
      item: metadata,
      series: series,
    );
    final record = await simkl.playbackProgress(media, syncRevision: revision);
    if (!context.mounted) return null;
    var position = fallback.position;
    if (record != null && !record.sameEpisode) {
      return preserveRemote;
    } else if (record != null && record.progress > 0 && !fromBeginning) {
      if ((metadata.runtimeTicks ?? 0) <= 0 || metadata.resumeTicks == null) {
        metadata = await repository.detail(server, item.id);
      }
      if (!context.mounted) return null;
      final runtimeTicks = metadata.runtimeTicks ?? 0;
      final resumeTicks = metadata.resumeTicks;
      final knownServerPosition = resumeTicks == null
          ? null
          : Duration(microseconds: resumeTicks ~/ 10);
      if (runtimeTicks <= 0) {
        return preserveRemote;
      } else {
        final simklPosition = Duration(
          microseconds: ((runtimeTicks ~/ 10) * record.progress / 100).round(),
        );
        if (knownServerPosition != null &&
            knownServerPosition <= Duration.zero) {
          position = simklPosition;
        } else if (knownServerPosition != null &&
            (knownServerPosition - simklPosition).abs() <=
                const Duration(seconds: 30)) {
          position = knownServerPosition;
        } else {
          final serverLabel = knownServerPosition == null
              ? '服务器进度（由服务器决定）'
              : '服务器进度 ${_positionLabel(knownServerPosition)}';
          final choice = await showCoveChoiceDialog<_SimklResumeChoice>(
            context,
            title: context.l10n.text('选择续播进度'),
            value: null,
            choices: [
              CoveChoiceOption(
                value: _SimklResumeChoice.simkl,
                label: context.l10n.text(
                  'Simkl 进度 ${_positionLabel(simklPosition)}',
                ),
              ),
              CoveChoiceOption(
                value: _SimklResumeChoice.server,
                label: context.l10n.text(serverLabel),
              ),
              CoveChoiceOption(
                value: _SimklResumeChoice.cancel,
                label: context.l10n.text('取消播放'),
              ),
            ],
          );
          if (choice == null || choice == _SimklResumeChoice.cancel) {
            return null;
          }
          position = choice == _SimklResumeChoice.simkl
              ? simklPosition
              : knownServerPosition;
        }
      }
    }
    if (!simkl.playbackSyncEnabled || revision != simkl.playbackSyncRevision) {
      throw const SimklException('Simkl 连接或同步设置已变化');
    }
    return SimklPlaybackSelection(
      position: position,
      media: media,
      syncRevision: revision,
    );
  } on Object catch (error) {
    simkl.reportSyncError(error);
    return preserveRemote;
  }
}

Future<Map<String, Object>> _resolveSimklMedia({
  required MediaServerRepository repository,
  required Server server,
  required MediaItem item,
  MediaItem? series,
}) async {
  var media = item;
  if (item.type == 'Episode') {
    if (item.parentIndexNumber == null || item.indexNumber == null) {
      throw const SimklException('剧集缺少季号或集号，无法同步 Simkl');
    }
    if (series != null &&
        series.type == 'Series' &&
        series.id == item.seriesId) {
      media = series;
    } else {
      final ancestors = await repository.ancestors(server, item.id);
      media =
          ancestors
              .where(
                (ancestor) =>
                    ancestor.type == 'Series' &&
                    (item.seriesId == null || ancestor.id == item.seriesId),
              )
              .firstOrNull ??
          (throw const SimklException('未找到剧集所属系列，无法同步 Simkl'));
    }
  }
  if (media.tmdbId == null && media.imdbId == null && media.tvdbId == null) {
    media = await repository.detail(server, media.id);
  }
  final tmdb = int.tryParse(media.tmdbId ?? '');
  final ids = <String, Object>{
    if (tmdb != null && tmdb > 0) 'tmdb': tmdb.toString(),
    if (media.imdbId != null) 'imdb': media.imdbId!,
    if (media.tvdbId != null) 'tvdb': media.tvdbId!,
  };
  if (ids.isEmpty) {
    throw SimklException(
      item.type == 'Episode'
          ? '系列缺少 TMDB、IMDb 或 TVDB ID，无法同步 Simkl'
          : '电影缺少 TMDB、IMDb 或 TVDB ID，无法同步 Simkl',
    );
  }
  if (item.type == 'Movie') {
    return {
      'movie': {'ids': ids},
    };
  }
  return {
    'show': {'ids': ids},
    'episode': {'season': item.parentIndexNumber!, 'number': item.indexNumber!},
  };
}

String _positionLabel(Duration value) {
  String two(int number) => number.toString().padLeft(2, '0');
  final hours = value.inHours;
  final minutes = value.inMinutes.remainder(60);
  final seconds = value.inSeconds.remainder(60);
  return hours > 0
      ? '$hours:${two(minutes)}:${two(seconds)}'
      : '${value.inMinutes}:${two(seconds)}';
}
