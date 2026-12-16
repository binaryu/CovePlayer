part of 'local_media_state_store.dart';

const _serverPlaybackProviderNames = {
  'tmdb',
  'imdb',
  'tvdb',
  'tvmaze',
  'anidb',
};

enum ServerPlaybackHistoryMatchConfidence { exactItem, strong, possible }

class ServerPlaybackHistoryMatch {
  const ServerPlaybackHistoryMatch({
    required this.record,
    required this.confidence,
  });

  final ServerPlaybackHistoryRecord record;
  final ServerPlaybackHistoryMatchConfidence confidence;

  bool get requiresConfirmation =>
      confidence == ServerPlaybackHistoryMatchConfidence.possible;
}

class ServerPlaybackHistoryRecord {
  const ServerPlaybackHistoryRecord({
    required this.serverId,
    required this.userId,
    required this.itemId,
    required this.mediaType,
    required this.title,
    required this.normalizedTitle,
    required this.normalizedSeriesTitle,
    required this.providerIds,
    required this.seriesProviderIds,
    required this.pathHash,
    required this.seasonNumber,
    required this.episodeNumber,
    required this.year,
    required this.runtimeMilliseconds,
    required this.positionMilliseconds,
    required this.durationMilliseconds,
    required this.updatedAt,
  });

  final String serverId;
  final String userId;
  final String itemId;
  final String mediaType;
  final String title;
  final String normalizedTitle;
  final String normalizedSeriesTitle;
  final Map<String, String> providerIds;
  final Map<String, String> seriesProviderIds;
  final String? pathHash;
  final int? seasonNumber;
  final int? episodeNumber;
  final int? year;
  final int? runtimeMilliseconds;
  final int positionMilliseconds;
  final int? durationMilliseconds;
  final DateTime updatedAt;

  Duration get resumePosition {
    final duration = durationMilliseconds;
    if (positionMilliseconds <= 0) return Duration.zero;
    if (duration != null && duration > 0) {
      final remaining = duration - positionMilliseconds;
      if (remaining <= 90000 || remaining <= duration * .05) {
        return Duration.zero;
      }
    }
    return Duration(milliseconds: positionMilliseconds);
  }

  Map<String, Object?> toJson() => {
    'serverId': serverId,
    'userId': userId,
    'itemId': itemId,
    'mediaType': mediaType,
    'title': title,
    'normalizedTitle': normalizedTitle,
    'normalizedSeriesTitle': normalizedSeriesTitle,
    'providerIds': providerIds,
    'seriesProviderIds': seriesProviderIds,
    'pathHash': pathHash,
    'seasonNumber': seasonNumber,
    'episodeNumber': episodeNumber,
    'year': year,
    'runtimeMilliseconds': runtimeMilliseconds,
    'positionMilliseconds': positionMilliseconds,
    'durationMilliseconds': durationMilliseconds,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  static ServerPlaybackHistoryRecord? fromJson(Object? value) {
    if (value is! Map) return null;
    String? string(String key, {int maximum = 512}) {
      final raw = value[key];
      if (raw is! String) return null;
      final normalized = raw.trim();
      return normalized.isNotEmpty && normalized.length <= maximum
          ? normalized
          : null;
    }

    int? integer(String key, {int maximum = 604800000}) {
      final raw = value[key];
      if (raw == null) return null;
      if (raw is! num) return null;
      final parsed = raw.toInt();
      return parsed >= 0 && parsed <= maximum ? parsed : null;
    }

    Map<String, String>? providers(String key) {
      final raw = value[key];
      if (raw is! Map || raw.length > 16) return null;
      final result = <String, String>{};
      for (final entry in raw.entries) {
        if (entry.key is! String || entry.value is! String) return null;
        final provider = (entry.key as String).trim().toLowerCase();
        final id = (entry.value as String).trim();
        if (provider.isEmpty ||
            provider.length > 64 ||
            !_serverPlaybackProviderNames.contains(provider) ||
            id.isEmpty ||
            id.length > 256) {
          return null;
        }
        result[provider] = id;
      }
      return Map<String, String>.unmodifiable(result);
    }

    final serverId = string('serverId');
    final userId = string('userId');
    final itemId = string('itemId');
    final mediaType = string('mediaType', maximum: 32);
    final title = string('title');
    final normalizedTitle = string('normalizedTitle');
    final normalizedSeriesTitle = value['normalizedSeriesTitle'] == ''
        ? ''
        : string('normalizedSeriesTitle');
    final providerIds = providers('providerIds');
    final seriesProviderIds = providers('seriesProviderIds');
    final pathHash = value['pathHash'] == null
        ? null
        : string('pathHash', maximum: 64);
    final position = integer('positionMilliseconds');
    final rawUpdatedAt = value['updatedAt'];
    final updatedAt = rawUpdatedAt is String
        ? DateTime.tryParse(rawUpdatedAt)
        : null;
    if (serverId == null ||
        userId == null ||
        itemId == null ||
        mediaType == null ||
        title == null ||
        normalizedTitle == null ||
        normalizedSeriesTitle == null ||
        providerIds == null ||
        seriesProviderIds == null ||
        position == null ||
        updatedAt == null ||
        (pathHash != null && !RegExp(r'^[0-9a-f]{64}$').hasMatch(pathHash))) {
      return null;
    }
    return ServerPlaybackHistoryRecord(
      serverId: serverId,
      userId: userId,
      itemId: itemId,
      mediaType: mediaType,
      title: title,
      normalizedTitle: normalizedTitle,
      normalizedSeriesTitle: normalizedSeriesTitle,
      providerIds: providerIds,
      seriesProviderIds: seriesProviderIds,
      pathHash: pathHash,
      seasonNumber: integer('seasonNumber', maximum: 100000),
      episodeNumber: integer('episodeNumber', maximum: 100000),
      year: integer('year', maximum: 9999),
      runtimeMilliseconds: integer('runtimeMilliseconds'),
      positionMilliseconds: position,
      durationMilliseconds: integer('durationMilliseconds'),
      updatedAt: updatedAt.toUtc(),
    );
  }
}

extension ServerPlaybackHistoryStore on LocalMediaStateStore {
  static const _serverHistorySchemaVersion = 1;
  static const _maximumServerPlaybackRecords = 512;

