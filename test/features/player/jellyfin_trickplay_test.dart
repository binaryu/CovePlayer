import 'package:cove_player/features/player/jellyfin_trickplay.dart';
import 'package:cove_player/features/player/playback_target.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'dart:io';

const _server = Server(
  id: 'jellyfin-1',
  kind: ServerKind.jellyfin,
  url: 'https://jellyfin.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Alice',
  deviceId: 'device-1',
);

void main() {
  test('trickplay cache keys isolate server identity and route', () {
    final source = File(
      'lib/features/player/jellyfin_trickplay.dart',
    ).readAsStringSync();

    expect(source, contains("Uri.encodeComponent(previewServer.id)"));
    expect(source, contains("Uri.encodeComponent(previewServer.url)"));
  });

  test('trickplay network failures degrade to ordinary seeking', () async {
    final loader = JellyfinTrickplayLoader(client: _FailingClient());
    addTearDown(loader.dispose);
    final target = PlaybackTarget(
      itemId: 'movie-1',
      mediaSourceId: 'source-1',
      playSessionId: 'session-1',
      playMethod: 'DirectPlay',
      source: Uri.parse('https://jellyfin.example.com/Videos/movie-1'),
      externalSubtitles: const <ExternalSubtitle>[],
      trickplay: const TrickplayInfo(
        width: 320,
        height: 180,
        tileWidth: 5,
        tileHeight: 5,
        intervalMilliseconds: 10000,
      ),
      resumePosition: Duration.zero,
    );

    expect(
      await loader.load(
        server: _server,
        target: target,
        position: const Duration(seconds: 10),
      ),
      isNull,
    );
  });

  test('trickplay rejects an HTML or empty image response', () async {
    final loader = JellyfinTrickplayLoader(
      client: _ResponseClient(http.Response('<html>login</html>', 200)),
    );
    addTearDown(loader.dispose);
    final target = PlaybackTarget(
      itemId: 'movie-1',
      mediaSourceId: 'source-1',
      playSessionId: 'session-1',
      playMethod: 'DirectPlay',
      source: Uri.parse('https://jellyfin.example.com/Videos/movie-1'),
      externalSubtitles: const <ExternalSubtitle>[],
      trickplay: const TrickplayInfo(
        width: 320,
        height: 180,
        tileWidth: 5,
        tileHeight: 5,
        intervalMilliseconds: 10000,
      ),
      resumePosition: Duration.zero,
    );

    expect(
      await loader.load(
        server: _server,
        target: target,
        position: const Duration(seconds: 10),
      ),
      isNull,
    );
  });

  test(
    'trickplay preserves the server base path and keeps the token in headers',
    () async {
      final client = _RecordingClient(
        http.Response(String.fromCharCodes([0xff, 0xd8, 0xff]), 200),
      );
      final loader = JellyfinTrickplayLoader(client: client);
      addTearDown(loader.dispose);
      final target = PlaybackTarget(
        itemId: 'movie/1',
        mediaSourceId: 'source-1',
        playSessionId: 'session-1',
        playMethod: 'DirectPlay',
        source: Uri.parse('https://jellyfin.example.com/emby/Videos/movie-1'),
        externalSubtitles: const <ExternalSubtitle>[],
        trickplay: const TrickplayInfo(
          width: 320,
          height: 180,
          tileWidth: 5,
          tileHeight: 5,
          intervalMilliseconds: 10000,
        ),
        resumePosition: Duration.zero,
      );

      await loader.load(
        server: _server.copyWith(url: 'https://jellyfin.example.com/emby/'),
        target: target,
        position: const Duration(seconds: 10),
      );

      expect(
        client.request.url.path,
        '/emby/Videos/movie%2F1/Trickplay/320/0.jpg',
      );
      expect(client.request.url.queryParameters, {'MediaSourceId': 'source-1'});
      expect(
        client.request.url.queryParameters.containsKey('api_key'),
        isFalse,
      );
      expect(client.request.headers['X-Emby-Token'], 'token');
    },
  );

  test('trickplay follows the playback session base path', () async {
    final client = _RecordingClient(
      http.Response(String.fromCharCodes([0xff, 0xd8, 0xff]), 200),
    );
    final loader = JellyfinTrickplayLoader(client: client);
    addTearDown(loader.dispose);
    final target = PlaybackTarget(
      itemId: 'movie-1',
      mediaSourceId: 'source-1',
      playSessionId: 'session-1',
      playMethod: 'DirectPlay',
      source: Uri.parse('https://jellyfin.example.com/emby/Videos/movie-1'),
      reportServerUrl: 'https://jellyfin.example.com/emby',
      externalSubtitles: const <ExternalSubtitle>[],
      trickplay: const TrickplayInfo(
        width: 320,
        height: 180,
        tileWidth: 5,
        tileHeight: 5,
        intervalMilliseconds: 10000,
      ),
      resumePosition: Duration.zero,
    );

    await loader.load(
      server: _server,
      target: target,
      position: const Duration(seconds: 10),
    );

    expect(client.request.url.path, '/emby/Videos/movie-1/Trickplay/320/0.jpg');
  });

  test('trickplay ignores unreasonable server tile geometry', () {
    expect(
      TrickplayInfo.fromJson({
        '320': {
          'Height': 180,
          'TileWidth': 65,
          'TileHeight': 5,
          'Interval': 10000,
        },
      }),
      isNull,
    );
  });
}

class _FailingClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      Future<http.StreamedResponse>.error(http.ClientException('offline'));
}

class _ResponseClient extends http.BaseClient {
  _ResponseClient(this.response);

  final http.Response response;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      http.StreamedResponse(
        Stream.value(response.bodyBytes),
        response.statusCode,
        headers: response.headers,
      );
}

class _RecordingClient extends http.BaseClient {
  _RecordingClient(this.response);

  final http.Response response;
  late http.BaseRequest request;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    this.request = request;
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
    );
  }
}
