import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'player_library_source.dart';

void main() {
  final source = readPlayerLibrary();

  test(
    'Windows player exposes hover, wheel, and secondary-click entry points',
    () {
      expect(source, contains('onHover: _onDesktopHover'));
      expect(source, contains('onPointerSignal: _onDesktopPointerSignal'));
      expect(source, contains('CoveWindowsContextFlyout('));
      expect(source, contains('WindowsPlayerChrome('));
      expect(source, contains('windowedChrome'));
      expect(source, contains('PointerScrollEvent'));
      expect(source, contains("delta > 0 ? -step : step"));
    },
  );

  test('hidden player controls leave the desktop Tab order', () {
    expect(source, contains('return ExcludeFocus('));
    expect(source, contains('excluding: !visible'));
    expect(
      source,
      contains('primaryFocus?.ancestors.contains(_remoteFocusNode)'),
    );
    expect(source, contains('skipTraversal: _isWindows'));
    expect(source, contains('FocusTraversalGroup('));
    expect(source, contains('WidgetOrderTraversalPolicy()'));
    expect(source, contains('_controlsHaveFocus'));
    expect(source, contains('_onPlayerControlFocusChange'));
    expect(source, contains('onFocusChange: onFocusChange'));
    expect(source, contains('canRequestFocus: false'));
    expect(source, contains('skipTraversal: true'));
    expect(source, contains('color: const Color(0xB8202124)'));
    expect(source, contains("label: text.text('播放进度')"));
    expect(source, contains('borderRadius: BorderRadius.circular(8)'));
  });

  test(
    'Windows keeps touch-only gestures disabled while pointer controls remain',
    () {
      expect(source, contains('!supportsDesktopPointerInteractions'));
      expect(source, contains('supportsWindowFullscreen: _isWindows'));
      expect(source, contains('_desktopContextMenu'));
    },
  );

  test(
    'player fixture captures native fullscreen and window chrome states',
    () {
      final controls = File(
        'lib/app/windows_window_controls.dart',
      ).readAsStringSync();
      final script = File(
        'tool/capture_windows_player_fixture.ps1',
      ).readAsStringSync();

      expect(script, contains('ExecutablePath'));
      expect(controls, contains('fullscreenChanged'));
      expect(controls, contains('ValueNotifier<bool> fullscreenState'));
      expect(controls, contains('ValueNotifier<bool> maximizedState'));
      expect(controls, contains('lastSystemMediaCommand'));
      expect(controls, contains('windowStateChanged'));
      expect(controls, contains('registerSystemMediaCommand'));
      expect(controls, contains('systemMediaCommand'));
      expect(controls, contains('setSystemMediaCommandEnabled'));
      expect(script, contains('CovePlayerFixtureWindow]::F11'));
      expect(script, contains('FullscreenAfterF11'));
      expect(script, contains('WindowedAfterEscape'));
      expect(script, contains('MaximizedAfterTitlebarClick'));
      expect(script, contains('[switch]\$FocusOnly'));
      expect(script, contains('[switch]\$DanmakuOnly'));
      expect(script, contains('[switch]\$MediaCommandOnly'));
      expect(script, contains('WmAppCommand'));
      expect(script, contains('AppCommandMediaPlay'));
      expect(script, contains('AppCommandMediaPause'));
      expect(script, contains('AppCommandMediaRewind'));
      expect(script, contains('AppCommandMediaFastForward'));
      expect(script, contains('AppCommandMediaPreviousTrack'));
      expect(script, contains('AppCommandMediaNextTrack'));
      expect(script, contains('AppCommandMediaStop'));
      expect(script, contains('AppCommandMediaPlayPause'));
      expect(script, contains('media-command-simulated'));
      expect(script, contains('CommandScreenshots'));
      expect(script, contains('COVE_PLAYER_FIXTURE_MEDIA_COMMAND_DIAGNOSTIC'));
      expect(script, contains('[ValidateSet("light", "dark")]'));
      expect(script, contains('[string]\$Theme = "dark"'));
      expect(script, contains('COVE_FIXTURE_THEME = \$Theme'));
      expect(script, contains('player_keyboard_focus_{0:D2}.png'));
      expect(script, contains('FocusScreenshots'));
      expect(script, contains('ChangedPixels'));
      expect(script, contains('FocusChangedTransitions'));
      expect(script, contains('focus capture'));
      expect(
        script,
        contains('Tab traversal produced no visible focus changes'),
      );
      expect(script, contains('COVE_PLAYER_FIXTURE_DANMAKU'));
      expect(script, contains('COVE_PLAYER_FIXTURE_ERROR'));
      expect(script, contains('COVE_PLAYER_FIXTURE_PROBE_PATH'));
      expect(script, contains('startup probe'));
      expect(script, contains('player_danmaku_visible.png'));
      expect(script, contains('GetDpiForWindow'));
      expect(script, contains('ActiveMonitorCount'));
      expect(script, contains('ExpectedDpi'));
      expect(script, contains('ExpectedMonitorCount'));
      expect(script, contains('OriginX'));
      expect(script, contains('OriginY'));
      expect(script, contains('EnableSoftwareRendering'));
      expect(script, contains('HasVisiblePixels'));
      expect(script, contains('SetWindowPos'));
      expect(script, contains('HwndTopmost'));
      expect(script, contains('GetForegroundWindow() != hWnd'));
      expect(script, contains('ClientToScreen'));
      expect(script, contains('CopyFromScreen'));
      expect(script, contains('refusing CopyFromScreen capture'));
      expect(script, contains('CopyFromScreen fallback remained black'));
      expect(script, contains('HasVisibleRegion'));
      expect(script, contains('Wait-ForRenderedWindow'));
      expect(script, contains('did not render a visible frame'));
      expect(script, contains('error state remained black'));
      expect(script, contains('error InfoBar region was not visible'));
      expect(script, contains('completion state remained black'));
      expect(script, contains('danmaku state remained black'));
      expect(script, contains('CompletionWaitSeconds'));
      expect(script, contains('CompletionCaptureMode'));
      expect(script, contains('dedicated -CompletionOnly mode'));
      expect(script, contains(r'Key([CovePlayerFixtureWindow]::Space)'));
      expect(script, contains('public static bool IsFullscreen'));
      expect(script, contains('if (IsZoomed(hWnd)) return false'));
      expect(
        source,
        contains('top: _isWindows && !_windowsFullscreen ? 44 : 0'),
      );
      expect(
        source,
        contains('danmaku; the comments are composed after this backdrop.'),
      );
    },
  );

  test('player fixture writes a startup probe for script entry validation', () {
    final fixture = File(
      'lib/main_windows_player_fixture.dart',
    ).readAsStringSync();
    expect(fixture, contains('COVE_PLAYER_FIXTURE_PROBE_PATH'));
    expect(fixture, contains('CovePlayer Windows Player Fixture'));
  });

  test('Windows player owns and handles system media commands', () {
    expect(source, contains('_onWindowsSystemMediaCommand'));
    expect(source, contains("case 'playPause':"));
    expect(source, contains("case 'rewind':"));
    expect(source, contains("case 'fastForward':"));
    expect(source, contains("case 'previous':"));
    expect(source, contains("case 'next':"));
    expect(source, contains("case 'stop':"));
  });

  test('Windows chrome exposes stable semantic names for icon buttons', () {
    final chrome = File(
      'lib/features/player/windows_player_window.dart',
    ).readAsStringSync();
    final navigation = File('lib/app/cove_navigation.dart').readAsStringSync();

    expect(chrome, contains('Semantics('));
    expect(chrome, contains('label: label'));
    expect(navigation, contains('statusLabel'));
    expect(navigation, contains('container: true'));
  });

  test('player completion actions clear the bottom control surface', () {
    expect(source, contains('static const _bottomClearance = 112.0'));
    expect(source, contains('bottom: _bottomClearance'));
    expect(source, contains('Keep the completion action above the progress'));
  });
}
