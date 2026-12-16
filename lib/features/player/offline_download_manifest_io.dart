import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../core/storage/app_data_directory.dart';
import 'offline_download_manifest_models.dart';

class OfflineDownloadManifestStore {
  OfflineDownloadManifestStore({
    Future<Directory> Function()? applicationSupportDirectory,
  }) : _directory =
           (applicationSupportDirectory ??
           AppDataDirectory.shared.applicationSupportDirectory)();

  static final shared = OfflineDownloadManifestStore();

  static const _schemaVersion = 1;
  static const _fileName = 'offline_download_manifest_v1.json';
  static const _maximumBytes = 4 * 1024 * 1024;

  final Future<Directory> _directory;
  Future<void> _pendingWrite = Future.value();

  Future<OfflineDownloadManifestSnapshot> read() async {
    await _pendingWrite;
    try {
      return OfflineDownloadManifestSnapshot(entries: await _readEntries());
    } on Object {
      return const OfflineDownloadManifestSnapshot(
        entries: {},
        isCorrupted: true,
      );
    }
  }

  Future<void> put(OfflineDownloadManifestEntry entry) => _serialize(() async {
    final entries = await _readEntries();
    entries[entry.downloadId] = entry;
    await _writeEntries(entries);
  });

  Future<void> remove(String downloadId) => _serialize(() async {
    final entries = await _readEntries();
    if (entries.remove(downloadId) == null) return;
    await _writeEntries(entries);
  });

  Future<void> _serialize(Future<void> Function() operation) {
    final result = _pendingWrite.then((_) => operation());
    _pendingWrite = result.catchError((Object _) {});
    return result;
  }

  Future<Map<String, OfflineDownloadManifestEntry>> _readEntries() async {
    final file = await _file();
    if (!await file.exists()) return {};
    if (await file.length() > _maximumBytes) {
      throw const FormatException('Offline download manifest is too large.');
    }
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map || decoded['schemaVersion'] != _schemaVersion) {
      throw const FormatException('Unsupported offline download manifest.');
    }
    final rawEntries = decoded['entries'];
    if (rawEntries is! List) {
      throw const FormatException('Invalid offline download manifest.');
    }
    final entries = <String, OfflineDownloadManifestEntry>{};
    for (final raw in rawEntries) {
      if (raw is! Map) {
        throw const FormatException('Invalid offline download manifest.');
      }
      final entry = OfflineDownloadManifestEntry.fromJson(
        Map<String, dynamic>.from(raw),
      );
      if (entries.containsKey(entry.downloadId)) {
        throw const FormatException(
          'Duplicate offline download manifest entry.',
        );
      }
      entries[entry.downloadId] = entry;
    }
    return entries;
  }

  Future<void> _writeEntries(
    Map<String, OfflineDownloadManifestEntry> entries,
  ) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final payload = jsonEncode({
      'schemaVersion': _schemaVersion,
      'entries': entries.values.map((entry) => entry.toJson()).toList(),
    });
    if (utf8.encode(payload).length > _maximumBytes) {
      throw const FormatException('Offline download manifest is too large.');
    }
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(payload, flush: true);
    try {
      await temporary.rename(file.path);
    } on FileSystemException {
      if (await file.exists()) await file.delete();
      await temporary.rename(file.path);
    }
  }

  Future<File> _file() async {
    final directory = await _directory;
    return File('${directory.path}${Platform.pathSeparator}$_fileName');
  }
}
