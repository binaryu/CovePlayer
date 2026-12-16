import 'package:flutter/material.dart';

import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../core/diagnostics/runtime_diagnostic_log.dart';
import '../library/local_media_state_store.dart';
import '../library/media_item.dart';
import '../servers/server.dart';

Future<Duration> resolveExternalMpvResumePosition(
  BuildContext context, {
  required Server server,
  required MediaItem item,
  MediaItem? series,
  required Duration serverPosition,
}) async {
  final store = LocalMediaStateStore.shared;
  ServerPlaybackHistoryMatch? match;
  try {
    match = await store.resolveServerPlaybackHistory(
      server: server,
      item: item,
      series: series,
    );
  } on Object catch (error) {
    _recordHistoryFailure('local_playback_history_read_failed', error);
    return serverPosition;
  }
  if (match == null) return serverPosition;

  final localPosition = match.record.resumePosition;
  if (match.confidence == ServerPlaybackHistoryMatchConfidence.strong) {
    try {
      await store.adoptServerPlaybackHistoryMatch(
        server: server,
        item: item,
        series: series,
        match: match,
      );
    } on Object catch (error) {
      _recordHistoryFailure('local_playback_history_migration_failed', error);
    }
  }
  if (localPosition <= serverPosition) return serverPosition;
  if (!match.requiresConfirmation) return localPosition;
  if (!context.mounted) return serverPosition;

  final confirmed = await showCoveConfirmationDialog(
    context,
    title: context.l10n.text('恢复本地观看进度'),
    message: context.l10n.format('找到可能属于此媒体的本地进度 {position}，是否继续播放？', {
      'position': _historyPositionLabel(localPosition),
    }),
    confirmLabel: context.l10n.text('恢复进度'),
    icon: Icons.history_rounded,
  );
  if (!confirmed) return serverPosition;
  try {
    await store.adoptServerPlaybackHistoryMatch(
      server: server,
      item: item,
      series: series,
      match: match,
    );
  } on Object catch (error) {
    _recordHistoryFailure('local_playback_history_migration_failed', error);
  }
  return localPosition;
}

void _recordHistoryFailure(String event, Object error) {
  RuntimeDiagnosticLog.instance.record(
    level: RuntimeDiagnosticLevel.warning,
    category: RuntimeDiagnosticCategory.playback,
    event: event,
    fields: {'error': error},
  );
}

String _historyPositionLabel(Duration value) {
  String two(int number) => number.toString().padLeft(2, '0');
  final hours = value.inHours;
  final minutes = value.inMinutes.remainder(60);
  final seconds = value.inSeconds.remainder(60);
  return hours > 0
      ? '$hours:${two(minutes)}:${two(seconds)}'
      : '${two(minutes)}:${two(seconds)}';
}
