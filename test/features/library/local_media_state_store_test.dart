import 'dart:io';

import 'package:cove_player/core/storage/app_data_directory.dart';
import 'package:cove_player/features/library/android_document_tree_source.dart';
import 'package:cove_player/features/library/local_media_source.dart';
import 'package:cove_player/features/library/local_media_state_store.dart';
import 'package:cove_player/features/library/local_subtitle_text_cache.dart';
import 'package:cove_player/features/library/media_source.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory mediaRoot;
  late Directory dataRoot;
  late Directory subtitleCacheRoot;

  setUp(() async {
    mediaRoot = await Directory.systemTemp.createTemp('cove-local-media-');
    dataRoot = await Directory.systemTemp.createTemp('cove-local-state-');
    subtitleCacheRoot = await Directory.systemTemp.createTemp(
      'cove-local-subtitle-state-',
    );
    await File(
      '${mediaRoot.path}${Platform.pathSeparator}Movie.mp4',
    ).writeAsString('media');
    await File(
      '${mediaRoot.path}${Platform.pathSeparator}Movie.zh.srt',
    ).writeAsString('1\n00:00:01,000 --> 00:00:02,000\n字幕\n');
  });

  tearDown(() async {
    if (await mediaRoot.exists()) await mediaRoot.delete(recursive: true);
    if (await dataRoot.exists()) await dataRoot.delete(recursive: true);
    if (await subtitleCacheRoot.exists()) {
      await subtitleCacheRoot.delete(recursive: true);
    }
  });

  test(
    'persists local favorite and resume state across source instances',
    () async {
      final dataDirectory = AppDataDirectory(
        systemApplicationSupportDirectory: () async => dataRoot,
        isWindows: false,
      );
      const resource = MediaResourceRef(
        sourceId: 'local-session',
        resourceId: 'Movie.mp4',
      );

      final firstSource = LocalMediaSource(
        root: mediaRoot,
        sourceId: 'local-session',
        stateStore: LocalMediaStateStore(dataDirectory: dataDirectory),
      );
      await firstSource.setFavorite(resource, isFavorite: true);
      await firstSource.recordPlayback(
        resource,
        const MediaPlaybackProgress(position: Duration(minutes: 3)),
      );

      final secondSource = LocalMediaSource(
        root: mediaRoot,
        sourceId: 'local-session',
        stateStore: LocalMediaStateStore(dataDirectory: dataDirectory),
      );
      final detail = await secondSource.detail(resource);

      expect(detail.resource.userState.isFavorite, isTrue);
      expect(
        detail.resource.userState.resumePosition,
        const Duration(minutes: 3),
      );
      expect(detail.resource.userState.lastPlayedAt, isNotNull);
    },
  );

  test('persists a local sidecar selection across source instances', () async {
    final dataDirectory = AppDataDirectory(
      systemApplicationSupportDirectory: () async => dataRoot,
      isWindows: false,
    );
    const resource = MediaResourceRef(
      sourceId: 'local-session',
      resourceId: 'Movie.mp4',
    );
    final first = LocalMediaSource(
      root: mediaRoot,
      sourceId: 'local-session',
      stateStore: LocalMediaStateStore(dataDirectory: dataDirectory),
      subtitleTextCache: LocalSubtitleTextCache(
        cacheDirectory: () async => subtitleCacheRoot,
      ),
    );
    await first.rememberExternalSubtitle(resource, label: 'zh');

    final restored = LocalMediaSource(
      root: mediaRoot,
      sourceId: 'local-session',
      stateStore: LocalMediaStateStore(dataDirectory: dataDirectory),
      subtitleTextCache: LocalSubtitleTextCache(
        cacheDirectory: () async => subtitleCacheRoot,
      ),
    );
    final playback = await restored.resolvePlayback(resource);

    expect(playback.externalSubtitles.single.label, 'zh');
    expect(playback.externalSubtitles.single.selectedByDefault, isTrue);
  });

  test(
    'keeps valid source entries when JSON maps are not typed maps',
    () async {
      final dataDirectory = AppDataDirectory(
        systemApplicationSupportDirectory: () async => dataRoot,
        isWindows: false,
      );
      final store = LocalMediaStateStore(dataDirectory: dataDirectory);
      await store.writeLastRoot(mediaRoot.path);
      await store.writeStates(mediaRoot.path, const {
        'Movie.mp4': MediaUserState(isFavorite: true),
      });

      final restored = await LocalMediaStateStore(
        dataDirectory: dataDirectory,
      ).readStates('${mediaRoot.path}${Platform.pathSeparator}');

      expect(restored['Movie.mp4']?.isFavorite, isTrue);
    },
  );

  test('persists a bounded filesystem index alongside user state', () async {
    final dataDirectory = AppDataDirectory(
      systemApplicationSupportDirectory: () async => dataRoot,
      isWindows: false,
    );
    final store = LocalMediaStateStore(dataDirectory: dataDirectory);
    await store.writeIndex(mediaRoot.path, const {
      'Movie.mp4': LocalMediaIndexEntry(
        resourceId: 'Movie.mp4',
        isDirectory: false,
        modifiedMilliseconds: 123,
        size: 456,
        contentIdentity:
            'v1:456:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
      ),
    });

    final restored = await LocalMediaStateStore(
      dataDirectory: dataDirectory,
    ).readIndex('${mediaRoot.path}${Platform.pathSeparator}');

    expect(restored['Movie.mp4']?.modifiedMilliseconds, 123);
    expect(restored['Movie.mp4']?.size, 456);
    expect(restored['Movie.mp4']?.contentIdentity, startsWith('v1:456:'));
  });

  test(
    'recovers the previous valid document when the primary is corrupt',
    () async {
      final dataDirectory = AppDataDirectory(
        systemApplicationSupportDirectory: () async => dataRoot,
        isWindows: false,
      );
      final store = LocalMediaStateStore(dataDirectory: dataDirectory);
      await store.writeStates(mediaRoot.path, const {
        'Movie.mp4': MediaUserState(isFavorite: true),
      });
      await store.writeIndex(mediaRoot.path, const {
        'Movie.mp4': LocalMediaIndexEntry(
          resourceId: 'Movie.mp4',
          isDirectory: false,
          modifiedMilliseconds: 1,
          size: 5,
        ),
      });

      final primary = File(
        '${dataRoot.path}${Platform.pathSeparator}local_media_state_v1.json',
      );
      expect(await File('${primary.path}.bak').exists(), isTrue);
      await primary.writeAsString('{broken', flush: true);

      final recoveredStore = LocalMediaStateStore(dataDirectory: dataDirectory);
      final states = await recoveredStore.readStates(mediaRoot.path);

      expect(states['Movie.mp4']?.isFavorite, isTrue);
      expect(recoveredStore.lastReadHadCorruption, isTrue);
      expect(recoveredStore.lastReadRecoveredFromBackup, isTrue);
    },
  );

  test(
    'moves local state only when a content identity has one target',
    () async {
      final dataDirectory = AppDataDirectory(
        systemApplicationSupportDirectory: () async => dataRoot,
        isWindows: false,
      );
      final store = LocalMediaStateStore(dataDirectory: dataDirectory);
      const original = MediaResourceRef(
        sourceId: 'local-session',
        resourceId: 'Movie.mp4',
      );
      final first = LocalMediaSource(
        root: mediaRoot,
        sourceId: 'local-session',
        stateStore: store,
      );
      await first.setFavorite(original, isFavorite: true);
      await first.recordPlayback(
        original,
        const MediaPlaybackProgress(position: Duration(minutes: 4)),
      );

      await File(
        '${mediaRoot.path}${Platform.pathSeparator}Movie.mp4',
      ).rename('${mediaRoot.path}${Platform.pathSeparator}Moved.mp4');
      final restored = LocalMediaSource(
        root: mediaRoot,
        sourceId: 'local-session',
        stateStore: store,
      );
      await restored.browse(const MediaBrowseRequest());
      await _waitForState(store, mediaRoot.path, 'Moved.mp4');

      const moved = MediaResourceRef(
        sourceId: 'local-session',
        resourceId: 'Moved.mp4',
      );
      final detail = await restored.detail(moved);
      expect(detail.resource.userState.isFavorite, isTrue);
      expect(
        detail.resource.userState.resumePosition,
        const Duration(minutes: 4),
      );
      expect(
        (await store.readStates(mediaRoot.path)),
        isNot(contains('Movie.mp4')),
      );
    },
  );

  test(
    'does not merge state when one fingerprint has multiple new paths',
    () async {
      final dataDirectory = AppDataDirectory(
        systemApplicationSupportDirectory: () async => dataRoot,
        isWindows: false,
      );
      final store = LocalMediaStateStore(dataDirectory: dataDirectory);
      const original = MediaResourceRef(
        sourceId: 'local-session',
        resourceId: 'Movie.mp4',
      );
      final first = LocalMediaSource(
        root: mediaRoot,
        sourceId: 'local-session',
        stateStore: store,
      );
      await first.setFavorite(original, isFavorite: true);
      final bytes = await File(
        '${mediaRoot.path}${Platform.pathSeparator}Movie.mp4',
      ).readAsBytes();
      await File(
        '${mediaRoot.path}${Platform.pathSeparator}Copy-A.mp4',
      ).writeAsBytes(bytes);
      await File(
        '${mediaRoot.path}${Platform.pathSeparator}Copy-B.mp4',
      ).writeAsBytes(bytes);
      await File(
        '${mediaRoot.path}${Platform.pathSeparator}Movie.mp4',
      ).delete();

      final restored = LocalMediaSource(
        root: mediaRoot,
        sourceId: 'local-session',
        stateStore: store,
      );
      await restored.browse(const MediaBrowseRequest());
      await Future<void>.delayed(const Duration(milliseconds: 100));

      final states = await store.readStates(mediaRoot.path);
      expect(states['Movie.mp4']?.isFavorite, isTrue);
      expect(states, isNot(contains('Copy-A.mp4')));
      expect(states, isNot(contains('Copy-B.mp4')));
    },
  );

  test('keeps Android document-tree roots opaque', () async {
    final dataDirectory = AppDataDirectory(
      systemApplicationSupportDirectory: () async => dataRoot,
      isWindows: false,
    );
    final store = LocalMediaStateStore(dataDirectory: dataDirectory);
    const root =
        'content://com.android.externalstorage.documents/tree/primary%3AMovies';
    const document =
        'content://com.android.externalstorage.documents/document/primary%3AMovies%2FMovie.mp4';

    await store.writeLastRoot(root);
    await store.writeStates(root, const {
      document: MediaUserState(isFavorite: true),
    });

    expect(await store.readLastRoot(), root);
    expect((await store.readStates(root))[document]?.isFavorite, isTrue);
  });

  test('SAF detail loads persisted state before updating a resource', () async {
    const channel = MethodChannel('cove_player/document_tree');
    const tree =
        'content://com.android.externalstorage.documents/tree/primary%3AMovies';
    const movie =
        'content://com.android.externalstorage.documents/document/primary%3AMovies%2FMovie.mp4';
    final dataDirectory = AppDataDirectory(
      systemApplicationSupportDirectory: () async => dataRoot,
      isWindows: false,
    );
    final store = LocalMediaStateStore(dataDirectory: dataDirectory);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method != 'document') return null;
          return {
            'uri': movie,
            'name': 'Movie.mp4',
            'mimeType': 'video/mp4',
            'isDirectory': false,
          };
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    const resource = MediaResourceRef(
      sourceId: 'local-session',
      resourceId: movie,
    );
    final first = AndroidDocumentTreeSource(
      treeUri: tree,
      sourceId: 'local-session',
      stateStore: store,
      subtitleTextCache: LocalSubtitleTextCache(
        cacheDirectory: () async => subtitleCacheRoot,
      ),
    );
    await first.setFavorite(resource, isFavorite: true);

    final restored = AndroidDocumentTreeSource(
      treeUri: tree,
      sourceId: 'local-session',
      stateStore: store,
      subtitleTextCache: LocalSubtitleTextCache(
        cacheDirectory: () async => subtitleCacheRoot,
      ),
    );
    final detail = await restored.detail(resource);

    expect(detail.resource.userState.isFavorite, isTrue);
  });

  test('SAF resolves an opaque content URI into a direct playback plan', () async {
    const channel = MethodChannel('cove_player/document_tree');
    const tree =
        'content://com.android.externalstorage.documents/tree/primary%3AMovies';
    const movie =
        'content://com.android.externalstorage.documents/document/primary%3AMovies%2FMovie.mp4';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'document');
          return {
            'uri': movie,
            'name': 'Movie.mp4',
            'mimeType': 'video/mp4',
            'isDirectory': false,
          };
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    final source = AndroidDocumentTreeSource(
      treeUri: tree,
      sourceId: 'saf-playback',
      subtitleTextCache: LocalSubtitleTextCache(
        cacheDirectory: () async => subtitleCacheRoot,
      ),
    );
    final playback = await source.resolvePlayback(
      const MediaResourceRef(sourceId: 'saf-playback', resourceId: movie),
    );

    expect(playback.method, MediaPlaybackMethod.direct);
    expect(playback.uri.toString(), movie);
    expect(playback.uri.scheme, 'content');
    expect(playback.headers, isEmpty);
  });

  test('SAF adds only matching sidecar subtitles to the playback plan', () async {
    const channel = MethodChannel('cove_player/document_tree');
    const tree =
        'content://com.android.externalstorage.documents/tree/primary%3AMovies';
    const movie =
        'content://com.android.externalstorage.documents/document/primary%3AMovies%2FMovie.mp4';
    const subtitle =
        'content://com.android.externalstorage.documents/document/primary%3AMovies%2FMovie.zh.srt';
    const unrelated =
        'content://com.android.externalstorage.documents/document/primary%3AMovies%2FMovie%25202.srt';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case 'document':
              return {
                'uri': movie,
                'name': 'Movie.mp4',
                'mimeType': 'video/mp4',
                'isDirectory': false,
              };
            case 'list':
              expect(call.arguments, {'treeUri': tree, 'parentUri': null});
              return [
                {
                  'uri': movie,
                  'name': 'Movie.mp4',
                  'mimeType': 'video/mp4',
                  'isDirectory': false,
                },
                {
                  'uri': subtitle,
                  'name': 'Movie.zh.srt',
                  'mimeType': 'application/x-subrip',
                  'isDirectory': false,
                },
                {
                  'uri': unrelated,
                  'name': 'Movie 2.srt',
                  'mimeType': 'application/x-subrip',
                  'isDirectory': false,
                },
              ];
            case 'readBytes':
              expect((call.arguments as Map)['documentUri'], subtitle);
              return Uint8List.fromList(
                '1\n00:00:01,000 --> 00:00:02,000\nSAF subtitle\n'.codeUnits,
              );
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    final source = AndroidDocumentTreeSource(
      treeUri: tree,
      sourceId: 'saf-subtitles',
      subtitleTextCache: LocalSubtitleTextCache(
        cacheDirectory: () async => subtitleCacheRoot,
      ),
    );
    final playback = await source.resolvePlayback(
      const MediaResourceRef(sourceId: 'saf-subtitles', resourceId: movie),
    );

    expect(playback.externalSubtitles, hasLength(1));
    expect(playback.externalSubtitles.single.uri.scheme, 'file');
    expect(
      await File.fromUri(playback.externalSubtitles.single.uri).readAsString(),
      contains('SAF subtitle'),
    );
    expect(playback.externalSubtitles.single.codec, 'srt');
    expect(playback.externalSubtitles.single.label, 'zh');
  });
}

Future<void> _waitForState(
  LocalMediaStateStore store,
  String root,
  String resourceId,
) async {
  for (var attempt = 0; attempt < 40; attempt++) {
    if ((await store.readStates(root)).containsKey(resourceId)) return;
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }
  final states = await store.readStates(root);
  final index = await store.readIndex(root);
  fail(
    'Timed out waiting for migrated local media state. '
    'states=${states.keys.toList()}, index='
    '${index.map((key, value) => MapEntry(key, value.contentIdentity))}',
  );
}
