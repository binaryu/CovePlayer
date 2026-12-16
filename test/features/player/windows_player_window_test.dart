import 'dart:io';

import 'package:cove_player/app/windows_window_controls.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('cove_player/window_control');

  test(
    'Flutter sends structured detached-window commands to the runner',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return true;
          });
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        CoveWindowsWindowControls.playerWindowMode.value =
            WindowsPlayerWindowMode.main;
        CoveWindowsWindowControls.playerWindowAlwaysOnTop.value = false;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      expect(
        await CoveWindowsWindowControls.setPlayerWindowMode(
          WindowsPlayerWindowMode.detached,
        ),
        isTrue,
      );
      expect(
        await CoveWindowsWindowControls.setPlayerWindowAlwaysOnTop(true),
        isTrue,
      );

      expect(calls[0].method, 'setPlayerWindowMode');
      expect(calls[0].arguments, 'detached');
      expect(calls[1].method, 'setPlayerWindowAlwaysOnTop');
      expect(calls[1].arguments, isTrue);
    },
  );

  test('detached mode does not overwrite the native topmost state', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    CoveWindowsWindowControls.playerWindowAlwaysOnTop.value = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => true);
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      CoveWindowsWindowControls.playerWindowMode.value =
          WindowsPlayerWindowMode.main;
      CoveWindowsWindowControls.playerWindowAlwaysOnTop.value = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    await CoveWindowsWindowControls.setPlayerWindowMode(
      WindowsPlayerWindowMode.detached,
    );

    expect(CoveWindowsWindowControls.playerWindowAlwaysOnTop.value, isTrue);
  });

  test('runner reuses one Flutter view and returns the session on close', () {
    final runner = File('windows/runner/flutter_window.cpp').readAsStringSync();
    final header = File('windows/runner/flutter_window.h').readAsStringSync();
    final player = File(
      'lib/features/player/player_page.dart',
    ).readAsStringSync();

    expect(runner, contains('class PlayerHostWindow : public Win32Window'));
    expect(runner, contains('flutter_controller_->view()->GetNativeWindow()'));
    expect(runner, contains('player_host_->SetChildContent('));
    expect(runner, contains('ReturnPlayerViewToMain(true)'));
    expect(runner, contains('NotifyPlayerWindowCloseRequested()'));
    expect(runner, contains('MONITOR_DEFAULTTONEAREST'));
    expect(runner, contains('GetDpiForWindow(reference_window)'));
    expect(runner, contains('HWND_TOPMOST'));
    expect(
      runner,
      contains('ApplyWindowPlacement(host, hidden_placement, 640, 400)'),
    );
    expect(header, contains('WINDOWPLACEMENT detached_placement_'));
    expect(player, contains('_onWindowsPlayerWindowCloseRequested'));
    expect(player, contains('await _endCurrentPlayback(_position)'));
    expect(
      RegExp(
        r'std::make_unique<flutter::FlutterViewController>\(',
      ).allMatches(runner),
      hasLength(1),
    );
  });
}
