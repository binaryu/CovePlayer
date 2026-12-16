import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'cove_secure_storage.dart';

class LibraryDisplayPreferences {
  const LibraryDisplayPreferences({
    this.type,
    this.watchState,
    this.sort,
    this.reverseSort = false,
    this.layout,
    this.cardOrientation,
    this.genres = const [],
    this.studios = const [],
    this.year,
  });

  final String? type;
  final String? watchState;
  final String? sort;
  final bool reverseSort;
  final String? layout;
  final String? cardOrientation;
  final List<String> genres;
  final List<String> studios;
  final int? year;
}

class LibraryDisplayPreferencesStore {
  LibraryDisplayPreferencesStore({FlutterSecureStorage? storage})
    : _storage = storage ?? coveSecureStorage;

  static final shared = LibraryDisplayPreferencesStore();
  static const _key = 'library_display_preferences';

  final FlutterSecureStorage _storage;
  Future<void> _writeTail = Future.value();

  Future<LibraryDisplayPreferences> read(
    String serverId,
    String libraryId,
  ) async {
    await _writeTail;
    final values = await _read();
    final serverValues = values[serverId];
    final libraryValues = serverValues?[libraryId];
    if (libraryValues == null) return const LibraryDisplayPreferences();
    return LibraryDisplayPreferences(
      type: libraryValues['type'],
      watchState: libraryValues['watchState'],
      sort: libraryValues['sort'],
      reverseSort: libraryValues['reverseSort'] == 'true',
      layout: libraryValues['layout'],
      cardOrientation: libraryValues['cardOrientation'],
      genres: _decodeStringList(libraryValues['genres']),
      studios: _decodeStringList(libraryValues['studios']),
      year: int.tryParse(libraryValues['year'] ?? ''),
    );
  }

  Future<void> write(
    String serverId,
    String libraryId, {
    required String type,
    required String watchState,
    required String sort,
    bool reverseSort = false,
    required String layout,
    required String cardOrientation,
    required Iterable<String> genres,
    required Iterable<String> studios,
    required int? year,
  }) {
    if (serverId.trim().isEmpty || libraryId.trim().isEmpty) {
      return Future.value();
    }
    final sortedGenres = genres.toList()..sort();
    final sortedStudios = studios.toList()..sort();
    final operation = _writeTail.then(
      (_) => _write(
        serverId,
        libraryId,
        type: type,
        watchState: watchState,
        sort: sort,
        reverseSort: reverseSort,
        layout: layout,
        cardOrientation: cardOrientation,
        genres: sortedGenres,
        studios: sortedStudios,
        year: year,
      ),
    );
    _writeTail = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }

  Future<void> _write(
    String serverId,
    String libraryId, {
    required String type,
    required String watchState,
    required String sort,
    required bool reverseSort,
    required String layout,
    required String cardOrientation,
    required List<String> genres,
    required List<String> studios,
    required int? year,
  }) async {
    final values = await _read();
    values.putIfAbsent(serverId, () => {})[libraryId] = {
      'type': type,
      'watchState': watchState,
      'sort': sort,
      if (reverseSort) 'reverseSort': 'true',
      'layout': layout,
      'cardOrientation': cardOrientation,
      'genres': jsonEncode(genres),
      'studios': jsonEncode(studios),
      if (year != null) 'year': '$year',
    };
    await _storage.write(key: _key, value: jsonEncode(values));
  }

  Future<Map<String, Map<String, Map<String, String>>>> _read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return {
        for (final serverEntry in decoded.entries)
          if (serverEntry.key is String && serverEntry.value is Map)
            serverEntry.key as String: {
              for (final libraryEntry in (serverEntry.value as Map).entries)
                if (libraryEntry.key is String && libraryEntry.value is Map)
                  libraryEntry.key as String: {
                    for (final setting in (libraryEntry.value as Map).entries)
                      if (setting.key is String && setting.value is String)
                        setting.key as String: setting.value as String,
                  },
            },
      };
    } on Object {
      return {};
    }
  }
}

List<String> _decodeStringList(String? raw) {
  if (raw == null || raw.isEmpty) return const [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return decoded.whereType<String>().toList(growable: false);
  } on Object {
    return const [];
  }
}
