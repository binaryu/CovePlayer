import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:media_kit/media_kit.dart';

import 'app/cove_design_system.dart';
import 'app/cove_fluent.dart';
import 'app/cove_localizations.dart';
import 'app/theme.dart';
import 'app/windows_window_controls.dart';
import 'core/domain/media_source.dart';
import 'core/domain/danmaku_models.dart';
import 'features/player/player_page.dart';
import 'core/storage/app_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  final probePath = Platform.environment['COVE_PLAYER_FIXTURE_PROBE_PATH'];
  if (probePath != null && probePath.trim().isNotEmpty) {
    // The capture script uses this marker to reject an accidentally launched
    // production executable before it records player evidence.
    File(probePath).writeAsStringSync('CovePlayer Windows Player Fixture');
  }
  runApp(const WindowsPlayerFixtureApp());
}

/// Runs the production [PlayerPage.local] against a local, generated clip.
///
/// The target never creates a server session. Set `COVE_PLAYER_FIXTURE_MEDIA`
/// to an existing local media file; otherwise the fixture looks in the ignored
/// `artifacts/windows_ui_fixture/` directory.
class WindowsPlayerFixtureApp extends StatefulWidget {
  const WindowsPlayerFixtureApp({super.key});

  @override
  State<WindowsPlayerFixtureApp> createState() =>
      _WindowsPlayerFixtureAppState();
}

class _WindowsPlayerFixtureAppState extends State<WindowsPlayerFixtureApp> {
  late final AppPreferences _preferences;
  late final Future<LocalPlaybackSession> _session;

  @override
  void initState() {
    super.initState();
    _preferences = AppPreferences();
    _preferences.restore();
    _session = _buildSession();
  }

  Future<LocalPlaybackSession> _buildSession() async {
    final mediaPath =
        Platform.environment['COVE_PLAYER_FIXTURE_MEDIA'] ??
        'artifacts/windows_ui_fixture/windows_player_fixture.mp4';
    final subtitlePath =
        Platform.environment['COVE_PLAYER_FIXTURE_SUBTITLE'] ??
        'test/fixtures/windows_player_fixture.srt';
    final mediaFile = File(mediaPath);
    final subtitleFile = File(subtitlePath);
    if (!await mediaFile.exists()) {
      throw StateError('Missing player fixture media: ${mediaFile.path}');
    }
    final resource = MediaResource(
      ref: const MediaResourceRef(
        sourceId: 'windows-player-fixture',
        resourceId: 'fixture-clip',
      ),
      title: 'Windows 播放器交互 fixture',
      kind: MediaResourceKind.video,
      duration: const Duration(seconds: 12),
      overview: '仅用于脱敏桌面播放器验收。',
    );
    final nextResource = MediaResource(
      ref: const MediaResourceRef(
        sourceId: 'windows-player-fixture',
        resourceId: 'fixture-clip-next',
      ),
      title: 'Windows 播放器下一集 fixture',
      kind: MediaResourceKind.video,
      duration: const Duration(seconds: 12),
      overview: '仅用于脱敏桌面播放器结束状态验收。',
    );
    final source = _FixtureMediaSource(
      resources: [resource, nextResource],
      mediaUri: Uri.file(mediaFile.absolute.path),
      subtitleUri: await subtitleFile.exists()
          ? Uri.file(subtitleFile.absolute.path)
          : null,
    );
    final playback = await source.resolvePlayback(resource.ref);
    return LocalPlaybackSession(
      source: source,
      resource: resource,
      playback: playback,
      queue: await source.queueFor(resource.ref),
    );
  }

