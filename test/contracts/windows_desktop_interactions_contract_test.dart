import 'package:flutter_test/flutter_test.dart';

import 'player_library_source.dart';

void main() {
  String source(String path) => readDartLibrary(path);

  test('desktop pointer policy includes Windows secondary-click support', () {
    final policy = source('lib/app/platform_interactions.dart');

    expect(policy, contains('TargetPlatform.windows'));
    expect(policy, contains('supportsDesktopPointerInteractions'));
  });

  test('Windows context menus expose Menu and Shift+F10 keyboard entry', () {
    final fluent = source('lib/app/cove_fluent.dart');

    expect(fluent, contains('LogicalKeyboardKey.contextMenu'));
    expect(fluent, contains('LogicalKeyboardKey.f10'));
    expect(fluent, contains('HardwareKeyboard.instance.isShiftPressed'));
    expect(fluent, contains('onKeyEvent: _handleKeyboard'));
    expect(fluent, contains('registerFocusedContextMenu'));
    expect(fluent, contains('onFocusChange: _handleFocusChange'));
    expect(fluent, contains('KeyEventResult.handled'));
    expect(fluent, contains('position: position'));
  });

  test(
    'Windows shell interaction smoke test captures maximize and restore',
    () {
      final script = source('tool/verify_windows_fixture_interactions.ps1');

      expect(script, contains('SwRestore'));
      expect(script, contains('IsZoomed'));
      expect(script, contains('ClickFlutterWindow'));
      expect(script, contains('Set-TitleBarMaximizedState'));
      expect(script, contains('MaximizedAfterTitlebarClick'));
      expect(script, contains('RestoredAfterTitlebarClick'));
      expect(
        script,
        contains('Windows shell maximize/restore state transition failed'),
      );
      expect(script, contains('Windows shell F11/Esc state transition failed'));
      expect(script, contains('interaction_maximized.png'));
      expect(script, contains('interaction_restored.png'));
    },
  );

  test('desktop server cards use a semantic secondary-click context menu', () {
    final home = source('lib/features/home/home_page.dart');
    final card = home.substring(
      home.indexOf('class _ResourceServerCard'),
      home.indexOf('class _LocalMediaSourceCard'),
    );

    expect(card, contains('onSecondaryTapDown:'));
    expect(card, contains('CoveMenuButton('));
    expect(card, contains('? (details) => showMenu(details.localPosition)'));
    expect(
      card,
      contains(
        'onLongPress: null',
      ),
    );
  });

  test(
    'desktop-only commands use secondary click instead of business long press',
    () {
      final mediaRail = source('lib/features/home/media_rail.dart');
      final appearance = source(
        'lib/features/home/appearance_settings_page.dart',
      );
      final servers = source('lib/features/servers/servers_page.dart');
      final fluent = source('lib/app/cove_fluent.dart');
      final player = source('lib/features/player/player_page.dart');

      expect(mediaRail, contains('onSecondaryTap:'));
      expect(mediaRail, contains('CoveWindowsContextFlyout('));
      expect(
        mediaRail.replaceAll(RegExp(r'\s+'), ' '),
        contains(
          'widget.onLongPress == null || supportsDesktopPointerInteractions',
        ),
      );
      expect(appearance, contains('onSecondaryTap:'));
      expect(appearance, contains('supportsDesktopPointerInteractions'));
      expect(servers, contains('CoveWindowsContextFlyout'));
      expect(servers, contains('supportsDesktopPointerInteractions'));
      expect(fluent, contains('onSecondaryTapDown:'));
      expect(fluent, contains('isWindowsDesktop'));
      expect(player, contains('onLongPressStart: !touchGesturesEnabled'));
      expect(player, contains('(_isAndroid || _isWindows) && _canUseTouchGestures'));
    },
  );
}
