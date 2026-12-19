import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:file_selector/file_selector.dart';
import 'package:http/http.dart' as http;

import '../../app/cove_design.dart';
import '../../app/cove_cupertino_design.dart';
import '../../app/cove_interactive.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_fluent.dart';
import '../../app/cove_localizations.dart';
import '../../app/device_layout.dart';
import '../../app/cove_tv_focus.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_motion.dart';
import '../../app/cove_navigation.dart';
import '../../app/cove_windows_command_palette.dart';
import '../../app/platform_interactions.dart';
import '../../app/cove_settings.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../../core/cache/media_snapshot_store.dart';
import '../../core/diagnostics/crash_reporter.dart';
import '../../core/network/cove_http_client.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/domain/mpv_custom_configuration.dart';
import '../player/player_toolbar_editor.dart';
import 'runtime_diagnostics_page.dart';
import '../../core/domain/video_audio_processing.dart';
import '../../ui/apple_settings.dart';
import '../player/player_setting_models.dart';
import '../player/player_shortcuts.dart';
import '../player/seek_step_picker.dart';
import '../player/windows_external_mpv_config.dart';
import '../../app/router.dart';
import 'about_page.dart';
import 'aggregate_home_page.dart';
import 'desktop_welcome_view.dart';
import 'cupertino_home_shell.dart';
import 'forward_widget_pages.dart';
import 'cupertino_home_components.dart';
import 'cupertino_home_page_coordinator.dart';
import 'cupertino_library_controller.dart';
import '../library/aggregate_search_page.dart';
import '../library/search_page.dart';
import 'appearance_settings_page.dart';
import 'crash_diagnostics_page.dart';
import 'display_preferences_page.dart';
import 'music_sound_settings_page.dart';
import 'music_cache_settings_page.dart';
import 'webdav_backup_page.dart';
import 'media_rail.dart';
import '../library/media_server_repository.dart';
import '../library/media_item.dart';
import 'library_section.dart';
import '../library/local_media_page.dart';
import '../library/local_media_state_store.dart';
import '../library/remote_media_connection.dart';
import '../library/remote_media_page.dart';
import '../player/danmaku/danmaku_settings_page.dart';
import '../player/offline_download.dart';
import '../../player/media3_video.dart';
import '../../player/subtitle_font_store.dart';
import '../remote/lan_remote_page.dart';
import '../servers/batch_server_import.dart';
import '../servers/login_page.dart';
import '../servers/server.dart';
import '../servers/server_configuration_page.dart';
import '../servers/server_icon_page.dart';
import '../servers/server_icon_cache.dart';
import '../servers/server_library_statistics_page.dart';
import '../servers/server_routes_page.dart';
import '../servers/server_authenticator.dart';
import '../servers/server_setup_page.dart';
import '../servers/session_controller.dart';
import '../servers/session_restore_failure.dart';
import 'server_library_summary_controller.dart';
import 'server_home_page.dart';
import 'watching_page.dart';
import 'tmdb_settings_page.dart';
import 'cupertino_general_settings_page.dart';
import 'ai_subtitle_settings_page.dart';
import 'assrt_subtitle_settings_page.dart';

part 'home_settings.dart';
part 'home_settings_cupertino.dart';
part 'home_settings_choices.dart';
part 'home_settings_player_directory.dart';
part 'home_settings_support.dart';
part 'home_settings_windows_workspace.dart';
part 'home_media_libraries.dart';
part 'home_source_cards.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.sessionController,
    required this.preferences,
    this.initialTab = 0,
  });

  final SessionController sessionController;
  final AppPreferences preferences;
  final int initialTab;

  @override
  State<HomePage> createState() => _HomePageState();
}

/// Settings content used when a Windows child route is shown inside the
/// desktop shell. The root app still uses [HomePage] as its settings tab.
class WindowsSettingsRoutePage extends StatelessWidget {
  const WindowsSettingsRoutePage({
    super.key,
    required this.preferences,
    required this.sessionController,
  });

  final AppPreferences preferences;
  final SessionController sessionController;

  @override
  Widget build(BuildContext context) => _SettingsTab(
    preferences: preferences,
    sessionController: sessionController,
  );
}