  @override
  void dispose() {
    _preferences.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'CovePlayer Windows Player Fixture',
    debugShowCheckedModeBanner: false,
    locale: const Locale('zh'),
    supportedLocales: CoveLocalizations.supportedLocales,
    localizationsDelegates: const [
      CoveLocalizations.delegate,
      fluent.FluentLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    themeMode: Platform.environment['COVE_FIXTURE_THEME'] == 'light'
        ? ThemeMode.light
        : ThemeMode.dark,
    builder: (context, child) => CoveDesignSystemScope(
      style: CoveInterfaceStyle.fluent,
      child: CoveWindowsFluentTheme(child: child!),
    ),
    home: FutureBuilder<LocalPlaybackSession>(
      future: _session,
      builder: (context, snapshot) {
        final session = snapshot.data;
        if (session != null) {
          final showDanmaku =
              Platform.environment['COVE_PLAYER_FIXTURE_DANMAKU'] == 'true';
          final player = PlayerPage.local(
            session: session,
            preferences: _preferences,
            danmakuComments: showDanmaku
                ? const [
                    DanmakuComment(
                      start: Duration(milliseconds: 300),
                      text: '脱敏 Windows 弹幕检查',
                      color: Color(0xFFFFFFFF),
                      fontSize: 22,
                    ),
                    DanmakuComment(
                      start: Duration(seconds: 2),
                      text: '桌面播放器保持控制层可用',
                      color: Color(0xFF9FC5FF),
                      fontSize: 20,
                    ),
                    DanmakuComment(
                      start: Duration(seconds: 4),
                      text: 'CovePlayer fixture',
                      color: Color(0xFFFFD166),
                      fontSize: 18,
                    ),
                  ]
                : const [],
            initialDanmakuEnabled: showDanmaku,
          );
          final viewport =
              switch (Platform.environment['COVE_PLAYER_FIXTURE_VIEWPORT']) {
                '960x600' => const Size(960, 600),
                '1300x795' => const Size(1300, 795),
                _ => null,
              };
          final playerViewport = viewport == null
              ? player
              : ColoredBox(
                  color: Colors.black,
                  child: Center(
                    child: MediaQuery(
                      data: MediaQuery.of(context).copyWith(size: viewport),
                      child: SizedBox.fromSize(size: viewport, child: player),
                    ),
                  ),
                );
          return _FixtureFeedbackOverlay(
            showError:
                Platform.environment['COVE_PLAYER_FIXTURE_ERROR'] == 'true',
            child:
                Platform.environment['COVE_PLAYER_FIXTURE_MEDIA_COMMAND_DIAGNOSTIC'] ==
                    'true'
                ? _FixtureMediaCommandDiagnostic(child: playerViewport)
                : playerViewport,
          );
        }
        return Scaffold(
          backgroundColor: Colors.black,
          body: Center(
            child: snapshot.hasError
                ? Text(
                    '${snapshot.error}',
                    style: const TextStyle(color: Colors.white),
                  )
                : const CircularProgressIndicator(color: Colors.white),
          ),
        );
      },
    ),
  );
}

class _FixtureMediaCommandDiagnostic extends StatelessWidget {
  const _FixtureMediaCommandDiagnostic({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      child,
      ValueListenableBuilder<String?>(
        valueListenable: CoveWindowsWindowControls.lastSystemMediaCommand,
        builder: (context, command, _) {
          if (command == null || command.isEmpty) {
            return const SizedBox.shrink();
          }
          return Positioned(
            top: 52,
            left: 16,
            child: SafeArea(
              child: CoveWindowsFluentTheme(
                child: fluent.InfoBar(
                  title: Text('模拟系统媒体命令：$command'),
                  severity: fluent.InfoBarSeverity.info,
                ),
              ),
            ),
          );
        },
      ),
    ],
  );
}

class _FixtureFeedbackOverlay extends StatelessWidget {
  const _FixtureFeedbackOverlay({required this.showError, required this.child});

  final bool showError;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      child,
      if (showError)
        Positioned(
          top: 52,
          right: 16,
          child: SafeArea(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: CoveWindowsFluentTheme(
                child: fluent.InfoBar(
                  title: const Text('MPV 播放失败：fixture 错误态'),
                  severity: fluent.InfoBarSeverity.error,
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

class _FixtureMediaSource implements MediaSource {
  _FixtureMediaSource({
    required this.resources,
    required this.mediaUri,
    required this.subtitleUri,
  });

  final List<MediaResource> resources;
  final Uri mediaUri;
  final Uri? subtitleUri;
  var lastProgress = MediaPlaybackProgress(position: Duration.zero);

  @override
  MediaSourceDescriptor get descriptor => const MediaSourceDescriptor(
    id: 'windows-player-fixture',
    name: 'Windows 播放器 fixture',
    kind: MediaSourceKind.local,
  );

  @override
  Future<MediaBrowsePage> browse(MediaBrowseRequest request) async =>
      MediaBrowsePage(items: resources, total: resources.length);

  @override
  Future<MediaResourceDetail> detail(MediaResourceRef ref) async =>
      MediaResourceDetail(resource: _resourceFor(ref));

  @override
  Future<MediaImage?> imageFor(
    MediaResourceRef ref, {
    required MediaImageKind kind,
  }) async => null;

  @override
  Future<MediaQueue> queueFor(MediaResourceRef ref) async => MediaQueue(
    items: resources,
    currentIndex: resources
        .indexWhere((item) => item.ref == ref)
        .clamp(0, resources.length - 1)
        .toInt(),
  );

  @override
  Future<MediaPlayback> resolvePlayback(MediaResourceRef ref) async =>
      MediaPlayback(
        resource: _resourceFor(ref).ref,
        uri: mediaUri,
        method: MediaPlaybackMethod.direct,
        externalSubtitles: subtitleUri == null
            ? const []
            : [
                MediaExternalSubtitle(
                  uri: subtitleUri!,
                  label: '脱敏中文',
                  codec: 'srt',
                ),
              ],
      );

  MediaResource _resourceFor(MediaResourceRef ref) =>
      resources.where((item) => item.ref == ref).firstOrNull ?? resources.first;

  @override
  Future<void> setFavorite(
    MediaResourceRef ref, {
    required bool isFavorite,
  }) async {}

  @override
  Future<void> recordPlayback(
    MediaResourceRef ref,
    MediaPlaybackProgress progress,
  ) async {
    lastProgress = progress;
  }
}
