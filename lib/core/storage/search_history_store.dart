import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'cove_secure_storage.dart';

class SearchHistoryStore {
  SearchHistoryStore({FlutterSecureStorage? storage})
    : _storage = storage ?? coveSecureStorage;

  static const _maximumEntries = 8;
  final FlutterSecureStorage _storage;

  String _keyFor(String serverId) => 'search_history_$serverId';

  Future<List<String>> read(String serverId) async {
    final raw = await _storage.read(key: _keyFor(serverId));
    if (raw == null) return const [];
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .whereType<String>()
          .where((term) => term.trim().isNotEmpty)
          .take(_maximumEntries)
          .toList();
    } on FormatException {
      return const [];
    }
  }

  Future<List<String>> add(String serverId, String term) async {
    final normalized = term.trim();
    if (normalized.isEmpty) return read(serverId);
    final history = await read(serverId);
    final updated = [
      normalized,
      ...history.where(
        (value) => value.toLowerCase() != normalized.toLowerCase(),
      ),
    ].take(_maximumEntries).toList();
    await _storage.write(key: _keyFor(serverId), value: jsonEncode(updated));
    return updated;
  }

  Future<void> clear(String serverId) =>
      _storage.delete(key: _keyFor(serverId));
}
