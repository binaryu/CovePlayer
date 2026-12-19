import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/cache/cove_image_cache_manager.dart';
import '../core/cache/media_snapshot_store.dart';
import '../core/config/cove_app_config.dart';
import '../core/diagnostics/runtime_diagnostic_log.dart';
import '../core/storage/app_preferences.dart';
import '../core/storage/session_store.dart';
import '../core/storage/webdav_auto_sync_coordinator.dart';
import '../core/network/cove_http_client.dart';
import '../core/update/release_update_checker.dart';
import 'app_version.dart';
import 'cove_feedback.dart';
import '../features/library/android_media_open_coordinator.dart';
import '../features/library/windows_media_open_coordinator.dart';
import '../features/player/offline_download.dart';
import '../features/player/offline_playback_progress.dart';
import '../features/remote/lan_remote_bridge.dart';
import '../features/servers/server_authenticator.dart';
import '../features/servers/server_transfer_link.dart';
import '../features/servers/session_controller.dart';
import 'cove_motion.dart';
import 'cove_cupertino_design.dart';
import 'cove_design_system.dart';
import 'cove_fluent.dart';
import 'windows_window_controls.dart';
import 'cove_localizations.dart';
import 'display_layout.dart';
import 'device_capabilities.dart';
import 'platform_interactions.dart';
import 'router.dart';
import 'theme.dart';
import '../player/subtitle_font_store.dart';
import '../ui/apple_theme.dart';

class CovePlayerApp extends StatefulWidget {
  const CovePlayerApp({
    super.key,
    this.updateChecker,
    this.config,
    this.preferences,
  });

  final ReleaseUpdateChecker? updateChecker;
  final CoveAppConfig? config;
  final AppPreferences? preferences;

  @override
  State<CovePlayerApp> createState() => _CovePlayerAppState();
}