  Future<ServerPlaybackHistoryMatch?> resolveServerPlaybackHistory({
    required Server server,
    required MediaItem item,
    MediaItem? series,
  }) async {
    await LocalMediaStateStore._documentMutationTail;
    final records = await _readServerPlaybackHistory();
    final scoped = records
        .where(
          (record) =>
              record.serverId == server.id && record.userId == server.userId,
        )
        .toList(growable: false);
    final exact = scoped
        .where((record) => record.itemId == item.id)
        .toList(growable: false);
    if (exact.length == 1) {
      return ServerPlaybackHistoryMatch(
        record: exact.single,
        confidence: ServerPlaybackHistoryMatchConfidence.exactItem,
      );
    }
    final identity = _serverPlaybackIdentity(item, series: series);
    final strong = scoped
        .where((record) => _isStrongServerPlaybackMatch(record, identity))
        .toList(growable: false);
    if (strong.length == 1) {
      return ServerPlaybackHistoryMatch(
        record: strong.single,
        confidence: ServerPlaybackHistoryMatchConfidence.strong,
      );
    }
    if (strong.length > 1) return null;
    final possible = scoped
        .where((record) => _isPossibleServerPlaybackMatch(record, identity))
        .toList(growable: false);
    if (possible.length != 1) return null;
    return ServerPlaybackHistoryMatch(
      record: possible.single,
      confidence: ServerPlaybackHistoryMatchConfidence.possible,
    );
  }

  Future<void> adoptServerPlaybackHistoryMatch({
    required Server server,
    required MediaItem item,
    MediaItem? series,
    required ServerPlaybackHistoryMatch match,
  }) => _updateServerPlaybackHistory((records) {
    final identity = _serverPlaybackIdentity(item, series: series);
    final index = records.indexWhere(
      (record) =>
          record.serverId == match.record.serverId &&
          record.userId == match.record.userId &&
          record.itemId == match.record.itemId &&
          record.updatedAt == match.record.updatedAt,
    );
    if (index < 0 ||
        server.id != match.record.serverId ||
        server.userId != match.record.userId) {
      return;
    }
    records[index] = _recordForIdentity(
      server,
      identity,
      position: match.record.positionMilliseconds,
      duration: match.record.durationMilliseconds,
      updatedAt: match.record.updatedAt,
    );
  });

  Future<void> recordServerPlayback({
    required Server server,
    required MediaItem item,
    MediaItem? series,
    required Duration position,
    Duration? duration,
  }) => _updateServerPlaybackHistory((records) {
    final identity = _serverPlaybackIdentity(item, series: series);
    final index = records.indexWhere(
      (record) =>
          record.serverId == server.id &&
          record.userId == server.userId &&
          record.itemId == item.id,
    );
    final record = _recordForIdentity(
      server,
      identity,
      position: position.inMilliseconds,
      duration: duration?.inMilliseconds,
      updatedAt: DateTime.now().toUtc(),
    );
    if (index >= 0) records.removeAt(index);
    records.insert(0, record);
  });

