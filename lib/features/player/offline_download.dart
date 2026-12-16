import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/storage/app_preferences.dart';
import '../../player/platform_channel_contract.dart';

class OfflineDownload {
  const OfflineDownload({
    required this.id,
    required this.title,
    required this.state,
    required this.bytesDownloaded,
    required this.contentLength,
    this.failureReason,
  });

  final String id;
  final String title;
  final OfflineDownloadState state;
  final int bytesDownloaded;
  final int contentLength;
  final OfflineDownloadFailureReason? failureReason;

  bool get isDownloaded => state == OfflineDownloadState.completed;
  bool get isActive =>
      state == OfflineDownloadState.queued ||
      state == OfflineDownloadState.waitingForWifi ||
      state == OfflineDownloadState.downloading;

  factory OfflineDownload.fromMap(Map<Object?, Object?> map) {
    final state = OfflineDownloadState.fromWireValue(map['state']);
    return OfflineDownload(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? map['id'] as String? ?? '',
      state: state,
      bytesDownloaded: (map['bytesDownloaded'] as num?)?.toInt() ?? 0,
      contentLength: (map['contentLength'] as num?)?.toInt() ?? 0,
      // Native failure data is intentionally allow-listed before it can reach
      // a widget. This prevents an accidental exception message from being
      // rendered if a platform implementation regresses.
      failureReason: state == OfflineDownloadState.failed
          ? OfflineDownloadFailureReason.fromWireValue(map['failureReason'])
          : null,
    );
  }
}

enum OfflineDownloadState {
  none,
  queued,
  waitingForWifi,
  downloading,
  paused,
  completed,
  failed;

  static OfflineDownloadState fromWireValue(Object? value) {
    if (value is! String) return OfflineDownloadState.none;
    for (final state in OfflineDownloadState.values) {
      if (state.name == value) return state;
    }
    return OfflineDownloadState.none;
  }
}

/// Raised only when the Android downloader can prove that admitting a media
/// file would violate the user's reserved free-space budget.
class OfflineDownloadStorageException implements Exception {
  const OfflineDownloadStorageException({
    required this.availableBytes,
    this.requiredBytes,
  });

  final int availableBytes;
  final int? requiredBytes;
}

/// A non-sensitive storage snapshot for an explicit offline download plan.
///
/// It intentionally omits native file paths, cache keys and media metadata.
class OfflineDownloadStorageStatus {
  const OfflineDownloadStorageStatus({
    required this.availableBytes,
    required this.storageReserveBytes,
    this.pendingReservedBytes = 0,
  });

  final int availableBytes;
  final int storageReserveBytes;
  final int pendingReservedBytes;

  int get bytesAvailableForDownloads {
    final available =
        availableBytes - storageReserveBytes - pendingReservedBytes;
    return available > 0 ? available : 0;
  }

  factory OfflineDownloadStorageStatus.fromMap(Map<Object?, Object?> map) =>
      OfflineDownloadStorageStatus(
        availableBytes: (map['availableBytes'] as num?)?.toInt() ?? 0,
        storageReserveBytes: (map['storageReserveBytes'] as num?)?.toInt() ?? 0,
        pendingReservedBytes:
            (map['pendingReservedBytes'] as num?)?.toInt() ?? 0,
      );
}

enum OfflineDownloadFailureReason {
  authentication,
  forbidden,
  sourceExpired,
  network,
  server,
  unknown;

  static OfflineDownloadFailureReason? fromWireValue(Object? value) {
    if (value is! String) return null;
    for (final reason in OfflineDownloadFailureReason.values) {
      if (reason.name == value) return reason;
    }
    return null;
  }
}

class OfflineDownloads {
  OfflineDownloads._();

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static const _channel = MethodChannel(CovePlatformChannels.offlineDownloads);
  static const _events = EventChannel(
    CovePlatformChannels.offlineDownloadEvents,
  );
  static final _changes = _events
      .receiveBroadcastStream()
      .where((event) => event is Map<Object?, Object?>)
      .map((event) => OfflineDownload.fromMap(event as Map<Object?, Object?>));
  static final _cached = Expando<OfflineDownload>('offline download');
  static final _updating = Expando<bool>('offline download update');
  static final _loaded = Expando<bool>('offline download loaded');

