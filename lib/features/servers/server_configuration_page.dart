import 'package:flutter/material.dart';

import '../../app/cove_design_system.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_motion.dart';
import '../../app/cove_settings.dart';
import '../../core/storage/app_preferences.dart';
import '../home/watching_page.dart';
import 'server.dart';
import 'server_library_configuration_page.dart';
import 'server_library_statistics_page.dart';
import 'server_routes_page.dart';
import 'session_controller.dart';

/// Keeps server-scoped actions together without duplicating global settings.
class ServerConfigurationPage extends StatefulWidget {
  const ServerConfigurationPage({
    super.key,
    required this.server,
    required this.sessionController,
    required this.preferences,
  });

  final Server server;
  final SessionController sessionController;
  final AppPreferences preferences;

  @override
  State<ServerConfigurationPage> createState() =>
      _ServerConfigurationPageState();
}

class _ServerConfigurationPageState extends State<ServerConfigurationPage> {
  late Server _server;

  @override
  void initState() {
    super.initState();
    _server = widget.server;
  }

  Future<void> _openRoutes() async {
    final updated =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino
        ? await showCoveAdaptiveSheet<Server>(
            context,
            builder: (_) => ServerRoutesPage(
              server: _server,
              sessionController: widget.sessionController,
              sheet: true,
            ),
          )
        : await Navigator.of(context).push<Server>(
            CoveRoute<Server>(
              preference: widget.preferences.motionPreference,
              pageTransition: widget.preferences.pageTransition,
              builder: (_) => ServerRoutesPage(
                server: _server,
                sessionController: widget.sessionController,
              ),
            ),
          );
    if (updated != null && mounted) setState(() => _server = updated);
  }

  Future<void> _openLibraries() => Navigator.of(context).push(
    CoveRoute<void>(
      preference: widget.preferences.motionPreference,
      pageTransition: widget.preferences.pageTransition,
      builder: (_) => ServerLibraryConfigurationPage(
        server: _server,
        sessionController: widget.sessionController,
      ),
    ),
  );

  Future<void> _openHistory() => Navigator.of(context).push(
    CoveRoute<void>(
      preference: widget.preferences.motionPreference,
      pageTransition: widget.preferences.pageTransition,
      builder: (_) => WatchingPage(
        server: _server,
        initialSection: WatchingSection.history,
      ),
    ),
  );

  Future<void> _openStatistics() =>
      showServerLibraryStatisticsDialog(context, _server);

  @override
  Widget build(BuildContext context) => CoveSettingsPage(
    title: context.l10n.text('服务器配置'),
    showCupertinoLeadingIcons: true,
    children: [
      CoveSettingsSection(
        children: [
          CoveSettingsTile(
            icon: Icons.link_rounded,
            title: context.l10n.text('STRM 直链播放'),
            value: context.l10n.text('自动检测'),
          ),
          CoveSettingsTile(
            icon: Icons.video_library_outlined,
            title: context.l10n.text('媒体库'),
            onTap: _openLibraries,
          ),
          CoveSettingsTile(
            icon: Icons.route_outlined,
            title: context.l10n.text('服务器线路'),
            value: _server.kind == ServerKind.emby
                ? _server.routeName
                : context.l10n.text('仅 Emby'),
            enabled: _server.kind == ServerKind.emby,
            onTap: _server.kind == ServerKind.emby ? _openRoutes : null,
          ),
          CoveSettingsTile(
            icon: Icons.history_rounded,
            title: context.l10n.text('观看记录'),
            onTap: _openHistory,
          ),
          CoveSettingsTile(
            icon: Icons.query_stats_rounded,
            title: context.l10n.text('媒体库统计'),
            onTap: _openStatistics,
          ),
        ],
      ),
    ],
  );
}
