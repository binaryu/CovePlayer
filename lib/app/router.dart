import 'package:flutter/material.dart';

import '../core/storage/app_preferences.dart';
import '../features/home/home_page.dart';
import '../features/home/server_home_page.dart';
import '../features/home/trakt_account_page.dart';
import '../features/home/simkl_account_page.dart';
import '../features/library/library_page.dart';
import '../features/library/media_detail_page.dart';
import '../features/library/media_item.dart';
import '../features/library/search_page.dart';
import '../features/player/danmaku/danmu_api.dart';
import '../features/player/playback_target.dart';
import '../features/player/offline_downloads_page.dart';
import '../features/player/player_page.dart';
import '../features/player/simkl_playback_resume.dart';
import '../features/servers/login_page.dart';
import '../features/servers/server.dart';
import '../features/servers/server_configuration_page.dart';
import '../features/servers/server_transfer_link.dart';
import '../features/servers/session_controller.dart';
import '../player/player_engine.dart';
import 'cove_motion.dart';

abstract final class AppRoutes {
  static const home = '/';
  static const serverHome = '/server-home';
  static const login = '/login';
  static const player = '/player';
  static const servers = '/servers';
  static const library = '/library';
  static const detail = '/detail';
  static const search = '/search';
  static const downloads = '/downloads';
  static const traktAccount = '/trakt-account';
  static const simklAccount = '/simkl-account';
  static const appSettings = '/settings';
  static const serverConfiguration = '/server-configuration';

  static Route<void> onGenerateRoute(
    RouteSettings settings,
    SessionController sessionController,
    AppPreferences preferences, {
    bool nestedWindows = false,
  }) {
    final transferLink = Uri.tryParse(settings.name ?? '');
    if (transferLink?.scheme == 'coveplayer-transfer' &&
        transferLink?.host == 'send') {
      return CoveRoute<void>(
        settings: settings,
        preference: preferences.motionPreference,
        pageTransition: preferences.pageTransition,
        builder: (context) => ServerTransferLinkPage(
          link: transferLink!,
          sessionController: sessionController,
        ),
      );
    }
    if (settings.name == player) {
      return CovePlayerRoute<void>(
        settings: settings,
        preference: preferences.motionPreference,
        builder: (context) => _playerRoute(
          settings.arguments! as PlayerRouteArguments,
          preferences,
          sessionController,
        ),
      );
    }
    if (settings.name == detail &&
        preferences.visualStyle == AppVisualStyle.cupertino &&
        preferences.cupertinoDetailTransition ==
            CupertinoDetailTransition.cardExpand &&
        settings.arguments is ServerMediaItemArguments &&
        (settings.arguments! as ServerMediaItemArguments).originRect != null) {
      return CoveCardExpandRoute<void>(
        settings: settings,
        origin: (settings.arguments! as ServerMediaItemArguments).originRect!,
        builder: (_) => _detailRoute(
          settings.arguments! as ServerMediaItemArguments,
          preferences,
          sessionController,
        ),
      );
    }
    return CoveRoute<void>(
      settings: settings,
      preference: preferences.motionPreference,
      pageTransition: preferences.pageTransition,
      builder: (context) => switch (settings.name) {
        login => LoginPage(sessionController: sessionController),
        serverHome => ServerHomePage(
          server: settings.arguments! as Server,
          preferences: preferences,
          sessionController: sessionController,
        ),
        appSettings =>
          nestedWindows
              ? WindowsSettingsRoutePage(
                  preferences: preferences,
                  sessionController: sessionController,
                )
              : HomePage(
                  sessionController: sessionController,
                  preferences: preferences,
                  initialTab: 3,
                ),
        serverConfiguration => ServerConfigurationPage(
          server: settings.arguments! as Server,
          sessionController: sessionController,
          preferences: preferences,
        ),
        servers => HomePage(
          sessionController: sessionController,
          preferences: preferences,
        ),
        library => _libraryRoute(
          settings.arguments! as ServerLibraryArguments,
          preferences,
          sessionController,
        ),
        detail => _detailRoute(
          settings.arguments! as ServerMediaItemArguments,
          preferences,
          sessionController,
        ),
        search => SearchPage(server: settings.arguments! as Server),
        traktAccount => TraktAccountPage(trakt: preferences.trakt),
        simklAccount => SimklAccountPage(simkl: preferences.simkl),
        downloads => OfflineDownloadsPage(
          sessionController: sessionController,
          preferences: preferences,
        ),
        _ => HomePage(
          sessionController: sessionController,
          preferences: preferences,
        ),
      },
    );
  }

