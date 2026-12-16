import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../../core/domain/server.dart';
import '../../core/storage/app_data_directory.dart';
import 'media_item.dart';
import 'media_source.dart';

part 'local_media_state_store_server_history.dart';

/// Stores local-source metadata and the bounded server playback fallback used
/// by managed external players.
///
/// Media files, raw server paths, directory permissions, server sessions, and
/// credentials never enter this document. A missing or invalid document is
/// treated as empty.
class LocalMediaStateStore {
  LocalMediaStateStore({AppDataDirectory? dataDirectory})
    : _dataDirectory = dataDirectory ?? AppDataDirectory.shared;

  static const _schemaVersion = 1;
  static const _fileName = 'local_media_state_v1.json';
  static const _maximumSources = 8;
  static const _maximumStatesPerSource = 1000;
  static const _maximumIndexEntriesPerSource = 20000;
  static final shared = LocalMediaStateStore();
  static Future<void> _documentMutationTail = Future<void>.value();

  final AppDataDirectory _dataDirectory;
  var _lastReadHadCorruption = false;
  var _lastReadRecoveredFromBackup = false;

  /// Whether the most recent read found an existing but invalid primary file.
  bool get lastReadHadCorruption => _lastReadHadCorruption;

  /// Whether the most recent read successfully used the `.bak` document.
  bool get lastReadRecoveredFromBackup => _lastReadRecoveredFromBackup;

  Future<String?> readLastRoot() async {
    await _documentMutationTail;
    final document = await _readDocument();
    final root = document?['lastRoot'];
    return root is String && root.trim().isNotEmpty ? root : null;
  }

  Future<void> writeLastRoot(String rootPath) async {
    await _mutateDocument(
      (document) => document['lastRoot'] = _normalizeRoot(rootPath),
    );
  }

  Future<void> clearLastRoot() async {
    await _mutateDocument((document) => document['lastRoot'] = null);
  }

  Future<Map<String, MediaUserState>> readAndroidStates() async {
    await _documentMutationTail;
    final document = await _readDocument();
    return _androidStates(document ?? const {});
  }

  Future<void> updateAndroidState(
    String id,
    MediaUserState Function(MediaUserState current) update,
  ) => _mutateDocument((document) {
    final states = _androidStates(document);
    final next = update(states.remove(id) ?? const MediaUserState());
    document['androidMediaStates'] = _encodeStates({id: next, ...states});
  }, exposeFailure: true);

  Map<String, MediaUserState> _androidStates(Map<String, dynamic> document) {
    final states = _decodeStates(document['androidMediaStates'] as List? ?? []);
    final sources = document['sources'] as List? ?? [];
    for (final source in sources.whereType<Map>()) {
      final root = source['root'];
      if (root is! String ||
          (!root.startsWith('content://') &&
              root != 'remote-media-source:android-open')) {
        continue;
      }
      for (final entry in _decodeStates(
        source['states'] as List? ?? [],
      ).entries) {
        final uri = Uri.tryParse(entry.key);
        final id = uri == null
            ? entry.key
            : androidDocumentStateId(uri) ?? entry.key;
        states.putIfAbsent(id, () => entry.value);
      }
    }
    return states;
  }

  static String? androidDocumentStateId(Uri uri) {
    final segments = uri.pathSegments;
    if (uri.scheme != 'content' ||
        segments.length < 2 ||
        segments[segments.length - 2] != 'document') {
      return null;
    }
    final id = segments.last;
    final separator = id.indexOf(':');
    if (uri.host == 'com.android.externalstorage.documents' && separator >= 0) {
      return 'storage:${id.substring(0, separator).toLowerCase()}:${id.substring(separator + 1)}';
    }
    return 'document:${uri.host}:$id';
  }

  Future<Map<String, dynamic>> readAndroidLibrary() async {
    await _documentMutationTail;
    final document = await _readDocument();
    return Map<String, dynamic>.from(document?['androidLibrary'] as Map? ?? {});
  }

  Future<void> updateAndroidLibrary(
    void Function(Map<String, dynamic> library) update,
  ) => _mutateDocument((document) {
    final library = Map<String, dynamic>.from(
      document['androidLibrary'] as Map? ?? {},
    );
    update(library);
    document['androidLibrary'] = library;
  }, exposeFailure: true);

  Future<Map<String, MediaUserState>> readStates(String rootPath) async {
    await _documentMutationTail;
    final document = await _readDocument();
    final sources = document?['sources'];
    if (sources is! List) return {};
    final normalizedRoot = _normalizeRoot(rootPath);
    for (final value in sources) {
      if (value is! Map) continue;
      if (value['root'] != normalizedRoot || value['states'] is! List) {
        continue;
      }
      return _decodeStates(value['states'] as List);
    }
    return {};
  }

