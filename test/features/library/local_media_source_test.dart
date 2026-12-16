import 'dart:io';

import 'package:cove_player/features/library/local_media_source.dart';
import 'package:cove_player/features/library/local_subtitle_text_cache.dart';
import 'package:cove_player/features/library/media_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late Directory cacheRoot;
  late MediaSource source;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('cove-local-media-source-');
    cacheRoot = await Directory.systemTemp.createTemp('cove-local-subtitles-');
    await File(
      '${root.path}${Platform.pathSeparator}Movie.mp4',
    ).writeAsString('not a real movie');
    await File(
      '${root.path}${Platform.pathSeparator}Movie.poster.jpg',
    ).writeAsString('poster');
    await File(
      '${root.path}${Platform.pathSeparator}Movie.backdrop.png',
    ).writeAsString('backdrop');
    await File(
      '${root.path}${Platform.pathSeparator}ignored.txt',
    ).writeAsString('not media');
    await File(
      '${root.path}${Platform.pathSeparator}Movie.zh-CN.srt',
    ).writeAsString('subtitle');
    await File(
      '${root.path}${Platform.pathSeparator}Movie.mp4.forced.ass',
    ).writeAsString('subtitle');
    await File(
      '${root.path}${Platform.pathSeparator}Movie 2.srt',
    ).writeAsString('unrelated subtitle');

    final season = Directory('${root.path}${Platform.pathSeparator}Season');
    await season.create();
    await File(
      '${season.path}${Platform.pathSeparator}Episode 02.mkv',
    ).writeAsString('not a real episode');
    await File(
      '${season.path}${Platform.pathSeparator}Episode 01.mkv',
    ).writeAsString('not a real episode');
    await File(
      '${season.path}${Platform.pathSeparator}backdrop.webp',
    ).writeAsString('season backdrop');

    await File(
      '${season.path}${Platform.pathSeparator}Episode 02.poster.jpg',
    ).writeAsString('poster');
    final audio = Directory('${root.path}${Platform.pathSeparator}Audio');
    await audio.create();
    await File(
      '${audio.path}${Platform.pathSeparator}Track.mp3',
    ).writeAsString('not a real track');

    source = LocalMediaSource(
      root: root,
      sourceId: 'local-test',
      name: 'Test library',
      subtitleTextCache: LocalSubtitleTextCache(
        cacheDirectory: () async => cacheRoot,
      ),
    );
  });

  tearDown(() async {
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
    if (await cacheRoot.exists()) {
      await cacheRoot.delete(recursive: true);
    }
  });

  test('browses folders, playable files, and recursive search', () async {
    final rootPage = await source.browse(const MediaBrowseRequest());

    expect(rootPage.total, 3);
    expect(rootPage.items.map((item) => item.title).toList(), [
      'Audio',
      'Season',
      'Movie',
    ]);
    expect(rootPage.items.first.isContainer, isTrue);

    final season = rootPage.items.singleWhere((item) => item.title == 'Season');
    final catalog = MediaSourceCatalog([source]);
    expect(catalog.sourceFor(season.ref), same(source));
    final seasonPage = await source.browse(
      MediaBrowseRequest(parent: season.ref),
    );
    expect(seasonPage.items.map((item) => item.ref.resourceId).toList(), [
      'Season/Episode 01.mkv',
      'Season/Episode 02.mkv',
    ]);

    final searchPage = await source.browse(
      const MediaBrowseRequest(query: 'episode 02'),
    );
    expect(searchPage.total, 1);
    expect(
      searchPage.items.single.ref,
      const MediaResourceRef(
        sourceId: 'local-test',
        resourceId: 'Season/Episode 02.mkv',
      ),
    );
  });

  test('paginates local browse results without duplicates', () async {
    for (var index = 0; index < 62; index++) {
      await File(
        '${root.path}${Platform.pathSeparator}Paged ${index.toString().padLeft(2, '0')}.mp4',
      ).writeAsString('not a real movie');
    }

    final first = await source.browse(const MediaBrowseRequest(limit: 60));
    final second = await source.browse(
      const MediaBrowseRequest(offset: 60, limit: 60),
    );

    expect(first.items, hasLength(60));
    expect(second.items, hasLength(5));
    expect(first.total, 65);
    expect(second.total, 65);
    expect({
      ...first.items.map((item) => item.ref),
      ...second.items.map((item) => item.ref),
    }, hasLength(65));
  });

  test('resolves a direct file playback target with sibling queue', () async {
    const episode = MediaResourceRef(
      sourceId: 'local-test',
      resourceId: 'Season/Episode 02.mkv',
    );

    final detail = await source.detail(episode);
    final image = await source.imageFor(episode, kind: MediaImageKind.primary);
    final queue = await source.queueFor(episode);

    expect(detail.resource.kind, MediaResourceKind.video);
    expect(image?.uri.pathSegments.last, 'Episode 02.poster.jpg');
    expect(queue.currentIndex, 1);
    expect(queue.items.map((item) => item.title).toList(), [
      'Episode 01',
      'Episode 02',
    ]);

    await source.recordPlayback(
      episode,
      MediaPlaybackProgress(
        position: const Duration(minutes: 12),
        duration: const Duration(minutes: 25),
        updatedAt: DateTime.utc(2026, 8, 2),
      ),
    );
    final playback = await source.resolvePlayback(episode);

    expect(playback.method, MediaPlaybackMethod.direct);
    expect(playback.uri.scheme, 'file');
    expect(playback.uri.queryParameters, isEmpty);
    expect(playback.headers, isEmpty);
    expect(playback.resumePosition, const Duration(minutes: 12));
  });

  test(
    'adds only matching sibling sidecar subtitles to the playback plan',
    () async {
      final playback = await source.resolvePlayback(
        const MediaResourceRef(sourceId: 'local-test', resourceId: 'Movie.mp4'),
      );

      expect(playback.externalSubtitles, hasLength(2));
      expect(playback.externalSubtitles.map((subtitle) => subtitle.codec), [
        'ass',
        'srt',
      ]);
      expect(playback.externalSubtitles.map((subtitle) => subtitle.label), [
        'forced',
        'zh-CN',
      ]);
      expect(
        playback.externalSubtitles.every(
          (subtitle) => subtitle.uri.scheme == 'file',
        ),
        isTrue,
      );
    },
  );

  test('applies the last local sidecar selection by stable label', () async {
    const movie = MediaResourceRef(
      sourceId: 'local-test',
      resourceId: 'Movie.mp4',
    );
    await (source as MediaSubtitlePreferenceSource).rememberExternalSubtitle(
      movie,
      label: 'zh-CN',
    );

    final selected = await source.resolvePlayback(movie);
    expect(
      selected.externalSubtitles
          .singleWhere((subtitle) => subtitle.label == 'zh-CN')
          .selectedByDefault,
      isTrue,
    );

    await (source as MediaSubtitlePreferenceSource).rememberExternalSubtitle(
      movie,
      label: null,
    );
    final disabled = await source.resolvePlayback(movie);
    expect(
      disabled.externalSubtitles.any((subtitle) => subtitle.selectedByDefault),
      isFalse,
    );
  });

  test(
    'resolves sidecar and folder artwork without exposing other files',
    () async {
      const movie = MediaResourceRef(
        sourceId: 'local-test',
        resourceId: 'Movie.mp4',
      );
      const episode = MediaResourceRef(
        sourceId: 'local-test',
        resourceId: 'Season/Episode 01.mkv',
      );

      final poster = await source.imageFor(movie, kind: MediaImageKind.primary);
      final backdrop = await source.imageFor(
        movie,
        kind: MediaImageKind.backdrop,
      );
      final folderBackdrop = await source.imageFor(
        episode,
        kind: MediaImageKind.backdrop,
      );

      expect(poster?.uri.path, endsWith('Movie.poster.jpg'));
      expect(backdrop?.uri.path, endsWith('Movie.backdrop.png'));
      expect(folderBackdrop?.uri.path, endsWith('backdrop.webp'));
      expect(poster?.headers, isEmpty);
    },
  );

  test('keeps favorites and history inside the local source', () async {
    const firstEpisode = MediaResourceRef(
      sourceId: 'local-test',
      resourceId: 'Season/Episode 01.mkv',
    );
    const secondEpisode = MediaResourceRef(
      sourceId: 'local-test',
      resourceId: 'Season/Episode 02.mkv',
    );

    await source.setFavorite(firstEpisode, isFavorite: true);
    await source.recordPlayback(
      firstEpisode,
      MediaPlaybackProgress(
        position: const Duration(minutes: 5),
        duration: const Duration(minutes: 25),
        updatedAt: DateTime.utc(2026, 8, 1),
      ),
    );
    await source.recordPlayback(
      secondEpisode,
      MediaPlaybackProgress(
        position: const Duration(minutes: 25),
        duration: const Duration(minutes: 25),
        updatedAt: DateTime.utc(2026, 8, 2),
      ),
    );

    final favorites = await source.browse(
      const MediaBrowseRequest(scope: MediaBrowseScope.favorites),
    );
    final history = await source.browse(
      const MediaBrowseRequest(scope: MediaBrowseScope.history),
    );
    final continueWatching = await source.browse(
      const MediaBrowseRequest(scope: MediaBrowseScope.continueWatching),
    );

    expect(favorites.items.single.ref, firstEpisode);
    expect(history.items.map((item) => item.ref).toList(), [
      secondEpisode,
      firstEpisode,
    ]);
    expect(continueWatching.items.single.ref, firstEpisode);
    expect(
      (await source.detail(secondEpisode)).resource.userState.isPlayed,
      isTrue,
    );
    expect(
      (await source.detail(secondEpisode)).resource.userState.resumePosition,
      Duration.zero,
    );
  });

  test('rejects references owned by another source', () async {
    await expectLater(
      source.detail(
        const MediaResourceRef(
          sourceId: 'another-source',
          resourceId: 'Movie.mp4',
        ),
      ),
      throwsA(isA<MediaSourceException>()),
    );
  });
}
