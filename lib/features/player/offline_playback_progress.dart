import 'dart:async';
import 'dart:convert';

import '../../core/diagnostics/runtime_diagnostic_log.dart';
import '../../core/storage/cove_secure_storage.dart';
import '../library/media_item.dart';
import '../library/media_server_repository.dart';
import '../servers/server.dart';

class OfflinePlaybackProgress {
  OfflinePlaybackProgress._();

  static final shared = OfflinePlaybackProgress._();
  static const _storageKey = 'offline_playback_progress_v1';

  final _active = <String, int>{};
  Map<String, _OfflineProgress>? _entries;
  Future<void> _writes = Future.value();
  bool _syncing = false;

  String _key(Server server, String itemId) =>
      jsonEncode([server.id, server.userId, itemId]);

  void begin(Server server, String itemId) {
    final key = _key(server, itemId);
    _active.update(key, (count) => count + 1, ifAbsent: () => 1);
  }

  void end(Server server, String itemId) {
    final key = _key(server, itemId);
    final count = _active[key] ?? 0;
    if (count <= 1) {
      _active.remove(key);
    } else {
      _active[key] = count - 1;
    }
  }

  Future<Duration?> resumePosition(Server server, MediaItem item) async {
    await _writes;
    final entry = (await _load())[_key(server, item.id)];
    if (entry == null || item.lastPlayedAt?.isAfter(entry.updatedAt) == true) {
      return null;
    }
    return entry.completed ? Duration.zero : entry.position;
  }

  Future<void> record(
    Server server,
    String itemId,
    Duration position, {
    required bool completed,
  }) {
    final entry = _OfflineProgress(
      position: position,
      completed: completed,
      updatedAt: DateTime.now().toUtc(),
      pending: true,
    );
    return _write((entries) {
      final key = _key(server, itemId);
      final previous = entries[key];
      if (previous?.position == position && previous?.completed == completed) {
        return false;
      }
      entries[key] = entry;
      return true;
    });
  }

  Future<void> sync(List<Server> Function() servers) async {
    if (_syncing || servers().isEmpty) return;
    _syncing = true;
    MediaServerRepository? repository;
    try {
      await _writes;
      final entries = await _load();
      final pending = entries.entries
          .where(
            (entry) => entry.value.pending && !_active.containsKey(entry.key),
          )
          .toList();
      if (pending.isEmpty) return;
      repository = MediaServerRepository();
      for (final record in pending) {
        final [serverId, userId, itemId] = (jsonDecode(record.key) as List)
            .cast<String>();
        final server = servers()
            .where(
              (server) =>
                  server.id == serverId &&
                  server.userId == userId &&
                  server.token.isNotEmpty,
            )
            .firstOrNull;
        if (server == null) continue;
        final progress = record.value;
        try {
          final state = await repository.offlineProgressState(server, itemId);
          await _writes;
          if (_active.containsKey(record.key) ||
              !identical(_entries?[record.key], progress) ||
              !servers().any(
                (current) =>
                    current.id == server.id &&
                    current.userId == server.userId &&
                    current.token == server.token,
              )) {
            continue;
          }
          final serverPlayedAt = state.item.lastPlayedAt;
          final newerServerProgress =
              serverPlayedAt != null &&
              serverPlayedAt.isAfter(progress.updatedAt);
          if (!newerServerProgress) {
            await repository.reportOfflineProgress(
              server,
              itemId,
              progress.position,
              playedAt: progress.updatedAt,
              completed: progress.completed,
              remoteServerId: state.remoteServerId,
            );
          }
          await _write((entries) {
            if (!identical(entries[record.key], progress)) return false;
            final serverTicks = state.item.resumeTicks ?? 0;
            entries[record.key] = _OfflineProgress(
              position: newerServerProgress
                  ? Duration(microseconds: serverTicks ~/ 10)
                  : progress.position,
              completed: newerServerProgress
                  ? state.item.isPlayed && serverTicks <= 0
                  : progress.completed,
              updatedAt: newerServerProgress
                  ? serverPlayedAt
                  : progress.updatedAt,
              pending: false,
            );
            return true;
          });
        } on Object catch (error) {
          logFailure('offline_progress_sync_failed', error);
        }
      }
    } on Object catch (error) {
      logFailure('offline_progress_sync_failed', error);
    } finally {
      repository?.dispose();
      _syncing = false;
    }
  }

  static void logFailure(String event, Object error) {
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: event,
      fields: {'error_type': error.runtimeType},
    );
  }

  Future<Map<String, _OfflineProgress>> _load() async {
    if (_entries case final entries?) return entries;
    final raw = await coveSecureStorage.read(key: _storageKey);
    if (raw == null) return _entries ??= {};
    final values = jsonDecode(raw) as Map<String, dynamic>;
    return _entries ??= values.map((key, value) {
      final json = value as Map<String, dynamic>;
      return MapEntry(
        key,
        _OfflineProgress(
          position: Duration(microseconds: json['position'] as int),
          completed: json['completed'] as bool,
          updatedAt: DateTime.parse(json['updatedAt'] as String),
          pending: json['pending'] as bool,
        ),
      );
    });
  }

  Future<void> _write(bool Function(Map<String, _OfflineProgress>) change) {
    final write = _writes.then((_) async {
      final entries = Map<String, _OfflineProgress>.of(await _load());
      if (!change(entries)) return;
      await coveSecureStorage.write(
        key: _storageKey,
        value: jsonEncode(entries),
      );
      _entries = entries;
    });
    _writes = write.catchError((Object _) {});
    return write;
  }
}

class _OfflineProgress {
  const _OfflineProgress({
    required this.position,
    required this.completed,
    required this.updatedAt,
    required this.pending,
  });

  final Duration position;
  final bool completed;
  final DateTime updatedAt;
  final bool pending;

  Map<String, Object> toJson() => {
    'position': position.inMicroseconds,
    'completed': completed,
    'updatedAt': updatedAt.toIso8601String(),
    'pending': pending,
  };
}
