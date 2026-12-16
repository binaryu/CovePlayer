import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'cove_secure_storage.dart';

/// Keeps the last library choice local to this device and scoped by server.
/// Library IDs are revalidated against the server before automatic opening.
class LastLibraryStore {
  LastLibraryStore({FlutterSecureStorage? storage})
    : _storage = storage ?? coveSecureStorage;

  static final shared = LastLibraryStore();
  static const _key = 'last_library_by_server';

  final FlutterSecureStorage _storage;

  Future<String?> readLibraryId(String serverId) async {
    final values = await _read();
    return values[serverId];
  }

  Future<void> writeLibraryId(String serverId, String libraryId) async {
    final normalizedServerId = serverId.trim();
    final normalizedLibraryId = libraryId.trim();
    if (normalizedServerId.isEmpty || normalizedLibraryId.isEmpty) return;
    final values = await _read();
    values[normalizedServerId] = normalizedLibraryId;
    await _storage.write(key: _key, value: jsonEncode(values));
  }

  Future<Map<String, String>> _read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return {
        for (final entry in decoded.entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
      };
    } on Object {
      return {};
    }
  }
}
