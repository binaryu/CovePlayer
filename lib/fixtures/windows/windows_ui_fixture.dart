import '../../features/library/media_item.dart';
import '../../core/domain/server.dart';

/// Stable, non-network data for Windows layout and interaction checks.
///
/// The `.invalid` hosts are intentionally unroutable and all sessions use an
/// empty token so this fixture cannot contact or identify a real server.
const windowsUiFixtureServers = <Server>[
  Server(
    id: 'fixture-main',
    kind: ServerKind.emby,
    url: 'https://main.fixture.invalid',
    token: '',
    userId: 'fixture-user-main',
    userName: 'Fixture User',
    deviceId: 'fixture-device-main',
    serverName: '示例主媒体库',
  ),
  Server(
    id: 'fixture-archive',
    kind: ServerKind.jellyfin,
    url: 'https://archive.fixture.invalid',
    token: '',
    userId: 'fixture-user-archive',
    userName: 'Fixture User',
    deviceId: 'fixture-device-archive',
    serverName: '示例长名称媒体库',
  ),
];

const windowsUiFixtureMedia = <MediaItem>[
  MediaItem(
    id: 'fixture-movie',
    name: '示例电影',
    type: 'Movie',
    isFolder: false,
    year: 2024,
    overview: '用于布局测试的脱敏简介。',
    primaryImageTag: 'fixture-image',
  ),
  MediaItem(
    id: 'fixture-long-title',
    name: '这是一个用于验证 Windows 桌面长标题省略和首屏布局稳定性的示例媒体名称',
    type: 'Episode',
    isFolder: false,
    seriesName: '示例剧集',
    seriesId: 'fixture-series',
    seasonId: 'fixture-season',
    parentIndexNumber: 2,
    indexNumber: 8,
    runtimeTicks: 27000000000,
    resumeTicks: 5400000000,
    primaryImageTag: 'fixture-image-long-title',
  ),
];

enum WindowsUiFixtureState {
  online,
  offline,
  loading,
  emptyFavorites,
  slowLoading,
  imageFailure,
}

const windowsUiFixtureStates = <WindowsUiFixtureState>[
  WindowsUiFixtureState.online,
  WindowsUiFixtureState.offline,
  WindowsUiFixtureState.loading,
  WindowsUiFixtureState.emptyFavorites,
  WindowsUiFixtureState.slowLoading,
  WindowsUiFixtureState.imageFailure,
];

class WindowsUiFixtureViewport {
  const WindowsUiFixtureViewport(this.label, this.width, this.height);

  final String label;
  final int width;
  final int height;
}

const windowsUiFixtureViewports = <WindowsUiFixtureViewport>[
  WindowsUiFixtureViewport('small', 960, 600),
  WindowsUiFixtureViewport('reference', 1090, 617),
  WindowsUiFixtureViewport('desktop', 1280, 720),
  WindowsUiFixtureViewport('wide', 1600, 900),
  WindowsUiFixtureViewport('maximized', 1920, 1080),
];

const windowsUiFixtureScaleFactors = <double>[1, 1.25, 1.5];