  Future<Map<String, Object?>> exportServerPlaybackHistory() async {
    await LocalMediaStateStore._documentMutationTail;
    final records = await _readServerPlaybackHistory();
    return {
      'schemaVersion': _serverHistorySchemaVersion,
      'records': records
          .map((record) => record.toJson())
          .toList(growable: false),
    };
  }

  Future<void> restoreServerPlaybackHistory(Object? value) async {
    final records = validateServerPlaybackHistoryBackup(value);
    await _updateServerPlaybackHistory((current) {
      current
        ..clear()
        ..addAll(records);
    });
  }

  static List<ServerPlaybackHistoryRecord> validateServerPlaybackHistoryBackup(
    Object? value,
  ) {
    if (value is! Map ||
        value['schemaVersion'] != _serverHistorySchemaVersion ||
        value['records'] is! List) {
      throw const FormatException('serverPlaybackHistory');
    }
    final rawRecords = value['records'] as List;
    if (rawRecords.length > _maximumServerPlaybackRecords) {
      throw const FormatException('serverPlaybackHistory');
    }
    final records = <ServerPlaybackHistoryRecord>[];
    for (final raw in rawRecords) {
      final record = ServerPlaybackHistoryRecord.fromJson(raw);
      if (record == null) {
        throw const FormatException('serverPlaybackHistory');
      }
      records.add(record);
    }
    return List<ServerPlaybackHistoryRecord>.unmodifiable(records);
  }

  Future<List<ServerPlaybackHistoryRecord>> _readServerPlaybackHistory() async {
    final document = await _readDocument();
    final raw = document?['serverPlaybackHistory'];
    if (raw is! List) return const [];
    final records = <ServerPlaybackHistoryRecord>[];
    for (final value in raw.take(_maximumServerPlaybackRecords)) {
      final record = ServerPlaybackHistoryRecord.fromJson(value);
      if (record != null) records.add(record);
    }
    return records;
  }

