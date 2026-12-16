import 'package:flutter_test/flutter_test.dart';

import 'player_library_source.dart';

void main() {
  final source = readDartLibrary('lib/features/library/media_detail_page.dart');

  test(
    'series navigation keeps the overview, season, and episode hierarchy',
    () {
      final detailBody = _classBody(source, '_DetailBody');
      final seasons = _classBody(source, '_SeasonsSectionState');
      final episodes = _classBody(source, '_SeasonEpisodeList');
      final episodeGrid = _classBody(source, '_SeasonEpisodeGrid');

      final overviewBranch = detailBody.indexOf('if (hasOverview)');
      final mediaContentBranch = detailBody.indexOf(
        'if (mediaContent != null || hierarchyState != null)',
      );
      final peopleBranch = detailBody.indexOf('if (hasPeople)');
      final similarBranch = detailBody.indexOf('if (similarItems != null');
      expect(overviewBranch, isNonNegative);
      expect(mediaContentBranch, greaterThan(overviewBranch));
      expect(peopleBranch, greaterThan(mediaContentBranch));
      expect(similarBranch, greaterThan(peopleBranch));
      expect(detailBody, contains('detail.isPlayable &&'));
      expect(seasons, contains('widget.onOpen!(season)'));
      expect(seasons, contains('episode.seasonId == season.id'));
      expect(
        episodeGrid,
        contains('onOpen(episodes[index])'),
      );
      expect(episodes, contains('onPlay!(episode)'));
      expect(episodes, contains('onOpen(episode, playbackQueue: episodes)'));
      expect(detailBody, contains('detail.isBoxSet && detail.children.isNotEmpty'));
      expect(detailBody, contains('detail.isSeason && detail.children.isNotEmpty'));
    },
  );

  test(
    'season episode browsing omits repeated credits and supports list/grid',
    () {
      final detailBody = _classBody(source, '_DetailBody');
      final episodes = _classBody(source, '_SeasonEpisodeList');
      final detailContent = _classBody(source, '_DetailContentState');
      final episodeGrid = _classBody(source, '_SeasonEpisodeGrid');
      final gridTile = _classBody(source, '_SeasonEpisodeGridTile');
      final heroAction = _classBody(source, '_HeroActionButton');

      expect(detailBody, contains('!detail.isSeason'));
      expect(episodes, isNot(contains("'{count} 集'")));
      expect(episodes, isNot(contains('widget.title')));
      expect(detailContent, contains('season-episode-layout-toggle'));
      expect(detailContent, contains('FloatingActionButton('));
      expect(detailContent, contains('PositionedDirectional('));
      expect(episodes, contains('_SeasonEpisodeGrid(episodes: episodes, onOpen: _openEpisode)'));
      expect(episodeGrid, contains('onOpen(episodes[index])'));
      expect(gridTile, contains('Semantics('));
      expect(heroAction, isNot(contains('backgroundColor')));
    },
  );

  test(
    'episode detail exposes queue context without duplicate playback metadata',
    () {
      expect(source, contains("'episode-context-strip-"));
      expect(source, contains("'episode-previous'"));
      expect(source, contains("'episode-next'"));
      expect(
        source,
        isNot(contains(String.fromCharCodes([0x6765, 0x81ea, 0x7b2c]))),
      );
      expect(source, isNot(contains('_EpisodeMediaSummary')));
      expect(source, contains('audioTracks'));
      expect(source, contains('subtitleTracks'));
      expect(source, contains('playback-source-choice'));
      expect(source, contains('playback-audio-choice'));
      expect(source, contains('playback-subtitle-choice'));
      expect(
        source,
        contains('_playbackQueueFor(detail, detail)'),
      );
    },
  );

  test('detail uses server logo art and anchored playback selection menus', () {
    final hero = _classBody(source, '_DetailHeroState');
    final configuration = _classBody(
      source,
      '_PlaybackDropdownConfigurationCardState',
    );
    final dropdown = _classBody(source, '_PlaybackDropdownMenu');
    final dropdownRow = _classBody(source, '_PlaybackDropdownRow');
    final detailSurface = _classBody(source, '_DetailSurface');
    final windowsControls = _classBody(
      source,
      '_WindowsDetailPlaybackControls',
    );
    final windowsMetadata = _classBody(source, '_WindowsDetailMetadata');

    expect(hero, contains('logoDetail.logoImageTag?.trim().isNotEmpty == true'));
    expect(hero, contains('MediaImageRequest.logo('));
    expect(hero, contains('detail.imageBaseUrl'));
    expect(dropdown, contains('CoveMenuButton('));
    expect(
      configuration,
      contains("ValueKey('playback-source-choice-\${option.id}')"),
    );
    expect(configuration, contains('source.selectableAudioTracks'));
    expect(configuration, contains('source.selectableSubtitleTracks'));
    expect(configuration, contains('for (final option in audioTracks)'));
    expect(
      configuration,
      contains('for (final option in subtitleTracks)'),
    );
    expect(dropdown, isNot(contains('showCoveChoiceDialog')));
    expect(dropdownRow, contains('CoveInterfaceStyle.fluent'));
    expect(dropdownRow, contains('CoveButton('));
    expect(detailSurface, contains('CoveCard('));
    expect(windowsControls, contains('fluent.SplitButton('));
    expect(
      windowsControls,
      contains("ValueKey('playback-source-choice-\${option.id}')"),
    );
    expect(windowsControls, contains("'playback-audio-choice'"));
    expect(windowsControls, contains("'playback-subtitle-choice'"));
    expect(windowsMetadata, contains('detail.officialRating'));
    expect(windowsMetadata, contains('detail.genres'));
    expect(source, contains("'windows-detail-title'"));
  });
}

String _classBody(String source, String name) {
  final declaration = RegExp('class\\s+${RegExp.escape(name)}\\b');
  final match = declaration.firstMatch(source);
  if (match == null) {
    throw StateError('Could not find class $name.');
  }
  final start = source.indexOf('{', match.end);
  var depth = 0;
  for (var index = start; index < source.length; index++) {
    switch (source[index]) {
      case '{':
        depth++;
      case '}':
        depth--;
        if (depth == 0) return source.substring(start, index + 1);
    }
  }
  throw StateError('Could not find the closing brace for $name.');
}
