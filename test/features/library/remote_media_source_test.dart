import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cove_player/core/storage/app_data_directory.dart';
import 'package:cove_player/features/library/local_media_state_store.dart';
import 'package:cove_player/features/library/local_subtitle_text_cache.dart';
import 'package:cove_player/features/library/media_source.dart';
import 'package:cove_player/features/library/remote_media_connection.dart';
import 'package:cove_player/features/library/smb_media_source.dart';
import 'package:cove_player/features/library/webdav_media_source.dart';
import 'package:cove_player/features/library/webdav_range_proxy.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dataRoot;
  late Directory cacheRoot;

  setUp(() async {
    dataRoot = await Directory.systemTemp.createTemp('cove-remote-state-');
    cacheRoot = await Directory.systemTemp.createTemp('cove-remote-subtitle-');
    FlutterSecureStorage.setMockInitialValues({});
  });

  tearDown(() async {
    if (await dataRoot.exists()) await dataRoot.delete(recursive: true);
    if (await cacheRoot.exists()) await cacheRoot.delete(recursive: true);
  });

  test(
    'remote connection credentials use their own secure-storage key',
    () async {
      final store = RemoteMediaConnectionStore();
      final connection = RemoteMediaConnection(
        id: 'webdav-test-id',
        protocol: RemoteMediaProtocol.webDav,
        name: 'Media WebDAV',
        endpoint: 'https://dav.example/media',
        username: 'viewer',
        password: 'secret',
      );

      await store.upsert(connection);
      final restored = (await store.read()).single;

      expect(restored.password, 'secret');
      expect(RemoteMediaConnectionStore.storageKey, isNot(contains('backup')));
      expect(restored.webDavRoot.toString(), 'https://dav.example/media/');
    },
  );

  test(
    'HTTP WebDAV transport parses DAV XML and rejects outside hrefs',
    () async {
      late http.Request captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response(
          '''<?xml version="1.0"?><d:multistatus xmlns:d="DAV:">
<d:response><d:href>/media/</d:href><d:propstat><d:prop>
<d:displayname>Media</d:displayname><d:resourcetype><d:collection/></d:resourcetype>
</d:prop></d:propstat></d:response>
<d:response><d:href>/media/Movie.mp4</d:href><d:propstat><d:prop>
<d:displayname>Movie.mp4</d:displayname><d:resourcetype/><d:getcontentlength>10</d:getcontentlength>
</d:prop></d:propstat></d:response>
<d:response><d:href>/private/secret.mp4</d:href><d:propstat><d:prop>
<d:displayname>secret.mp4</d:displayname><d:resourcetype/>
</d:prop></d:propstat></d:response></d:multistatus>''',
          207,
        );
      });
      final transport = HttpWebDavTransport(
        root: Uri.parse('https://dav.example/media/'),
        username: 'viewer',
        password: 'secret',
        client: client,
      );

      final entries = await transport.list(
        Uri.parse('https://dav.example/media/'),
      );

      expect(captured.method, 'PROPFIND');
      expect(captured.headers['Depth'], '1');
      expect(captured.headers['Authorization'], startsWith('Basic '));
      expect(entries.map((entry) => entry.name), ['Media', 'Movie.mp4']);
      expect(entries.last.size, 10);
    },
  );

  test('WebDAV transport cancellation aborts an in-flight request', () async {
    final client = _AbortWaitingWebDavClient();
    final transport = HttpWebDavTransport(
      root: Uri.parse('https://dav.example/media/'),
      username: 'viewer',
      password: 'secret',
      client: client,
    );
    addTearDown(transport.dispose);

    final request = transport.list(Uri.parse('https://dav.example/media/'));
    await client.started.future;
    transport.cancelPendingRequests();

    await expectLater(request, throwsA(isA<http.RequestAbortedException>()));
    expect(client.aborted, isTrue);
  });

  test('WebDAV transport releases an unconsumed response body', () async {
    final client = _TrackingWebDavClient();
    final transport = HttpWebDavTransport(
      root: Uri.parse('https://dav.example/media/'),
      username: '',
      password: '',
      client: client,
    );
    addTearDown(transport.dispose);

    await transport.openRead(Uri.parse('https://dav.example/media/Movie.mka'));
    transport.cancelPendingRequests();

    await client.bodyCanceled.future.timeout(const Duration(seconds: 1));
  });

  test('WebDAV non-success responses release their response body', () async {
    final client = _TrackingWebDavClient(statusCode: HttpStatus.notFound);
    final transport = HttpWebDavTransport(
      root: Uri.parse('https://dav.example/media/'),
      username: '',
      password: '',
      client: client,
    );
    addTearDown(transport.dispose);

    await expectLater(
      transport.openRead(Uri.parse('https://dav.example/media/Movie.mka')),
      throwsA(isA<MediaSourceException>()),
    );
    await client.bodyCanceled.future.timeout(const Duration(seconds: 1));
  });

  test(
    'WebDAV source browses, queues, and plans authenticated sidecars',
    () async {
      final root = Uri.parse('https://dav.example/media/');
      final movie = root.resolve('Movie.mp4');
      final second = root.resolve('Second.mkv');
      final subtitle = root.resolve('Movie.zh.srt');
      final transport = _FakeWebDavTransport(
        {
          root.toString(): [
            WebDavEntry(uri: root, name: 'Media', isDirectory: true),
            WebDavEntry(
              uri: movie,
              name: 'Movie.mp4',
              isDirectory: false,
              size: 5,
            ),
            WebDavEntry(
              uri: second,
              name: 'Second.mkv',
              isDirectory: false,
              size: 6,
            ),
            WebDavEntry(
              uri: subtitle,
              name: 'Movie.zh.srt',
              isDirectory: false,
              size: 8,
            ),
            WebDavEntry(
              uri: root.resolve('Movie.en.mka'),
              name: 'Movie.en.mka',
              isDirectory: false,
              size: 12,
            ),
          ],
        },
        bytes: {
          subtitle.toString(): utf8.encode(
            '1\n00:00:01,000 --> 00:00:02,000\nWebDAV\n',
          ),
        },
      );
      final source = WebDavMediaSource(
        connection: RemoteMediaConnection(
          id: 'webdav-source-id',
          protocol: RemoteMediaProtocol.webDav,
          name: 'WebDAV',
          endpoint: root.toString(),
        ),
        transport: transport,
        stateStore: _stateStore(dataRoot),
        subtitleTextCache: LocalSubtitleTextCache(
          cacheDirectory: () async => cacheRoot,
        ),
      );
      addTearDown(source.dispose);
      final page = await source.browse(const MediaBrowseRequest());
      final movieResource = page.items.firstWhere(
        (entry) => entry.title == 'Movie.mp4',
      );
      await source.rememberExternalSubtitle(movieResource.ref, label: 'zh');

      final playback = await source.resolvePlayback(movieResource.ref);
      final queue = await source.queueFor(movieResource.ref);

      expect(page.items, hasLength(2));
      expect(playback.uri.host, InternetAddress.loopbackIPv4.address);
      expect(playback.uri.toString(), isNot(contains('dav.example')));
      expect(playback.headers, isEmpty);
      expect(playback.externalSubtitles.single.uri.scheme, 'file');
      expect(playback.externalSubtitles.single.selectedByDefault, isTrue);
      expect(playback.externalAudioTracks, hasLength(1));
      expect(
        playback.externalAudioTracks.single.uri.host,
        InternetAddress.loopbackIPv4.address,
      );
      expect(queue.items, hasLength(2));

      final audioUri = playback.externalAudioTracks.single.uri;
      await playback.release();
      await playback.release();
      expect(await _proxyStatus(playback.uri), HttpStatus.notFound);
      expect(await _proxyStatus(audioUri), HttpStatus.notFound);
    },
  );

  test(
    'WebDAV sidecar directory failures preserve the primary media URL',
    () async {
      final root = Uri.parse('https://dav.example/media/');
      final movie = root.resolve('Movie.mp4');
      final source = WebDavMediaSource(
        connection: RemoteMediaConnection(
          id: 'webdav-sidecar-failure',
          protocol: RemoteMediaProtocol.webDav,
          name: 'WebDAV',
          endpoint: root.toString(),
        ),
        transport: _FakeWebDavTransport(
          {
            root.toString(): [
              WebDavEntry(
                uri: movie,
                name: 'Movie.mp4',
                isDirectory: false,
                size: 10,
              ),
            ],
          },
          failingLists: {root.toString()},
        ),
        stateStore: _stateStore(dataRoot),
        subtitleTextCache: LocalSubtitleTextCache(
          cacheDirectory: () async => cacheRoot,
        ),
      );
      addTearDown(source.dispose);

      final playback = await source.resolvePlayback(
        const MediaResourceRef(
          sourceId: 'webdav-webdav-sidecar-failure',
          resourceId: 'https://dav.example/media/Movie.mp4',
        ),
      );

      expect(playback.uri.host, InternetAddress.loopbackIPv4.address);
      expect(playback.externalSubtitles, isEmpty);
      expect(playback.externalAudioTracks, isEmpty);
    },
  );

  test('SMB source exposes a bounded loopback Range playback URL', () async {
    final bytes = utf8.encode('0123456789');
    final backend = _FakeSmbBackend(
      {
        '/share': [
          SmbEntry(
            path: '/share/Movie.mp4',
            name: 'Movie.mp4',
            isDirectory: false,
            size: bytes.length,
          ),
          const SmbEntry(
            path: '/share/Movie.zh.srt',
            name: 'Movie.zh.srt',
            isDirectory: false,
            size: 44,
          ),
          const SmbEntry(
            path: '/share/Second.mkv',
            name: 'Second.mkv',
            isDirectory: false,
            size: 6,
          ),
        ],
      },
      bytes: {
        '/share/Movie.mp4': bytes,
        '/share/Movie.zh.srt': utf8.encode(
          '1\n00:00:01,000 --> 00:00:02,000\nSMB\n',
        ),
        '/share/Second.mkv': utf8.encode('second'),
      },
    );
    final proxy = SmbRangeProxy();
    final source = SmbMediaSource(
      connection: RemoteMediaConnection(
        id: 'smb-source-id',
        protocol: RemoteMediaProtocol.smb,
        name: 'NAS',
        endpoint: 'nas.local',
        rootPath: '/share',
      ),
      backend: backend,
      proxy: proxy,
      stateStore: _stateStore(dataRoot),
      subtitleTextCache: LocalSubtitleTextCache(
        cacheDirectory: () async => cacheRoot,
      ),
    );
    addTearDown(() async {
      source.dispose();
      await proxy.dispose();
    });
    final page = await source.browse(const MediaBrowseRequest());
    final movie = page.items.firstWhere((entry) => entry.title == 'Movie.mp4');
    final playback = await source.resolvePlayback(movie.ref);
    final requestTarget = playback.uri.hasQuery
        ? '${playback.uri.path}?${playback.uri.query}'
        : playback.uri.path;
    final socket = await Socket.connect(playback.uri.host, playback.uri.port);
    socket.add(
      ascii.encode(
        'GET $requestTarget HTTP/1.1\r\n'
        'Host: ${playback.uri.host}:${playback.uri.port}\r\n'
        'Range: bytes=2-5\r\n'
        'Connection: close\r\n\r\n',
      ),
    );
    await socket.flush();
    final rawResponse = await latin1.decoder.bind(socket).join();
    final headerEnd = rawResponse.indexOf('\r\n\r\n');
    final responseHeaders = rawResponse.substring(0, headerEnd).toLowerCase();
    final responseBody = rawResponse.substring(headerEnd + 4);

    expect(playback.uri.host, InternetAddress.loopbackIPv4.address);
    expect(playback.uri.toString(), isNot(contains('nas.local')));
    expect(responseHeaders, startsWith('http/1.1 206'));
    expect(responseHeaders, contains('\r\ncontent-range: bytes 2-5/10'));
    expect(responseBody, '2345');
    expect(playback.externalSubtitles.single.uri.scheme, 'file');
    expect((await source.queueFor(movie.ref)).items, hasLength(2));

    final subtitleUri = playback.externalSubtitles.single.uri;
    await playback.release();
    await playback.release();
    expect(await _proxyStatus(playback.uri), HttpStatus.notFound);
    expect(subtitleUri.scheme, 'file');
  });

  test(
    'SMB sidecar directory failures preserve the primary media URL',
    () async {
      final backend = _FakeSmbBackend(
        {
          '/share/Movie.mp4': const [],
          '/share': [
            const SmbEntry(
              path: '/share/Movie.mp4',
              name: 'Movie.mp4',
              isDirectory: false,
              size: 10,
            ),
          ],
        },
        bytes: {'/share/Movie.mp4': utf8.encode('0123456789')},
        failingLists: {'/share'},
      );
      final source = SmbMediaSource(
        connection: RemoteMediaConnection(
          id: 'smb-sidecar-failure',
          protocol: RemoteMediaProtocol.smb,
          name: 'NAS',
          endpoint: 'nas.local',
          rootPath: '/share',
        ),
        backend: backend,
        stateStore: _stateStore(dataRoot),
        subtitleTextCache: LocalSubtitleTextCache(
          cacheDirectory: () async => cacheRoot,
        ),
      );
      addTearDown(source.dispose);

      final playback = await source.resolvePlayback(
        const MediaResourceRef(
          sourceId: 'smb-smb-sidecar-failure',
          resourceId: '/share/Movie.mp4',
        ),
      );

      expect(playback.uri.host, InternetAddress.loopbackIPv4.address);
      expect(playback.externalSubtitles, isEmpty);
      expect(playback.externalAudioTracks, isEmpty);
    },
  );

  test('source-owned range proxies reject new URLs after disposal', () async {
    final webDavProxy = WebDavRangeProxy(
      stat: (uri) async => const WebDavProxyFile(name: 'Movie.mp4', size: 1),
      openRead: (uri, {start, endExclusive}) async => Stream.value([1]),
    );
    await webDavProxy.urlFor(Uri.parse('https://dav.example/Movie.mp4'));
    await webDavProxy.dispose();
    await expectLater(
      webDavProxy.urlFor(Uri.parse('https://dav.example/Movie.mp4')),
      throwsA(isA<StateError>()),
    );

    final smbProxy = SmbRangeProxy();
    final token = smbProxy.register(
      _FakeSmbBackend({'/share': const []}, bytes: const {}),
    );
    await smbProxy.dispose();
    await expectLater(
      smbProxy.urlFor(token, '/share/Movie.mp4'),
      throwsA(isA<MediaSourceException>()),
    );
  });

  test('releasing a range URL closes its active response', () async {
    final bodyStarted = Completer<void>();
    final bodyCanceled = Completer<void>();
    late final StreamController<List<int>> body;
    body = StreamController<List<int>>(
      onListen: () {
        if (!bodyStarted.isCompleted) bodyStarted.complete();
        body.add([1]);
      },
      onCancel: () {
        if (!bodyCanceled.isCompleted) bodyCanceled.complete();
        return body.close();
      },
    );
    final proxy = WebDavRangeProxy(
      stat: (uri) async => const WebDavProxyFile(name: 'Movie.mp4', size: 1),
      openRead: (uri, {start, endExclusive}) async => body.stream,
    );
    Socket? socket;
    addTearDown(() async {
      await proxy.dispose();
      await socket?.close();
    });

    final url = await proxy.urlFor(Uri.parse('https://dav.example/Movie.mp4'));
    socket = await Socket.connect(url.host, url.port);
    socket.add(
      ascii.encode(
        'GET ${url.path} HTTP/1.1\r\n'
        'Host: ${url.host}:${url.port}\r\n'
        'Connection: close\r\n\r\n',
      ),
    );
    await socket.flush();
    final responseFuture = latin1.decoder.bind(socket).join();
    await bodyStarted.future;

    proxy.release(url);
    try {
      await responseFuture.timeout(const Duration(seconds: 1));
    } on Object {
      // Releasing a live response may close the client side with an error.
    }
    await bodyCanceled.future.timeout(const Duration(seconds: 1));
  });

  test(
    'WebDAV rejects a browse result that completes after source disposal',
    () async {
      final root = Uri.parse('https://dav.example/media/');
      final release = Completer<List<WebDavEntry>>();
      final transport = _DelayedWebDavTransport(
        listResult: release,
        listEntry: WebDavEntry(
          uri: root.resolve('Movie.mp4'),
          name: 'Movie.mp4',
          isDirectory: false,
          size: 1,
        ),
      );
      final source = WebDavMediaSource(
        connection: RemoteMediaConnection(
          id: 'webdav-late-browse',
          protocol: RemoteMediaProtocol.webDav,
          name: 'WebDAV',
          endpoint: root.toString(),
        ),
        transport: transport,
        stateStore: _stateStore(dataRoot),
        subtitleTextCache: LocalSubtitleTextCache(
          cacheDirectory: () async => cacheRoot,
        ),
      );
      addTearDown(source.dispose);

      final browse = source.browse(const MediaBrowseRequest());
      await transport.listStarted.future;
      source.dispose();
      release.complete([transport.listEntry]);

      await expectLater(browse, throwsA(isA<MediaSourceException>()));
    },
  );

  test(
    'SMB rejects a browse result that completes after source disposal',
    () async {
      final release = Completer<List<SmbEntry>>();
      final backend = _DelayedSmbBackend(
        listResult: release,
        listEntry: const SmbEntry(
          path: '/share/Movie.mp4',
          name: 'Movie.mp4',
          isDirectory: false,
          size: 1,
        ),
      );
      final source = SmbMediaSource(
        connection: RemoteMediaConnection(
          id: 'smb-late-browse',
          protocol: RemoteMediaProtocol.smb,
          name: 'SMB',
          endpoint: 'nas.local',
          rootPath: '/share',
        ),
        backend: backend,
        stateStore: _stateStore(dataRoot),
        subtitleTextCache: LocalSubtitleTextCache(
          cacheDirectory: () async => cacheRoot,
        ),
      );
      addTearDown(source.dispose);

      final browse = source.browse(const MediaBrowseRequest());
      await backend.listStarted.future;
      source.dispose();
      release.complete([backend.listEntry]);

      await expectLater(browse, throwsA(isA<MediaSourceException>()));
    },
  );

  test(
    'one failed WebDAV audio sidecar does not hide other sidecars',
    () async {
      final root = Uri.parse('https://dav.example/media/');
      final movie = root.resolve('Movie.mp4');
      final good = root.resolve('Movie.en.mka');
      final bad = root.resolve('Movie.ja.mka');
      final source = WebDavMediaSource(
        connection: RemoteMediaConnection(
          id: 'webdav-audio-failure',
          protocol: RemoteMediaProtocol.webDav,
          name: 'WebDAV',
          endpoint: root.toString(),
        ),
        transport: _FakeWebDavTransport(
          {
            root.toString(): [
              WebDavEntry(
                uri: movie,
                name: 'Movie.mp4',
                isDirectory: false,
                size: 1,
              ),
              WebDavEntry(
                uri: good,
                name: 'Movie.en.mka',
                isDirectory: false,
                size: 1,
              ),
              WebDavEntry(
                uri: bad,
                name: 'Movie.ja.mka',
                isDirectory: false,
                size: 1,
              ),
            ],
          },
          bytes: {
            movie.toString(): [1],
            good.toString(): [1],
          },
          failingStats: {bad.toString()},
        ),
        stateStore: _stateStore(dataRoot),
        subtitleTextCache: LocalSubtitleTextCache(
          cacheDirectory: () async => cacheRoot,
        ),
      );
      addTearDown(source.dispose);

      final playback = await source.resolvePlayback(
        const MediaResourceRef(
          sourceId: 'webdav-webdav-audio-failure',
          resourceId: 'https://dav.example/media/Movie.mp4',
        ),
      );

      expect(playback.uri.host, InternetAddress.loopbackIPv4.address);
      expect(playback.externalAudioTracks, hasLength(2));
      final goodTrack = playback.externalAudioTracks.firstWhere(
        (track) => track.label == 'en',
      );
      final badTrack = playback.externalAudioTracks.firstWhere(
        (track) => track.label == 'ja',
      );
      expect(await _proxyStatus(playback.uri), HttpStatus.ok);
      expect(await _proxyStatus(goodTrack.uri), HttpStatus.ok);
      expect(await _proxyStatus(badTrack.uri), HttpStatus.internalServerError);
    },
  );
}

