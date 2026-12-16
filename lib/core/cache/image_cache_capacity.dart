/// A cache entry reduced to the information needed for capacity eviction.
class ImageCacheCapacityEntry {
  const ImageCacheCapacityEntry({
    required this.key,
    required this.bytes,
    required this.lastAccessed,
  });

  final String key;
  final int bytes;
  final DateTime? lastAccessed;
}

/// Returns the oldest entries that must be removed to fit [maximumBytes].
///
/// Entries without a positive byte length do not contribute to the calculated
/// total. A missing access timestamp is treated as the oldest possible entry.
List<ImageCacheCapacityEntry> imageCacheEvictions(
  Iterable<ImageCacheCapacityEntry> entries, {
  required int maximumBytes,
}) {
  if (maximumBytes < 0) {
    throw ArgumentError.value(maximumBytes, 'maximumBytes');
  }

  final tracked = entries.where((entry) => entry.bytes > 0).toList();
  var totalBytes = tracked.fold<int>(0, (sum, entry) => sum + entry.bytes);
  if (totalBytes <= maximumBytes) return const [];

  tracked.sort((left, right) {
    final leftAccessed =
        left.lastAccessed ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final rightAccessed =
        right.lastAccessed ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final byAccess = leftAccessed.compareTo(rightAccessed);
    return byAccess != 0 ? byAccess : left.key.compareTo(right.key);
  });

  final evictions = <ImageCacheCapacityEntry>[];
  for (final entry in tracked) {
    if (totalBytes <= maximumBytes) break;
    evictions.add(entry);
    totalBytes -= entry.bytes;
  }
  return List<ImageCacheCapacityEntry>.unmodifiable(evictions);
}
