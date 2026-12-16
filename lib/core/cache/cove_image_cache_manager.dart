import 'dart:async';
import 'dart:typed_data';

import 'package:file/file.dart' show File;
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import 'cove_image_cache_config.dart';
import 'image_cache_capacity.dart';

class CoveImageCacheManager extends CacheManager with ImageCacheManager {
  CoveImageCacheManager._()
    : super(
        createCoveImageCacheConfig(
          cacheKey: cacheKey,
          stalePeriod: const Duration(days: 30),
          // The byte capacity below is the primary eviction policy. This is
          // only a guard against a large number of tiny files.
          maxNrOfCacheObjects: 5000,
        ),
      );

  static const cacheKey = 'coveplayer-image-cache';
  static const defaultMaximumBytes = 512 * 1024 * 1024;
  static final instance = CoveImageCacheManager._();

  late final Future<void> _repositoryReady = store.getCacheSize().then<void>(
    (_) {},
  );
  Future<void> _maintenance = Future.value();
  DateTime? _lastTrimScheduledAt;
  final Map<String, ImageCacheCapacityEntry> _capacityEntries = {};
  var _capacityIndexReady = false;
  var _maximumBytes = defaultMaximumBytes;
  Duration? _maximumAge = const Duration(days: 30);

  int get maximumBytes => _maximumBytes;

  Future<int> cacheSizeBytes() => store.getCacheSize();

  /// Applies a new user-selected byte limit and immediately trims old images.
  Future<void> configureCapacity(int maximumBytes) {
    if (maximumBytes <= 0) {
      throw ArgumentError.value(maximumBytes, 'maximumBytes');
    }
    _maximumBytes = maximumBytes;
    return enforceCapacity();
  }

  void configureExpiry(Duration? maximumAge) => _maximumAge = maximumAge;

