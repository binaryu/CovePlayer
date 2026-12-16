part of 'home_page.dart';

extension _SettingsTabPlayerDirectory on _SettingsTabState {
  List<Widget> _playerDirectorySections(BuildContext context) => [
    CoveSettingsSection(
      children: [
        _playerEngineTile(context),
        ..._playbackBehaviorTiles(context),
        _playerDirectoryTile(
          context,
          destination: _SettingsDestination.picture,
          icon: Icons.aspect_ratio_outlined,
          title: '画面与方向',
        ),
        _playerDirectoryTile(
          context,
          destination: _SettingsDestination.tracks,
          icon: Icons.subtitles_outlined,
          title: '音频与字幕',
        ),
        _playerDirectoryTile(
          context,
          destination: _SettingsDestination.streaming,
          icon: Icons.network_check_outlined,
          title: '网络与缓冲',
        ),
        _playerDirectoryTile(
          context,
          destination: _SettingsDestination.mpv,
          icon: Icons.movie_filter_outlined,
          title: 'MPV 播放器设置',
        ),
        if (!isWindowsDesktop)
          _playerDirectoryTile(
            context,
            destination: _SettingsDestination.exoPlayer,
            icon: Icons.smart_display_outlined,
            title: 'ExoPlayer 播放器设置',
          ),
      ],
    ),
  ];

  Widget _playerEngineTile(BuildContext context) {
    return CoveSettingsChoiceTile<PlayerEnginePreference>(
      icon: Icons.play_circle_outline,
      title: context.l10n.text('播放器内核'),
      value: preferences.playerEngine,
      choices: [
        CoveSettingsChoice(
          value: PlayerEnginePreference.automatic,
          label: context.l10n.text('自动（推荐）'),
        ),
        if (!isWindowsDesktop)
          const CoveSettingsChoice(
            value: PlayerEnginePreference.exoPlayer,
            label: 'ExoPlayer',
          ),
        CoveSettingsChoice(
          value: PlayerEnginePreference.mpv,
          label: context.l10n.text('MPV（实验性）'),
        ),
        if (!kIsWeb)
          const CoveSettingsChoice(
            value: PlayerEnginePreference.mdk,
            label: 'MDK',
          ),
      ],
      onSelected: preferences.setPlayerEngine,
    );
  }

  Widget _playerDirectoryTile(
    BuildContext context, {
    required _SettingsDestination destination,
    required IconData icon,
    required String title,
  }) {
    final tile = CoveSettingsTile(
      icon: icon,
      title: context.l10n.text(title),
      onTap: () => _openDestination(context, destination),
    );
    if (!isWindowsDesktop) return tile;
    return _wrapWindowsHighlightTarget(context, destination, tile);
  }
}