  Future<void> writeStates(
    String rootPath,
    Map<String, MediaUserState> states,
  ) async {
    final normalizedRoot = _normalizeRoot(rootPath);
    final encoded = _encodeStates(states);
    await _mutateDocument((document) {
      final sources = (document['sources'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map(Map<String, dynamic>.from)
          .where((source) => source['root'] is String)
          .toList();
      final existing = sources
          .where((source) => source['root'] == normalizedRoot)
          .firstOrNull;
      final source = existing ?? <String, dynamic>{'root': normalizedRoot};
      source['states'] = encoded;
      sources.removeWhere((entry) => entry['root'] == normalizedRoot);
      sources.insert(0, source);
      document['sources'] = sources.take(_maximumSources).toList();
    });
  }

  List<Map<String, Object?>> _encodeStates(
    Map<String, MediaUserState> states,
  ) => states.entries
      .where((entry) => _validResourceId(entry.key))
      .take(_maximumStatesPerSource)
      .map(
        (entry) => {
          'resourceId': entry.key,
          'isFavorite': entry.value.isFavorite,
          'resumeMilliseconds': entry.value.resumePosition.inMilliseconds,
          'lastPlayedAt': entry.value.lastPlayedAt?.toIso8601String(),
          'isPlayed': entry.value.isPlayed,
          'externalSubtitleLabel': entry.value.externalSubtitleLabel,
          'externalSubtitlesDisabled': entry.value.externalSubtitlesDisabled,
        },
      )
      .toList(growable: false);

  Future<Map<String, LocalMediaIndexEntry>> readIndex(String rootPath) async {
    await _documentMutationTail;
    final document = await _readDocument();
    final sources = document?['sources'];
    if (sources is! List) return {};
    final normalizedRoot = _normalizeRoot(rootPath);
    for (final value in sources) {
      if (value is! Map || value['root'] != normalizedRoot) continue;
      final rawIndex = value['index'];
      if (rawIndex is! List) return {};
      final result = <String, LocalMediaIndexEntry>{};
      for (final raw in rawIndex.take(_maximumIndexEntriesPerSource)) {
        if (raw is! Map) continue;
        final entry = LocalMediaIndexEntry.fromJson(raw);
        if (entry != null) result[entry.resourceId] = entry;
      }
      return result;
    }
    return {};
  }

  Future<void> writeIndex(
    String rootPath,
    Map<String, LocalMediaIndexEntry> index,
  ) async {
    final normalizedRoot = _normalizeRoot(rootPath);
    final encoded = index.values
        .where((entry) => _validResourceId(entry.resourceId))
        .take(_maximumIndexEntriesPerSource)
        .map((entry) => entry.toJson())
        .toList(growable: false);
    await _mutateDocument((document) {
      final sources = (document['sources'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map(Map<String, dynamic>.from)
          .where((source) => source['root'] is String)
          .toList();
      final existing = sources
          .where((source) => source['root'] == normalizedRoot)
          .firstOrNull;
      final source = existing ?? <String, dynamic>{'root': normalizedRoot};
      source['index'] = encoded;
      if (existing == null) sources.insert(0, source);
      document['sources'] = sources.take(_maximumSources).toList();
    });
  }

  Future<void> _mutateDocument(
    void Function(Map<String, dynamic> document) update, {
    bool exposeFailure = false,
  }) {
    final operation = _documentMutationTail.then((_) async {
      final document = await _readDocument() ?? _emptyDocument();
      update(document);
      await _writeDocument(document, exposeFailure: exposeFailure);
    });
    _documentMutationTail = operation.then<void>((_) {}, onError: (_, _) {});
    return operation;
  }

  Future<Map<String, dynamic>?> _readDocument() async {
    _lastReadHadCorruption = false;
    _lastReadRecoveredFromBackup = false;
    try {
      final file = await _file();
      if (!await file.exists()) return null;
      final document = await _decodeDocument(file);
      if (document != null) return document;
      _lastReadHadCorruption = true;
      final backup = File('${file.path}.bak');
      if (await backup.exists()) {
        final recovered = await _decodeDocument(backup);
        if (recovered != null) {
          _lastReadRecoveredFromBackup = true;
          return recovered;
        }
      }
    } on Object {
      _lastReadHadCorruption = true;
    }
    return null;
  }

  Future<Map<String, dynamic>?> _decodeDocument(File file) async {
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map || decoded['schemaVersion'] != _schemaVersion) {
        return null;
      }
      return Map<String, dynamic>.from(decoded);
    } on Object {
      return null;
    }
  }

  Future<void> _writeDocument(
    Map<String, dynamic> document, {
    bool exposeFailure = false,
  }) async {
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      final temporary = File('${file.path}.tmp');
      await temporary.writeAsString(jsonEncode(document), flush: true);
      final backup = File('${file.path}.bak');
      final recoveredFromBackup =
          _lastReadHadCorruption && _lastReadRecoveredFromBackup;
      if (await file.exists()) {
        if (recoveredFromBackup) {
          // Keep the known-good backup while replacing the corrupt primary.
          await file.delete();
        } else {
          if (await backup.exists()) await backup.delete();
          await file.rename(backup.path);
        }
      }
      try {
        await temporary.rename(file.path);
      } catch (_) {
        if (await backup.exists() && !await file.exists()) {
          await backup.rename(file.path);
        }
        rethrow;
      } finally {
        if (await temporary.exists()) await temporary.delete();
      }
    } on Object {
      if (exposeFailure) rethrow;
      // Playback and browsing remain usable when app-owned metadata cannot be
      // persisted because the platform data directory is unavailable.
    }
  }

  Future<File> _file() async {
    final directory = await _dataDirectory.applicationSupportDirectory();
    return File('${directory.path}${Platform.pathSeparator}$_fileName');
  }

  Map<String, dynamic> _emptyDocument() => {
    'schemaVersion': _schemaVersion,
    'lastRoot': null,
    'sources': <Map<String, dynamic>>[],
  };

  Map<String, MediaUserState> _decodeStates(List values) {
    final states = <String, MediaUserState>{};
    for (final value in values.take(_maximumStatesPerSource)) {
      if (value is! Map) continue;
      final resourceId = value['resourceId'];
      if (resourceId is! String || !_validResourceId(resourceId)) continue;
      final milliseconds = value['resumeMilliseconds'];
      final lastPlayedAt = value['lastPlayedAt'];
      final parsedMilliseconds = milliseconds is num ? milliseconds.toInt() : 0;
      states[resourceId] = MediaUserState(
        isFavorite: value['isFavorite'] == true,
        resumePosition: Duration(
          milliseconds: parsedMilliseconds.clamp(0, 7 * 24 * 60 * 60 * 1000),
        ),
        lastPlayedAt: lastPlayedAt is String
            ? DateTime.tryParse(lastPlayedAt)?.toUtc()
            : null,
        isPlayed: value['isPlayed'] == true,
        externalSubtitleLabel: switch (value['externalSubtitleLabel']) {
          final String label
              when label.trim().isNotEmpty && label.length <= 256 =>
            label.trim(),
          _ => null,
        },
        externalSubtitlesDisabled: value['externalSubtitlesDisabled'] == true,
      );
    }
    return states;
  }

  String _normalizeRoot(String path) {
    if (path.startsWith('content://') ||
        path.startsWith('remote-media-source:')) {
      return path;
    }
    var normalized = Directory(path).absolute.path.replaceAll(r'\', '/');
    while (normalized.length > 1 && normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    return Platform.isWindows ? normalized.toLowerCase() : normalized;
  }

  bool _validResourceId(String value) =>
      value.isNotEmpty && value.length <= 2048 && !value.contains('\\');
}

class LocalMediaIndexEntry {
  const LocalMediaIndexEntry({
    required this.resourceId,
    required this.isDirectory,
    required this.modifiedMilliseconds,
    required this.size,
    this.contentIdentity,
  });

  final String resourceId;
  final bool isDirectory;
  final int modifiedMilliseconds;
  final int size;
  final String? contentIdentity;

  Map<String, Object> toJson() => {
    'resourceId': resourceId,
    'isDirectory': isDirectory,
    'modifiedMilliseconds': modifiedMilliseconds,
    'size': size,
    'contentIdentity': ?contentIdentity,
  };

  static LocalMediaIndexEntry? fromJson(Map raw) {
    final resourceId = raw['resourceId'];
    final modified = raw['modifiedMilliseconds'];
    final size = raw['size'];
    final identity = raw['contentIdentity'];
    if (resourceId is! String ||
        resourceId.isEmpty ||
        resourceId.contains('\\') ||
        modified is! num ||
        size is! num) {
      return null;
    }
    return LocalMediaIndexEntry(
      resourceId: resourceId,
      isDirectory: raw['isDirectory'] == true,
      // Keep the persisted bounds exactly representable in JavaScript. The
      // index only needs to distinguish practical filesystem timestamps and
      // sizes; using the signed 53-bit range also preserves the int type after
      // num.clamp on Web.
      modifiedMilliseconds: modified.toInt().clamp(0, 9007199254740991).toInt(),
      size: size.toInt().clamp(0, 9007199254740991).toInt(),
      contentIdentity:
          identity is String &&
              RegExp(r'^v1:\d+:[0-9a-f]{64}$').hasMatch(identity)
          ? identity
          : null,
    );
  }
}

extension on Iterable<Map<String, dynamic>> {
  Map<String, dynamic>? get firstOrNull => isEmpty ? null : first;
}
