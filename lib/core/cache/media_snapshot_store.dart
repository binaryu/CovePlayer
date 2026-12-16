import 'dart:convert';
import 'dart:io';

import '../domain/server.dart';
import '../storage/app_data_directory.dart';

class MediaSnapshotStore {
  MediaSnapshotStore({
    Future<Directory> Function()? applicationSupportDirectory,
  }) : _applicationSupportDirectory =
           applicationSupportDirectory ??
           AppDataDirectory.shared.applicationSupportDirectory;

  static const _schemaVersion = 1;
  static int _temporarySequence = 0;
  static bool _cacheEnabled = true;
  static Duration? _maximumAge = const Duration(days: 30);

  static void configure({
    required bool enabled,
    required Duration? maximumAge,
  }) {
    _cacheEnabled = enabled;
    _maximumAge = maximumAge;
  }

  final Future<Directory> Function() _applicationSupportDirectory;

  Future<Map<String, dynamic>?> read(Server server, String resourceKey) async {
    if (!_cacheEnabled) return null;
    final file = await _fileFor(server, resourceKey);
    await _restoreBackupIfNeeded(file);
    if (!await file.exists()) return null;
    try {
      final value = jsonDecode(await file.readAsString());
      if (value is! Map<String, dynamic> ||
          value['schemaVersion'] != _schemaVersion ||
          value['serverId'] != server.id ||
          value['userId'] != server.userId ||
          value['resourceKey'] != resourceKey) {
        return null;
      }
      final maximumAge = _maximumAge;
      final savedAt = DateTime.tryParse(value['savedAt'] as String? ?? '');
      if (maximumAge != null &&
          (savedAt == null ||
              DateTime.now().toUtc().difference(savedAt.toUtc()) >
                  maximumAge)) {
        await file.delete();
        return null;
      }
      final payload = value['payload'];
      return payload is Map<String, dynamic> ? payload : null;
    } on FormatException {
      return null;
    }
  }

  Future<void> write(
    Server server,
    String resourceKey,
    Map<String, dynamic> payload,
  ) async {
    if (!_cacheEnabled) return;
    final file = await _fileFor(server, resourceKey);
    await file.parent.create(recursive: true);
    final temporary = _temporaryFileFor(file);
    try {
      await temporary.writeAsString(
        jsonEncode({
          'schemaVersion': _schemaVersion,
          'serverId': server.id,
          'userId': server.userId,
          'resourceKey': resourceKey,
          'savedAt': DateTime.now().toUtc().toIso8601String(),
          'payload': payload,
        }),
        flush: true,
      );
      await _replaceSnapshot(file, temporary);
    } on Object {
      try {
        if (await temporary.exists()) await temporary.delete();
      } on Object {
        // Preserve the write failure when temporary cleanup also fails.
      }
      rethrow;
    }
  }

  Future<void> remove(Server server, String resourceKey) async {
    final file = await _fileFor(server, resourceKey);
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Cache invalidation is best effort; callers have already updated the
      // authoritative in-memory state.
    }
  }

  Future<int> cacheSizeBytes() async {
    final directory = await _cacheDirectory();
    if (!await directory.exists()) return 0;
    var total = 0;
    await for (final entity in directory.list(recursive: true)) {
      if (entity is File) total += await entity.length();
    }
    return total;
  }

  Future<void> clear() async {
    final directory = await _cacheDirectory();
    if (await directory.exists()) await directory.delete(recursive: true);
  }

  Future<Directory> _cacheDirectory() async {
    final directory = await _applicationSupportDirectory();
    return Directory('${directory.path}/browse-snapshots/v1');
  }

  Future<File> _fileFor(Server server, String resourceKey) async {
    final serverKey = Uri.encodeComponent(server.id);
    final userKey = Uri.encodeComponent(server.userId);
    final resource = Uri.encodeComponent(resourceKey);
    return File(
      '${(await _cacheDirectory()).path}/$serverKey/$userKey/$resource.json',
    );
  }

  File _temporaryFileFor(File file) => File(
    '${file.path}.${DateTime.now().microsecondsSinceEpoch}.${_temporarySequence++}.tmp',
  );

  File _backupFileFor(File file) => File(
    '${file.path}.${DateTime.now().microsecondsSinceEpoch}.${_temporarySequence++}.bak',
  );

  /// Replaces a snapshot without ever writing directly into its live file.
  ///
  /// POSIX filesystems atomically replace an existing target with [File.rename].
  /// Windows may reject that operation when the target exists, so its fallback
  /// moves the old complete snapshot aside first and restores it if the new
  /// rename fails. A power loss during that small fallback window leaves a
  /// complete `.bak` file which [read] recovers on the next launch.
  Future<void> _replaceSnapshot(File target, File replacement) async {
    try {
      await replacement.rename(target.path);
      return;
    } on FileSystemException {
      if (!await target.exists()) rethrow;
    }

    final backup = _backupFileFor(target);
    await target.rename(backup.path);
    try {
      await replacement.rename(target.path);
    } on Object {
      try {
        if (!await target.exists() && await backup.exists()) {
          await backup.rename(target.path);
        }
      } on Object {
        // A later read can still recover the complete backup.
      }
      rethrow;
    }

    try {
      if (await backup.exists()) await backup.delete();
    } on Object {
      // A stale backup is harmless while the new snapshot is present.
    }
  }

  Future<void> _restoreBackupIfNeeded(File target) async {
    if (await target.exists() || !await target.parent.exists()) return;
    final prefix = '${_normalizedPath(target.absolute.path)}.';
    final backups = <File>[];
    await for (final entity in target.parent.list()) {
      if (entity is File &&
          _normalizedPath(entity.absolute.path).startsWith(prefix) &&
          _normalizedPath(entity.absolute.path).endsWith('.bak')) {
        backups.add(entity);
      }
    }
    if (backups.isEmpty) return;
    backups.sort(
      (left, right) =>
          right.lastModifiedSync().compareTo(left.lastModifiedSync()),
    );
    try {
      await backups.first.rename(target.path);
    } on FileSystemException {
      // The caller will treat a missing/corrupt snapshot as a cache miss.
    }
  }

  String _normalizedPath(String value) => value.replaceAll('\\', '/');
}
