import 'dart:io';

import 'package:cove_player/features/player/danmaku/danmaku_cache.dart';
import 'package:cove_player/features/player/danmaku/danmaku_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('explicit rematch can invalidate one media endpoint cache', () async {
    final directory = await Directory.systemTemp.createTemp(
      'cove-danmaku-rematch-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final cache = DanmakuCacheStore(cacheDirectory: () async => directory);
    const key = (
      serverId: 'server-a',
      mediaId: 'episode-a',
      endpointUrl: 'https://danmu.example',
    );
    await cache.write(
      serverId: key.serverId,
      mediaId: key.mediaId,
      endpointUrl: key.endpointUrl,
      comments: const [
        DanmakuComment(
          start: Duration(seconds: 1),
          text: 'old match',
          type: DanmakuItemType.scroll,
          color: Colors.white,
          fontSize: 18,
        ),
      ],
    );

    await cache.remove(
      serverId: key.serverId,
      mediaId: key.mediaId,
      endpointUrl: key.endpointUrl,
    );

    expect(
      await cache.read(
        serverId: key.serverId,
        mediaId: key.mediaId,
        endpointUrl: key.endpointUrl,
      ),
      isNull,
    );
  });
}
