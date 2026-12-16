import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/player/device_profile.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _server = Server(
  id: 'server-1',
  kind: ServerKind.emby,
  url: 'https://emby.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Alice',
  deviceId: 'device-1',
);

void main() {
  test(
    'transport errors preserve their user-facing message in diagnostics',
    () {
      expect(
        const MediaServerException(
          '服务器响应超时，请检查网络后重试。',
          isTransportFailure: true,
        ).toString(),
        '服务器响应超时，请检查网络后重试。',
      );
    },
  );

  test('detail playback only falls back from marked transport failures', () {
    final detailPage = File(
      'lib/features/library/media_detail_page.dart',
    ).readAsStringSync();

    expect(
      detailPage,
      contains('error is MediaServerException && error.isTransportFailure'),
    );
  });

  test(
    'transport failures stay eligible for the offline playback fallback',
    () async {
      final repository = MediaServerRepository(
        client: _ThrowingClient(),
        isWifiConnection: () async => true,
      );
      addTearDown(repository.dispose);

      await expectLater(
        repository.playbackTarget(
          _server,
          'movie-1',
          runtime: PlaybackRuntime.androidMedia3,
        ),
        throwsA(
          isA<MediaServerException>().having(
            (error) => error.isTransportFailure,
            'isTransportFailure',
            isTrue,
          ),
        ),
      );
    },
  );

  test(
    'HTTP playback errors remain server errors instead of transport errors',
    () async {
      final repository = MediaServerRepository(
        client: _StatusClient(503),
        isWifiConnection: () async => true,
      );
      addTearDown(repository.dispose);

      await expectLater(
        repository.playbackTarget(
          _server,
          'movie-1',
          runtime: PlaybackRuntime.androidMedia3,
        ),
        throwsA(
          isA<MediaServerException>()
              .having((error) => error.statusCode, 'statusCode', 503)
              .having(
                (error) => error.isTransportFailure,
                'isTransportFailure',
                isFalse,
              ),
        ),
      );
    },
  );

  test(
    'playback target does not wait for optional metadata endpoints',
    () async {
      final client = _PlaybackInfoOnlyClient();
      final repository = MediaServerRepository(
        client: client,
        isWifiConnection: () async => true,
      );
      addTearDown(repository.dispose);

      final target = await repository.playbackTarget(
        _server,
        'movie-1',
        runtime: PlaybackRuntime.androidMedia3,
      );

      expect(target.source.path, '/Videos/movie-1/stream.mp4');
      expect(client.paths, ['/Items/movie-1/PlaybackInfo']);
    },
  );

  test('request timeout aborts the underlying media server request', () async {
    final client = _AbortWaitingClient();
    final repository = MediaServerRepository(
      client: client,
      requestTimeout: const Duration(milliseconds: 10),
    );
    addTearDown(repository.dispose);

    await expectLater(
      repository.items(_server, 'library-1'),
      throwsA(
        isA<MediaServerException>()
            .having((error) => error.message, 'message', '服务器响应超时，请检查网络后重试。')
            .having(
              (error) => error.isTransportFailure,
              'isTransportFailure',
              isTrue,
            ),
      ),
    );
    expect(client.aborted, isTrue);
  });

  test('a caller can abort an in-flight home request', () async {
    final client = _AbortWaitingClient();
    final repository = MediaServerRepository(client: client);
    final abort = Completer<void>();
    addTearDown(repository.dispose);

    final request = repository.resumeItems(_server, abortTrigger: abort.future);
    await client.started.future;
    abort.complete();

    await expectLater(request, throwsA(isA<http.RequestAbortedException>()));
    expect(client.aborted, isTrue);
  });

  test('repository disposal does not close an injected client', () {
    final client = _CloseTrackingClient();
    final repository = MediaServerRepository(client: client);

    repository.dispose();

    expect(client.closed, isFalse);
    client.close();
  });
}

class _AbortWaitingClient extends http.BaseClient {
  var aborted = false;
  final started = Completer<void>();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (!started.isCompleted) started.complete();
    final abortTrigger = (request as http.AbortableRequest).abortTrigger;
    await abortTrigger;
    aborted = true;
    throw http.RequestAbortedException(request.url);
  }
}

class _CloseTrackingClient extends http.BaseClient {
  var closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    throw UnimplementedError();
  }

  @override
  void close() => closed = true;
}

class _ThrowingClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    throw http.ClientException('offline', request.url);
  }
}

class _StatusClient extends http.BaseClient {
  _StatusClient(this.statusCode);

  final int statusCode;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      http.StreamedResponse(
        Stream<List<int>>.value(const []),
        statusCode,
        headers: const {'content-type': 'application/json'},
      );
}

class _PlaybackInfoOnlyClient extends http.BaseClient {
  final paths = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest baseRequest) async {
    final request = baseRequest as http.Request;
    paths.add(request.url.path);
    return http.StreamedResponse(
      Stream.value(
        utf8.encode(
          jsonEncode({
            'MediaSources': [
              {'DirectStreamUrl': '/Videos/movie-1/stream.mp4'},
            ],
          }),
        ),
      ),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }
}