  Future<void> _updateServerPlaybackHistory(
    void Function(List<ServerPlaybackHistoryRecord> records) update,
  ) => _mutateDocument((document) {
    final raw = document['serverPlaybackHistory'];
    final records = <ServerPlaybackHistoryRecord>[];
    if (raw is List) {
      for (final value in raw.take(_maximumServerPlaybackRecords)) {
        final record = ServerPlaybackHistoryRecord.fromJson(value);
        if (record != null) records.add(record);
      }
    }
    update(records);
    records.sort((left, right) => right.updatedAt.compareTo(left.updatedAt));
    document['serverPlaybackHistory'] = records
        .take(_maximumServerPlaybackRecords)
        .map((record) => record.toJson())
        .toList(growable: false);
  }, exposeFailure: true);
}

typedef _ServerPlaybackIdentity = ({
  String itemId,
  String mediaType,
  String title,
  String normalizedTitle,
  String normalizedSeriesTitle,
  Map<String, String> providerIds,
  Map<String, String> seriesProviderIds,
  String? pathHash,
  int? seasonNumber,
  int? episodeNumber,
  int? year,
  int? runtimeMilliseconds,
});

_ServerPlaybackIdentity _serverPlaybackIdentity(
  MediaItem item, {
  MediaItem? series,
}) => (
  itemId: item.id,
  mediaType: item.type.toLowerCase(),
  title: item.title.trim(),
  normalizedTitle: _normalizeServerPlaybackTitle(item.name),
  normalizedSeriesTitle: _normalizeServerPlaybackTitle(
    series?.name ?? item.seriesName ?? '',
  ),
  providerIds: _serverPlaybackProviderIds(item.providerIds),
  seriesProviderIds: _serverPlaybackProviderIds(
    series?.providerIds ?? const {},
  ),
  pathHash: _serverPlaybackPathHash(item.path),
  seasonNumber: item.parentIndexNumber,
  episodeNumber: item.indexNumber,
  year: item.year,
  runtimeMilliseconds: item.runtimeTicks == null
      ? null
      : item.runtimeTicks! ~/ 10000,
);

ServerPlaybackHistoryRecord _recordForIdentity(
  Server server,
  _ServerPlaybackIdentity identity, {
  required int position,
  required int? duration,
  required DateTime updatedAt,
}) => ServerPlaybackHistoryRecord(
  serverId: server.id,
  userId: server.userId,
  itemId: identity.itemId,
  mediaType: identity.mediaType,
  title: identity.title,
  normalizedTitle: identity.normalizedTitle,
  normalizedSeriesTitle: identity.normalizedSeriesTitle,
  providerIds: identity.providerIds,
  seriesProviderIds: identity.seriesProviderIds,
  pathHash: identity.pathHash,
  seasonNumber: identity.seasonNumber,
  episodeNumber: identity.episodeNumber,
  year: identity.year,
  runtimeMilliseconds: identity.runtimeMilliseconds,
  positionMilliseconds: position.clamp(0, 604800000),
  durationMilliseconds: duration?.clamp(0, 604800000),
  updatedAt: updatedAt.toUtc(),
);

bool _isStrongServerPlaybackMatch(
  ServerPlaybackHistoryRecord record,
  _ServerPlaybackIdentity identity,
) {
  if (record.mediaType != identity.mediaType) return false;
  final samePath =
      record.pathHash != null && record.pathHash == identity.pathHash;
  final sameProvider = _hasSharedServerPlaybackProvider(
    record.providerIds,
    identity.providerIds,
  );
  if (identity.mediaType == 'episode') {
    final sameEpisode =
        record.seasonNumber == identity.seasonNumber &&
        record.episodeNumber == identity.episodeNumber &&
        identity.seasonNumber != null &&
        identity.episodeNumber != null;
    final sameSeriesTitle =
        record.normalizedSeriesTitle.isNotEmpty &&
        record.normalizedSeriesTitle == identity.normalizedSeriesTitle;
    return sameEpisode &&
        (_hasSharedServerPlaybackProvider(
              record.seriesProviderIds,
              identity.seriesProviderIds,
            ) ||
            sameProvider ||
            (samePath && sameSeriesTitle));
  }
  final sameTitle =
      record.normalizedTitle.isNotEmpty &&
      record.normalizedTitle == identity.normalizedTitle;
  final sameYear = record.year != null && record.year == identity.year;
  final leftRuntime = record.runtimeMilliseconds;
  final rightRuntime = identity.runtimeMilliseconds;
  final similarRuntime =
      leftRuntime != null &&
      rightRuntime != null &&
      (leftRuntime - rightRuntime).abs() <= 120000;
  return sameTitle &&
      (sameProvider || (samePath && (sameYear || similarRuntime)));
}

bool _isPossibleServerPlaybackMatch(
  ServerPlaybackHistoryRecord record,
  _ServerPlaybackIdentity identity,
) {
  if (record.mediaType != identity.mediaType) return false;
  if (identity.mediaType == 'episode') {
    return record.normalizedSeriesTitle.isNotEmpty &&
        record.normalizedSeriesTitle == identity.normalizedSeriesTitle &&
        record.seasonNumber == identity.seasonNumber &&
        record.episodeNumber == identity.episodeNumber &&
        identity.seasonNumber != null &&
        identity.episodeNumber != null;
  }
  if (record.normalizedTitle != identity.normalizedTitle ||
      identity.normalizedTitle.isEmpty) {
    return false;
  }
  final sameYear = record.year != null && record.year == identity.year;
  final leftRuntime = record.runtimeMilliseconds;
  final rightRuntime = identity.runtimeMilliseconds;
  final similarRuntime =
      leftRuntime != null &&
      rightRuntime != null &&
      (leftRuntime - rightRuntime).abs() <= 120000;
  return sameYear || similarRuntime;
}

bool _hasSharedServerPlaybackProvider(
  Map<String, String> left,
  Map<String, String> right,
) {
  for (final entry in left.entries) {
    if (right[entry.key] == entry.value) return true;
  }
  return false;
}

Map<String, String> _serverPlaybackProviderIds(Map<String, String> values) {
  final result = <String, String>{};
  for (final entry in values.entries) {
    final provider = entry.key.trim().toLowerCase();
    final id = entry.value.trim();
    if (_serverPlaybackProviderNames.contains(provider) &&
        id.isNotEmpty &&
        id.length <= 256) {
      result[provider] = id;
    }
  }
  return Map<String, String>.unmodifiable(result);
}

String _normalizeServerPlaybackTitle(String value) => value
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '');

String? _serverPlaybackPathHash(String? value) {
  final path = value?.trim().replaceAll('\\', '/').toLowerCase();
  if (path == null || path.isEmpty) return null;
  return sha256.convert(utf8.encode(path)).toString();
}
