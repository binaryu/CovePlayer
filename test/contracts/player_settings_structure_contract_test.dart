import 'package:flutter_test/flutter_test.dart';

import 'player_library_source.dart';

void main() {
  final source = readDartLibrary('lib/features/home/home_page.dart');

  test('phone settings enter the focused player directory', () {
    expect(source, contains('void _openPlayerDirectory(BuildContext context)'));
    expect(source, contains('children: _playerDirectorySections(context)'));
    expect(source, contains("title: context.l10n.text('播放器')"));
    expect(source, contains('List<Widget> _playerDirectorySections'));
    expect(source, contains("title: context.l10n.text('播放器内核')"));

    final directory = source.substring(
      source.indexOf('void _openPlayerDirectory'),
      source.indexOf('List<Widget> _playerDirectorySections'),
    );
    expect(
      directory,
      contains('builder: (directoryContext) => AnimatedBuilder('),
    );
    expect(directory, contains('animation: preferences'));
  });

  test('player engine is a direct player option, not playback behavior', () {
    final playerDirectory = source.substring(
      source.indexOf('List<Widget> _playerDirectorySections'),
      source.indexOf('Widget _playerDirectoryTile'),
    );
    final playback = source.substring(
      source.indexOf('List<Widget> _playbackBehaviorTiles'),
      source.indexOf('List<Widget> _pictureTiles'),
    );

    expect(playerDirectory, contains("title: context.l10n.text('播放器内核')"));
    expect(playback, isNot(contains("title: context.l10n.text('播放器内核')")));
  });

  test('wide settings keep every player subpage in the master list', () {
    for (final destination in [
      'playback',
      'picture',
      'interaction',
      'tracks',
      'streaming',
      'mpv',
      'exoPlayer',
      'experiments',
    ]) {
      expect(
        source,
        contains('_SettingsDestination.$destination'),
        reason: 'Missing player settings destination: $destination',
      );
    }
    expect(
      source,
      contains('for (final destination in _wideSettingsDestinations)'),
    );
  });

  test('experiments wire real preferences and platform playback settings', () {
    final experiments = source.substring(
      source.indexOf('List<Widget> _experimentTiles('),
      source.indexOf('class _ImageCacheTile'),
    );
    expect(experiments, contains('value: preferences.ignoreInvalidCertificates'));
    expect(experiments, contains('onChanged: preferences.setIgnoreInvalidCertificates'));
    expect(experiments, contains('androidPlaybackPlatformSettings(context, preferences)'));
  });
}