  static Widget _libraryRoute(
    ServerLibraryArguments arguments,
    AppPreferences preferences,
    SessionController sessionController,
  ) => LibraryPage(
    server: arguments.server,
    library: arguments.library,
    preferences: preferences,
    session: sessionController,
  );

  static Widget _detailRoute(
    ServerMediaItemArguments arguments,
    AppPreferences preferences,
    SessionController sessionController,
  ) => MediaDetailPage(
    server: arguments.server,
    item: arguments.item,
    preferences: preferences,
    sessionController: sessionController,
    playbackQueue: arguments.playbackQueue,
    initialMediaSourceId: arguments.initialMediaSourceId,
    autoplay: arguments.autoplay,
  );

  static Widget _playerRoute(
    PlayerRouteArguments arguments,
    AppPreferences preferences,
    SessionController sessionController,
  ) => PlayerPage(
    source: arguments.source,
    server: arguments.server,
    sessionController: sessionController,
    target: arguments.target,
    engine: arguments.engine,
    requestedEngine: arguments.requestedEngine,
    initialEngineReason: arguments.initialEngineReason,
    preferences: preferences,
    playbackPreferences: arguments.playbackPreferences,
    initialMaxStreamingBitrateMbps: arguments.initialMaxStreamingBitrateMbps,
    queue: arguments.queue,
    queueIndex: arguments.queueIndex,
    initialAudioStreamIndex: arguments.initialAudioStreamIndex,
    initialSubtitleStreamIndex: arguments.initialSubtitleStreamIndex,
    subtitleInitiallyDisabled: arguments.subtitleInitiallyDisabled,
    mediaSourceLocked: arguments.mediaSourceLocked,
    mediaItem: arguments.mediaItem,
    simklPlayback: arguments.simklPlayback,
    danmuApiEndpoints: arguments.danmuApiEndpoints,
  );
}

class ServerLibraryArguments {
  const ServerLibraryArguments({required this.server, required this.library});

  final Server server;
  final MediaItem library;
}

class ServerMediaItemArguments {
  const ServerMediaItemArguments({
    required this.server,
    required this.item,
    this.playbackQueue = const [],
    this.initialMediaSourceId,
    this.autoplay = false,
    this.originRect,
  });

  final Server server;
  final MediaItem item;
  final List<MediaItem> playbackQueue;
  final String? initialMediaSourceId;
  final bool autoplay;
  final Rect? originRect;
}

class PlayerRouteArguments {
  const PlayerRouteArguments({
    required this.source,
    required this.server,
    required this.target,
    required this.engine,
    required this.playbackPreferences,
    this.requestedEngine,
    this.initialEngineReason,
    this.initialMaxStreamingBitrateMbps,
    this.queue = const [],
    this.queueIndex = 0,
    this.initialAudioStreamIndex,
    this.initialSubtitleStreamIndex,
    this.subtitleInitiallyDisabled = false,
    this.mediaSourceLocked = false,
    this.mediaItem,
    this.simklPlayback,
    this.danmuApiEndpoints = const [],
  });

  final PlayerSource source;
  final Server server;
  final PlaybackTarget target;
  final PlayerEnginePreference engine;
  final PlaybackPreferences playbackPreferences;
  final PlayerEnginePreference? requestedEngine;
  final String? initialEngineReason;
  final int? initialMaxStreamingBitrateMbps;
  final List<MediaItem> queue;
  final int queueIndex;
  final int? initialAudioStreamIndex;
  final int? initialSubtitleStreamIndex;
  final bool subtitleInitiallyDisabled;
  final bool mediaSourceLocked;
  final List<DanmuApiEndpoint> danmuApiEndpoints;

  /// The item that started this route. The player uses it only for the
  /// in-player information surface; playback negotiation remains driven by
  /// [target].
  final MediaItem? mediaItem;
  final SimklPlaybackSelection? simklPlayback;
}
