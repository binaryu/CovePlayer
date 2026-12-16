import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app/cove_design_system.dart';
import 'app/cove_fluent.dart';
import 'app/cove_localizations.dart';
import 'app/cove_modal.dart';
import 'app/cove_navigation.dart';
import 'app/theme.dart';
import 'app/windows_ui_fixture.dart';
import 'core/storage/session_store.dart';
import 'features/library/media_item.dart';
import 'features/servers/login_page.dart';
import 'core/domain/server.dart';
import 'features/servers/server_authenticator.dart';
import 'features/servers/session_controller.dart';

part 'fixtures/windows/capture.dart';
part 'fixtures/windows/shell.dart';
part 'fixtures/windows/dialogs.dart';
part 'fixtures/windows/pages.dart';
part 'fixtures/windows/pages_settings.dart';
part 'fixtures/windows/components.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final probePath = Platform.environment['COVE_WINDOWS_FIXTURE_PROBE_PATH'];
  if (probePath != null && probePath.trim().isNotEmpty) {
    // Capture scripts use this marker to reject an accidentally launched
    // production executable before recording shell evidence.
    File(probePath).writeAsStringSync('CovePlayer Windows UI Fixture');
  }
  runApp(const WindowsUiFixtureApp());
}

/// A read-only desktop target for repeatable Windows UI review.
///
/// Runtime environment variables select the page, state and theme without
/// touching the production session store or making network requests:
/// `COVE_FIXTURE_PAGE`, `COVE_FIXTURE_STATE`, and `COVE_FIXTURE_THEME`.
class WindowsUiFixtureApp extends StatelessWidget {
  const WindowsUiFixtureApp({super.key, this.page, this.state});

  final String? page;
  final WindowsUiFixtureState? state;

  @override
  Widget build(BuildContext context) {
    final dark = Platform.environment['COVE_FIXTURE_THEME'] == 'dark';
    return MaterialApp(
      title: 'CovePlayer Windows Fixture',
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
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      builder: (context, child) => CoveDesignSystemScope(
        style: CoveInterfaceStyle.fluent,
        child: CoveWindowsFluentTheme(
          child: _WindowsFixtureCaptureBoundary(child: child!),
        ),
      ),
      home: _WindowsUiFixtureShell(page: page, state: state),
    );
  }
}