Future<int> _proxyStatus(Uri uri) async {
  final target = uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path;
  final socket = await Socket.connect(uri.host, uri.port);
  socket.add(
    ascii.encode(
      'GET $target HTTP/1.1\r\n'
      'Host: ${uri.host}:${uri.port}\r\n'
      'Connection: close\r\n\r\n',
    ),
  );
  await socket.flush();
  final response = await latin1.decoder.bind(socket).join();
  final status = RegExp(r'^HTTP/\d(?:\.\d)? (\d+)').firstMatch(response);
  if (status == null) throw StateError('Missing proxy status line.');
  return int.parse(status.group(1)!);
}

LocalMediaStateStore _stateStore(Directory root) => LocalMediaStateStore(
  dataDirectory: AppDataDirectory(
    systemApplicationSupportDirectory: () async => root,
    isWindows: false,
  ),
);

class _AbortWaitingWebDavClient extends http.BaseClient {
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

class _TrackingWebDavClient extends http.BaseClient {
  _TrackingWebDavClient({this.statusCode = HttpStatus.ok});

  final int statusCode;
  final bodyCanceled = Completer<void>();
  late final StreamController<List<int>> _body;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    _body = StreamController<List<int>>(
      onCancel: () {
        if (!bodyCanceled.isCompleted) bodyCanceled.complete();
        return _body.close();
      },
    );
    return http.StreamedResponse(
      _body.stream,
      statusCode,
      headers: const {'content-type': 'application/octet-stream'},
    );
  }

