import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path_provider/path_provider.dart';

import 'media_source.dart';
import '../../player/platform_channel_contract.dart';

class LocalVideoThumbnailCache {
  static const _maximumEntries = 128;
  static final instance = LocalVideoThumbnailCache();
  static const _documentChannel = MethodChannel(
    CovePlatformChannels.documentTree,
  );

  Future<void> _generation = Future<void>.value();
  final Map<String, Future<MediaImage?>> _pending = {};

  Future<MediaImage?> imageFor(
    Uri uri, {
    required String version,
    String? treeUri,
  }) {
    // 旧版 Android 缩略图可能缓存了黑场，访问时按新策略重新生成。
    final cacheVersion = Platform.isAndroid
        ? '$version\nandroid-frame-v2'
        : version;
    final key = sha256.convert(utf8.encode('$uri\n$cacheVersion')).toString();
    return _pending.putIfAbsent(key, () {
      final result = _enqueue(key, uri, treeUri);
      result.then(
        (_) => _pending.remove(key),
        onError: (Object _) => _pending.remove(key),
      );
      return result;
    });
  }

  Future<MediaImage?> _enqueue(String key, Uri uri, String? treeUri) {
    final result = Completer<MediaImage?>();
    _generation = _generation.then((_) async {
      try {
        result.complete(await _load(key, uri, treeUri));
      } catch (error, stackTrace) {
        result.completeError(error, stackTrace);
      }
    });
    return result.future;
  }

  Future<MediaImage?> _load(String key, Uri uri, String? treeUri) async {
    final directory = Directory(
      '${(await getTemporaryDirectory()).path}${Platform.pathSeparator}cove_video_thumbnails',
    );
    await directory.create(recursive: true);
    final extension = (Platform.isWindows || Platform.isLinux) ? 'png' : 'jpg';
    final file = File(
      '${directory.path}${Platform.pathSeparator}$key.$extension',
    );
    if (await file.exists() && await file.length() > 0) {
      await file.setLastModified(DateTime.now());
      return MediaImage(uri: file.uri);
    }

    final bytes = Platform.isAndroid
        ? await _documentChannel.invokeMethod<Uint8List>('videoThumbnail', {
            'uri': uri.toString(),
            'treeUri': ?treeUri,
          })
        : (Platform.isWindows || Platform.isLinux) && uri.scheme == 'file'
        ? await _windowsThumbnail(uri)
        : null;
    if (bytes == null || bytes.isEmpty) return null;
    await file.writeAsBytes(bytes, flush: true);
    await _trim(directory, keep: file.path);
    return MediaImage(uri: file.uri);
  }

  Future<Uint8List?> _windowsThumbnail(Uri uri) async {
    final player = Player(
      configuration: const PlayerConfiguration(muted: true),
    );
    try {
      VideoController(player);
      await player.open(Media(uri.toFilePath()), play: false);
      await player.stream.width
          .firstWhere((width) => width != null)
          .timeout(const Duration(seconds: 8));
      final bytes = await player.screenshot(format: 'image/jpeg');
      if (bytes == null) return null;
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 320);
      try {
        final frame = await codec.getNextFrame();
        try {
          final image = await frame.image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          return image?.buffer.asUint8List();
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } finally {
      await player.dispose();
    }
  }

  Future<void> _trim(Directory directory, {required String keep}) async {
    final files = <({File file, DateTime modified})>[];
    await for (final entry in directory.list(followLinks: false)) {
      if (entry is File) {
        files.add((file: entry, modified: (await entry.stat()).modified));
      }
    }
    if (files.length <= _maximumEntries) return;
    files.sort((a, b) => a.modified.compareTo(b.modified));
    for (final entry in files.take(files.length - _maximumEntries)) {
      if (entry.file.path != keep) {
        try {
          await entry.file.delete();
        } on FileSystemException {
          // 缓存清理失败不影响媒体浏览。
        }
      }
    }
  }
}
