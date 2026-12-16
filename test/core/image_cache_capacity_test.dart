import 'package:cove_player/core/cache/image_cache_capacity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final oldest = DateTime.utc(2026, 8, 1, 8);
  final middle = DateTime.utc(2026, 8, 1, 9);
  final newest = DateTime.utc(2026, 8, 1, 10);

  test('evicts the least recently used entries until under the byte cap', () {
    final evictions = imageCacheEvictions([
      ImageCacheCapacityEntry(key: 'oldest', bytes: 80, lastAccessed: oldest),
      ImageCacheCapacityEntry(key: 'middle', bytes: 50, lastAccessed: middle),
      ImageCacheCapacityEntry(key: 'newest', bytes: 60, lastAccessed: newest),
    ], maximumBytes: 110);

    expect(evictions.map((entry) => entry.key), ['oldest']);
  });

  test('does not evict when the cache is exactly at capacity', () {
    final evictions = imageCacheEvictions([
      ImageCacheCapacityEntry(key: 'poster', bytes: 80, lastAccessed: oldest),
      ImageCacheCapacityEntry(key: 'backdrop', bytes: 40, lastAccessed: newest),
    ], maximumBytes: 120);

    expect(evictions, isEmpty);
  });

  test('lowering the capacity keeps newer entries when possible', () {
    final entries = [
      ImageCacheCapacityEntry(key: 'oldest', bytes: 64, lastAccessed: oldest),
      ImageCacheCapacityEntry(key: 'middle', bytes: 64, lastAccessed: middle),
      ImageCacheCapacityEntry(key: 'newest', bytes: 64, lastAccessed: newest),
    ];

    expect(imageCacheEvictions(entries, maximumBytes: 192), isEmpty);
    expect(
      imageCacheEvictions(entries, maximumBytes: 128).map((entry) => entry.key),
      ['oldest'],
    );
  });

  test('missing access times sort before known entries', () {
    final evictions = imageCacheEvictions([
      const ImageCacheCapacityEntry(
        key: 'unknown',
        bytes: 32,
        lastAccessed: null,
      ),
      ImageCacheCapacityEntry(key: 'recent', bytes: 32, lastAccessed: newest),
    ], maximumBytes: 32);

    expect(evictions.single.key, 'unknown');
  });
}