  @override
  void close() {
    if (!_body.isClosed) unawaited(_body.close());
  }
}

class _FakeWebDavTransport implements WebDavTransport {
  _FakeWebDavTransport(
    this.directories, {
    this.bytes = const {},
    this.failingLists = const {},
    this.failingStats = const {},
  });

  final Map<String, List<WebDavEntry>> directories;
  final Map<String, List<int>> bytes;
  final Set<String> failingLists;
  final Set<String> failingStats;

  @override
  Map<String, String> get playbackHeaders => const {
    'Authorization': 'Basic test-only',
  };

  @override
  Future<List<WebDavEntry>> list(Uri directory) async {
    if (failingLists.contains(directory.toString())) {
      throw const MediaSourceException('sidecar directory unavailable');
    }
    return directories[directory.toString()] ?? const [];
  }

  @override
  Future<WebDavEntry> stat(Uri resource) async {
    if (failingStats.contains(resource.toString())) {
      throw const MediaSourceException('sidecar unavailable');
    }
    for (final values in directories.values) {
      for (final entry in values) {
        if (entry.uri == resource) return entry;
      }
    }
    throw const MediaSourceException('missing');
  }

  @override
  Future<Stream<List<int>>> openRead(
    Uri resource, {
    int? start,
    int? endExclusive,
  }) async {
    final value = bytes[resource.toString()] ?? const [];
    final from = (start ?? 0).clamp(0, value.length);
    final to = (endExclusive ?? value.length).clamp(from, value.length);
    return Stream.value(value.sublist(from, to));
  }

