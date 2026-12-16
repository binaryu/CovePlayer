import 'dart:convert';
import 'dart:io';

import 'package:cove_player/app/display_layout.dart';
import 'package:cove_player/app/app_version.dart';
import 'package:cove_player/app/cove_modal.dart';
import 'package:cove_player/app/theme.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/core/storage/webdav_backup_service.dart';
import 'package:cove_player/core/update/release_update_checker.dart';
import 'package:cove_player/features/home/about_page.dart';
import 'package:cove_player/features/home/media_rail.dart';
import 'package:cove_player/features/library/media_image_request.dart';
import 'package:cove_player/features/library/media_detail_page.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/player/device_profile.dart';
import 'package:cove_player/features/player/playback_target.dart';
import 'package:cove_player/player/mpv_network_policy.dart';
import 'package:cove_player/player/player_engine.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/features/servers/batch_server_import.dart';
import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  test('MPV TCP 读取超时使用更宽松的启动窗口并精确识别', () {
    expect(MpvNetworkPolicy.initialReadTimeout, const Duration(seconds: 30));
    expect(
      MpvNetworkPolicy.isInitialReadTimeout(
        'tcp: ffurl_read returned 0xffffff92',
      ),
      isTrue,
    );
    expect(
      MpvNetworkPolicy.isInitialReadTimeout('tcp: ffurl_read returned -110'),
      isTrue,
    );
    expect(
      MpvNetworkPolicy.isInitialReadTimeout('HTTP error 401 Unauthorized'),
      isFalse,
    );
  });

  test('离线播放源明确区分缓存优先和仅缓存模式', () {
    final onlineSource = PlayerSource(
      url: Uri.parse('https://example.com/video'),
    );
    final offlineSource = PlayerSource(
      url: Uri.parse('https://example.com/video'),
      offlineCacheKey: 'server:item',
      offlineOnly: true,
    );

    expect(onlineSource.offlineOnly, isFalse);
    expect(offlineSource.offlineCacheKey, 'server:item');
    expect(offlineSource.offlineOnly, isTrue);
  });

  test('Material3 亮色主题保留动态主色和定制 surface', () {
    final dynamicScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFFB3261E),
      brightness: Brightness.light,
    );

    final theme = AppTheme.light(AppVisualStyle.material3, dynamicScheme);

    expect(theme.colorScheme.primary, dynamicScheme.primary);
    expect(theme.colorScheme.surface, const Color(0xFFF7F8FC));
    expect(theme.colorScheme.brightness, Brightness.light);
  });

  test('all visual styles use a compact Material 3 floating toast theme', () {
    for (final style in AppVisualStyle.values) {
      final theme = AppTheme.light(style);
      final snackBar = theme.snackBarTheme;

      expect(snackBar.behavior, SnackBarBehavior.floating);
      expect(snackBar.backgroundColor, theme.colorScheme.inverseSurface);
      expect(snackBar.actionTextColor, theme.colorScheme.inversePrimary);
      expect(snackBar.elevation, 6);
      expect(
        snackBar.shape,
        const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(8)),
        ),
      );
    }
  });

  test('Cupertino 明暗主题使用平台蓝色并保留亮度设置', () {
    final light = AppTheme.light(AppVisualStyle.cupertino);
    final dark = AppTheme.dark(style: AppVisualStyle.cupertino);
    expect(light.brightness, Brightness.light);
    expect(dark.brightness, Brightness.dark);
    expect(light.colorScheme.primary, isNot(AppTheme.light().colorScheme.primary));
  });

  test('色彩标准会改变主题对比度', () {
    final standard = AppTheme.light();
    final updated = AppTheme.light(
      AppVisualStyle.material3,
      null,
      null,
      AppMotionPreference.standard,
      AppPageTransition.system,
      AppPaletteStyle.tonalSpot,
      AppColorSpec.spec2025,
    );
    expect(updated.colorScheme.primary, isNot(standard.colorScheme.primary));
  });

  test('无动态配色时主题使用固定种子色并启用 Material 3', () {
    final lightTheme = AppTheme.light();
    final darkTheme = AppTheme.dark(style: AppVisualStyle.cupertino);

    expect(lightTheme.useMaterial3, isTrue);
    expect(darkTheme.useMaterial3, isTrue);
    expect(lightTheme.colorScheme.brightness, Brightness.light);
    expect(darkTheme.colorScheme.brightness, Brightness.dark);
  });

  test('AMOLED 暗色主题使用纯黑基础表面并保留容器层级', () {
    final theme = AppTheme.dark(amoledDarkMode: true);

    expect(theme.scaffoldBackgroundColor, Colors.black);
    expect(theme.appBarTheme.backgroundColor, Colors.black);
    expect(theme.navigationBarTheme.backgroundColor, Colors.black);
    expect(theme.colorScheme.surface, Colors.black);
    expect(theme.colorScheme.surfaceContainerHighest, const Color(0xFF121212));
    expect(theme.cardTheme.color, const Color(0xFF0C0C0C));
    expect(theme.inputDecorationTheme.fillColor, const Color(0xFF0C0C0C));
  });

  test('AMOLED 暗色主题保留 Material 3 动态主色', () {
    final dynamicScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFFB3261E),
      brightness: Brightness.dark,
    );

    final theme = AppTheme.dark(
      style: AppVisualStyle.material3,
      dynamicScheme: dynamicScheme,
      amoledDarkMode: true,
    );

    expect(theme.colorScheme.primary, dynamicScheme.primary);
    expect(theme.colorScheme.surface, Colors.black);
  });

  test('AMOLED 偏好包含在备份数据中', () {
    final preferences = AppPreferences();

    expect(preferences.toBackupJson()['amoledDarkMode'], isFalse);
  });

  testWidgets('选择对话框展示当前项并在点选后立即提交', (tester) async {
    ThemeMode? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  selected = await showCoveChoiceDialog<ThemeMode>(
                    context,
                    title: '主题',
                    subtitle: '选择后会立即应用',
                    value: ThemeMode.system,
                    choices: const [
                      CoveChoiceOption(
                        value: ThemeMode.system,
                        label: '跟随系统',
                        description: '按设备外观自动切换',
                        icon: Icons.brightness_auto_outlined,
                      ),
                      CoveChoiceOption(
                        value: ThemeMode.dark,
                        label: '深色',
                        description: '始终使用深色界面',
                        icon: Icons.dark_mode_outlined,
                      ),
                    ],
                  );
                },
                child: const Text('打开主题'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开主题'));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('按设备外观自动切换'), findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsNothing);
    expect(
      find.byWidgetPredicate((widget) => widget is Radio<ThemeMode>),
      findsNWidgets(2),
    );

    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();

    expect(selected, ThemeMode.dark);
    expect(find.byType(Dialog), findsNothing);
  });

  test('显示偏好默认保持标准值并纳入备份', () {
    final preferences = AppPreferences();

    expect(preferences.fontScale, AppFontScale.standard);
    expect(preferences.posterSize, PosterSize.standard);
    expect(preferences.listDensity, ListDensity.standard);
    expect(preferences.imageQuality, ImageQuality.standard);
    expect(preferences.toBackupJson(), containsPair('fontScale', 'standard'));
    expect(preferences.toBackupJson(), containsPair('posterSize', 'standard'));
    expect(preferences.toBackupJson(), containsPair('listDensity', 'standard'));
    expect(
      preferences.toBackupJson(),
      containsPair('imageQuality', 'standard'),
    );
  });

  test('媒体浏览布局按海报大小和密度调整', () {
    final preferences = AppPreferences();
    final standard = MediaBrowseLayout.fromPreferences(preferences);

    expect(standard.gridColumnsFor(360), 3);
    expect(standard.gridColumnsFor(600), 4);
    expect(standard.gridColumnsFor(900), 6);
    expect(standard.posterWidth, 120);
    expect(standard.railSpacing, 12);

    final small = MediaBrowseLayout(
      posterWidth: 132 * .86,
      railHeight: 132 * .86 * 1.5 + 50,
      railSpacing: 9,
      gridMainAxisSpacing: 13.5,
      gridCrossAxisSpacing: 9,
      posterSize: PosterSize.small,
    );
    final large = MediaBrowseLayout(
      posterWidth: 132 * 1.16,
      railHeight: 132 * 1.16 * 1.5 + 50,
      railSpacing: 15,
      gridMainAxisSpacing: 22.5,
      gridCrossAxisSpacing: 15,
      posterSize: PosterSize.large,
    );

    expect(small.gridColumnsFor(360), 4);
    expect(large.gridColumnsFor(360), 2);
    expect(small.railSpacing, lessThan(standard.railSpacing));
    expect(large.railSpacing, greaterThan(standard.railSpacing));
  });

  test('字体大小映射为预期全局倍率', () {
    expect(fontScaleFactor(AppFontScale.small), .9);
    expect(fontScaleFactor(AppFontScale.standard), 1);
    expect(fontScaleFactor(AppFontScale.large), 1.15);
    expect(fontScaleFactor(AppFontScale.extraLarge), 1.3);
  });

  test('横轨为大和特大字体增加标题区域高度', () {
    expect(railTextHeightFor(AppFontScale.small), 50);
    expect(railTextHeightFor(AppFontScale.standard), 50);
    expect(railTextHeightFor(AppFontScale.large), 58);
    expect(railTextHeightFor(AppFontScale.extraLarge), 66);
  });

  const server = Server(
    id: 'server-1',
    kind: ServerKind.emby,
    url: 'https://emby.example.com',
    token: 'token',
    userId: 'user-1',
    userName: 'Alice',
    deviceId: 'device',
  );

  test('服务器鉴权同时提供 Jellyfin 标准令牌头与 Emby 兼容头', () {
    final headers = mediaServerAuthorizationHeaders(server);

    expect(
      headers['Authorization'],
      'MediaBrowser Token="token", Client="CovePlayer", '
      'Device="Android", DeviceId="device", Version="0.1.0"',
    );
    expect(headers['X-Emby-Token'], 'token');
    expect(
      headers['X-Emby-Authorization'],
      'MediaBrowser Client="CovePlayer", Device="Android", '
      'DeviceId="device", Version="0.1.0"',
    );
    expect(headers['X-Emby-Client'], 'CovePlayer');
    expect(headers['X-Emby-Device-Name'], 'Android');
    expect(headers['X-Emby-Device-Id'], 'device');
    expect(headers['X-Emby-Client-Version'], '0.1.0');
    expect(headers['X-Emby-Language'], 'zh-cn');
    expect(headers['User-Agent'], 'CovePlayer/0.1');
  });

  test('认证器发送 Emby 登录请求并解析会话', () async {
    final client = _FakeClient(
      http.Response(
        jsonEncode({
          'AccessToken': 'token-1',
          'User': {'Id': 'user-1', 'Name': 'Alice'},
        }),
        200,
      ),
    );
    final authenticator = ServerAuthenticator(client: client);

    final result = await authenticator.login(
      kind: ServerKind.emby,
      serverUrl: 'https://emby.example.com/',
      username: 'alice',
      password: 'secret',
    );

    expect(client.request.url.path, '/System/Info/Public');
    expect(
      client.requests.first.headers['Authorization'],
      contains('Client="CovePlayer"'),
    );
    expect(
      client.requests.first.headers['X-Emby-Authorization'],
      client.requests.first.headers['Authorization'],
    );
    expect(result.userName, 'Alice');
    expect(result.url, 'https://emby.example.com');
    expect(result.token, 'token-1');
  });

  test('认证器为 emya 根地址回退到 /emby 并保留该 API 前缀', () async {
    final client = _FakeClient.responses([
      http.Response('Not found', 404),
      http.Response(
        jsonEncode({
          'AccessToken': 'token-1',
          'User': {'Id': 'user-1', 'Name': 'Alice'},
        }),
        200,
      ),
      http.Response(
        jsonEncode({'ProductName': 'Emya Server', 'ServerName': 'Emya'}),
        200,
      ),
    ]);
    final authenticator = ServerAuthenticator(client: client);

    final result = await authenticator.login(
      kind: ServerKind.emby,
      serverUrl: 'https://emya.example.com',
      username: 'alice',
      password: 'secret',
    );

    expect(client.requests.map((request) => request.url.path), [
      '/Users/AuthenticateByName',
      '/emby/Users/AuthenticateByName',
      '/emby/System/Info/Public',
    ]);
    expect(result.url, 'https://emya.example.com/emby');
    expect(result.serverName, 'Emya');
  });

  test('认证器根据服务端产品自动识别 Jellyfin', () async {
    final client = _FakeClient.responses([
      http.Response(
        jsonEncode({
          'AccessToken': 'token-1',
          'User': {'Id': 'user-1', 'Name': 'Alice'},
        }),
        200,
      ),
      http.Response(
        jsonEncode({
          'ProductName': 'Jellyfin Server',
          'ServerName': 'Home media',
        }),
        200,
      ),
    ]);
    final authenticator = ServerAuthenticator(client: client);

    final result = await authenticator.login(
      kind: ServerKind.emby,
      serverUrl: 'https://media.example.com',
      username: 'alice',
      password: 'secret',
    );

    expect(result.kind, ServerKind.jellyfin);
    expect(result.serverName, 'Home media');
    expect(result.icon, 'asset:assets/images/servers/jellyfin.png');
  });

  test('刷新登录状态复用令牌并更新用户和服务器名称', () async {
    final client = _FakeClient.responses([
      http.Response(jsonEncode({'Name': 'Alice refreshed'}), 200),
      http.Response(jsonEncode({'ServerName': 'Media refreshed'}), 200),
    ]);
    final authenticator = ServerAuthenticator(client: client);

    final result = await authenticator.refresh(server.copyWith(note: '家庭库'));

    expect(client.requests[0].method, 'GET');
    expect(client.requests[0].url.path, '/Users/user-1');
    expect(client.requests[0].headers['X-Emby-Token'], 'token');
    expect(result.token, 'token');
    expect(result.userName, 'Alice refreshed');
    expect(result.serverName, 'Media refreshed');
    expect(result.displayName, 'Media refreshed');
  });

  test('缓冲预设包含在备份数据中', () {
    final preferences = AppPreferences();

    expect(
      preferences.toBackupJson(),
      containsPair('bufferPreset', 'balanced'),
    );
    expect(preferences.toBackupJson(), containsPair('seekMode', 'precise'));
    expect(
      preferences.toBackupJson(),
      containsPair('controlOverlayDurationSeconds', 4),
    );
  });

  test('播放偏好快照保留启动会话需要的默认值', () {
    final preferences = AppPreferences();
    final snapshot = preferences.playbackPreferences();

    expect(snapshot.autoPlayNext, isTrue);
    expect(snapshot.introSkipPolicy, SegmentSkipPolicy.showButton);
    expect(snapshot.outroSkipPolicy, SegmentSkipPolicy.showButton);
    expect(snapshot.defaultSpeed, 1);
    expect(snapshot.longPressSpeedEnabled, isTrue);
    expect(snapshot.longPressSpeed, 2);
    expect(snapshot.defaultResizeMode, 'fit');
    expect(snapshot.seekStepSeconds, 10);
    expect(snapshot.seekMode, SeekMode.precise);
    expect(snapshot.controlOverlayDurationSeconds, 4);
    expect(snapshot.anime4kMode, Anime4kMode.off);
    expect(snapshot.audioLanguage, TrackLanguagePreference.system);
    expect(snapshot.subtitleLanguage, TrackLanguagePreference.system);
    expect(snapshot.subtitleScale, 1);
    expect(snapshot.subtitleBottomPadding, .08);
    expect(snapshot.wifiMaxBitrateMbps, 120);
    expect(snapshot.mobileMaxBitrateMbps, 120);
    expect(snapshot.bufferPreset, BufferPreset.balanced);
    expect(
      snapshot.defaultOrientation,
      PlayerDefaultOrientation.sensorLandscape,
    );
    expect(snapshot.centerDoubleTapEnabled, isTrue);
    expect(snapshot.sideDoubleTapSeekEnabled, isTrue);
    expect(snapshot.horizontalSeekGestureEnabled, isTrue);
    expect(snapshot.brightnessGestureEnabled, isTrue);
    expect(snapshot.volumeGestureEnabled, isTrue);
  });

  test(
    'subtitle style reset writes defaults in one preference revision',
    () async {
      FlutterSecureStorage.setMockInitialValues(<String, String>{});
      final preferences = AppPreferences();
      await preferences.setSubtitleScale(1.3);
      await preferences.setSubtitleBottomPadding(.16);

      await preferences.resetSubtitleStyle();

      expect(preferences.subtitleScale, 1);
      expect(preferences.subtitleBottomPadding, .08);
      expect(preferences.toBackupJson()['subtitleScale'], 1);
      expect(preferences.toBackupJson()['subtitleBottomPadding'], .08);
    },
  );

  test('语言偏好匹配语言代码和常用中文标签', () {
    expect(
      matchesTrackLanguage(TrackLanguagePreference.chinese, label: '简体中文'),
      isTrue,
    );
    expect(
      matchesTrackLanguage(TrackLanguagePreference.english, label: 'English'),
      isTrue,
    );
    expect(
      matchesTrackLanguage(
        TrackLanguagePreference.japanese,
        label: '默认音轨',
        language: 'ja-JP',
      ),
      isTrue,
    );
    expect(
      matchesTrackLanguage(TrackLanguagePreference.english, label: 'Japanese'),
      isFalse,
    );
  });

  test('服务器列表可以编码并恢复', () {
    expect(
      Server.decodeList(Server.encodeList([server])).single.url,
      server.url,
    );
  });

  test('批量服务器导入解析预览并忽略空行和注释', () {
    final results = parseBatchServers('''
# 家庭服务器
https://emby.example.com | alice | secret | emby
https://jellyfin.example.com,bob,password,jellyfin
not enough fields
''');

    expect(results, hasLength(3));
    expect(results[0].draft?.kind, ServerKind.emby);
    expect(results[1].draft?.kind, ServerKind.jellyfin);
    expect(results[1].draft?.username, 'bob');
    expect(results[2].isValid, isFalse);
  });

  test('WebDAV 备份默认不包含登录会话', () {
    final service = WebDavBackupService();
    final backup =
        jsonDecode(
              service.buildBackup(
                preferences: AppPreferences(),
                servers: [server],
                includeLoginSessions: false,
              ),
            )
            as Map<String, dynamic>;

    expect(backup['schemaVersion'], WebDavBackupService.schemaVersion);
    expect(backup['includesLoginSessions'], isFalse);
    expect(backup.containsKey('servers'), isFalse);
    service.dispose();
  });

  test('WebDAV 备份仅在显式选择时导出登录会话', () {
    final service = WebDavBackupService();
    final backup =
        jsonDecode(
              service.buildBackup(
                preferences: AppPreferences(),
                servers: [server],
                includeLoginSessions: true,
              ),
            )
            as Map<String, dynamic>;

    expect(service.serversFromBackup(backup).single.token, 'token');
    service.dispose();
  });

  test('WebDAV 连通性检查配置目录而非尚不存在的备份文件', () async {
    final client = _FakeClient(http.Response('', 204));
    final service = WebDavBackupService(client: client);
    const configuration = WebDavConfiguration(
      url: 'https://dav.example.com/files',
      userName: 'alice',
      password: 'secret',
      remotePath: 'CovePlayer',
    );

    await service.testConnection(configuration);

    expect(client.request.method, 'OPTIONS');
    expect(client.request.url.path, '/files/CovePlayer/');
    service.dispose();
  });

  test('媒体库请求使用用户路径和认证 token', () async {
    final client = _FakeClient(
      http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'Items': [
              {'Id': 'library-1', 'Name': '电影', 'Type': 'CollectionFolder'},
            ],
          }),
        ),
        200,
      ),
    );
    final repository = MediaServerRepository(client: client);

    final libraries = await repository.libraries(server);

    expect(client.request.url.path, '/Users/user-1/Views');
    expect(client.request.headers['x-emby-token'], 'token');
    expect(libraries.single.name, '电影');
  });

  test('剧集队列保留顺序并定位续播项', () {
    const first = MediaItem(
      id: 'episode-1',
      name: '第一集',
      type: 'Episode',
      isFolder: false,
    );
    const resume = MediaItem(
      id: 'episode-2',
      name: '第二集',
      type: 'Episode',
      isFolder: false,
      resumeTicks: 1,
    );
    const third = MediaItem(
      id: 'episode-3',
      name: '第三集',
      type: 'Episode',
      isFolder: false,
    );
    const series = MediaDetail(
      id: 'series-1',
      name: '剧集',
      type: 'Series',
      isFolder: true,
      children: [first, resume, third],
    );

    expect(series.children.map((item) => item.id), [
      'episode-1',
      'episode-2',
      'episode-3',
    ]);
    expect(series.children.indexOf(series.playableItem!), 1);
  });

  test('剧集优先选择有续播进度的单集', () {
    const first = MediaItem(
      id: 'episode-1',
      name: '第一集',
      type: 'Episode',
      isFolder: false,
    );
    const resume = MediaItem(
      id: 'episode-2',
      name: '第二集',
      type: 'Episode',
      isFolder: false,
      resumeTicks: 1,
    );
    const series = MediaDetail(
      id: 'series-1',
      name: '剧集',
      type: 'Series',
      isFolder: true,
      children: [first, resume],
    );

    expect(series.playableItem?.id, 'episode-2');
  });

  test('接近片尾的播放位置从头播放', () {
    const item = MediaItem(
      id: 'episode-1',
      name: '第一集',
      type: 'Episode',
      isFolder: false,
      runtimeTicks: 1200000000,
      resumeTicks: 400000000,
    );

    expect(item.hasResume, isFalse);
  });

  test('播放目标先返回核心协商，章节和媒体段随后独立加载', () async {
    final client = _FakeClient.responses([
      http.Response(
        jsonEncode({
          'MediaSources': [
            {
              'Id': 'source-1',
              'SupportsDirectStream': true,
              'DirectStreamUrl': '/Videos/item-1/stream.mkv',
            },
          ],
        }),
        200,
      ),
      http.Response('', 206),
      http.Response('', 404),
      http.Response('[]', 200),
      http.Response('{"Items":[]}', 200),
      http.Response.bytes(
        utf8.encode(
          jsonEncode([
            {'Name': '片头结束', 'StartPositionTicks': 125000000},
          ]),
        ),
        200,
      ),
      http.Response('{}', 200),
    ]);
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    final target = await repository.playbackTarget(
      server,
      'item-1',
      runtime: PlaybackRuntime.androidMedia3,
    );

    expect(client.requests.map((request) => request.url.path), [
      '/Items/item-1/PlaybackInfo',
      '/Videos/item-1/stream.mkv',
      '/emby/Videos/item-1/stream.mkv',
    ]);
    expect(target.chapters, isEmpty);
    expect(target.mediaSegments, isEmpty);

    final metadata = await repository.playbackMetadata(server, 'item-1');
    expect(client.requests.map((request) => request.url.path), [
      '/Items/item-1/PlaybackInfo',
      '/Videos/item-1/stream.mkv',
      '/emby/Videos/item-1/stream.mkv',
      '/Items/item-1/MediaSegments',
      '/Items',
      '/Items/item-1/Chapters',
      '/Users/user-1/Items/item-1',
    ]);
    expect(metadata.chapters, hasLength(1));
    expect(metadata.chapters.single.name, '片头结束');
    expect(
      metadata.chapters.single.position,
      const Duration(seconds: 12, milliseconds: 500),
    );
  });

  test('播放协商按网络类型使用对应最大码率', () async {
    for (final scenario in [
      (isWifi: true, bitrate: 40),
      (isWifi: false, bitrate: 8),
    ]) {
      final client = _FakeClient(
        http.Response(
          jsonEncode({
            'MediaSources': [
              {
                'SupportsDirectStream': true,
                'DirectStreamUrl': '/Videos/item-1/stream.mkv',
              },
            ],
          }),
          200,
        ),
      );
      const preferences = PlaybackPreferences(
        autoPlayNext: true,
        introSkipPolicy: SegmentSkipPolicy.off,
        outroSkipPolicy: SegmentSkipPolicy.off,
        defaultSpeed: 1,
        longPressSpeedEnabled: true,
        longPressSpeed: 2,
        defaultResizeMode: 'fit',
        seekStepSeconds: 10,
        seekMode: SeekMode.precise,
        controlOverlayDurationSeconds: 4,
        anime4kMode: Anime4kMode.off,
        audioLanguage: TrackLanguagePreference.system,
        subtitleLanguage: TrackLanguagePreference.system,
        subtitleScale: 1,
        subtitleBottomPadding: .08,
        wifiMaxBitrateMbps: 40,
        mobileMaxBitrateMbps: 8,
        bufferPreset: BufferPreset.balanced,
        defaultOrientation: PlayerDefaultOrientation.landscape,
        centerDoubleTapEnabled: true,
        sideDoubleTapSeekEnabled: true,
        horizontalSeekGestureEnabled: true,
        brightnessGestureEnabled: true,
        volumeGestureEnabled: true,
      );
      final repository = MediaServerRepository(
        client: client,
        isWifiConnection: () async => scenario.isWifi,
      );

      await repository.playbackTarget(
        server,
        'item-1',
        preferences: preferences,
        runtime: PlaybackRuntime.androidMedia3,
      );

      final profile =
          jsonDecode(client.requests.first.body)['DeviceProfile']
              as Map<String, dynamic>;
      expect(profile['MaxStreamingBitrate'], scenario.bitrate * 1000000);
      expect(profile['MaxStaticBitrate'], scenario.bitrate * 1000000);
    }
  });

  test('播放协商按运行时声明设备身份并保留给流请求', () async {
    final client = _FakeClient(
      http.Response(
        jsonEncode({
          'MediaSources': [
            {
              'SupportsDirectStream': true,
              'DirectStreamUrl': '/Videos/item-1/stream.mp4',
            },
          ],
        }),
        200,
      ),
    );
    final repository = MediaServerRepository(client: client);

    final target = await repository.playbackTarget(
      server,
      'item-1',
      runtime: PlaybackRuntime.windowsMpv,
    );

    final requestAuthorization = client.requests.first.headers.entries
        .singleWhere(
          (entry) => entry.key.toLowerCase() == 'x-emby-authorization',
        )
        .value;
    expect(requestAuthorization, contains('Device="Windows MPV"'));
    expect(
      target.headers['X-Emby-Authorization'],
      contains('Device="Windows MPV"'),
    );
    expect(target.headers.containsKey('Content-Type'), isFalse);
  });

  test('章节请求失败时返回空列表', () async {
    final repository = MediaServerRepository(
      client: _FakeClient(http.Response('error', 500)),
    );

    expect(await repository.chapters(server, 'item-1'), isEmpty);
  });

  test('播放信息保留会话与续播位置', () {
    final target = const PlaybackResolver().fromPlaybackInfo(server, 'item-1', {
      'PlaySessionId': 'session-1',
      'StartPositionTicks': 125000000,
      'MediaSources': [
        {
          'Id': 'source-1',
          'SupportsDirectStream': true,
          'DirectStreamUrl': '/Videos/item-1/stream.mkv',
        },
      ],
    });

    expect(target.playSessionId, 'session-1');
    expect(target.mediaSourceId, 'source-1');
    expect(
      target.resumePosition,
      const Duration(seconds: 12, milliseconds: 500),
    );
    expect(target.headers['X-Emby-Token'], 'token');
    expect(
      target.headers['X-Emby-Authorization'],
      contains('DeviceId="device"'),
    );
  });

  test('播放协商 fixture 依次选择直放、直连和转码', () async {
    final resolver = const PlaybackResolver();
    final directPlay = resolver.fromPlaybackInfo(
      server,
      'item-direct',
      await _playbackInfoFixture('playback_info_direct_play.json'),
    );
    final directStream = resolver.fromPlaybackInfo(
      server,
      'item-stream',
      await _playbackInfoFixture('playback_info_direct_stream.json'),
    );
    final transcode = resolver.fromPlaybackInfo(
      server,
      'item-transcode',
      await _playbackInfoFixture('playback_info_transcode.json'),
    );

    expect(directPlay.playMethod, 'DirectPlay');
    expect(directPlay.source.path, '/Videos/item-direct/stream.mp4');
    expect(directPlay.source.queryParameters['api_key'], 'token');
    expect(directPlay.mediaSourceId, 'source-direct-play');
    expect(directPlay.playSessionId, 'session-direct-play');
    expect(directPlay.liveStreamId, 'live-direct-play');
    expect(directStream.playMethod, 'DirectStream');
    expect(transcode.playMethod, 'Transcode');
  });

  test('播放信息解析 DirectStreamUrl 并补全服务器地址', () {
    final target = const PlaybackResolver().fromPlaybackInfo(server, 'item-1', {
      'MediaSources': [
        {
          'SupportsDirectStream': true,
          'DirectStreamUrl': '/Videos/item-1/stream.mkv',
        },
      ],
    });

    expect(
      target.source.toString(),
      'https://emby.example.com/Videos/item-1/stream.mkv?api_key=token',
    );
  });

  test('播放地址保留服务器子路径并在缺失时回退标准流路由', () {
    const subpathServer = Server(
      id: 'server-2',
      kind: ServerKind.emby,
      url: 'https://emby.example.com/emby',
      token: 'token',
      userId: 'user-1',
      userName: 'Alice',
      deviceId: 'device',
    );
    final direct = const PlaybackResolver().fromPlaybackInfo(
      subpathServer,
      'item-1',
      {
        'MediaSources': [
          {
            'Id': 'source-1',
            'SupportsDirectStream': true,
            'DirectStreamUrl': '/Videos/item-1/stream.mkv',
          },
        ],
      },
    );
    final fallback = const PlaybackResolver().fromPlaybackInfo(
      subpathServer,
      'item-2',
      {
        'MediaSources': [
          {'Id': 'source-2', 'Container': 'mkv'},
        ],
      },
    );

    expect(
      direct.source.toString(),
      'https://emby.example.com/emby/Videos/item-1/stream.mkv?api_key=token',
    );
    expect(
      fallback.source.toString(),
      'https://emby.example.com/emby/Videos/item-2/stream.mkv?static=true&mediaSourceId=source-2&deviceId=device&api_key=token',
    );
  });

  test('章节解析保留标题和跳转时间', () {
    final chapter = MediaChapter.fromJson({
      'Name': '片头结束',
      'StartPositionTicks': 125000000,
    });

    expect(chapter.name, '片头结束');
    expect(chapter.position, const Duration(seconds: 12, milliseconds: 500));
  });

  test('媒体段解析可用于片头片尾跳过', () {
    final intro = MediaSegment.fromJson({
      'Type': 'Intro',
      'StartTicks': 100000000,
      'EndTicks': 300000000,
    });
    final outro = MediaSegment.fromJson({
      'Type': 'Outro',
      'StartPositionTicks': 900000000,
      'EndPositionTicks': 1000000000,
    });

    expect(intro.start, const Duration(seconds: 10));
    expect(intro.end, const Duration(seconds: 30));
    expect(intro.contains(const Duration(seconds: 20)), isTrue);
    expect(intro.label, '跳过片头');
    expect(outro.isSkippable, isTrue);
    expect(outro.label, '跳过片尾');
  });

  test('媒体段兼容类型大小写并忽略无效区间', () {
    final intro = MediaSegment.fromJson({
      'Type': 'intro',
      'StartTicks': 100000000,
      'EndTicks': 200000000,
    });
    final emptyOutro = MediaSegment.fromJson({
      'Type': 'outro',
      'StartTicks': 900000000,
      'EndTicks': 900000000,
    });
    final reversedOutro = MediaSegment.fromJson({
      'Type': 'Outro',
      'StartTicks': 1000000000,
      'EndTicks': 900000000,
    });

    expect(intro.type, 'Intro');
    expect(intro.isSkippable, isTrue);
    expect(emptyOutro.isValid, isFalse);
    expect(emptyOutro.isSkippable, isFalse);
    expect(reversedOutro.contains(const Duration(seconds: 95)), isFalse);
  });

  test('播放信息保留内嵌音频与字幕轨道元数据', () {
    final target = const PlaybackResolver().fromPlaybackInfo(server, 'item-1', {
      'MediaSources': [
        {
          'SupportsDirectStream': true,
          'DirectStreamUrl': '/Videos/item-1/stream.mkv',
          'MediaStreams': [
            {
              'Index': 1,
              'Type': 'Audio',
              'DisplayTitle': '日语 5.1',
              'Language': 'ja-JP',
              'Codec': 'eac3',
            },
            {
              'Index': 2,
              'Type': 'Subtitle',
              'DisplayTitle': '简体中文',
              'Language': 'zh-CN',
              'Codec': 'ass',
              'IsExternal': false,
            },
          ],
        },
      ],
    });

    expect(target.audioStreams.single.index, 1);
    expect(target.audioStreams.single.language, 'ja-JP');
    expect(target.subtitleStreams.single.label, '简体中文');
    expect(target.subtitleStreams.single.isExternal, isFalse);
  });

  test('播放信息保留外挂字幕地址', () {
    final target = const PlaybackResolver().fromPlaybackInfo(server, 'item-1', {
      'MediaSources': [
        {
          'SupportsDirectStream': true,
          'DirectStreamUrl': '/Videos/item-1/stream.mkv',
          'MediaStreams': [
            {
              'Type': 'Subtitle',
              'IsExternal': true,
              'DeliveryUrl': '/Videos/item-1/subtitles/1/stream.srt',
              'DisplayTitle': '简体中文',
              'Codec': 'srt',
            },
          ],
        },
      ],
    });

    expect(target.externalSubtitles, hasLength(1));
    expect(target.externalSubtitles.single.label, '简体中文');
    expect(
      target.externalSubtitles.single.url.toString(),
      'https://emby.example.com/Videos/item-1/subtitles/1/stream.srt?api_key=token',
    );
  });

  test('播放目标按实际流类型标记方法并回退文本字幕地址', () {
    final target = const PlaybackResolver().fromPlaybackInfo(server, 'item-1', {
      'MediaSources': [
        {
          'Id': 'source-1',
          'SupportsDirectStream': true,
          'DirectStreamUrl': '/Videos/item-1/stream.mkv',
          'TranscodingUrl': '/Videos/item-1/master.m3u8',
          'MediaStreams': [
            {
              'Index': 4,
              'Type': 'Subtitle',
              'IsExternal': true,
              'Language': 'zh',
              'Codec': 'subrip',
            },
            {
              'Index': 5,
              'Type': 'Subtitle',
              'IsExternal': true,
              'Codec': 'pgs',
            },
          ],
        },
      ],
    });

    expect(target.playMethod, 'DirectStream');
    expect(target.playSessionId, 'device-item-1');
    expect(target.externalSubtitles, hasLength(2));
    expect(
      target.externalSubtitles.map((subtitle) => subtitle.url.toString()),
      containsAll([
        'https://emby.example.com/Videos/item-1/source-1/Subtitles/4/0/Stream.srt?api_key=token',
        'https://emby.example.com/Videos/item-1/source-1/Subtitles/5/0/Stream.sup?api_key=token',
      ]),
    );
  });

  test('播放协商声明 Media3 能力且进度上报带兼容字段', () async {
    final client = _FakeClient(
      http.Response(
        jsonEncode({
          'MediaSources': [
            {
              'SupportsDirectStream': true,
              'DirectStreamUrl': '/Videos/item-1/stream.mkv',
            },
          ],
        }),
        200,
      ),
    );
    final repository = MediaServerRepository(client: client);
    await repository.playbackTarget(
      server,
      'item-1',
      runtime: PlaybackRuntime.androidMedia3,
    );
    final profile =
        jsonDecode(client.requests.first.body)['DeviceProfile']
            as Map<String, dynamic>;
    expect(profile['Id'], 'cove-player.android-media3.v1');
    expect(
      profile['DirectPlayProfiles'],
      contains(containsPair('VideoCodec', 'h264')),
    );
    expect(
      profile['TranscodingProfiles'],
      contains(containsPair('Protocol', 'hls')),
    );
    expect(
      profile['SubtitleProfiles'],
      contains(containsPair('Format', 'srt')),
    );

    final target = PlaybackTarget(
      itemId: 'item-1',
      mediaSourceId: 'source-1',
      playSessionId: 'session-1',
      playMethod: 'DirectStream',
      source: Uri.parse('https://emby.example.com/video'),
      liveStreamId: 'live-1',
      externalSubtitles: [],
      resumePosition: Duration.zero,
    );
    await repository.reportStart(server, target, const Duration(seconds: 1));
    var body = jsonDecode(client.request.body) as Map<String, dynamic>;
    expect(body['CanSeek'], isTrue);
    expect(body['LiveStreamId'], 'live-1');
    await repository.reportProgress(
      server,
      target,
      const Duration(seconds: 2),
      isPaused: false,
      audioStreamIndex: 1,
      subtitleStreamIndex: 2,
    );
    body = jsonDecode(client.request.body) as Map<String, dynamic>;
    expect(body['EventName'], 'timeupdate');
    expect(body['AudioStreamIndex'], 1);
    expect(body['SubtitleStreamIndex'], 2);
  });

  test('图片请求使用无令牌的稳定缓存身份和认证请求头', () {
    const item = MediaItem(
      id: 'item-1',
      name: '电影',
      type: 'Movie',
      isFolder: false,
      primaryImageTag: 'image-tag',
    );
    const updatedTokenServer = Server(
      id: 'server-1',
      kind: ServerKind.emby,
      url: 'https://emby.example.com',
      token: 'updated-token',
      userId: 'user-1',
      userName: '用户',
      deviceId: 'device-1',
    );

    final standard = MediaImageRequest.primary(
      server,
      item,
      role: MediaImageRole.poster,
      quality: ImageQuality.standard,
    );
    final refreshedToken = MediaImageRequest.primary(
      updatedTokenServer,
      item,
      role: MediaImageRole.poster,
      quality: ImageQuality.standard,
    );
    final highQuality = MediaImageRequest.primary(
      server,
      item,
      role: MediaImageRole.poster,
      quality: ImageQuality.high,
    );

    expect(standard.uri.queryParameters['maxHeight'], '480');
    expect(standard.uri.queryParameters.containsKey('api_key'), isFalse);
    expect(standard.headers, {
      'Authorization':
          'MediaBrowser Token="token", Client="CovePlayer", '
          'Device="Android", DeviceId="device", Version="0.1.0"',
      'X-Emby-Token': 'token',
      'X-Emby-Authorization':
          'MediaBrowser Client="CovePlayer", Device="Android", '
          'DeviceId="device", Version="0.1.0"',
      'X-Emby-Client': 'CovePlayer',
      'X-Emby-Device-Name': 'Android',
      'X-Emby-Device-Id': 'device',
      'X-Emby-Client-Version': '0.1.0',
      'X-Emby-Language': 'zh-cn',
      'User-Agent': 'CovePlayer/0.1',
    });
    expect(standard.cacheKey, contains('server:server-1'));
    expect(standard.cacheKey, contains('item:item-1'));
    expect(standard.cacheKey, contains('type:Primary'));
    expect(standard.cacheKey, contains('tag:image-tag'));
    expect(standard.cacheKey, isNot(contains('token')));
    expect(refreshedToken.cacheKey, standard.cacheKey);
    expect(highQuality.cacheKey, isNot(standard.cacheKey));
  });

  test('详情背景图使用 Backdrop 路由和独立缓存身份', () {
    const item = MediaItem(
      id: 'item-1',
      name: '电影',
      type: 'Movie',
      isFolder: false,
      backdropImageTag: 'backdrop-tag',
    );

    final request = MediaImageRequest.backdrop(
      server,
      item,
      role: MediaImageRole.detailHero,
      quality: ImageQuality.standard,
    );

    expect(request.uri.path, '/Items/item-1/Images/Backdrop/0');
    expect(request.uri.queryParameters['tag'], 'backdrop-tag');
    expect(request.cacheKey, contains('type:Backdrop'));
    expect(request.cacheKey, contains('tag:backdrop-tag'));
  });

  test('详情标题图使用服务器 Logo 标签和独立缓存身份', () {
    const item = MediaItem(
      id: 'item-1',
      name: '电影',
      type: 'Movie',
      isFolder: false,
      logoImageTag: 'logo-tag',
    );

    final request = MediaImageRequest.logo(
      server,
      item,
      quality: ImageQuality.standard,
    );

    expect(request.uri.path, '/Items/item-1/Images/Logo');
    expect(request.uri.queryParameters['tag'], 'logo-tag');
    expect(request.cacheKey, contains('type:Logo'));
    expect(request.cacheKey, contains('tag:logo-tag'));
  });

  test('媒体数据解析背景图和季集编号', () {
    final item = MediaItem.fromJson({
      'Id': 'episode-1',
      'Name': '第一集',
      'Type': 'Episode',
      'IsFolder': false,
      'ParentIndexNumber': 2,
      'IndexNumber': 3,
      'BackdropImageTags': ['backdrop-tag'],
      'ImageTags': {'Logo': 'logo-tag'},
    });

    expect(item.parentIndexNumber, 2);
    expect(item.indexNumber, 3);
    expect(item.backdropImageTag, 'backdrop-tag');
    expect(item.logoImageTag, 'logo-tag');
  });

  test('媒体数据保留最近播放时间供跨服务器续播排序', () {
    final item = MediaItem.fromJson({
      'Id': 'item-1',
      'Name': '电影',
      'Type': 'Movie',
      'IsFolder': false,
      'UserData': {'LastPlayedDate': '2026-08-01T10:30:00.000Z'},
    });

    expect(item.lastPlayedAt, DateTime.utc(2026, 8, 1, 10, 30));
    expect(
      MediaItem.fromSnapshotJson(item.toSnapshotJson()).lastPlayedAt,
      DateTime.utc(2026, 8, 1, 10, 30),
    );
  });

  test('音乐媒体解析专辑信息并将专辑视为可播放队列', () {
    final track = MediaItem.fromJson({
      'Id': 'track-1',
      'Name': '第一首',
      'Type': 'Audio',
      'IsFolder': false,
      'Album': '专辑',
      'AlbumArtist': '艺术家',
    });
    final album = MediaDetail(
      id: 'album-1',
      name: '专辑',
      type: 'MusicAlbum',
      isFolder: true,
      children: [track],
    );

    expect(track.isAudio, isTrue);
    expect(track.albumArtist, '艺术家');
    expect(album.playableItem?.id, 'track-1');
  });

  test('标准图片质量保持现有角色尺寸基线', () {
    expect(imageHeightFor(MediaImageRole.poster, ImageQuality.standard), 480);
    expect(imageHeightFor(MediaImageRole.episode, ImageQuality.standard), 240);
    expect(
      imageHeightFor(MediaImageRole.detailHero, ImageQuality.standard),
      900,
    );
    expect(
      imageHeightFor(MediaImageRole.featuredHero, ImageQuality.standard),
      1080,
    );
    expect(imageHeightFor(MediaImageRole.logo, ImageQuality.standard), 320);
  });

  testWidgets('媒体横轨仅在宽屏提供分页按钮', (tester) async {
    const item = MediaItem(
      id: 'item-1',
      name: '电影',
      type: 'Movie',
      isFolder: false,
    );

    Future<void> pumpRail(double width) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        MaterialApp(
          home: AppDisplayLayoutScope(
            media: MediaBrowseLayout.fromPreferences(AppPreferences()),
            imageQuality: ImageQuality.standard,
            child: Scaffold(
              body: MediaRail(
                title: '最近添加',
                server: server,
                items: const [item],
                onOpen: (_) {},
              ),
            ),
          ),
        ),
      );
    }

    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpRail(1200);
    expect(find.byTooltip('向左翻页'), findsOneWidget);
    expect(find.byTooltip('向右翻页'), findsOneWidget);

    await pumpRail(600);
    expect(find.byTooltip('向左翻页'), findsNothing);
    expect(find.byTooltip('向右翻页'), findsNothing);
  });

  testWidgets('详情页 Hero 承载辅助操作，正文只保留主播放入口', (tester) async {
    const downloadChannel = MethodChannel('cove_player/offline_downloads');
    const downloadEvents = MethodChannel('cove_player/offline_download_events');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(downloadChannel, (call) async {
      if (call.method == 'status') {
        return {
          'id': 'server-1:movie-1',
          'title': '电影',
          'state': 'none',
          'bytesDownloaded': 0,
          'contentLength': 0,
        };
      }
      return null;
    });
    messenger.setMockMethodCallHandler(downloadEvents, (_) async => null);
    addTearDown(
      () => messenger.setMockMethodCallHandler(downloadChannel, null),
    );
    addTearDown(() => messenger.setMockMethodCallHandler(downloadEvents, null));

    final client = _FakeClient(
      http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'Items': [
              {
                'Id': 'movie-1',
                'Name': '示例影片',
                'Type': 'Movie',
                'IsFolder': false,
                'UserData': {'IsFavorite': false, 'PlaybackPositionTicks': 0},
              },
            ],
          }),
        ),
        200,
      ),
    );
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: AppDisplayLayoutScope(
          media: MediaBrowseLayout.fromPreferences(AppPreferences()),
          imageQuality: ImageQuality.standard,
          child: MediaDetailPage(
            server: server,
            item: const MediaItem(
              id: 'movie-1',
              name: '示例影片',
              type: 'Movie',
              isFolder: false,
            ),
            preferences: AppPreferences(),
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final playButton = find.widgetWithText(FilledButton, '开始播放');
    expect(playButton, findsOneWidget);
    expect(
      find.ancestor(of: playButton, matching: find.byType(SliverAppBar)),
      findsNothing,
    );
    final actions = find.byKey(const ValueKey('media-detail-actions'));
    final markPlayedAction = find.byKey(
      const ValueKey('hero-mark-played-action'),
    );
    final favoriteAction = find.byKey(const ValueKey('hero-favorite-action'));
    final moreActions = find.byKey(const ValueKey('hero-more-actions'));
    expect(actions, findsOneWidget);
    expect(markPlayedAction, findsOneWidget);
    expect(favoriteAction, findsOneWidget);
    expect(moreActions, findsOneWidget);
    expect(
      find.ancestor(of: markPlayedAction, matching: find.byType(SliverAppBar)),
      findsOneWidget,
    );
    expect(
      find.ancestor(of: favoriteAction, matching: find.byType(SliverAppBar)),
      findsOneWidget,
    );
    expect(
      find.ancestor(of: moreActions, matching: find.byType(SliverAppBar)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: actions, matching: find.byTooltip('收藏')),
      findsNothing,
    );
    expect(
      find.descendant(of: actions, matching: find.text('从头播放')),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(SliverAppBar),
        matching: find.text('示例影片'),
      ),
      findsNothing,
    );
    expect(find.byTooltip('从头播放'), findsNothing);

    await tester.tap(favoriteAction);
    await tester.pumpAndSettle();

    expect(find.byTooltip('取消收藏'), findsOneWidget);
    expect(client.requests.last.method, 'POST');
    expect(
      client.requests.last.url.path,
      '/Users/user-1/FavoriteItems/movie-1',
    );
  });

  testWidgets('详情页续播显示断点进度，正文提供播放扩展菜单', (tester) async {
    const downloadChannel = MethodChannel('cove_player/offline_downloads');
    const downloadEvents = MethodChannel('cove_player/offline_download_events');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(downloadChannel, (call) async {
      if (call.method == 'status') {
        return {
          'id': 'server-1:movie-1',
          'title': '电影',
          'state': 'none',
          'bytesDownloaded': 0,
          'contentLength': 0,
        };
      }
      return null;
    });
    messenger.setMockMethodCallHandler(downloadEvents, (_) async => null);
    addTearDown(
      () => messenger.setMockMethodCallHandler(downloadChannel, null),
    );
    addTearDown(() => messenger.setMockMethodCallHandler(downloadEvents, null));

    final repository = MediaServerRepository(
      client: _FakeClient(
        http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'Items': [
                {
                  'Id': 'movie-1',
                  'Name': '电影',
                  'Type': 'Movie',
                  'IsFolder': false,
                  'RunTimeTicks': 7200000000,
                  'UserData': {
                    'IsFavorite': false,
                    'PlaybackPositionTicks': 3600000000,
                  },
                },
              ],
            }),
          ),
          200,
        ),
      ),
    );
    addTearDown(repository.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: AppDisplayLayoutScope(
          media: MediaBrowseLayout.fromPreferences(AppPreferences()),
          imageQuality: ImageQuality.standard,
          child: MediaDetailPage(
            server: server,
            item: const MediaItem(
              id: 'movie-1',
              name: '电影',
              type: 'Movie',
              isFolder: false,
              runtimeTicks: 7200000000,
              resumeTicks: 3600000000,
            ),
            preferences: AppPreferences(),
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final resumeButton = find.widgetWithText(FilledButton, '继续播放');
    expect(resumeButton, findsOneWidget);
    expect(
      find.ancestor(of: resumeButton, matching: find.byType(SliverAppBar)),
      findsNothing,
    );
    final actions = find.byKey(const ValueKey('media-detail-actions'));
    final favoriteAction = find.byKey(const ValueKey('hero-favorite-action'));
    final moreActions = find.byKey(const ValueKey('hero-more-actions'));
    expect(
      find.ancestor(of: favoriteAction, matching: find.byType(SliverAppBar)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: actions, matching: find.byTooltip('收藏')),
      findsNothing,
    );
    expect(
      find.descendant(of: actions, matching: find.text('从头播放')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('hero-restart-action')), findsNothing);
    final progress = tester.widget<LinearProgressIndicator>(
      find.descendant(
        of: actions,
        matching: find.byType(LinearProgressIndicator),
      ),
    );
    expect(progress.value, .5);
    expect(find.text('· 6:00'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('playback-more-actions')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('playback-restart-action')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('playback-cast-action')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('playback-external-action')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('playback-more-actions')));
    await tester.pumpAndSettle();

    await tester.tap(moreActions);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('hero-restart-action')), findsNothing);
    expect(find.widgetWithText(MenuItemButton, '从头播放'), findsNothing);
    expect(
      find.descendant(of: actions, matching: find.text('从头播放')),
      findsNothing,
    );
  });

  testWidgets('关于页保留品牌标志并将更新检查合并到版本信息', (tester) async {
    final preferences = AppPreferences();
    final current = ReleaseVersion.tryParse('0.1.1')!;
    PackageInfo.setMockInitialValues(
      appName: 'CovePlayer',
      packageName: 'com.coveplayer.app',
      version: '0.1.1',
      buildNumber: '20260827',
      buildSignature: '',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: AboutPage(
          preferences: preferences,
          updateChecker: _StaticUpdateChecker(
            ReleaseUpdateCheck.upToDate(
              currentVersion: current,
              latestVersion: current,
            ),
          ),
        ),
      ),
    );

    expect(find.text('应用'), findsNothing);
    expect(find.text('开源项目'), findsNothing);
    expect(find.byKey(const ValueKey('about-brand-logo')), findsOneWidget);
    expect(find.text('CovePlayer'), findsOneWidget);
    expect(find.text('检查更新'), findsOneWidget);
    expect(find.text('每次启动时检查更新'), findsOneWidget);
    expect(find.text('Telegram 频道'), findsOneWidget);
    expect(find.text('版本信息'), findsOneWidget);
    expect(find.text(CoveAppVersion.fallback), findsWidgets);
    expect(find.text('开源致谢'), findsOneWidget);
    expect(find.text('开源许可证'), findsNothing);

    await tester.tap(find.text('每次启动时检查更新'));
    await tester.pump();
    expect(preferences.checkForUpdatesOnStartup, isTrue);

    await tester.tap(find.text('版本信息'));
    await tester.pump();
    await tester.pump();
    expect(find.text('当前已是最新稳定版本'), findsWidgets);
  });

  testWidgets('开源致谢页列出可跳转的项目仓库', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: OpenSourcePage()));

    expect(find.text('flutter_secure_storage'), findsOneWidget);
    expect(find.text('Apache-2.0'), findsWidgets);
    expect(find.text('AndroidLiquidGlass'), findsOneWidget);
    expect(find.text('Google Cast SDK'), findsOneWidget);
    expect(find.text('connectivity_plus / package_info_plus'), findsOneWidget);
    expect(find.text('Anime4K'), findsOneWidget);

    await tester.tap(find.text('查看清单'));
    await tester.pumpAndSettle();
    expect(find.text('第三方许可证与归属'), findsWidgets);
    expect(find.byType(SelectableText), findsOneWidget);
  });

  test('首页媒体轨道使用服务器排序并请求海报', () async {
    final client = _FakeClient(
      http.Response.bytes(utf8.encode(jsonEncode({'Items': []})), 200),
    );
    final repository = MediaServerRepository(client: client);

    await repository.resumeItems(server);
    expect(client.request.url.path, '/Users/user-1/Items/Resume');
    expect(
      client.request.url.queryParameters['IncludeItemTypes'],
      'Movie,Series,Episode',
    );

    await repository.latestItems(server);
    expect(client.request.url.queryParameters['SortBy'], 'DateCreated');

    await repository.recommendedItems(server);
    expect(client.request.url.queryParameters['SortBy'], 'Random');
    expect(
      client.request.url.queryParameters['Fields'],
      allOf(
        contains('BackdropImageTags'),
        contains('CommunityRating'),
        contains('CriticRating'),
        contains('OfficialRating'),
        contains('Genres'),
      ),
    );

    const item = MediaItem(
      id: 'item-1',
      name: '电影',
      type: 'Movie',
      isFolder: false,
      primaryImageTag: 'image-tag',
    );
    final image = MediaImageRequest.primary(
      server,
      item,
      role: MediaImageRole.poster,
      quality: ImageQuality.standard,
    );
    expect(
      image.uri.toString(),
      'https://emby.example.com/Items/item-1/Images/Primary?maxHeight=480&tag=image-tag',
    );
  });

  test('媒体库查询支持服务端筛选、排序与分页', () async {
    final client = _FakeClient(
      http.Response.bytes(utf8.encode(jsonEncode({'Items': []})), 200),
    );
    final repository = MediaServerRepository(client: client);

    await repository.items(
      server,
      'library-1',
      includeItemTypes: 'Movie',
      sortBy: 'DateCreated',
      descending: true,
      filters: 'IsResumable',
      startIndex: 60,
      limit: 60,
    );

    expect(
      client.request.url.queryParameters,
      containsPair('ParentId', 'library-1'),
    );
    expect(
      client.request.url.queryParameters,
      containsPair('IncludeItemTypes', 'Movie'),
    );
    expect(
      client.request.url.queryParameters,
      containsPair('SortBy', 'DateCreated'),
    );
    expect(
      client.request.url.queryParameters,
      containsPair('SortOrder', 'Descending'),
    );
    expect(
      client.request.url.queryParameters,
      containsPair('Filters', 'IsResumable'),
    );
    expect(
      client.request.url.queryParameters,
      containsPair('StartIndex', '60'),
    );
    expect(client.request.url.queryParameters, containsPair('Limit', '60'));
    repository.dispose();
  });
}

Future<Map<String, dynamic>> _playbackInfoFixture(String name) async {
  final contents = await File('test/fixtures/$name').readAsString();
  return jsonDecode(contents) as Map<String, dynamic>;
}

class _FakeClient extends http.BaseClient {
  _FakeClient(http.Response response) : _responses = [response];

  _FakeClient.responses(List<http.Response> responses) : _responses = responses;

  final List<http.Response> _responses;
  late http.Request request;
  final List<http.Request> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest baseRequest) async {
    request = baseRequest as http.Request;
    requests.add(request);
    final response =
        _responses[(requests.length - 1)
            .clamp(0, _responses.length - 1)
            .toInt()];
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: {
        ...response.headers,
        'content-type': 'application/json; charset=utf-8',
      },
    );
  }
}

class _StaticUpdateChecker implements ReleaseUpdateChecker {
  const _StaticUpdateChecker(this.result);

  final ReleaseUpdateCheck result;

  @override
  Future<ReleaseUpdateCheck> check({required String currentVersion}) async =>
      result;
}
