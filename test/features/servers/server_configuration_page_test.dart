import 'package:cove_player/app/cove_settings.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/core/storage/session_store.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:cove_player/features/servers/server_configuration_page.dart';
import 'package:cove_player/features/servers/session_controller.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _emby = Server(
  id: 'server-1',
  kind: ServerKind.emby,
  url: 'https://emby.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Alice',
  deviceId: 'device-1',
);

const _jellyfin = Server(
  id: 'jellyfin-1',
  kind: ServerKind.jellyfin,
  url: 'https://jellyfin.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Alice',
  deviceId: 'device-1',
);

void main() {
  testWidgets('server configuration shows automatic STRM direct play state', (
    tester,
  ) async {
    final session = SessionController(SessionStore(), ServerAuthenticator());
    addTearDown(session.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: ServerConfigurationPage(
          server: _emby,
          sessionController: session,
          preferences: AppPreferences(),
        ),
      ),
    );

    expect(find.text('服务器配置'), findsOneWidget);
    expect(find.text('STRM 直链播放'), findsOneWidget);
    expect(find.text('自动检测'), findsOneWidget);
    expect(find.text('媒体库'), findsOneWidget);
    expect(find.text('服务器线路'), findsOneWidget);
    expect(find.text('观看记录'), findsOneWidget);
    expect(find.text('媒体库统计'), findsOneWidget);
    final strmSwitchFinder = find.byWidgetPredicate(
      (widget) => widget is Switch || widget is fluent.ToggleSwitch,
    );
    expect(strmSwitchFinder, findsOneWidget);
    final strmSwitch = tester.widget<Widget>(strmSwitchFinder);
    if (strmSwitch is Switch) {
      expect(strmSwitch.value, isTrue);
      expect(strmSwitch.onChanged, isNull);
    } else {
      final fluentSwitch = strmSwitch as fluent.ToggleSwitch;
      expect(fluentSwitch.checked, isTrue);
      expect(fluentSwitch.onChanged, isNull);
    }
  });

  testWidgets('server routes stay unavailable for Jellyfin', (tester) async {
    final session = SessionController(SessionStore(), ServerAuthenticator());
    addTearDown(session.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: ServerConfigurationPage(
          server: _jellyfin,
          sessionController: session,
          preferences: AppPreferences(),
        ),
      ),
    );

    final routeTile = tester.widget<CoveSettingsTile>(
      find.byWidgetPredicate(
        (widget) => widget is CoveSettingsTile && widget.title == '服务器线路',
      ),
    );
    expect(routeTile.enabled, isFalse);
    expect(routeTile.value, '仅 Emby');
  });
}