  static OfflineDownload? cached(Object owner) => _cached[owner];
  static void cache(Object owner, OfflineDownload download) =>
      _cached[owner] = download;
  static bool isUpdating(Object owner) => _updating[owner] ?? false;
  static void setUpdating(Object owner, bool value) => _updating[owner] = value;
  static bool markLoaded(Object owner) {
    if (_loaded[owner] ?? false) return false;
    _loaded[owner] = true;
    return true;
  }

  static String idFor(String serverId, String itemId) => '$serverId:$itemId';

  static String musicCacheIdFor(String serverId, String itemId) =>
      'music:$serverId:$itemId';

  static bool isMusicCacheId(String id) => id.startsWith('music:');

  static Stream<OfflineDownload> get changes => _changes;

  static Future<OfflineDownload> status(String id) async {
    final map = await _channel.invokeMethod<Map<Object?, Object?>>('status', {
      'id': id,
    });
    return OfflineDownload.fromMap(
      map ?? {'id': id, 'title': id, 'state': 'none'},
    );
  }

  static Future<List<OfflineDownload>> list() async {
    final values = await _channel.invokeMethod<List<Object?>>('list');
    return (values ?? const [])
        .whereType<Map<Object?, Object?>>()
        .map(OfflineDownload.fromMap)
        .toList();
  }

  static Future<OfflineDownloadStorageStatus> storageStatus() async {
    final map = await _channel.invokeMethod<Map<Object?, Object?>>(
      'storageStatus',
    );
    return OfflineDownloadStorageStatus.fromMap(map ?? const {});
  }

  static Future<void> enqueue({
    required String id,
    required Uri source,
    required Map<String, String> headers,
    required String title,
    int? expectedBytes,
  }) async {
    try {
      await _channel.invokeMethod<void>('enqueue', {
        'id': id,
        'url': source.toString(),
        'headers': headers,
        'title': title,
        if (expectedBytes != null && expectedBytes > 0)
          'expectedBytes': expectedBytes,
      });
    } on PlatformException catch (error) {
      if (error.code == 'insufficient_space') {
        final details = error.details;
        final values = details is Map ? details : const <Object?, Object?>{};
        throw OfflineDownloadStorageException(
          availableBytes: (values['availableBytes'] as num?)?.toInt() ?? 0,
          requiredBytes: (values['requiredBytes'] as num?)?.toInt(),
        );
      }
      rethrow;
    }
  }

  /// Makes Android's background manager observe the app-owned preferences.
  /// The native side persists the values too, so DownloadService can resume
  /// queued work after the Flutter process is no longer running.
  static Future<void> configure({
    required OfflineDownloadNetworkPolicy networkPolicy,
    required OfflineDownloadStorageReserve storageReserve,
  }) => _channel.invokeMethod<void>('configure', {
    'networkPolicy': networkPolicy.name,
    'storageReserveBytes': storageReserve.bytes,
  });

  static Future<void> configureMusicCache({
    required bool enabled,
    required MusicCacheSize size,
  }) => _channel.invokeMethod<void>('configureMusicCache', {
    'enabled': enabled,
    'limitBytes': size.bytes,
  });

  static Future<void> enqueueMusic({
    required String id,
    required Uri source,
    required Map<String, String> headers,
    required String title,
    required int expectedBytes,
  }) => _channel.invokeMethod<void>('enqueueMusic', {
    'id': id,
    'url': source.toString(),
    'headers': headers,
    'title': title,
    'expectedBytes': expectedBytes,
  });

  static Future<void> pause(String id) =>
      _channel.invokeMethod<void>('pause', {'id': id});

  static Future<void> resume(String id) =>
      _channel.invokeMethod<void>('resume', {'id': id});

  static Future<void> retry(String id) =>
      _channel.invokeMethod<void>('retry', {'id': id});

  static Future<void> remove(String id) =>
      _channel.invokeMethod<void>('remove', {'id': id});

  static Future<Uri?> completedSource(String id) async {
    final value = await _channel.invokeMethod<String>('completedSource', {
      'id': id,
    });
    return value == null ? null : Uri.tryParse(value);
  }
}