  @override
  Future<List<int>> readBytes(
    Uri resource, {
    required int maximumBytes,
  }) async => bytes[resource.toString()] ?? const [];

  @override
  void dispose() {}
}

class _DelayedWebDavTransport implements WebDavTransport {
  _DelayedWebDavTransport({required this.listResult, required this.listEntry});

  final Completer<List<WebDavEntry>> listResult;
  final WebDavEntry listEntry;
  final listStarted = Completer<void>();

  @override
  Map<String, String> get playbackHeaders => const {};

  @override
  Future<List<WebDavEntry>> list(Uri directory) {
    if (!listStarted.isCompleted) listStarted.complete();
    return listResult.future;
  }

  @override
  Future<WebDavEntry> stat(Uri resource) async => listEntry;

  @override
  Future<Stream<List<int>>> openRead(
    Uri resource, {
    int? start,
    int? endExclusive,
  }) async => Stream<List<int>>.empty();

  @override
  Future<List<int>> readBytes(
    Uri resource, {
    required int maximumBytes,
  }) async => const [];

  @override
  void dispose() {}
}

class _FakeSmbBackend implements SmbBackend {
  _FakeSmbBackend(
    this.directories, {
    required this.bytes,
    this.failingLists = const {},
  });

  final Map<String, List<SmbEntry>> directories;
  final Map<String, List<int>> bytes;
  final Set<String> failingLists;

