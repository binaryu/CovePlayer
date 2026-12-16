import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  String runnerFile(String name) =>
      File('windows/runner/$name').readAsStringSync();

  test('Windows runner restores only visible persisted placements', () {
    final state = runnerFile('window_state.cpp');
    final main = runnerFile('main.cpp');

    expect(state, contains('kMinimumLogicalWindowWidth = 960'));
    expect(state, contains('kMinimumLogicalWindowHeight = 600'));
    expect(state, contains('GetDpiForWindow(window)'));
    expect(state, contains('ScaleLogicalDimension'));
    expect(
      state,
      contains(
        'if (!IsValidPlacement(window, placement, kMinimumLogicalWindowWidth,',
      ),
    );
    expect(
      state,
      contains(
        'RehomePlacement(window, &placement, kMinimumLogicalWindowWidth,',
      ),
    );
    expect(state, contains('RegGetValue('));
    expect(state, contains('RRF_RT_REG_BINARY'));
    expect(state, contains('MonitorFromRect(&bounds, MONITOR_DEFAULTTONULL)'));
    expect(state, contains('GetMonitorInfo(monitor, &monitor_info)'));
    expect(
      state,
      contains('IntersectRect(&visible, &bounds, &monitor_info.rcWork)'),
    );
    expect(state, contains('SetWindowPlacement(window, &placement)'));
    expect(state, contains('bool ApplyWindowPlacement(HWND window'));
    expect(
      state,
      contains('MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST)'),
    );
    expect(
      state,
      contains(
        'RehomePlacement(window, &placement, kMinimumLogicalWindowWidth,',
      ),
    );
    expect(main, contains('window.RestorePlacement();'));
  });

  test('Windows runner saves state only while ending a session', () {
    final flutterWindow = runnerFile('flutter_window.cpp');
    final state = runnerFile('window_state.cpp');

    expect(
      flutterWindow,
      contains('WM_CLOSE || (message == WM_ENDSESSION && wparam != FALSE)'),
    );
    expect(flutterWindow, contains('SaveWindowPlacement(hwnd);'));
    expect(state, contains('GetWindowPlacement(window, &placement)'));
    expect(state, contains('RegSetValueEx('));
  });

  test('Windows runner preserves restored maximized state on first show', () {
    final win32Window = runnerFile('win32_window.cpp');

    expect(win32Window, contains('IsZoomed(window_handle_)'));
    expect(win32Window, contains('SW_SHOWMAXIMIZED'));
    expect(win32Window, contains('GetDpiForWindow(hwnd)'));
    expect(win32Window, contains('Scale(8, (dpi == 0 ? 96 : dpi) / 96.0)'));
  });

  test(
    'Windows runner keeps the shell above its supported logical viewport',
    () {
      final win32Window = runnerFile('win32_window.cpp');

      expect(win32Window, contains('case WM_GETMINMAXINFO'));
      expect(win32Window, contains('ptMinTrackSize.x'));
      expect(win32Window, contains('ptMinTrackSize.y'));
      expect(win32Window, contains('kMinimumWindowWidth = 960'));
      expect(win32Window, contains('kMinimumWindowHeight = 600'));
      expect(
        win32Window,
        contains('const double scale_factor = (dpi == 0 ? 96 : dpi) / 96.0;'),
      );
    },
  );

  test(
    'Windows runner applies the suggested rect when a monitor DPI changes',
    () {
      final win32Window = runnerFile('win32_window.cpp');

      expect(win32Window, contains('case WM_DPICHANGED'));
      expect(win32Window, contains('reinterpret_cast<RECT*>(lparam)'));
      expect(
        win32Window,
        contains('SetWindowPos(hwnd, nullptr, newRectSize->left'),
      );
      expect(win32Window, contains('MoveWindow(child_content_'));
    },
  );

  test('Windows runner declares per-monitor DPI awareness', () {
    final manifest = runnerFile('runner.exe.manifest');

    expect(manifest, contains('<dpiAwareness'));
    expect(manifest, contains('PerMonitorV2'));
  });

  test('Windows runner exposes a borderless fullscreen player channel', () {
    final flutterWindow = runnerFile('flutter_window.cpp');
    final header = runnerFile('flutter_window.h');

    expect(header, contains('bool SetFullscreen(bool enabled);'));
    expect(flutterWindow, contains('cove_player/window_control'));
    expect(flutterWindow, contains('WS_OVERLAPPEDWINDOW'));
    expect(flutterWindow, contains('SWP_FRAMECHANGED'));
    expect(flutterWindow, contains('SetFullscreen(false);'));
    expect(
      flutterWindow,
      contains(
        'ApplyWindowPlacement(hwnd, windowed_placement_, minimum_width,',
      ),
    );
    expect(flutterWindow, contains('fullscreenChanged'));
    expect(flutterWindow, contains('NotifyFullscreenChanged();'));
    expect(flutterWindow, contains('windowStateChanged'));
    expect(flutterWindow, contains('NotifyWindowStateChanged(hwnd);'));
    expect(flutterWindow, contains('contextMenuRequested'));
    expect(flutterWindow, contains('WM_CONTEXTMENU'));
    expect(flutterWindow, contains('lparam == static_cast<LPARAM>(-1)'));
  });

  test('Windows runner handles F11 and Esc without Flutter focus', () {
    final flutterWindow = runnerFile('flutter_window.cpp');

    expect(flutterWindow, contains('wparam == VK_F11'));
    expect(flutterWindow, contains('wparam == VK_ESCAPE && fullscreen_'));
    expect(flutterWindow, contains('SetFullscreen(!fullscreen_)'));
  });

  test('Windows runner forwards system media commands to Flutter', () {
    final flutterWindow = runnerFile('flutter_window.cpp');

    expect(flutterWindow, contains('NotifySystemMediaCommand'));
    expect(flutterWindow, contains('WM_APPCOMMAND'));
    expect(flutterWindow, contains('GET_APPCOMMAND_LPARAM'));
    expect(flutterWindow, contains('APPCOMMAND_MEDIA_PLAY'));
    expect(flutterWindow, contains('APPCOMMAND_MEDIA_PAUSE'));
    expect(flutterWindow, contains('APPCOMMAND_MEDIA_REWIND'));
    expect(flutterWindow, contains('APPCOMMAND_MEDIA_FAST_FORWARD'));
    expect(flutterWindow, contains('APPCOMMAND_MEDIA_PLAY_PAUSE'));
    expect(flutterWindow, contains('APPCOMMAND_MEDIA_PREVIOUSTRACK'));
    expect(flutterWindow, contains('APPCOMMAND_MEDIA_NEXTTRACK'));
    expect(flutterWindow, contains('APPCOMMAND_MEDIA_STOP'));
    expect(flutterWindow, contains('systemMediaCommand'));
    expect(flutterWindow, contains('setSystemMediaCommandEnabled'));
    expect(flutterWindow, contains('system_media_command_enabled_'));
    expect(
      flutterWindow,
      contains('system_media_command_enabled_ && message == WM_APPCOMMAND'),
    );
  });

  test(
    'Windows runner guards WM_GETOBJECT unless accessibility is active',
    () {
      final flutterWindow = runnerFile('flutter_window.cpp');

      expect(
        flutterWindow,
        contains('bool ShouldForwardAccessibilityGetObject()'),
      );
      expect(flutterWindow, contains('SPI_GETSCREENREADER'));
      expect(
        flutterWindow,
        contains('COVE_ENABLE_WINDOWS_ACCESSIBILITY'),
      );
      expect(
        flutterWindow,
        contains(
          'if (message == WM_GETOBJECT && !ShouldForwardAccessibilityGetObject())',
        ),
      );
      expect(
        flutterWindow,
        contains('return DefWindowProc(window, message, wparam, lparam);'),
      );
    },
  );

  test(
    'Windows runner implements secondary monitor blackout and ITaskbarList3 controls',
    () {
      final flutterWindow = runnerFile('flutter_window.cpp');
      final header = runnerFile('flutter_window.h');

      expect(header, contains('struct ITaskbarList3;'));
      expect(header, contains('SetDimSecondaryDisplays'));
      expect(header, contains('SetTaskbarPlaybackState'));
      expect(flutterWindow, contains('EnumDisplayMonitors'));
      expect(flutterWindow, contains('UpdateSecondaryMonitorBlackout'));
      expect(flutterWindow, contains('ClearSecondaryMonitorBlackout'));
      expect(flutterWindow, contains('CLSID_TaskbarList'));
      expect(flutterWindow, contains('ThumbBarAddButtons'));
      expect(flutterWindow, contains('ThumbBarUpdateButtons'));
      expect(flutterWindow, contains('THBN_CLICKED'));
      expect(flutterWindow, contains('setDimSecondaryDisplays'));
      expect(flutterWindow, contains('setTaskbarPlaybackState'));
      expect(header, contains('main_taskbar_buttons_added_'));
      expect(header, contains('host_taskbar_buttons_added_'));
      expect(flutterWindow, contains('IsIconic(active)'));
    },
  );
}