class _HomePageState extends State<HomePage> {
  late int _tab;
  var _navigationVisible = true;
  var _crashPromptShown = false;
  var _lastServerHomeAutoOpenAttempted = false;
  var _lastServerHomeAutoOpenScheduled = false;
  var _lastServerHomeAutoOpenInFlight = false;
  var _startupPreferenceObserved = false;
  final _windowsContentNavigatorKey = GlobalKey<NavigatorState>();
  Server? _libraryServer;
  List<MediaItem> _windowsLibraries = const [];
  final _windowsCanPop = ValueNotifier<bool>(false);
  String? _activeWindowsLibrary;
  late final _windowsBackObserver = _WindowsNavigatorBackObserver(
    _windowsCanPop,
    (id) {
      if (mounted && _activeWindowsLibrary != id) {
        setState(() => _activeWindowsLibrary = id);
      }
    },
  );
  final _localMediaStateStore = LocalMediaStateStore();
  var _localMediaRevision = 0;
  var _windowsMediaCategory = CoveWindowsMediaCategory.online;
  var _windowsMediaWorkspace = _WindowsMediaWorkspace.local;
  RemoteMediaProtocol? _pendingRemoteMediaAdd;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 3).toInt();
    _startupPreferenceObserved = widget.preferences.hasRestoredFromStorage;
    CrashReporter.instance.addListener(_maybeShowCrashPrompt);
    widget.preferences.addListener(_observeStartupPreference);
    widget.sessionController.addListener(_scheduleLastServerHomeAutoOpen);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _maybeShowCrashPrompt(),
    );
    _scheduleLastServerHomeAutoOpen();
  }

  @override
  void dispose() {
    CrashReporter.instance.removeListener(_maybeShowCrashPrompt);
    widget.preferences.removeListener(_observeStartupPreference);
    widget.sessionController.removeListener(_scheduleLastServerHomeAutoOpen);
    _windowsCanPop.dispose();
    super.dispose();
  }

  void _observeStartupPreference() {
    if (_startupPreferenceObserved) return;
    _startupPreferenceObserved = true;
    _scheduleLastServerHomeAutoOpen();
  }

  void _scheduleLastServerHomeAutoOpen() {
    if (!mounted || _lastServerHomeAutoOpenScheduled) return;
    _lastServerHomeAutoOpenScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _lastServerHomeAutoOpenScheduled = false;
      if (mounted) unawaited(_openLastServerHomeIfNeeded());
    });
  }

  Future<void> _openLastServerHomeIfNeeded() async {
    if (!mounted ||
        _lastServerHomeAutoOpenAttempted ||
        _lastServerHomeAutoOpenInFlight ||
        !widget.preferences.autoOpenLastLibraryOnStartup ||
        widget.preferences.visualStyle == AppVisualStyle.cupertino ||
        widget.initialTab != 0 ||
        _tab != 0 ||
        (isWindowsDesktop &&
            _windowsMediaCategory != CoveWindowsMediaCategory.online) ||
        widget.sessionController.isLoading) {
      return;
    }
    final server =
        _lastOpenedServer() ??
        widget.sessionController.activeServer ??
        widget.sessionController.servers.firstOrNull;
    if (server == null) return;

    _lastServerHomeAutoOpenInFlight = true;
    _lastServerHomeAutoOpenAttempted = true;
    try {
      await _openServer(server);
    } on Object {
      // A failed server-home transition must not block the normal home page.
    } finally {
      _lastServerHomeAutoOpenInFlight = false;
    }
  }

  Server? _lastOpenedServer() {
    Server? latest;
    for (final server in widget.sessionController.servers) {
      final openedAt = server.lastOpenedAt;
      final latestOpenedAt = latest?.lastOpenedAt;
      if (openedAt != null &&
          (latestOpenedAt == null || openedAt.isAfter(latestOpenedAt))) {
        latest = server;
      }
    }
    return latest;
  }

  void _maybeShowCrashPrompt() {
    if (!mounted ||
        _crashPromptShown ||
        !CrashReporter.instance.hasUnreviewedFatalReport) {
      return;
    }
    _crashPromptShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showCoveFeedback(
        context,
        context.l10n.text('检测到上次运行异常退出'),
        severity: CoveFeedbackSeverity.warning,
        duration: const Duration(seconds: 8),
        action: CoveFeedbackAction(
          label: context.l10n.text('查看'),
          onPressed: _openCrashDiagnostics,
        ),
      );
    });
  }

  void _openCrashDiagnostics() {
    _contentNavigator(context).push(
      CoveRoute<void>(
        preference: widget.preferences.motionPreference,
        pageTransition: widget.preferences.pageTransition,
        builder: (_) => const CrashDiagnosticsPage(),
      ),
    );
  }

  bool _handleNavigationScroll(ScrollNotification notification) {
    if (notification.depth != 0 ||
        notification.metrics.axis != Axis.vertical ||
        notification is! UserScrollNotification) {
      return false;
    }
    if (!widget.preferences.autoHideBottomNavigation) {
      if (!_navigationVisible) setState(() => _navigationVisible = true);
      return false;
    }
    final visible = switch (notification.direction) {
      ScrollDirection.forward => true,
      ScrollDirection.reverse => false,
      ScrollDirection.idle => _navigationVisible,
    };
    if (visible != _navigationVisible) {
      setState(() => _navigationVisible = visible);
    }
    return false;
  }

  void _selectTab(int value) {
    _popWindowsContentRoute();
    setState(() {
      _tab = value;
      _windowsMediaCategory = CoveWindowsMediaCategory.online;
      _pendingRemoteMediaAdd = null;
      _navigationVisible = true;
    });
  }

  void _selectWindowsMediaCategory(CoveWindowsMediaCategory category) {
    if (_windowsMediaCategory == category) return;
    _popWindowsContentRoute();
    setState(() {
      _windowsMediaCategory = category;
      _pendingRemoteMediaAdd = null;
      _navigationVisible = true;
    });
  }

  void _selectWindowsMediaWorkspace(
    _WindowsMediaWorkspace workspace, {
    RemoteMediaProtocol? addProtocol,
  }) {
    _popWindowsContentRoute();
    setState(() {
      _windowsMediaCategory = CoveWindowsMediaCategory.files;
      _windowsMediaWorkspace = workspace;
      _pendingRemoteMediaAdd = workspace == _WindowsMediaWorkspace.remote
          ? addProtocol
          : null;
      _navigationVisible = true;
    });
  }

  void _consumeRemoteMediaAdd(RemoteMediaProtocol protocol) {
    if (_pendingRemoteMediaAdd != protocol) return;
    setState(() => _pendingRemoteMediaAdd = null);
  }

  void _popWindowsContentRoute() {
    final navigator = _windowsContentNavigatorKey.currentState;
    if (!isWindowsDesktop || navigator?.canPop() != true) return;
    navigator!.popUntil(
      (route) => route.settings.name == '_windows-shell-stage',
    );
  }

  NavigatorState _contentNavigator(BuildContext context) => isWindowsDesktop
      ? _windowsContentNavigatorKey.currentState ?? Navigator.of(context)
      : Navigator.of(context);

  Future<void> _openServer(Server server) async {
    _lastServerHomeAutoOpenAttempted = true;
    await widget.sessionController.select(server);
    if (!mounted) return;
    if (isWindowsDesktop) {
      _popWindowsContentRoute();
      setState(() {
        _tab = 0;
        _windowsMediaCategory = CoveWindowsMediaCategory.online;
        _pendingRemoteMediaAdd = null;
        _navigationVisible = true;
      });
      return;
    }
    await Navigator.of(context).push(
      CoveRoute<void>(
        preference: widget.preferences.motionPreference,
        pageTransition: widget.preferences.pageTransition,
        builder: (_) => ServerHomePage(
          server: server,
          preferences: widget.preferences,
          sessionController: widget.sessionController,
        ),
      ),
    );
  }

  Future<void> _openLocalMedia() async {
    if (isWindowsDesktop) {
      _selectWindowsMediaWorkspace(_WindowsMediaWorkspace.local);
      return;
    }
    await _contentNavigator(context).push(
      CoveRoute<void>(
        preference: widget.preferences.motionPreference,
        pageTransition: widget.preferences.pageTransition,
        builder: (_) => LocalMediaPage(preferences: widget.preferences),
      ),
    );
  }

  Future<void> _openRemoteMedia({RemoteMediaProtocol? addProtocol}) async {
    if (isWindowsDesktop) {
      _selectWindowsMediaWorkspace(
        _WindowsMediaWorkspace.remote,
        addProtocol: addProtocol,
      );
      return;
    }
    await _contentNavigator(context).push(
      CoveRoute<void>(
        preference: widget.preferences.motionPreference,
        pageTransition: widget.preferences.pageTransition,
        builder: (_) => RemoteMediaPage(
          preferences: widget.preferences,
          initialAddProtocol: addProtocol,
        ),
      ),
    );
  }

  Future<void> _addLocalMedia() async {
    if (kIsWeb) return;
    final root = await pickLocalMediaRoot(context);
    if (root == null || !mounted) return;
    await _localMediaStateStore.writeLastRoot(root);
    if (!mounted) return;
    if (isWindowsDesktop) {
      _popWindowsContentRoute();
      setState(() {
        _localMediaRevision++;
        _windowsMediaCategory = CoveWindowsMediaCategory.files;
        _windowsMediaWorkspace = _WindowsMediaWorkspace.local;
        _pendingRemoteMediaAdd = null;
        _navigationVisible = true;
      });
      return;
    }
    setState(() => _localMediaRevision++);
  }

  Future<void> _showAddMediaSource() async {
    Widget buildSourcePicker(
      BuildContext context,
      ScrollController? scrollController,
    ) => CoveModalSheetContent(
        title: context.l10n.text('添加媒体源'),
        subtitle: context.l10n.text('选择要添加的媒体来源'),
        showDragHandle: MediaQuery.sizeOf(context).width < 720,
        scrollController: scrollController,
        content: Column(
          children: [
            _MediaSourceOption(
              icon: Image.asset(
                'assets/images/servers/emby.png',
                fit: BoxFit.contain,
              ),
              label: 'Emby',
              autofocus: true,
              onTap: () => Navigator.of(context).pop(_MediaSourceType.emby),
            ),
            const Divider(height: 1, indent: 74, endIndent: 16),
            _MediaSourceOption(
              icon: Image.asset(
                'assets/images/servers/jellyfin.png',
                fit: BoxFit.contain,
              ),
              label: 'Jellyfin',
              onTap: () => Navigator.of(context).pop(_MediaSourceType.jellyfin),
            ),
            const Divider(height: 1, indent: 74, endIndent: 16),
            if (!kIsWeb)
              _MediaSourceOption(
                icon: const Icon(Icons.folder_open_rounded, size: 32),
                label: context.l10n.text('本地文件夹'),
                onTap: () =>
                    Navigator.of(context).pop(_MediaSourceType.localMedia),
              ),
            if (!kIsWeb) const Divider(height: 1, indent: 74, endIndent: 16),
            _MediaSourceOption(
              icon: const Icon(Icons.cloud_outlined, size: 32),
              label: context.l10n.text('远程媒体'),
              onTap: () =>
                  Navigator.of(context).pop(_MediaSourceType.remoteMedia),
            ),
          ],
        ),
      );
    final selection = await showCoveAdaptiveSheet<_MediaSourceType>(
      context,
      barrierLabel: context.l10n.text('关闭添加媒体源'),
      builder: (context) => buildSourcePicker(context, null),
      snapBuilder: (context, controller) =>
          buildSourcePicker(context, controller),
    );
    if (!mounted) return;
    switch (selection) {
      case _MediaSourceType.emby:
        await _showAddServer(ServerKind.emby);
      case _MediaSourceType.jellyfin:
        await _showAddServer(ServerKind.jellyfin);
      case _MediaSourceType.localMedia:
        await _addLocalMedia();
      case _MediaSourceType.remoteMedia:
        await _openRemoteMedia();
      case null:
        break;
    }
  }

  Future<void> _showAddServer([ServerKind? initialKind]) async {
    if (!await _restoreSessionBeforeServerMutation()) return;
    if (!mounted) return;
    if (DeviceLayout.isTv(context)) {
      final mode = await showCoveDialog<_TvServerAddMode>(
        context,
        builder: (dialogContext) => CoveDialog(
          title: const Text('添加服务器'),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CoveInteractiveSurface(
                  autofocus: true,
                  semanticLabel: '用手机添加',
                  onTap: () =>
                      Navigator.pop(dialogContext, _TvServerAddMode.phone),
                  child: const ListTile(
                    leading: Icon(Icons.qr_code_2_rounded),
                    title: Text('用手机添加'),
                    subtitle: Text('扫描电视上的二维码，可一次添加多台服务器'),
                  ),
                ),
                const Divider(height: 1),
                CoveInteractiveSurface(
                  semanticLabel: '使用遥控器输入',
                  onTap: () =>
                      Navigator.pop(dialogContext, _TvServerAddMode.remote),
                  child: const ListTile(
                    leading: Icon(Icons.keyboard_alt_outlined),
                    title: Text('使用遥控器输入'),
                    subtitle: Text('填写地址、用户名和密码'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            CoveDialogAction(
              label: context.l10n.text('取消'),
              onPressed: () => Navigator.pop(dialogContext),
            ),
          ],
        ),
      );
      if (!mounted || mode == null) return;
      if (mode == _TvServerAddMode.phone) {
        await _showPhoneServerSetup();
        return;
      }
    }
    Widget buildServerKindPicker(
      BuildContext context,
      ScrollController? scrollController,
    ) => CoveModalSheetContent(
            title: context.l10n.text('选择服务器类型'),
            subtitle: context.l10n.text('选择要连接的媒体服务器'),
            showDragHandle: MediaQuery.sizeOf(context).width < 720,
            scrollController: scrollController,
            content: Column(
              children: [
                _MediaSourceOption(
                  icon: Image.asset(
                    'assets/images/servers/emby.png',
                    fit: BoxFit.contain,
                  ),
                  label: 'Emby',
                  description: context.l10n.text('功能丰富，可自部署的媒体服务器'),
                  autofocus: true,
                  onTap: () => Navigator.of(context).pop(ServerKind.emby),
                ),
                const Divider(height: 1, indent: 74, endIndent: 16),
                _MediaSourceOption(
                  icon: Image.asset(
                    'assets/images/servers/jellyfin.png',
                    fit: BoxFit.contain,
                  ),
                  label: 'Jellyfin',
                  description: context.l10n.text('免费开源，无会员限制'),
                  onTap: () => Navigator.of(context).pop(ServerKind.jellyfin),
                ),
              ],
            ),
          );
    final kind =
        initialKind ??
        await showCoveAdaptiveSheet<ServerKind>(
          context,
          barrierLabel: context.l10n.text('关闭选择服务器类型'),
          builder: (context) => buildServerKindPicker(context, null),
          snapBuilder: (context, controller) =>
              buildServerKindPicker(context, controller),
        );
    if (!mounted || kind == null) return;
    if (!isWindowsDesktop &&
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
      await _contentNavigator(context).push(
        CoveRoute<void>(
          preference: widget.preferences.motionPreference,
          pageTransition: widget.preferences.pageTransition,
          builder: (_) => LoginPage(
            sessionController: widget.sessionController,
            cupertinoPage: true,
            initialKind: kind,
          ),
        ),
      );
      return;
    }
    await showCoveDialog<void>(
      context,
      builder: (context) {
        if (isWindowsDesktop) {
          return LoginPage(
            sessionController: widget.sessionController,
            windowsDialog: true,
            initialKind: kind,
          );
        }
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 28,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: DeviceLayout.isTv(context) ? 680 : 440,
              maxHeight: DeviceLayout.isTv(context) ? 720 : double.infinity,
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: LoginPage(
                sessionController: widget.sessionController,
                embedded: true,
                initialKind: kind,
              ),
            ),
          ),
        );
      },
    );
  }

  Future<bool> _restoreSessionBeforeServerMutation() async {
    if (!widget.sessionController.hasRestoreFailure) return true;
    await widget.sessionController.restore();
    if (!mounted) return false;
    if (widget.sessionController.hasRestoreFailure) {
      _showError(context.l10n.text('无法读取服务器数据'));
      return false;
    }
    return true;
  }

  void _showError(String message) {
    showCoveFeedback(context, message, severity: CoveFeedbackSeverity.error);
  }

  Future<void> _showBatchImport() async {
    if (!await _restoreSessionBeforeServerMutation()) return;
    if (!mounted) return;
    if (DeviceLayout.isTv(context)) {
      await _showPhoneServerSetup();
      return;
    }
    final input = TextEditingController();
    final raw = await showCoveDialog<String>(
      context,
      builder: (context) => CoveDialog(
        title: Text(context.l10n.text('批量添加服务器')),
        content: SizedBox(
          width: 480,
          child: CoveTextField(
            controller: input,
            minLines: 5,
            maxLines: 10,
            placeholder: context.l10n.text(
              '地址 | 用户名 | 密码 | 类型\nhttps://emby.example.com | alice | password | emby',
            ),
          ),
        ),
        actions: [
          CoveDialogAction(
            label: context.l10n.text('取消'),
            onPressed: () => Navigator.pop(context),
          ),
          CoveDialogAction(
            label: context.l10n.text('预览导入'),
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(context, input.text),
          ),
        ],
      ),
    );
    input.dispose();
    if (raw == null) return;
    final parsed = parseBatchServers(raw);
    final drafts = parsed
        .where((entry) => entry.isValid)
        .map((entry) => entry.draft!)
        .toList();
    if (drafts.isEmpty) {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('没有可导入的服务器，请检查文本格式'),
          severity: CoveFeedbackSeverity.warning,
        );
      }
      return;
    }
    if (!mounted) return;
    final confirmed = await showCoveDialog<bool>(
      context,
      builder: (context) => CoveDialog(
        title: Text(
          context.l10n.format('确认导入 {count} 个服务器', {'count': drafts.length}),
        ),
        content: SizedBox(
          width: 480,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final draft in drafts)
                ListTile(
                  leading: Icon(
                    draft.kind == ServerKind.emby
                        ? Icons.video_library_outlined
                        : Icons.cloud_outlined,
                  ),
                  title: Text(draft.url),
                  subtitle: Text('${draft.username} · ${draft.kind.name}'),
                ),
              for (final invalid in parsed.where((entry) => !entry.isValid))
                ListTile(
                  leading: const Icon(Icons.error_outline),
                  title: Text(context.l10n.text('已跳过无效条目')),
                  subtitle: Text(invalid.error!),
                ),
            ],
          ),
        ),
        actions: [
          CoveDialogAction(
            label: context.l10n.text('取消'),
            onPressed: () => Navigator.pop(context, false),
          ),
          CoveDialogAction(
            label: context.l10n.text('开始验证并导入'),
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final results = await widget.sessionController.importBatch(drafts);
    if (!mounted) return;
    final failures = results.where((result) => !result.isSuccess).length;
    showCoveFeedback(
      context,
      failures == 0
          ? context.l10n.format('已导入 {count} 个服务器', {'count': results.length})
          : context.l10n.format('已导入 {success} 个，{failures} 个未能连接', {
              'success': results.length - failures,
              'failures': failures,
            }),
      severity: failures == 0
          ? CoveFeedbackSeverity.success
          : CoveFeedbackSeverity.warning,
    );
  }

  Future<void> _showPhoneServerSetup() async {
    await _contentNavigator(context).push(
      CoveRoute<void>(
        preference: widget.preferences.motionPreference,
        pageTransition: widget.preferences.pageTransition,
        builder: (_) =>
            ServerSetupPage(sessionController: widget.sessionController),
      ),
    );
  }

  Future<void> _showServerEditor(
    Server server, {
    bool reauthenticate = false,
  }) async {
    final savedPassword = await widget.sessionController.savedPassword(server);
    if (!mounted) return;
    if (!isWindowsDesktop &&
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
      await _contentNavigator(context).push(
        CoveRoute<void>(
          preference: widget.preferences.motionPreference,
          pageTransition: widget.preferences.pageTransition,
          builder: (_) => LoginPage(
            sessionController: widget.sessionController,
            cupertinoPage: true,
            initialServer: server,
            reauthenticate: reauthenticate,
            initialSavedPassword: savedPassword,
            savedPasswordLoaded: true,
          ),
        ),
      );
      return;
    }
    await showCoveDialog<void>(
      context,
      builder: (context) {
        if (isWindowsDesktop) {
          return LoginPage(
            sessionController: widget.sessionController,
            windowsDialog: true,
            initialServer: server,
            reauthenticate: reauthenticate,
            initialSavedPassword: savedPassword,
            savedPasswordLoaded: true,
          );
        }
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 28,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440, maxHeight: 680),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: LoginPage(
                sessionController: widget.sessionController,
                embedded: true,
                initialServer: server,
                reauthenticate: reauthenticate,
                initialSavedPassword: savedPassword,
                savedPasswordLoaded: true,
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _openServerConfiguration(Server server) async {
    await _contentNavigator(context).push(
      CoveRoute<void>(
        preference: widget.preferences.motionPreference,
        pageTransition: widget.preferences.pageTransition,
        builder: (_) => ServerConfigurationPage(
          server: server,
          sessionController: widget.sessionController,
          preferences: widget.preferences,
        ),
      ),
    );
  }

  Future<void> _showServerStatistics(Server server) async {
    await showServerLibraryStatisticsDialog(context, server);
  }

  Future<void> _copyServerAddress(Server server) async {
    await Clipboard.setData(ClipboardData(text: server.url));
    if (mounted) {
      showCoveFeedback(context, context.l10n.text('服务器地址已复制'));
    }
  }

  Future<void> _moveWindowsServer(Server server, int offset) async {
    final servers = widget.sessionController.servers;
    final sourceIndex = servers.indexWhere((item) => item.id == server.id);
    final targetIndex = sourceIndex + offset;
    if (sourceIndex < 0 || targetIndex < 0 || targetIndex >= servers.length) {
      return;
    }
    await widget.sessionController.reorderServers(
      sourceId: server.id,
      targetId: servers[targetIndex].id,
    );
  }

  Future<void> _refreshServer(Server server) async {
    final password = await widget.sessionController.savedPassword(server);
    if (!mounted) return;
    if (password == null) {
      await _showServerEditor(server, reauthenticate: true);
      return;
    }
    try {
      await widget.sessionController.updateCredentials(
        server,
        kind: server.kind,
        serverUrl: server.originUrl,
        username: server.userName,
        password: password,
      );
      if (mounted) {
        showCoveFeedback(context, context.l10n.text('重新登录成功'));
      }
    } on ServerAuthenticationException catch (error) {
      if (mounted) _showError(context.l10n.text(error.message));
    } on Object {
      if (mounted) _showError(context.l10n.text('网络异常，无法连接服务器'));
    }
  }

  Future<void> _showNoteEditor(Server server) async {
    final note = TextEditingController(text: server.note);
    final saved = await showCoveDialog<bool>(
      context,
      builder: (context) {
        final width = math.min(360.0, MediaQuery.sizeOf(context).width - 96);
        return CoveDialog(
          title: Text(context.l10n.text('修改备注')),
          content: SizedBox(
            width: width,
            child: CoveTextField(
              controller: note,
              label: context.l10n.text('备注'),
              maxLength: 24,
              autofocus: true,
            ),
          ),
          actions: [
            CoveDialogAction(
              label: context.l10n.text('取消'),
              onPressed: () => Navigator.pop(context),
            ),
            CoveDialogAction(
              label: context.l10n.text('保存'),
              tone: CoveButtonTone.filled,
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
        );
      },
    );
    if (saved == true) {
      await widget.sessionController.updateMetadata(
        server,
        note: note.text,
        routeName: server.routeName,
      );
    }
    note.dispose();
  }

  Future<void> _showServerFolderEditor(Server server) async {
    final folder = TextEditingController(
      text: widget.preferences.serverFolder(server.id) ?? '',
    );
    final saved = await showCoveDialog<bool>(
      context,
      builder: (context) => CoveDialog(
        title: Text(context.l10n.text('设置服务器文件夹')),
        content: SizedBox(
          width: math.min(360.0, MediaQuery.sizeOf(context).width - 96),
          child: CoveTextField(
            controller: folder,
            label: context.l10n.text('文件夹名称'),
            placeholder: context.l10n.text('例如：公益服、付费服、保号服'),
            helperText: context.l10n.text('留空即可移出文件夹'),
            maxLength: 32,
            autofocus: true,
          ),
        ),
        actions: [
          CoveDialogAction(
            label: context.l10n.text('取消'),
            onPressed: () => Navigator.pop(context),
          ),
          CoveDialogAction(
            label: context.l10n.text('保存'),
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (saved == true) {
      await widget.preferences.setServerFolder(server.id, folder.text);
    }
    folder.dispose();
  }

  Future<void> _openServerRoutes(Server server) async {
    if (isWindowsDesktop) {
      await showCoveDialog<Server>(
        context,
        builder: (_) => ServerRoutesPage(
          server: server,
          sessionController: widget.sessionController,
          dialog: true,
        ),
      );
      return;
    }
    if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
      await showCoveAdaptiveSheet<Server>(
        context,
        builder: (_) => ServerRoutesPage(
          server: server,
          sessionController: widget.sessionController,
          sheet: true,
        ),
      );
      return;
    }
    await _contentNavigator(context).push(
      CoveRoute<void>(
        preference: widget.preferences.motionPreference,
        pageTransition: widget.preferences.pageTransition,
        builder: (_) => ServerRoutesPage(
          server: server,
          sessionController: widget.sessionController,
        ),
      ),
    );
  }

  Future<void> _changeServerIcon(Server server) async {
    final String? icon;
    if (isWindowsDesktop) {
      icon = await showCoveDialog<String>(
        context,
        builder: (_) => ServerIconPage(server: server),
      );
    } else if (CoveDesignSystemScope.of(context) ==
        CoveInterfaceStyle.cupertino) {
      icon = await showCoveAdaptiveSheet<String>(
        context,
        builder: (_) => ServerIconPage(server: server, cupertinoSheet: true),
      );
    } else {
      icon = await _contentNavigator(context).push<String>(
        CoveRoute<String>(
          preference: widget.preferences.motionPreference,
          pageTransition: widget.preferences.pageTransition,
          builder: (_) => ServerIconPage(server: server),
        ),
      );
    }
    if (icon != null) await widget.sessionController.updateIcon(server, icon);
  }

  Future<void> _handleWindowsServerAction(
    Server server,
    _WindowsServerMenuAction action,
  ) async {
    switch (action) {
      case _WindowsServerMenuAction.edit:
        await _showServerEditor(server);
      case _WindowsServerMenuAction.icon:
        await _changeServerIcon(server);
      case _WindowsServerMenuAction.configuration:
        await _openServerConfiguration(server);
      case _WindowsServerMenuAction.statistics:
        await _showServerStatistics(server);
      case _WindowsServerMenuAction.routes:
        await _openServerRoutes(server);
      case _WindowsServerMenuAction.reauthenticate:
        await _refreshServer(server);
      case _WindowsServerMenuAction.copyAddress:
        await _copyServerAddress(server);
      case _WindowsServerMenuAction.note:
        await _showNoteEditor(server);
      case _WindowsServerMenuAction.folder:
        await _showServerFolderEditor(server);
      case _WindowsServerMenuAction.private:
        await widget.sessionController.setPrivate(server, !server.isPrivate);
      case _WindowsServerMenuAction.password:
        await _changePassword(server);
      case _WindowsServerMenuAction.moveUp:
        await _moveWindowsServer(server, -1);
      case _WindowsServerMenuAction.moveDown:
        await _moveWindowsServer(server, 1);
      case _WindowsServerMenuAction.delete:
        await _deleteServer(server);
    }
  }

  Future<void> _changePassword(Server server) async {
    if (server.kind != ServerKind.emby) {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('当前仅支持 Emby 修改密码'),
          severity: CoveFeedbackSeverity.warning,
        );
      }
      return;
    }
    final current = TextEditingController();
    final next = TextEditingController();
    final confirmed = await showCoveDialog<bool>(
      context,
      builder: (context) => CoveDialog(
        title: Text(context.l10n.text('修改密码')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CoveTextField(
              controller: current,
              obscureText: true,
              label: context.l10n.text('当前密码'),
            ),
            const SizedBox(height: 12),
            CoveTextField(
              controller: next,
              obscureText: true,
              label: context.l10n.text('新密码'),
            ),
          ],
        ),
        actions: [
          CoveDialogAction(
            label: context.l10n.text('取消'),
            onPressed: () => Navigator.pop(context),
          ),
          CoveDialogAction(
            label: context.l10n.text('保存'),
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (confirmed == true && current.text.isNotEmpty && next.text.isNotEmpty) {
      try {
        await widget.sessionController.changePassword(
          server,
          currentPassword: current.text,
          newPassword: next.text,
        );
        if (mounted) {
          showCoveFeedback(context, context.l10n.text('密码已修改'));
        }
      } on ServerAuthenticationException catch (error) {
        if (mounted) _showError(context.l10n.text(error.message));
      } on Object {
        if (mounted) _showError(context.l10n.text('网络异常，无法连接服务器'));
      }
    }
    current.dispose();
    next.dispose();
  }

  Future<void> _deleteServer(Server server) async {
    final confirmed = await showCoveDialog<bool>(
      context,
      builder: (context) => CoveDialog(
        title: Text(context.l10n.text('删除服务器')),
        content: Text(
          context.l10n.format('删除 {name} 后无法恢复。', {'name': server.displayName}),
        ),
        actions: [
          CoveDialogAction(
            label: context.l10n.text('取消'),
            onPressed: () => Navigator.pop(context, false),
          ),
          CoveDialogAction(
            label: context.l10n.text('删除'),
            tone: CoveButtonTone.destructive,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.preferences.setServerFolder(server.id, null);
      await widget.preferences.removeServerMediaPreferences(server.id);
      await widget.preferences.setCupertinoSourceHomePage(server.id, null);
      final pageSelection = widget.preferences.cupertinoHomePageSelection;
      if (pageSelection?.type == CupertinoHomePageSelectionType.server &&
          pageSelection?.id == server.id) {
        await widget.preferences.setCupertinoHomePageSelection(null);
      }
      await widget.sessionController.remove(server);
    }
  }

  Widget _buildWindowsShell(
    BuildContext context, {
    required int selectedTab,
    required List<CoveNavigationDestination> destinations,
    required Server? server,
    required CoveWindowsMediaCategory mediaCategory,
    required _WindowsMediaWorkspace mediaWorkspace,
    required Widget stage,
  }) {
    final allServers = widget.sessionController.servers;
    final servers = [
      for (final item in widget.sessionController.servers)
        if (widget.preferences.showPrivateServers || !item.isPrivate)
          CoveWindowsServerDestination(
            id: item.id,
            onMoveBeforeOrAfter: (sourceId) => unawaited(
              widget.sessionController.reorderServers(
                sourceId: sourceId,
                targetId: item.id,
              ),
            ),
            label: item.displayName,
            subtitle: switch (widget.sessionController.serverReachability(
              item,
            )) {
              true => context.l10n.text('在线'),
              false => context.l10n.text(
                widget.sessionController.loginExpired(item) ? '登录已失效' : '离线',
              ),
              null => context.l10n.text('检测中'),
            },
            tooltip: widget.sessionController.loginExpired(item)
                ? context.l10n.text('登录已过期，请重新登录')
                : widget.sessionController.serverReachability(item) == false
                ? context.l10n.text('连接失败')
                : item.hostName,
            reachable: widget.sessionController.serverReachability(item),
            menuActions: _windowsServerMenuActions(
              context,
              item,
              canMoveUp:
                  allServers.indexWhere((server) => server.id == item.id) > 0,
              canMoveDown:
                  allServers.indexWhere((server) => server.id == item.id) <
                  allServers.length - 1,
              onAction: (action) =>
                  unawaited(_handleWindowsServerAction(item, action)),
            ),
            selected:
                mediaCategory == CoveWindowsMediaCategory.online &&
                server?.id == item.id,
            icon: _ServerAvatar(server: item, size: 20),
            onSelected: () => _openServer(item),
          ),
    ];
    final content = CoveWindowsContentNavigator(
      navigatorKey: _windowsContentNavigatorKey,
      observers: [_windowsBackObserver],
      child: stage,
      onGenerateRoute: (settings) => AppRoutes.onGenerateRoute(
        settings,
        widget.sessionController,
        widget.preferences,
        nestedWindows: true,
      ),
    );
    void search(String query) {
      final currentServerScope = server != null && selectedTab <= 1;
      _contentNavigator(context).push(
        CoveRoute<void>(
          preference: widget.preferences.motionPreference,
          pageTransition: widget.preferences.pageTransition,
          builder: (_) => currentServerScope
              ? SearchPage(
                  server: server,
                  servers: widget.sessionController.servers,
                  initialQuery: query,
                )
              : AggregateSearchPage(
                  servers: widget.sessionController.servers,
                  initialQuery: query,
                  searchHistoryEnabled: widget.preferences.searchHistoryEnabled,
                ),
        ),
      );
    }

    final brand = ClipRSuperellipse(
      borderRadius: BorderRadius.circular(5),
      child: Image.asset(
        'assets/images/cove_logo.jpg',
        width: 22,
        height: 22,
        fit: BoxFit.cover,
      ),
    );
    final hasActiveServerSection = server != null && destinations.length >= 4;
    final fluentDestinations = hasActiveServerSection
        ? <CoveNavigationDestination>[destinations[2], destinations.last]
        : destinations;
    final fluentSelectedIndex = mediaCategory == CoveWindowsMediaCategory.files
        ? null
        : hasActiveServerSection
        ? switch (selectedTab) {
            2 => 0,
            3 => 1,
            _ => null,
          }
        : selectedTab;
    return CoveWindowsNavigationView(
      selectedIndex: fluentSelectedIndex,
      onSelected: hasActiveServerSection
          ? (index) => _selectTab(index == 0 ? 2 : 3)
          : _selectTab,
      destinations: fluentDestinations,
      title: 'CovePlayer',
      footerDestination: fluentDestinations.last,
      canNavigateBack: _windowsCanPop,
      onNavigateBack: () {
        final nav = _windowsContentNavigatorKey.currentState;
        if (nav != null && nav.canPop()) nav.pop();
      },
      mediaCategory: mediaCategory,
      onMediaCategoryChanged: _selectWindowsMediaCategory,
      servers: servers,
      serverSectionLabel: server == null
          ? null
          : '${server.displayName} ${context.l10n.text('分区')}',
      serverSectionDestinations: server == null
          ? const []
          : [
              CoveWindowsServerSectionDestination(
                id: 'home',
                label: context.l10n.text('首页'),
                icon: Icons.home_outlined,
                selected:
                    mediaCategory == CoveWindowsMediaCategory.online &&
                    _activeWindowsLibrary == null &&
                    selectedTab == 0,
                onSelected: () => _selectTab(0),
              ),
              CoveWindowsServerSectionDestination(
                id: 'favorites',
                label: context.l10n.text('我的收藏'),
                icon: Icons.favorite_border,
                selected:
                    mediaCategory == CoveWindowsMediaCategory.online &&
                    selectedTab == 1,
                onSelected: () => _selectTab(1),
              ),
              if (_libraryServer?.id == server.id &&
                  _libraryServer?.url == server.url &&
                  _libraryServer?.userId == server.userId)
                for (final library in server.arrangeLibraries(
                  _windowsLibraries, (item) => item.id,
                ))
                  CoveWindowsServerSectionDestination(
                    id: 'library-${library.id}',
                    label: library.title,
                    icon: switch (library.collectionType?.toLowerCase()) {
                      'movies' => Icons.movie_outlined,
                      'tvshows' => Icons.live_tv_outlined,
                      'music' => Icons.music_note_outlined,
                      'boxsets' => Icons.collections_bookmark_outlined,
                      _ => Icons.video_library_outlined,
                    },
                    selected: _activeWindowsLibrary == library.id,
                    onSelected: () {
                      _selectTab(0);
                      _contentNavigator(context).pushNamed(
                        AppRoutes.library,
                        arguments: ServerLibraryArguments(server: server, library: library),
                      );
                    },
                  ),
            ],
      mediaSourceSectionLabel: context.l10n.text('服务列表'),
      mediaSourceDestinations: [
        CoveWindowsMediaSourceDestination(
          id: 'local',
          label: context.l10n.text('本地媒体'),
          icon: Icons.folder_outlined,
          selected:
              mediaCategory == CoveWindowsMediaCategory.files &&
              mediaWorkspace == _WindowsMediaWorkspace.local,
          onSelected: () => unawaited(_openLocalMedia()),
        ),
        CoveWindowsMediaSourceDestination(
          id: 'remote',
          label: context.l10n.text('远程媒体'),
          icon: Icons.cloud_outlined,
          selected:
              mediaCategory == CoveWindowsMediaCategory.files &&
              mediaWorkspace == _WindowsMediaWorkspace.remote,
          onSelected: () => unawaited(_openRemoteMedia()),
        ),
      ],
      onlineMediaActions: [
        CoveMenuAction(
          label: 'Emby',
          icon: Icons.dns_outlined,
          onPressed: () => unawaited(_showAddServer(ServerKind.emby)),
        ),
        CoveMenuAction(
          label: 'Jellyfin',
          icon: Icons.dns_outlined,
          onPressed: () => unawaited(_showAddServer(ServerKind.jellyfin)),
        ),
        CoveMenuAction(
          label: context.l10n.text('批量添加服务器'),
          icon: Icons.playlist_add_rounded,
          onPressed: () => unawaited(_showBatchImport()),
        ),
        CoveMenuAction(
          label: context.l10n.text(
            widget.preferences.showPrivateServers ? '隐藏私密服务器' : '显示私密服务器',
          ),
          icon: widget.preferences.showPrivateServers
              ? Icons.lock_outline_rounded
              : Icons.lock_open_rounded,
          selected: widget.preferences.showPrivateServers,
          onPressed: () => unawaited(
            widget.preferences.setShowPrivateServers(
              !widget.preferences.showPrivateServers,
            ),
          ),
        ),
      ],
      fileServiceActions: [
        CoveMenuAction(
          label: context.l10n.text('本地文件夹'),
          icon: Icons.create_new_folder_outlined,
          onPressed: () => unawaited(_addLocalMedia()),
        ),
        CoveMenuAction(
          label: 'WebDAV',
          icon: Icons.cloud_outlined,
          onPressed: () => unawaited(
            _openRemoteMedia(addProtocol: RemoteMediaProtocol.webDav),
          ),
        ),
        if (!kIsWeb)
          CoveMenuAction(
            label: 'SMB',
            icon: Icons.storage_outlined,
            onPressed: () => unawaited(
              _openRemoteMedia(addProtocol: RemoteMediaProtocol.smb),
            ),
          ),
      ],
      onSearch: mediaCategory == CoveWindowsMediaCategory.online
          ? search
          : null,
      searchPlaceholder: mediaCategory == CoveWindowsMediaCategory.online
          ? server != null && selectedTab <= 1
                ? context.l10n.format('搜索 {server}', {
                    'server': server.displayName,
                  })
                : context.l10n.text('搜索全部服务器')
          : null,
      commandActions: [
        CoveWindowsCommandAction(
          id: 'toggle-theme',
          label: context.l10n.text(
            Theme.of(context).brightness == Brightness.dark
                ? '切换为浅色主题'
                : '切换为深色主题',
          ),
          subtitle: context.l10n.text('外观与明暗模式'),
          icon: Theme.of(context).brightness == Brightness.dark
              ? Icons.light_mode_outlined
              : Icons.dark_mode_outlined,
          onSelected: () {
            final next = Theme.of(context).brightness == Brightness.dark
                ? ThemeMode.light
                : ThemeMode.dark;
            unawaited(widget.preferences.setThemeMode(next));
          },
        ),
        CoveWindowsCommandAction(
          id: 'toggle-engine',
          label: context.l10n.text(
            widget.preferences.playerEngine == PlayerEnginePreference.mdk
                ? '切换默认播放内核为 MPV'
                : '切换默认播放内核为 MDK',
          ),
          subtitle:
              '${context.l10n.text('当前默认')}: ${widget.preferences.playerEngine == PlayerEnginePreference.mdk ? 'MDK' : 'MPV'}',
          icon: Icons.swap_horiz_rounded,
          onSelected: () {
            final next =
                widget.preferences.playerEngine == PlayerEnginePreference.mdk
                ? PlayerEnginePreference.mpv
                : PlayerEnginePreference.mdk;
            unawaited(widget.preferences.setPlayerEngine(next));
          },
        ),
      ],
      leading: brand,
      child: NotificationListener<WindowsLibrariesLoaded>(
        onNotification: (event) {
          if (server?.id != event.server.id) return false;
          if (event.authorized != null) {
            widget.sessionController.reportLibraryAccess(
              event.server, authorized: event.authorized!,
            );
          }
          setState(() {
            _libraryServer = event.server;
            _windowsLibraries = event.items ?? const [];
          });
          return true;
        },
        child: NotificationListener<WindowsLoginRequested>(
          onNotification: (event) {
            if (server?.id != event.server.id) return false;
            _popWindowsContentRoute();
            unawaited(_refreshServer(event.server));
            return true;
          },
          child: content,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        widget.preferences,
        widget.sessionController,
      ]),
      builder: (context, _) {
        final windowsServer =
            isWindowsDesktop && widget.sessionController.servers.isNotEmpty
            ? widget.sessionController.activeServer ??
                  widget.sessionController.servers.first
            : null;
        final hasWindowsFavorites = isWindowsDesktop && windowsServer != null;
        final mediaLibrariesPage = _MediaLibraries(
          session: widget.sessionController,
          preferences: widget.preferences,
          localMediaRevision: _localMediaRevision,
          onOpen: _openServer,
          onAdd: _showAddMediaSource,
          onBatchImport: _showBatchImport,
          onReauthenticate: _refreshServer,
          onRoutes: _openServerRoutes,
          onIcon: _changeServerIcon,
          onNote: _showNoteEditor,
          onFolder: _showServerFolderEditor,
          onPrivate: widget.sessionController.setPrivate,
          onPassword: _changePassword,
          onEdit: _showServerEditor,
          onDelete: _deleteServer,
          onLocalMedia: _openLocalMedia,
          onRemoteMedia: _openRemoteMedia,
        );
        final useCupertinoRoot =
            !DeviceLayout.isTv(context) &&
            widget.preferences.visualStyle == AppVisualStyle.cupertino;
        final pages = isWindowsDesktop
            ? [
                if (windowsServer != null)
                  ServerHomePage(
                    key: ValueKey('windows-server-home-${windowsServer.id}'),
                    server: windowsServer,
                    preferences: widget.preferences,
                    sessionController: widget.sessionController,
                    embedWindowsNavigation: true,
                  )
                else
                  mediaLibrariesPage,
                if (hasWindowsFavorites)
                  FavoritesPage(
                    key: ValueKey('windows-favorites-${windowsServer.id}'),
                    server: windowsServer,
                  ),
                AggregateHomePage(sessionController: widget.sessionController),
                _SettingsTab(
                  preferences: widget.preferences,
                  sessionController: widget.sessionController,
                ),
              ]
            : useCupertinoRoot
            ? [
                AggregateHomePage(sessionController: widget.sessionController),
                _WatchingTab(
                  sessionController: widget.sessionController,
                  onAdd: _showAddMediaSource,
                ),
                mediaLibrariesPage,
                _SettingsTab(
                  preferences: widget.preferences,
                  sessionController: widget.sessionController,
                ),
              ]
            : [
                mediaLibrariesPage,
                AggregateHomePage(sessionController: widget.sessionController),
                _SettingsTab(
                  preferences: widget.preferences,
                  sessionController: widget.sessionController,
                ),
              ];
        final selectedTab = _tab.clamp(0, pages.length - 1).toInt();
        if (useCupertinoRoot) {
          return CupertinoHomeShell(
            session: widget.sessionController,
            preferences: widget.preferences,
            initialTab: selectedTab,
            onTabChanged: _selectTab,
            settings: pages.last,
            onAdd: _showAddMediaSource,
            onAddServer: _showAddServer,
            onBatchImport: _showBatchImport,
            onAddLocal: _addLocalMedia,
            onLocal: _openLocalMedia,
            onRemote: _openRemoteMedia,
            onEditServer: _showServerEditor,
            onChangeServerIcon: _changeServerIcon,
            onShowServerStatistics: _showServerStatistics,
            onServerRoutes: _openServerRoutes,
            onChangeServerPassword: _changePassword,
            onReauthenticate: _refreshServer,
            onNote: _showNoteEditor,
            onFolder: _showServerFolderEditor,
            onPrivate: widget.sessionController.setPrivate,
            onDeleteServer: _deleteServer,
          );
        }
        final sidebar = DeviceLayout.useSidebar(
          context,
          widget.preferences.navigationMode,
        );
        final floating =
            !sidebar &&
            widget.preferences.bottomNavigationStyle ==
                AppBottomNavigationStyle.floating;
        final destinations = isWindowsDesktop
            ? [
                CoveNavigationDestination(
                  icon: isWindowsDesktop
                      ? Icons.home_outlined
                      : Icons.video_library_outlined,
                  selectedIcon: isWindowsDesktop
                      ? Icons.home
                      : Icons.video_library,
                  label: isWindowsDesktop
                      ? context.l10n.text('首页')
                      : context.l10n.text('媒体库'),
                ),
                if (hasWindowsFavorites)
                  CoveNavigationDestination(
                    icon: Icons.favorite_border,
                    selectedIcon: Icons.favorite,
                    label: context.l10n.text('我的收藏'),
                  ),
                CoveNavigationDestination(
                  icon: Icons.travel_explore_outlined,
                  selectedIcon: Icons.travel_explore,
                  label: context.l10n.text('聚合视界'),
                ),
                CoveNavigationDestination(
                  icon: Icons.settings_outlined,
                  selectedIcon: Icons.settings,
                  label: context.l10n.text('设置'),
                ),
              ]
            : [
                CoveNavigationDestination(
                  icon: Icons.video_library_outlined,
                  selectedIcon: Icons.video_library,
                  label: context.l10n.text('媒体库'),
                ),
                CoveNavigationDestination(
                  icon: Icons.travel_explore_outlined,
                  selectedIcon: Icons.travel_explore,
                  label: context.l10n.text('聚合视界'),
                ),
                CoveNavigationDestination(
                  icon: Icons.settings_outlined,
                  selectedIcon: Icons.settings,
                  label: context.l10n.text('设置'),
                ),
              ];
        if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
          return CupertinoTabScaffold(
            tabBar: CupertinoTabBar(
              currentIndex: selectedTab,
              onTap: _selectTab,
              items: [
                for (final destination in destinations)
                  BottomNavigationBarItem(
                    icon: Icon(destination.icon),
                    activeIcon: Icon(destination.selectedIcon),
                    label: destination.label,
                  ),
              ],
            ),
            tabBuilder: (context, index) => pages[index],
          );
        }
        final tabStage = CoveTabStage(
          selectedIndex: selectedTab,
          children: pages,
        );
        final stage =
            isWindowsDesktop &&
                _windowsMediaCategory == CoveWindowsMediaCategory.files
            ? switch (_windowsMediaWorkspace) {
                _WindowsMediaWorkspace.local => LocalMediaPage(
                  key: ValueKey('windows-local-media-$_localMediaRevision'),
                  preferences: widget.preferences,
                  stateStore: _localMediaStateStore,
                ),
                _WindowsMediaWorkspace.remote => RemoteMediaPage(
                  preferences: widget.preferences,
                  initialAddProtocol: _pendingRemoteMediaAdd,
                  onInitialAddHandled: _consumeRemoteMediaAdd,
                ),
              }
            : tabStage;
        final navigationBottomInset =
            CoveFloatingNavigationInsets.bottomPaddingFor(
              context,
              style: widget.preferences.bottomNavigationStyle,
              destinations: destinations,
            );
        return Scaffold(
          extendBody: floating,
          body: NotificationListener<ScrollNotification>(
            onNotification: _handleNavigationScroll,
            child: CoveFloatingNavigationInsets(
              bottom: sidebar ? 0 : navigationBottomInset,
              child: sidebar
                  ? SafeArea(
                      child: isWindowsDesktop
                          ? _buildWindowsShell(
                              context,
                              selectedTab: selectedTab,
                              destinations: destinations,
                              server: windowsServer,
                              mediaCategory: _windowsMediaCategory,
                              mediaWorkspace: _windowsMediaWorkspace,
                              stage: stage,
                            )
                          : Row(
                              children: [
                                CoveNavigationRail(
                                  selectedIndex: selectedTab,
                                  onSelected: _selectTab,
                                  leading: const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 24),
                                    child: Icon(
                                      Icons.play_circle_fill,
                                      size: 36,
                                    ),
                                  ),
                                  destinations: destinations,
                                ),
                                const VerticalDivider(width: 1),
                                Expanded(child: stage),
                              ],
                            ),
                    )
                  : SafeArea(
                      bottom: false,
                      child: SizedBox.expand(child: stage),
                    ),
            ),
          ),
          // The floating style extends page paint behind the transparent
          // navigation slot; root scrollables consume navigationBottomInset
          // so their final content still stops above the pill.
          bottomNavigationBar: sidebar
              ? null
              : CoveNavigationBar(
                  selectedIndex: selectedTab,
                  onSelected: _selectTab,
                  style: widget.preferences.bottomNavigationStyle,
                  destinations: destinations,
                  visible:
                      !floating ||
                      !widget.preferences.autoHideBottomNavigation ||
                      _navigationVisible,
                ),
        );
      },
    );
  }
}

class _WatchingTab extends StatelessWidget {
  const _WatchingTab({required this.sessionController, required this.onAdd});

  final SessionController sessionController;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final server =
        sessionController.activeServer ?? sessionController.servers.firstOrNull;
    if (server != null) {
      return WatchingPage(server: server);
    }
    return CovePageScaffold(
      title: context.l10n.text('观看'),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.l10n.text('添加媒体来源后，这里会显示继续观看和历史记录'),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              CoveButton(
                onPressed: onAdd,
                icon: const Icon(Icons.add),
                child: Text(context.l10n.text('添加媒体来源')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _LibraryMenuAction {
  search,
  sortDefault,
  sortLastOpened,
  grid,
  list,
  showUserName,
  showLastOpened,
  showPrivate,
  showStatistics,
  batchImport,
}

enum _MediaSourceType { emby, jellyfin, localMedia, remoteMedia }

enum _TvServerAddMode { phone, remote }

enum _WindowsMediaWorkspace { local, remote }

class _MediaSourceOption extends StatelessWidget {
  const _MediaSourceOption({
    required this.icon,
    required this.label,
    required this.onTap,
    this.description,
    this.autofocus = false,
  });

  final Widget icon;
  final String label;
  final VoidCallback onTap;
  final String? description;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CoveInteractiveSurface(
      onTap: onTap,
      autofocus: autofocus,
      semanticLabel: label,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: SizedBox.square(dimension: 42, child: Center(child: icon)),
        title: Text(
          label,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
        subtitle: description == null
            ? null
            : Text(
                description!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
      ),
    );
  }
}

class _ServerFolderBar extends StatelessWidget {
  const _ServerFolderBar({
    required this.folders,
    required this.selectedFolder,
    required this.onSelected,
  });

  final List<String> folders;
  final String? selectedFolder;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          CoveSelectionChip(
            label: context.l10n.text('全部服务器'),
            selected: selectedFolder == null,
            onPressed: () => onSelected(null),
          ),
          for (final folder in folders) ...[
            const SizedBox(width: 8),
            CoveSelectionChip(
              label: folder,
              selected: selectedFolder == folder,
              onPressed: () => onSelected(folder),
            ),
          ],
        ],
      ),
    ),
  );
}

class _ServerFolderBarDelegate extends SliverPersistentHeaderDelegate {
  const _ServerFolderBarDelegate({
    required this.folders,
    required this.selectedFolder,
    required this.onSelected,
  });

  final List<String> folders;
  final String? selectedFolder;
  final ValueChanged<String?> onSelected;

  @override
  double get minExtent => 56;

  @override
  double get maxExtent => 56;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => Material(
    color: Theme.of(context).scaffoldBackgroundColor,
    child: _ServerFolderBar(
      folders: folders,
      selectedFolder: selectedFolder,
      onSelected: onSelected,
    ),
  );

  @override
  bool shouldRebuild(covariant _ServerFolderBarDelegate oldDelegate) =>
      folders != oldDelegate.folders ||
      selectedFolder != oldDelegate.selectedFolder;
}

/// Keeps the library actions identical across compact and wide layouts.
class _LibraryOptionsButton extends StatelessWidget {
  const _LibraryOptionsButton({
    required this.preferences,
    required this.onAction,
    required this.onShowOptions,
  });

  final AppPreferences preferences;
  final Future<void> Function(_LibraryMenuAction action) onAction;
  final Future<void> Function() onShowOptions;

  @override
  Widget build(BuildContext context) {
    final tooltip = context.l10n.text('更多选项');
    if (MediaQuery.sizeOf(context).width < 720 &&
        CoveDesignSystemScope.of(context) != CoveInterfaceStyle.material3) {
      return IconButton(
        tooltip: tooltip,
        onPressed: onShowOptions,
        icon: const Icon(Icons.more_horiz_rounded),
      );
    }
    final actions = [
      CoveMenuAction(
        onPressed: () => onAction(_LibraryMenuAction.search),
        icon: Icons.search_rounded,
        label: _libraryMenuActionLabel(context, _LibraryMenuAction.search),
      ),
      CoveMenuAction(
        onPressed: () => onAction(
          preferences.serverListSort == ServerListSort.defaultOrder
              ? _LibraryMenuAction.sortLastOpened
              : _LibraryMenuAction.sortDefault,
        ),
        icon: Icons.sort_rounded,
        label: preferences.serverListSort == ServerListSort.defaultOrder
            ? context.l10n.text('排序：默认')
            : context.l10n.text('排序：上次观看日期'),
      ),
      CoveMenuAction(
        onPressed: () => onAction(
          preferences.serverListLayout == ServerListLayout.grid
              ? _LibraryMenuAction.list
              : _LibraryMenuAction.grid,
        ),
        icon: preferences.serverListLayout == ServerListLayout.grid
            ? Icons.view_list_rounded
            : Icons.grid_view_rounded,
        label: preferences.serverListLayout == ServerListLayout.grid
            ? context.l10n.text('切换为列表')
            : context.l10n.text('切换为网格'),
      ),
      CoveMenuAction(
        onPressed: () => onAction(_LibraryMenuAction.showUserName),
        icon: preferences.showServerUserNames
            ? Icons.person_outline_rounded
            : Icons.person_off_outlined,
        label: context.l10n.text(
          preferences.showServerUserNames ? '隐藏用户名' : '显示用户名',
        ),
        selected: preferences.showServerUserNames,
      ),
      CoveMenuAction(
        onPressed: () => onAction(_LibraryMenuAction.showLastOpened),
        icon: preferences.showServerLastOpened
            ? Icons.schedule_rounded
            : Icons.schedule_outlined,
        label: context.l10n.text(
          preferences.showServerLastOpened ? '隐藏上次观看日期' : '显示上次观看日期',
        ),
        selected: preferences.showServerLastOpened,
      ),
      CoveMenuAction(
        onPressed: () => onAction(_LibraryMenuAction.showPrivate),
        icon: preferences.showPrivateServers
            ? Icons.lock_outline_rounded
            : Icons.lock_open_rounded,
        label: context.l10n.text(
          preferences.showPrivateServers ? '隐藏私密服务器' : '显示私密服务器',
        ),
        selected: preferences.showPrivateServers,
      ),
      CoveMenuAction(
        onPressed: () => onAction(_LibraryMenuAction.showStatistics),
        icon: Icons.bar_chart_rounded,
        label: context.l10n.text(
          preferences.showServerStatistics ? '隐藏媒体库统计' : '显示媒体库统计',
        ),
        selected: preferences.showServerStatistics,
      ),
      CoveMenuAction(
        onPressed: () => onAction(_LibraryMenuAction.batchImport),
        icon: Icons.playlist_add_rounded,
        label: _libraryMenuActionLabel(context, _LibraryMenuAction.batchImport),
      ),
    ];
    return CoveMenuButton(
      actions: actions,
      minimumWidth: 236,
      builder: (context, onPressed, isOpen) => CoveIconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: const Icon(Icons.more_vert_rounded),
      ),
    );
  }
}

class _LibraryOptionsSheet extends StatelessWidget {
  const _LibraryOptionsSheet({
    required this.preferences,
    required this.onAction,
    this.scrollController,
  });

  final AppPreferences preferences;
  final Future<void> Function(_LibraryMenuAction action) onAction;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: preferences,
    builder: (context, _) => CoveModalSheetContent(
      title: context.l10n.text('更多选项'),
      subtitle: context.l10n.text('浏览、显示与服务器管理'),
      showDragHandle: MediaQuery.sizeOf(context).width < 720,
      scrollController: scrollController,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CoveSettingsSection(
            title: context.l10n.text('浏览'),
            children: [
              CoveSettingsTile(
                icon: Icons.search_rounded,
                title: _libraryMenuActionLabel(
                  context,
                  _LibraryMenuAction.search,
                ),
                onTap: () => _closeAndRun(context, _LibraryMenuAction.search),
              ),
              CoveSettingsTile(
                icon: Icons.sort_rounded,
                title: context.l10n.text('排序方式'),
                subtitle: _libraryMenuActionLabel(
                  context,
                  preferences.serverListSort == ServerListSort.defaultOrder
                      ? _LibraryMenuAction.sortDefault
                      : _LibraryMenuAction.sortLastOpened,
                ),
                onTap: () => _chooseSort(context),
              ),
            ],
          ),
          CoveSettingsSection(
            title: context.l10n.text('显示'),
            children: [
              CoveSettingsTile(
                icon: Icons.dashboard_customize_rounded,
                title: context.l10n.text('布局'),
                subtitle: _libraryMenuActionLabel(
                  context,
                  preferences.serverListLayout == ServerListLayout.grid
                      ? _LibraryMenuAction.grid
                      : _LibraryMenuAction.list,
                ),
                onTap: () => _chooseLayout(context),
              ),
              CoveSettingsSwitchTile(
                icon: Icons.person_outline_rounded,
                title: _libraryMenuActionLabel(
                  context,
                  _LibraryMenuAction.showUserName,
                ),
                value: preferences.showServerUserNames,
                onChanged: (_) => onAction(_LibraryMenuAction.showUserName),
              ),
              CoveSettingsSwitchTile(
                icon: Icons.schedule_rounded,
                title: _libraryMenuActionLabel(
                  context,
                  _LibraryMenuAction.showLastOpened,
                ),
                value: preferences.showServerLastOpened,
                onChanged: (_) => onAction(_LibraryMenuAction.showLastOpened),
              ),
              CoveSettingsSwitchTile(
                icon: Icons.visibility_off_outlined,
                title: _libraryMenuActionLabel(
                  context,
                  _LibraryMenuAction.showPrivate,
                ),
                value: preferences.showPrivateServers,
                onChanged: (_) => onAction(_LibraryMenuAction.showPrivate),
              ),
              CoveSettingsSwitchTile(
                icon: Icons.bar_chart_rounded,
                title: _libraryMenuActionLabel(
                  context,
                  _LibraryMenuAction.showStatistics,
                ),
                value: preferences.showServerStatistics,
                onChanged: (_) => onAction(_LibraryMenuAction.showStatistics),
              ),
            ],
          ),
          CoveSettingsSection(
            title: context.l10n.text('管理'),
            children: [
              CoveSettingsTile(
                icon: Icons.playlist_add_rounded,
                title: _libraryMenuActionLabel(
                  context,
                  _LibraryMenuAction.batchImport,
                ),
                onTap: () =>
                    _closeAndRun(context, _LibraryMenuAction.batchImport),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Future<void> _closeAndRun(
    BuildContext context,
    _LibraryMenuAction action,
  ) async {
    Navigator.of(context).pop();
    await onAction(action);
  }

  Future<void> _chooseSort(BuildContext context) async {
    final selected = await showCoveChoiceSheet<ServerListSort>(
      context,
      title: context.l10n.text('排序方式'),
      value: preferences.serverListSort,
      choices: {
        ServerListSort.defaultOrder: _libraryMenuActionLabel(
          context,
          _LibraryMenuAction.sortDefault,
        ),
        ServerListSort.lastOpened: _libraryMenuActionLabel(
          context,
          _LibraryMenuAction.sortLastOpened,
        ),
      },
    );
    if (selected == null || selected == preferences.serverListSort) return;
    await onAction(
      selected == ServerListSort.defaultOrder
          ? _LibraryMenuAction.sortDefault
          : _LibraryMenuAction.sortLastOpened,
    );
  }

  Future<void> _chooseLayout(BuildContext context) async {
    final selected = await showCoveChoiceSheet<ServerListLayout>(
      context,
      title: context.l10n.text('布局'),
      value: preferences.serverListLayout,
      choices: {
        ServerListLayout.grid: _libraryMenuActionLabel(
          context,
          _LibraryMenuAction.grid,
        ),
        ServerListLayout.list: _libraryMenuActionLabel(
          context,
          _LibraryMenuAction.list,
        ),
      },
    );
    if (selected == null || selected == preferences.serverListLayout) return;
    await onAction(
      selected == ServerListLayout.grid
          ? _LibraryMenuAction.grid
          : _LibraryMenuAction.list,
    );
  }
}

String _libraryMenuActionLabel(
  BuildContext context,
  _LibraryMenuAction action,
) => context.l10n.text(switch (action) {
  _LibraryMenuAction.search => '搜索服务器',
  _LibraryMenuAction.sortDefault => '默认排序',
  _LibraryMenuAction.sortLastOpened => '按上次观看日期排序',
  _LibraryMenuAction.grid => '网格布局',
  _LibraryMenuAction.list => '列表布局',
  _LibraryMenuAction.showUserName => '显示用户名',
  _LibraryMenuAction.showLastOpened => '显示上次观看日期',
  _LibraryMenuAction.showPrivate => '显示私密服务器',
  _LibraryMenuAction.showStatistics => '显示媒体库统计',
  _LibraryMenuAction.batchImport => '批量添加服务器',
});

class _WindowsNavigatorBackObserver extends NavigatorObserver {
  _WindowsNavigatorBackObserver(this.canPopNotifier, this.onLibraryChanged);

  final ValueNotifier<bool> canPopNotifier;
  final ValueChanged<String?> onLibraryChanged;
  final _libraries = <Route<dynamic>, String>{};

  void _sync() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (navigator == null) return;
      onLibraryChanged(_libraries.values.lastOrNull);
      final latest = navigator?.canPop() ?? false;
      if (canPopNotifier.value != latest) {
        canPopNotifier.value = latest;
      }
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    final args = route.settings.arguments;
    if (args is ServerLibraryArguments) _libraries[route] = args.library.id;
    _sync();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _libraries.remove(route);
    _sync();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      didPop(route, previousRoute);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _libraries.remove(oldRoute);
    if (newRoute != null) didPush(newRoute, null);
    _sync();
  }
}