  @override
  Future<List<SmbEntry>> list(String path) async {
    if (failingLists.contains(path)) {
      throw const MediaSourceException('sidecar directory unavailable');
    }
    return directories[path] ?? const [];
  }

  @override
  Future<SmbEntry> stat(String path) async {
    for (final values in directories.values) {
      for (final entry in values) {
        if (entry.path == path) return entry;
      }
    }
    throw const MediaSourceException('missing');
  }

  @override
  Future<Stream<List<int>>> openRead(
    String path, {
    int? start,
    int? endExclusive,
  }) async {
    final value = bytes[path] ?? const [];
    final from = (start ?? 0).clamp(0, value.length);
    final to = (endExclusive ?? value.length).clamp(from, value.length);
    return Stream.value(value.sublist(from, to));
  }

  @override
  Future<List<int>> readBytes(String path, {required int maximumBytes}) async {
    final value = bytes[path] ?? const [];
    if (value.length > maximumBytes) throw const MediaSourceException('large');
    return value;
  }
}

class _DelayedSmbBackend implements SmbBackend {
  _DelayedSmbBackend({required this.listResult, required this.listEntry});

  final Completer<List<SmbEntry>> listResult;
  final SmbEntry listEntry;
  final listStarted = Completer<void>();

  @override
  Future<List<SmbEntry>> list(String path) {
    if (!listStarted.isCompleted) listStarted.complete();
    return listResult.future;
  }

  @override
  Future<SmbEntry> stat(String path) async => listEntry;

  @override
  Future<Stream<List<int>>> openRead(
    String path, {
    int? start,
    int? endExclusive,
  }) async => Stream<List<int>>.empty();

  @override
  Future<List<int>> readBytes(String path, {required int maximumBytes}) async =>
      const [];
}
