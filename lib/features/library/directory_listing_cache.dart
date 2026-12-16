/// Short-lived in-memory directory listing cache with in-flight deduplication.
class DirectoryListingCache<K, T> {
  DirectoryListingCache({
    this.ttl = const Duration(seconds: 30),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Duration ttl;
  final DateTime Function() _clock;
  final Map<K, _CachedDirectoryListing<T>> _entries = {};
  final Map<K, Future<List<T>>> _inFlight = {};

  /// Returns cached entries for [key] if fresh, or awaits one shared [loader]
  /// call when multiple callers request the same directory concurrently.
  Future<List<T>> getOrLoad(K key, Future<List<T>> Function() loader) {
    final now = _clock();
    final cached = _entries[key];
    if (cached != null && !cached.isExpired(now, ttl)) {
      return Future.value(cached.items);
    }
    final active = _inFlight[key];
    if (active != null) {
      return active;
    }
    late final Future<List<T>> future;
    future = () async {
      try {
        final loaded = List<T>.unmodifiable(await loader());
        if (identical(_inFlight[key], future)) {
          _entries[key] = _CachedDirectoryListing<T>(
            items: loaded,
            storedAt: _clock(),
          );
        }
        return loaded;
      } finally {
        if (identical(_inFlight[key], future)) {
          _inFlight.remove(key);
        }
      }
    }();
    _inFlight[key] = future;
    return future;
  }

  /// Stores pre-fetched [items] for [key] without triggering [loader].
  void put(K key, Iterable<T> items) {
    _entries[key] = _CachedDirectoryListing<T>(
      items: List<T>.unmodifiable(items),
      storedAt: _clock(),
    );
  }

  /// Clears all cached entries and pending futures.
  void clear() {
    _entries.clear();
    _inFlight.clear();
  }

  void invalidate(K key) {
    _entries.remove(key);
    _inFlight.remove(key);
  }
}

class _CachedDirectoryListing<T> {
  const _CachedDirectoryListing({required this.items, required this.storedAt});

  final List<T> items;
  final DateTime storedAt;

  bool isExpired(DateTime now, Duration ttl) => now.difference(storedAt) >= ttl;
}
