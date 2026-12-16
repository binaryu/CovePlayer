import 'dart:io';

import 'package:cove_player/player/platform_channel_contract.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Media3 缩略图通道在 Flutter 与 Android 之间保持一致', () {
    final media3Video = _projectFile('lib/player/media3_video.dart');
    final playerPage = _projectFile('lib/features/player/player_page.dart');
    final mainActivity = _projectFile(
      'android/app/src/main/kotlin/com/coveplayer/app/MainActivity.kt',
    );

    final playback = _projectFile(
      'android/app/src/main/kotlin/com/coveplayer/app/Media3Playback.kt',
    );
    final channels = _projectFile(
      'android/app/src/main/kotlin/com/coveplayer/app/CovePlatformChannels.kt',
    );
    expect(channels, contains('media3Control = "${CovePlatformChannels.media3Control}"'));
    expect(
      media3Video,
      contains('MethodChannel(CovePlatformChannels.media3Control)'),
    );
    expect(media3Video, contains("'url': widget.source.url.toString()"));
    expect(media3Video, contains("'headers': widget.source.headers"));
    expect(
      media3Video,
      contains("'mediaHeaders': widget.source.requestHeaders"),
    );
    expect(playerPage, contains("'thumbnail'"));

    expect(
      mainActivity,
      contains(
        'MethodChannel(messenger, CovePlatformChannels.media3Control)',
      ),
    );
    expect(mainActivity, contains('"thumbnail" ->'));
    expect(mainActivity, contains('media3Player.thumbnail('));
    expect(playback, contains('thumbnailUrl = url'));
    expect(
      playback,
      contains('thumbnailHeaders = CoveNetworkPolicy.withUserAgent(headers)'),
    );
    expect(
      playback,
      contains('HashMap(CoveNetworkPolicy.withUserAgent(headers))'),
    );
  });
}

String _projectFile(String relativePath) {
  final file = File(relativePath);
  expect(file.existsSync(), isTrue, reason: '缺少跨层契约文件：$relativePath');
  return file.readAsStringSync();
}