  Future<void> enforceCapacity() => _enqueue(_trimToCapacity);

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) async* {
    final cacheKey = key ?? url;
    await _expireKeyIfNeeded(cacheKey);
    await for (final response in super.getFileStream(
      url,
      key: key,
      headers: headers,
      withProgress: withProgress,
    )) {
      if (response is FileInfo) {
        _track(cacheKey, response, trim: true);
      }
      yield response;
    }
  }

  @override
  Stream<FileResponse> getImageFile(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
    int? maxHeight,
    int? maxWidth,
  }) async* {
    final originalKey = key ?? url;
    final resizedKey = _resizedKey(
      originalKey,
      maxHeight: maxHeight,
      maxWidth: maxWidth,
    );
    await _expireKeyIfNeeded(originalKey);
    if (resizedKey != originalKey) await _expireKeyIfNeeded(resizedKey);
    await for (final response in super.getImageFile(
      url,
      key: key,
      headers: headers,
      withProgress: withProgress,
      maxHeight: maxHeight,
      maxWidth: maxWidth,
    )) {
      if (response is FileInfo) {
        _track(originalKey, response, trim: true);
        if (resizedKey != originalKey) {
          _track(resizedKey, response, trim: true);
        }
      }
      yield response;
    }
  }

  @override
  Future<FileInfo?> getFileFromCache(
    String key, {
    bool ignoreMemCache = false,
  }) async {
    final info = await super.getFileFromCache(
      key,
      ignoreMemCache: ignoreMemCache,
    );
    if (info != null) _track(key, info, trim: false);
    return info;
  }

  @override
  Future<FileInfo?> getFileFromMemory(String key) async {
    final info = await super.getFileFromMemory(key);
    if (info != null) _track(key, info, trim: false);
    return info;
  }

  @override
  Future<FileInfo> downloadFile(
    String url, {
    String? key,
    Map<String, String>? authHeaders,
    bool force = false,
  }) async {
    final info = await super.downloadFile(
      url,
      key: key,
      authHeaders: authHeaders,
      force: force,
    );
    _track(key ?? url, info, trim: true);
    return info;
  }

  @override
  Future<File> putFile(
    String url,
    Uint8List fileBytes, {
    String? key,
    String? eTag,
    Duration maxAge = const Duration(days: 30),
    String fileExtension = 'file',
  }) async {
    final file = await super.putFile(
      url,
      fileBytes,
      key: key,
      eTag: eTag,
      maxAge: maxAge,
      fileExtension: fileExtension,
    );
    _trackFile(key ?? url, file, trim: true);
    return file;
  }

  @override
  Future<File> putFileStream(
    String url,
    Stream<List<int>> source, {
    String? key,
    String? eTag,
    Duration maxAge = const Duration(days: 30),
    String fileExtension = 'file',
  }) async {
    final file = await super.putFileStream(
      url,
      source,
      key: key,
      eTag: eTag,
      maxAge: maxAge,
      fileExtension: fileExtension,
    );
    _trackFile(key ?? url, file, trim: true);
    return file;
  }

  @override
  Future<void> emptyCache() => _enqueue(() async {
    await super.emptyCache();
    _capacityEntries.clear();
    _capacityIndexReady = true;
  });

  Future<void> _expireKeyIfNeeded(String key) async {
    final maximumAge = _maximumAge;
    if (maximumAge == null) return;
    final info = await super.getFileFromCache(key, ignoreMemCache: true);
    if (info == null) return;
    final modified = await info.file.lastModified();
    if (DateTime.now().difference(modified) <= maximumAge) return;
    await super.removeFile(key);
    _capacityEntries.remove(key);
  }

  void _track(String key, FileInfo info, {required bool trim}) =>
      _trackFile(key, info.file, trim: trim);

  void _trackFile(String key, File file, {required bool trim}) {
    unawaited(_enqueue(() => _recordFile(key, file)).catchError((_) {}));
    if (trim) _scheduleCapacityTrim();
  }

  void _scheduleCapacityTrim() {
    final now = DateTime.now();
    final last = _lastTrimScheduledAt;
    if (last != null && now.difference(last) < const Duration(seconds: 15)) {
      return;
    }
    _lastTrimScheduledAt = now;
    unawaited(_enqueue(_trimToCapacity).catchError((_) {}));
  }

  Future<void> _recordFile(String key, File file) async {
    await _repositoryReady;
    final object = await _objectFor(key);
    final bytes = await file.length();
    if (object != null) {
      await config.repo.update(object.copyWith(length: bytes));
    }
    _capacityEntries[key] = ImageCacheCapacityEntry(
      key: key,
      bytes: bytes,
      lastAccessed: object?.touched ?? DateTime.now(),
    );
  }

  Future<CacheObject?> _objectFor(String key) async {
    for (var attempt = 0; attempt < 5; attempt++) {
      final object = await config.repo.get(key);
      if (object != null) return object;
      if (attempt < 4) {
        await Future<void>.delayed(Duration(milliseconds: 5 * (1 << attempt)));
      }
    }
    return null;
  }

  Future<void> _trimToCapacity() async {
    await _repositoryReady;
    // Build the index once in the maintenance queue. Subsequent downloads and
    // cache hits update byte lengths incrementally, so normal trims no longer
    // read every cache file from disk.
    if (!_capacityIndexReady) await _rebuildCapacityIndex();

    for (final entry in imageCacheEvictions(
      _capacityEntries.values,
      maximumBytes: _maximumBytes,
    )) {
      await super.removeFile(entry.key);
      _capacityEntries.remove(entry.key);
    }
  }

  Future<void> _rebuildCapacityIndex() async {
    final objects = await config.repo.getAllObjects();
    final entries = <String, ImageCacheCapacityEntry>{};
    for (final object in objects) {
      final bytes = await _bytesFor(object);
      entries[object.key] = ImageCacheCapacityEntry(
        key: object.key,
        bytes: bytes,
        lastAccessed: object.touched,
      );
    }
    _capacityEntries
      ..clear()
      ..addAll(entries);
    _capacityIndexReady = true;
  }

  Future<int> _bytesFor(CacheObject object) async {
    if (object.length != null) return object.length!;
    try {
      final file = await config.fileSystem.createFile(object.relativePath);
      final bytes = await file.length();
      if (object.id != null) {
        await config.repo.update(
          object.copyWith(length: bytes),
          setTouchedToNow: false,
        );
      }
      return bytes;
    } on Object {
      return 0;
    }
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    final next = _maintenance.then((_) => operation());
    _maintenance = next.catchError((_) {});
    return next;
  }

  String _resizedKey(
    String key, {
    required int? maxHeight,
    required int? maxWidth,
  }) {
    if (maxHeight == null && maxWidth == null) return key;
    var resizedKey = 'resized';
    if (maxWidth != null) resizedKey += '_w$maxWidth';
    if (maxHeight != null) resizedKey += '_h$maxHeight';
    return '${resizedKey}_$key';
  }
}