class _CovePlayerAppState extends State<CovePlayerApp>
    with WidgetsBindingObserver {
  late final AppPreferences _preferences;
  late final Future<void> _preferencesRestoreFuture;
  late final _AppRootPreferences _rootPreferences;
  final _cupertinoArtwork = ValueNotifier(
    const CoveCupertinoArtwork(null, null),
  );
  late final SessionController _sessionController;
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final WindowsMediaOpenCoordinator _windowsMediaOpenCoordinator;
  AndroidMediaOpenCoordinator? _androidMediaOpenCoordinator;
  late final WebDavAutoSyncCoordinator _webDavAutoSync;
  StreamSubscription<List<ConnectivityResult>>? _offlineProgressConnectivity;
  Timer? _offlineProgressRetry;
  final Object _lanRemoteSettingsOwner = Object();
  Uri? _pendingServerTransferLink;
  bool? _lastMusicCacheEnabled;
  MusicCacheSize? _lastMusicCacheSize;

  @override
  void initState() {
    super.initState();
    _preferences = widget.preferences ?? AppPreferences(config: widget.config);
    _webDavAutoSync = WebDavAutoSyncCoordinator(preferences: _preferences);
    CoveNetworkSecurity.setIgnoreInvalidCertificates(
      _preferences.ignoreInvalidCertificates,
    );
    CoveNetworkSecurity.setProxyRoutes(_preferences.networkProxyRoutes);
    WidgetsBinding.instance.addObserver(this);
    _rootPreferences = _AppRootPreferences(_preferences);
    _preferences.addListener(_syncImageCacheCapacity);
    _preferences.addListener(_syncCachePolicies);
    _preferences.addListener(_syncDisplayRefreshRate);
    _preferences.addListener(_syncOfflineDownloadPreferences);
    _preferences.addListener(_syncMusicCachePreferences);
    _preferences.addListener(_syncNetworkSecurity);
    _configureDecodedImageCache();
    _syncImageCacheCapacity();
    _syncCachePolicies();
    _syncDisplayRefreshRate();
    _syncOfflineDownloadPreferences();
    _syncMusicCachePreferences();
    _sessionController = SessionController(
      SessionStore(),
      ServerAuthenticator(),
    );
    if (OfflineDownloads.isSupported) {
      _sessionController.addListener(_syncOfflineProgress);
      _offlineProgressConnectivity = Connectivity()
          .onConnectivityChanged
          .listen((connections) {
            if (connections.any((result) => result != ConnectivityResult.none)) {
              _syncOfflineProgress();
            }
          });
      _offlineProgressRetry = Timer.periodic(
        const Duration(seconds: 30),
        (_) => _syncOfflineProgress(),
      );
    }
    unawaited(ServerTransferLinkBridge.initialize(_handleServerTransferLink));
    _windowsMediaOpenCoordinator = WindowsMediaOpenCoordinator(
      navigatorKey: _navigatorKey,
      preferences: _preferences,
    );
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      _androidMediaOpenCoordinator = AndroidMediaOpenCoordinator(_preferences);
    }
    _preferencesRestoreFuture =
        (_preferences.hasRestoredFromStorage
                ? Future<void>.value()
                : _preferences.restore())
            .then((_) async {
              if (_preferences.cupertinoFontPath.isNotEmpty) {
                await AppFontRuntime.load(_preferences.cupertinoFontPath);
              }
            });
    LanRemoteBridge.shared.attachSettings(
      _lanRemoteSettingsOwner,
      snapshot: _lanRemoteSettingsSnapshot,
      handler: _handleLanRemoteSetting,
    );
    unawaited(_restorePreferencesAndCheckForUpdates());
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _windowsMediaOpenCoordinator.initialize(),
    );
  }

  @override
  void dispose() {
    _offlineProgressRetry?.cancel();
    unawaited(_offlineProgressConnectivity?.cancel());
    _sessionController.removeListener(_syncOfflineProgress);
    LanRemoteBridge.shared.detachSettings(_lanRemoteSettingsOwner);
    WidgetsBinding.instance.removeObserver(this);
    _windowsMediaOpenCoordinator.dispose();
    _androidMediaOpenCoordinator?.dispose();
    _preferences.removeListener(_syncImageCacheCapacity);
    _preferences.removeListener(_syncCachePolicies);
    _preferences.removeListener(_syncDisplayRefreshRate);
    _preferences.removeListener(_syncOfflineDownloadPreferences);
    _preferences.removeListener(_syncMusicCachePreferences);
    _preferences.removeListener(_syncNetworkSecurity);
    _rootPreferences.dispose();
    _cupertinoArtwork.dispose();
    _webDavAutoSync.dispose();
    _preferences.dispose();
    _sessionController.dispose();
    super.dispose();
  }

  void _handleServerTransferLink(Uri link) {
    _pendingServerTransferLink = link;
    if (_navigatorKey.currentState != null) {
      _openPendingServerTransfer();
    } else {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _openPendingServerTransfer(),
      );
    }
  }

  void _openPendingServerTransfer() {
    final navigator = _navigatorKey.currentState;
    final link = _pendingServerTransferLink;
    if (!mounted || navigator == null || link == null) return;
    _pendingServerTransferLink = null;
    navigator.pushNamed(link.toString());
  }

  Map<String, Object?> _lanRemoteSettingsSnapshot() => {
    'themeMode': _preferences.themeMode.name,
    'appLocale': _preferences.appLocalePreference.name,
    'autoPlayNext': _preferences.autoPlayNext,
    'danmakuEnabled': _preferences.danmakuEnabled,
    'mediaSessionEnabled': _preferences.mediaSessionEnabled,
  };

  Future<void> _handleLanRemoteSetting(String key, Object? value) async {
    switch (key) {
      case 'themeMode' when value is String:
        final mode = ThemeMode.values
            .where((item) => item.name == value)
            .firstOrNull;
        if (mode == null) throw StateError('不支持的主题模式');
        await _preferences.setThemeMode(mode);
      case 'appLocale' when value is String:
        final locale = AppLocalePreference.values
            .where((item) => item.name == value)
            .firstOrNull;
        if (locale == null) throw StateError('不支持的界面语言');
        await _preferences.setAppLocalePreference(locale);
      case 'autoPlayNext' when value is bool:
        await _preferences.setAutoPlayNext(value);
      case 'danmakuEnabled' when value is bool:
        await _preferences.setDanmakuEnabled(value);
      case 'mediaSessionEnabled' when value is bool:
        await _preferences.setMediaSessionEnabled(value);
      default:
        throw StateError('不支持的设置项');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _webDavAutoSync.onAppResumed();
        _syncOfflineProgress();
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _webDavAutoSync.onAppPaused();
    }
  }

  void _syncOfflineProgress() {
    if (!OfflineDownloads.isSupported ||
        !mounted ||
        _sessionController.isLoading ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    unawaited(
      OfflinePlaybackProgress.shared.sync(
        () => mounted ? _sessionController.servers : const [],
      ),
    );
  }

  @override
  void didHaveMemoryPressure() {
    final imageCache = PaintingBinding.instance.imageCache;
    imageCache.clear();
    imageCache.clearLiveImages();
  }

  void _configureDecodedImageCache() {
    if (!DeviceCapabilities.prefersReducedEffects) return;
    final imageCache = PaintingBinding.instance.imageCache;
    imageCache.maximumSize = 200;
    imageCache.maximumSizeBytes = 32 * 1024 * 1024;
  }

  void _syncImageCacheCapacity() {
    unawaited(
      CoveImageCacheManager.instance
          .configureCapacity(_preferences.imageCacheLimit.maximumBytes)
          .catchError((_) {}),
    );
  }

  void _syncCachePolicies() {
    CoveImageCacheManager.instance.configureExpiry(
      _preferences.imageCacheExpiry.duration,
    );
    MediaSnapshotStore.configure(
      enabled: _preferences.mediaDataCacheEnabled,
      maximumAge: _preferences.mediaDataCacheExpiry.duration,
    );
  }

  void _syncDisplayRefreshRate() {
    unawaited(
      DeviceCapabilities.setHighestRefreshRate(
        _preferences.playerUiPreferences.forceHighestRefreshRate,
      ).catchError((Object _) {}),
    );
  }

  void _syncOfflineDownloadPreferences() {
    unawaited(
      OfflineDownloads.configure(
        networkPolicy: _preferences.offlineDownloadNetworkPolicy,
        storageReserve: _preferences.offlineDownloadStorageReserve,
      ).catchError((_) {}),
    );
  }

  void _syncMusicCachePreferences() {
    if (!OfflineDownloads.isSupported) return;
    final enabled = _preferences.musicCacheEnabled;
    final size = _preferences.musicCacheSize;
    if (_lastMusicCacheEnabled == enabled && _lastMusicCacheSize == size) {
      return;
    }
    _lastMusicCacheEnabled = enabled;
    _lastMusicCacheSize = size;
    unawaited(
      OfflineDownloads.configureMusicCache(
        enabled: enabled,
        size: size,
      ).catchError((Object error) {
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.warning,
          category: RuntimeDiagnosticCategory.app,
          event: 'music_cache_configuration_failed',
        );
        _lastMusicCacheEnabled = null;
        _lastMusicCacheSize = null;
      }),
    );
  }

  void _syncNetworkSecurity() {
    CoveNetworkSecurity.setIgnoreInvalidCertificates(
      _preferences.ignoreInvalidCertificates,
    );
    CoveNetworkSecurity.setProxyRoutes(_preferences.networkProxyRoutes);
  }

  Future<void> _restorePreferencesAndCheckForUpdates() async {
    final sessionRestore = _sessionController.restore();
    try {
      await _preferencesRestoreFuture;
    } on Object catch (error) {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.app,
        event: 'preferences_restore_failed',
        fields: {'error_type': error.runtimeType.toString()},
      );
    }

    // Server sessions use their own store and run independently from the
    // platform preference backend.
    await sessionRestore;

    try {
      await _webDavAutoSync.restore();
    } on Object catch (error) {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.app,
        event: 'webdav_restore_failed',
        fields: {'error_type': error.runtimeType.toString()},
      );
    }

    try {
      if (!_preferences.checkForUpdatesOnStartup || !mounted) return;
      final checker =
          widget.updateChecker ??
          GitHubReleaseUpdateChecker(channel: _preferences.updateChannel);
      final result = await checker.check(
        currentVersion: await CoveAppVersion.loadReleaseVersion(),
      );
      if (!mounted || !result.hasUpdate || result.releasePage == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final context = _navigatorKey.currentContext;
        if (!mounted || context == null) return;
        showCoveFeedback(
          context,
          context.l10n.format('发现新版本 {version}', {
            'version': result.latestVersion,
          }),
          action: CoveFeedbackAction(
            label: context.l10n.text('查看发布页'),
            onPressed: () => unawaited(
              launchUrl(
                result.releasePage!,
                mode: LaunchMode.externalApplication,
              ),
            ),
          ),
        );
      });
    } on Object {
      // Update checks are optional and must never interfere with app startup.
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _preferencesRestoreFuture,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done &&
          !snapshot.hasError) {
        return const _CoveStartupSurface();
      }
      return _buildConfiguredApp(context);
    },
  );

  Widget _buildConfiguredApp(BuildContext context) {
    final androidMediaOpen = _androidMediaOpenCoordinator;
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) => ListenableBuilder(
        listenable: _rootPreferences,
        builder: (context, _) {
          // Windows always owns the control language. Material remains in the
          // tree for shared Flutter primitives, while Fluent tokens are
          // provided at the application boundary for every reachable page.
          final useWindowsFluent = isWindowsDesktop;
          final useCupertino = _preferences.visualStyle == AppVisualStyle.cupertino;
          final visualStyle = _preferences.visualStyle;
          final interfaceStyle = useWindowsFluent
              ? CoveInterfaceStyle.fluent
              : useCupertino
              ? CoveInterfaceStyle.cupertino
              : CoveInterfaceStyle.material3;
          return WebDavAutoSyncScope(
            coordinator: _webDavAutoSync,
            child: MaterialApp(
              navigatorKey: _navigatorKey,
              navigatorObservers: [?androidMediaOpen],
              title: 'CovePlayer',
              debugShowCheckedModeBanner: false,
              locale: _preferences.appLocale,
              supportedLocales: CoveLocalizations.supportedLocales,
              localeResolutionCallback: (locale, supportedLocales) =>
                  CoveLocalizations.resolve(locale),
              localizationsDelegates: const [
                CoveLocalizations.delegate,
                fluent.FluentLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              theme: AppTheme.light(
                visualStyle,
                useWindowsFluent || useCupertino ? null : lightDynamic,
                useWindowsFluent || useCupertino
                    ? null
                    : _preferences.accentColor,
                _preferences.motionPreference,
                _preferences.pageTransition,
                useWindowsFluent || useCupertino
                    ? AppPaletteStyle.tonalSpot
                    : _preferences.paletteStyle,
                useWindowsFluent || useCupertino
                    ? AppColorSpec.spec2021
                    : _preferences.colorSpec,
                useWindowsFluent || useCupertino
                    ? false
                    : _preferences.materialDynamicColorEnabled,
              ),
              darkTheme: AppTheme.dark(
                style: visualStyle,
                dynamicScheme: useWindowsFluent || useCupertino
                    ? null
                    : darkDynamic,
                accentColor: useWindowsFluent || useCupertino
                    ? null
                    : _preferences.accentColor,
                amoledDarkMode: useWindowsFluent || useCupertino
                    ? false
                    : _preferences.amoledDarkMode,
                motionPreference: _preferences.motionPreference,
                pageTransition: _preferences.pageTransition,
                paletteStyle: useWindowsFluent || useCupertino
                    ? AppPaletteStyle.tonalSpot
                    : _preferences.paletteStyle,
                colorSpec: useWindowsFluent || useCupertino
                    ? AppColorSpec.spec2021
                    : _preferences.colorSpec,
                materialDynamicColorEnabled: useWindowsFluent || useCupertino
                    ? false
                    : _preferences.materialDynamicColorEnabled,
              ),
              themeMode: _preferences.themeMode,
              builder: (context, child) {
                final mediaQuery = MediaQuery.of(context);
                return MediaQuery(
                  data: mediaQuery.copyWith(
                    textScaler: TextScaler.linear(
                      mediaQuery.textScaler.scale(1) *
                          fontScaleFactor(_preferences.fontScale),
                    ),
                  ),
                  child: CoveMotionScope(
                    preference: _preferences.motionPreference,
                    pageTransition: useCupertino &&
                            !kIsWeb &&
                            defaultTargetPlatform == TargetPlatform.android &&
                            _preferences.pageTransition == AppPageTransition.system
                        ? AppPageTransition.cupertino
                        : _preferences.pageTransition,
                    child: CoveCupertinoGeneralScope(
                      preferences: _preferences,
                      notifier: _cupertinoArtwork,
                      child: AppDisplayLayoutScope(
                        media: MediaBrowseLayout.fromPreferences(_preferences),
                        imageQuality: _preferences.imageQuality,
                        showPosterRatings: _preferences.showPosterRatings,
                        showSeriesEpisodeCounts:
                            _preferences.showSeriesEpisodeCounts,
                        searchHistoryEnabled: _preferences.searchHistoryEnabled,
                        aggregateMaxRows: _preferences.aggregateMaxRows,
                        showSearchTechnicalTags:
                            _preferences.showSearchTechnicalTags,
                        child: Theme(
                          data:
                              useCupertino &&
                                  _preferences.cupertinoFontPath.isNotEmpty
                              ? Theme.of(context).copyWith(
                                  textTheme: Theme.of(context).textTheme
                                      .apply(fontFamily: AppFontRuntime.family),
                                  primaryTextTheme: Theme.of(context)
                                      .primaryTextTheme
                                      .apply(fontFamily: AppFontRuntime.family),
                                )
                              : Theme.of(context),
                          child: CoveDesignSystemScope(
                            style: interfaceStyle,
                            child: useWindowsFluent
                                ? Builder(
                                    builder: (context) {
                                      final isDark =
                                          Theme.of(context).brightness ==
                                          Brightness.dark;
                                      if (isLinuxDesktop) {
                                        WidgetsBinding.instance
                                            .addPostFrameCallback((_) {
                                              unawaited(
                                                CoveWindowsWindowControls
                                                    .setWindowTheme(
                                                      isDark: isDark,
                                                    ),
                                              );
                                            });
                                      }
                                      return CoveWindowsFluentTheme(
                                        accentColor: _preferences.accentColor,
                                        child: child!,
                                      );
                                    },
                                  )
                                : useCupertino
                                ? AppleMaterialTheme(
                                    compactMedia: false,
                                    child: Builder(
                                      builder: (context) => CupertinoTheme(
                                        data: CupertinoThemeData(
                                          brightness: Theme.of(context).brightness,
                                          primaryColor:
                                              CoveCupertinoLayout.usesAndroidStyle(context)
                                              ? Theme.of(context).colorScheme.primary
                                              : CupertinoColors.systemBlue,
                                          primaryContrastingColor:
                                              CoveCupertinoLayout.usesAndroidStyle(context)
                                              ? Theme.of(context).colorScheme.onPrimary
                                              : null,
                                          textTheme:
                                              _preferences
                                                  .cupertinoFontPath
                                                  .isNotEmpty
                                              ? _cupertinoAppTextTheme(context)
                                              : null,
                                        ),
                                        child: Builder(
                                          builder: (context) => LiquidGlassWidgets.wrap(
                                            child: DefaultTextStyle(
                                              style: CupertinoTheme.of(context)
                                                  .textTheme
                                                  .textStyle,
                                              child: child!,
                                            ),
                                            respectSystemAccessibility: true,
                                          ),
                                        ),
                                      ),
                                    ),
                                  )
                                : child!,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
              initialRoute: AppRoutes.home,
              onGenerateRoute: (settings) => AppRoutes.onGenerateRoute(
                settings,
                _sessionController,
                _preferences,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CoveStartupSurface extends StatelessWidget {
  const _CoveStartupSurface();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFF7F7F7),
    child: Center(child: CupertinoActivityIndicator()),
  );
}

CupertinoTextThemeData _cupertinoAppTextTheme(BuildContext context) {
  final base = CupertinoTheme.of(context).textTheme;
  TextStyle withFont(TextStyle style) =>
      style.copyWith(fontFamily: AppFontRuntime.family);
  return base.copyWith(
    textStyle: withFont(base.textStyle),
    actionTextStyle: withFont(base.actionTextStyle),
    actionSmallTextStyle: withFont(base.actionSmallTextStyle),
    tabLabelTextStyle: withFont(base.tabLabelTextStyle),
    navTitleTextStyle: withFont(base.navTitleTextStyle),
    navLargeTitleTextStyle: withFont(base.navLargeTitleTextStyle),
    navActionTextStyle: withFont(base.navActionTextStyle),
    pickerTextStyle: withFont(base.pickerTextStyle),
    dateTimePickerTextStyle: withFont(base.dateTimePickerTextStyle),
  );
}

/// Filters the broad preference model down to values that affect the app
/// shell. Playback, cache, server-list and danmaku changes still notify their
/// local consumers, but no longer rebuild the whole [MaterialApp].
class _AppRootPreferences extends ChangeNotifier {
  _AppRootPreferences(this._preferences)
    : _lastValues = _valuesFor(_preferences) {
    _preferences.addListener(_handlePreferencesChanged);
  }

  final AppPreferences _preferences;
  List<Object?> _lastValues;

  static List<Object?> _valuesFor(AppPreferences preferences) => [
    preferences.themeMode,
    preferences.visualStyle,
    preferences.cupertinoGlassStyle,
    preferences.cupertinoBackgroundStyle,
    preferences.materialDynamicColorEnabled,
    preferences.paletteStyle,
    preferences.colorSpec,
    preferences.appLocalePreference,
    preferences.accentColor?.toARGB32(),
    preferences.motionPreference,
    preferences.pageTransition,
    preferences.amoledDarkMode,
    preferences.fontScale,
    preferences.cupertinoFontPath,
    preferences.posterSize,
    preferences.listDensity,
    preferences.imageQuality,
    preferences.showPosterRatings,
    preferences.showSeriesEpisodeCounts,
    preferences.searchHistoryEnabled,
    preferences.aggregateMaxRows,
    preferences.showSearchTechnicalTags,
  ];

  void _handlePreferencesChanged() {
    final nextValues = _valuesFor(_preferences);
    if (listEquals(_lastValues, nextValues)) return;
    _lastValues = nextValues;
    notifyListeners();
  }

  @override
  void dispose() {
    _preferences.removeListener(_handlePreferencesChanged);
    super.dispose();
  }
}
