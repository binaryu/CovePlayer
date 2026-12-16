import 'dart:io';

import 'package:cove_player/features/player/danmaku/danmaku_cache.dart';
import 'package:cove_player/features/player/danmaku/danmaku_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'cache restores comments only for the same server media and endpoint',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'cove-danmaku-test-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final cache = DanmakuCacheStore(cacheDirectory: () async => directory);
      const comments = [
        DanmakuComment(
          start: Duration(seconds: 12),
          text: 'hello',
          type: DanmakuItemType.top,
          color: Colors.red,
          fontSize: 20,
        ),
      ];

      await cache.write(
        serverId: 'server-a',
        mediaId: 'media-a',
        endpointUrl: 'https://danmu.example/api',
        comments: comments,
      );

      final restored = await cache.read(
        serverId: 'server-a',
        mediaId: 'media-a',
        endpointUrl: 'https://danmu.example/api',
      );
      final isolated = await cache.read(
        serverId: 'server-a',
        mediaId: 'media-a',
        endpointUrl: 'https://other.example/api',
      );

      expect(restored?.comments, hasLength(1));
      expect(restored!.comments.single.start, comments.single.start);
      expect(restored.comments.single.text, comments.single.text);
      expect(restored.comments.single.type, comments.single.type);
      expect(restored.comments.single.duration, comments.single.duration);
      expect(
        restored.comments.single.color.toARGB32(),
        comments.single.color.toARGB32(),
      );
      expect(restored.comments.single.fontSize, comments.single.fontSize);
      expect(isolated, isNull);
    },
  );
}
