import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/storage/app_data_directory.dart';
import 'danmaku_models.dart';

class DanmakuCacheEntry {
  const DanmakuCacheEntry({required this.comments, required this.savedAt});

  final List<DanmakuComment> comments;
  final DateTime savedAt;
}

class DanmakuCacheStore {
  DanmakuCacheStore({Future<Directory> Function()? cacheDirectory})
    : _cacheDirectory =
          (cacheDirectory ??
          (() => AppDataDirectory.shared.root().then(
            (root) => root.cacheDirectory,
          )))();

  static final shared = DanmakuCacheStore();

  static const _schemaVersion = 2;
  static const _maximumBytes = 3 * 1024 * 1024;
  static const _maximumAge = Duration(days: 14);

  final Future<Directory> _cacheDirectory;
  final _pendingWrites = <String, Future<void>>{};

  String _operationKey(String serverId, String mediaId, String endpointUrl) =>
      '$serverId\u0000$mediaId\u0000$endpointUrl';

  // 自定义路径和查询可能包含认证令牌，不能写进可逆的缓存文件名。
  bool _allowsDiskCache(String endpointUrl) {
    final uri = Uri.tryParse(endpointUrl);
    if (uri == null || uri.hasQuery || uri.userInfo.isNotEmpty) return false;
    return uri.path.isEmpty || uri.path == '/' || uri.path == '/danmaku';
  }

  Future<void> _serialize(String key, Future<void> Function() action) {
    final previous = _pendingWrites[key] ?? Future<void>.value();
    final ready = previous.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    final operation = ready.then((_) => action());
    _pendingWrites[key] = operation;
    unawaited(operation.then<void>((_) {
      if (identical(_pendingWrites[key], operation)) _pendingWrites.remove(key);
    }, onError: (Object _, StackTrace _) {
      if (identical(_pendingWrites[key], operation)) _pendingWrites.remove(key);
    }));
    return operation;
  }

  Future<DanmakuCacheEntry?> read({
    required String serverId,
    required String mediaId,
    required String endpointUrl,
    String? scopeToken,
  }) async {
    if (!_allowsDiskCache(endpointUrl)) return null;
    final pending = _pendingWrites[_operationKey(serverId, mediaId, endpointUrl)];
    if (pending != null) {
      try {
        await pending;
      } on Object {
        return null;
      }
    }
    final file = await _fileFor(serverId, mediaId, endpointUrl);
    if (!await file.exists() || await file.length() > _maximumBytes) {
      return null;
    }
    try {
      final value = jsonDecode(await file.readAsString());
      if (value is! Map || value['schemaVersion'] != _schemaVersion) {
        return null;
      }
      if (value['serverId'] != serverId ||
          value['mediaId'] != mediaId ||
          value['endpointUrl'] != endpointUrl ||
          value['scopeToken'] != scopeToken) {
        return null;
      }
      final savedAt = DateTime.tryParse(value['savedAt'] as String? ?? '');
      final rawComments = value['comments'];
      if (savedAt == null ||
          DateTime.now().toUtc().difference(savedAt.toUtc()) > _maximumAge ||
          rawComments is! List) {
        return null;
      }
      final comments = rawComments
          .whereType<Map>()
          .map(_commentFromJson)
          .whereType<DanmakuComment>()
          .toList(growable: false);
      return comments.isEmpty
          ? null
          : DanmakuCacheEntry(comments: comments, savedAt: savedAt);
    } on Object {
      return null;
    }
  }

  Future<void> write({
    required String serverId,
    required String mediaId,
    required String endpointUrl,
    required List<DanmakuComment> comments,
    String? scopeToken,
  }) => _serialize(_operationKey(serverId, mediaId, endpointUrl), () async {
    if (comments.isEmpty || !_allowsDiskCache(endpointUrl)) return;
    final payload = jsonEncode({
      'schemaVersion': _schemaVersion,
      'serverId': serverId,
      'mediaId': mediaId,
      'endpointUrl': endpointUrl,
      'scopeToken': ?scopeToken,
      'savedAt': DateTime.now().toUtc().toIso8601String(),
      'comments': comments.map(_commentToJson).toList(growable: false),
    });
    if (utf8.encode(payload).length > _maximumBytes) return;
    final file = await _fileFor(serverId, mediaId, endpointUrl);
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(payload, flush: true);
    try {
      await temporary.rename(file.path);
    } on FileSystemException {
      if (await file.exists()) await file.delete();
      await temporary.rename(file.path);
    }
  });

