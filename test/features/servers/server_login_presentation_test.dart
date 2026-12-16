import 'dart:convert';

import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/core/storage/session_store.dart';
import 'package:cove_player/features/servers/login_page.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:cove_player/features/servers/session_controller.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('server login auto-detects the product without a type selector', (
    tester,
  ) async {
    final session = SessionController(SessionStore(), ServerAuthenticator());
    addTearDown(session.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LoginPage(sessionController: session, embedded: true),
        ),
      ),
    );

    expect(find.byType(SegmentedButton), findsNothing);
    expect(find.text('Emby'), findsNothing);
    expect(find.text('Jellyfin'), findsNothing);
    expect(find.text('服务器地址'), findsOneWidget);
    expect(find.text('用户名'), findsOneWidget);
    expect(find.text('密码'), findsOneWidget);
  });

  testWidgets(
    'pasting a complete server URL splits protocol, host, port and path',
    (tester) async {
      final session = SessionController(SessionStore(), ServerAuthenticator());
      addTearDown(session.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LoginPage(sessionController: session, embedded: true),
          ),
        ),
      );

      final hostField = find.byType(TextFormField).first;
      await tester.enterText(hostField, 'https://emby.example.com:443/emby');
      await tester.pump();

      expect(
        tester.widget<TextFormField>(hostField).controller?.text,
        'emby.example.com',
      );
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).at(1))
            .controller
            ?.text,
        '443',
      );
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).at(2))
            .controller
            ?.text,
        'emby',
      );
    },
  );

  testWidgets('server login permits an empty password', (tester) async {
    final session = SessionController(SessionStore(), ServerAuthenticator());
    addTearDown(session.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LoginPage(sessionController: session, embedded: true),
        ),
      ),
    );

    final passwordField = tester.widget<TextFormField>(
      find.byType(TextFormField).last,
    );
    expect(passwordField.validator, isNull);
  });

  testWidgets('editing a server masks its saved password until requested', (
    tester,
  ) async {
    const server = Server(
      id: 'server-1',
      kind: ServerKind.emby,
      url: 'https://emby.example.com',
      token: 'token',
      userId: 'user-1',
      userName: 'Alice',
      deviceId: 'device-1',
    );
    final store = _PasswordSessionStore({'server-1': 'saved-password'});
    final session = SessionController(store, ServerAuthenticator());
    addTearDown(session.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LoginPage(
            sessionController: session,
            embedded: true,
            initialServer: server,
            initialSavedPassword: 'saved-password',
            savedPasswordLoaded: true,
          ),
        ),
      ),
    );
    final passwordField = find.byType(TextFormField).last;
    expect(store.passwordReadCount, 0);
    expect(
      tester.widget<TextFormField>(passwordField).controller?.text,
      isEmpty,
    );
    expect(
      find.text(List<String>.filled('saved-password'.length, '•').join()),
      findsOneWidget,
    );
    final passwordEditor = find.descendant(
      of: passwordField,
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(passwordEditor).obscureText, isTrue);

    await tester.tap(find.byTooltip('显示密码'));
    await tester.pump();

    expect(tester.widget<EditableText>(passwordEditor).obscureText, isFalse);
    expect(
      tester.widget<TextFormField>(passwordField).controller?.text,
      'saved-password',
    );

    await tester.enterText(passwordField, 'temporary-password');
    await tester.enterText(passwordField, '');
    await tester.pump();
    expect(
      find.text(List<String>.filled('saved-password'.length, '•').join()),
      findsNothing,
    );
  });

  test(
    'connection test authenticates without saving or activating a server',
    () async {
      final authenticator = ServerAuthenticator(
        client: MockClient((request) async {
          if (request.url.path.endsWith('/Users/AuthenticateByName')) {
            return http.Response(
              jsonEncode({
                'AccessToken': 'test-token',
                'User': {'Id': 'user-1', 'Name': 'Cove'},
              }),
              200,
              headers: const {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({
              'ServerName': 'Test Server',
              'ProductName': 'Emby Server',
            }),
            200,
            headers: const {'content-type': 'application/json'},
          );
        }),
      );
      final session = SessionController(SessionStore(), authenticator);
      addTearDown(session.dispose);

      final tested = await session.testConnection(
        kind: ServerKind.emby,
        serverUrl: 'https://emby.example.com',
        username: 'Cove',
        password: 'password',
      );

      expect(tested.serverName, 'Test Server');
      expect(session.servers, isEmpty);
      expect(session.activeServer, isNull);
    },
  );

  testWidgets(
    'Windows server editor keeps fields and fixed actions visible at 960x600',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view
        ..physicalSize = const Size(960, 600)
        ..devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      const server = Server(
        id: 'server-1',
        kind: ServerKind.emby,
        url: 'https://emby.example.com',
        token: 'token',
        userId: 'user-1',
        userName: 'Alice',
        deviceId: 'device-1',
      );
      final session = SessionController(SessionStore(), ServerAuthenticator());
      addTearDown(session.dispose);

      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => CoveDesignSystemScope(
            style: CoveInterfaceStyle.fluent,
            child: child!,
          ),
          localizationsDelegates: const [
            fluent.FluentLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          home: Scaffold(
            body: LoginPage(
              sessionController: session,
              windowsDialog: true,
              initialServer: server,
              initialSavedPassword: 'saved-password',
              savedPasswordLoaded: true,
            ),
          ),
        ),
      );

      expect(find.byType(fluent.ContentDialog), findsOneWidget);
      for (final label in [
        '服务器地址',
        '协议',
        '端口',
        '路径（可选）',
        '显示名称（可选）',
        '用户名',
        '密码',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('取消'), findsOneWidget);
      expect(find.text('测试连接'), findsOneWidget);
      expect(find.text('保存'), findsOneWidget);
      expect(
        find.text(List<String>.filled('saved-password'.length, '•').join()),
        findsOneWidget,
      );
      expect(tester.getRect(find.text('密码')).bottom, lessThan(520));
      expect(tester.getRect(find.text('保存')).bottom, lessThan(600));
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    },
  );
}

class _PasswordSessionStore extends SessionStore {
  _PasswordSessionStore(this.passwords);

  final Map<String, String> passwords;
  var passwordReadCount = 0;

  @override
  Future<String?> readServerPassword(String serverId) async {
    passwordReadCount++;
    return passwords[serverId];
  }
}
