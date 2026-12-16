part of 'webdav_sync_service.dart';

class _RemoteSyncState {
  _RemoteSyncState({
    required this.etag,
    required this.snapshotHash,
    required List<String> patchHashes,
    required this.stateHash,
    required Map<String, dynamic> state,
  }) : patchHashes = List<String>.unmodifiable(patchHashes),
       state = Map<String, dynamic>.unmodifiable(state);

  final String etag;
  final String snapshotHash;
  final List<String> patchHashes;
  final String stateHash;
  final Map<String, dynamic> state;
}

class _HeadDocument {
  const _HeadDocument({
    required this.snapshotHash,
    required this.patchHashes,
    required this.stateHash,
  });

  final String snapshotHash;
  final List<String> patchHashes;
  final String stateHash;
}

class _PatchDocument {
  const _PatchDocument({
    required this.baseStateHash,
    required this.resultStateHash,
    required this.operations,
  });

  final String baseStateHash;
  final String resultStateHash;
  final List<_PatchOperation> operations;
}

class _PatchOperation {
  const _PatchOperation(this.key, this.value);
  final String key;
  final Object? value;
}

class _LocalBaseline {
  _LocalBaseline(Map<String, dynamic> state)
    : state = Map<String, dynamic>.unmodifiable(state);
  final Map<String, dynamic> state;
}

class _MergeResult {
  _MergeResult({required this.state, required this.conflicts});
  final Map<String, dynamic> state;
  final Set<String> conflicts;
}

class _WebDavHeadChanged implements Exception {
  const _WebDavHeadChanged();
}

Map<String, dynamic> _jsonObject(Object? value) {
  if (value is! Map) throw const FormatException();
  final result = <String, dynamic>{};
  for (final entry in value.entries) {
    if (entry.key is! String) throw const FormatException();
    result[entry.key as String] = entry.value;
  }
  return result;
}

void _requireOnlyKeys(Map<String, dynamic> value, Set<String> keys) {
  if (value.length != keys.length || !value.keys.every(keys.contains)) {
    throw const WebDavBackupException('同步文件格式不受支持');
  }
}

bool _validDate(Object? value) =>
    value is String && DateTime.tryParse(value) != null;

bool _validHash(Object? value) =>
    value is String && WebDavSyncService._hashPattern.hasMatch(value);

bool _jsonEquals(Object? left, Object? right) =>
    _canonicalJson(left) == _canonicalJson(right);

String _hash(Object? value) =>
    sha256.convert(utf8.encode(_canonicalJson(value))).toString();

String _canonicalJson(Object? value) => jsonEncode(_canonicalValue(value));

Object? _canonicalValue(Object? value) {
  if (value == null || value is bool || value is String || value is int) {
    return value;
  }
  if (value is double) {
    if (!value.isFinite) throw const FormatException();
    return value;
  }
  if (value is num) {
    final converted = value.toDouble();
    if (!converted.isFinite) throw const FormatException();
    return converted;
  }
  if (value is List) {
    return value.map(_canonicalValue).toList(growable: false);
  }
  if (value is Map) {
    final entries = <MapEntry<String, Object?>>[];
    for (final entry in value.entries) {
      if (entry.key is! String) throw const FormatException();
      entries.add(MapEntry(entry.key as String, _canonicalValue(entry.value)));
    }
    entries.sort((left, right) => left.key.compareTo(right.key));
    return <String, Object?>{
      for (final entry in entries) entry.key: entry.value,
    };
  }
  throw const FormatException();
}