  Future<void> remove({
    required String serverId,
    required String mediaId,
    required String endpointUrl,
  }) => _serialize(_operationKey(serverId, mediaId, endpointUrl), () async {
    final file = await _fileFor(serverId, mediaId, endpointUrl);
    if (await file.exists()) await file.delete();
  });

  Future<File> _fileFor(
    String serverId,
    String mediaId,
    String endpointUrl,
  ) async {
    final directory = await _cacheDirectory;
    final key = base64Url
        .encode(utf8.encode('$serverId\u0000$mediaId\u0000$endpointUrl'))
        .replaceAll('=', '');
    return File(
      '${directory.path}${Platform.pathSeparator}danmaku/v1/$key.json',
    );
  }

  Map<String, Object?> _commentToJson(DanmakuComment comment) => {
    'startMs': comment.start.inMilliseconds,
    'text': comment.text,
    'type': comment.type.name,
    'durationMs': comment.duration.inMilliseconds,
    'color': comment.color.toARGB32(),
    'fontSize': comment.fontSize,
    'count': comment.count,
    if (comment.gradient case final gradient?)
      'gradient': {
        'angle': gradient.angle,
        'stops': gradient.stops
            .map(
              (stop) => {
                'position': stop.position,
                'color': stop.color.toARGB32(),
              },
            )
            .toList(growable: false),
      },
  };

  DanmakuComment? _commentFromJson(Map<dynamic, dynamic> value) {
    final startMs = value['startMs'];
    final durationMs = value['durationMs'];
    final text = value['text'];
    final typeName = value['type'];
    final color = value['color'];
    final fontSize = value['fontSize'];
    final count = value['count'];
    final gradient = _gradientFromJson(value['gradient']);
    if (startMs is! int ||
        startMs < 0 ||
        durationMs is! int ||
        durationMs <= 0 ||
        text is! String ||
        text.isEmpty ||
        typeName is! String ||
        color is! int ||
        color < 0 ||
        color > 0xFFFFFFFF ||
        fontSize is! num ||
        !fontSize.isFinite ||
        fontSize <= 0 ||
        (count != null && (count is! int || count <= 0))) {
      return null;
    }
    final type = DanmakuItemType.values
        .where((value) => value.name == typeName)
        .firstOrNull;
    if (type == null) return null;
    return DanmakuComment(
      start: Duration(milliseconds: startMs),
      text: text,
      type: type,
      duration: Duration(milliseconds: durationMs),
      color: Color(color),
      fontSize: fontSize.toDouble(),
      count: count,
      gradient: gradient,
    );
  }

  DanmakuLinearGradient? _gradientFromJson(Object? value) {
    if (value is! Map || value['stops'] is! List) return null;
    final rawAngle = value['angle'];
    final angle = rawAngle is num ? rawAngle.toDouble() : null;
    final rawStops = value['stops'] as List;
    if (angle == null ||
        !angle.isFinite ||
        rawStops.length < 2 ||
        rawStops.length > 16) {
      return null;
    }
    final stops = <DanmakuGradientStop>[];
    for (final rawStop in rawStops) {
      if (rawStop is! Map) return null;
      final rawPosition = rawStop['position'];
      final rawColor = rawStop['color'];
      if (rawPosition is! num ||
          !rawPosition.isFinite ||
          rawPosition < 0 ||
          rawPosition > 1 ||
          rawColor is! int ||
          rawColor < 0 ||
          rawColor > 0xFFFFFFFF) {
        return null;
      }
      stops.add(
        DanmakuGradientStop(
          position: rawPosition.toDouble(),
          color: Color(rawColor),
        ),
      );
    }
    stops.sort((left, right) => left.position.compareTo(right.position));
    return DanmakuLinearGradient(
      angle: ((angle % 360) + 360) % 360,
      stops: List.unmodifiable(stops),
    );
  }
}
