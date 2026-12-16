import 'dart:convert';

import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/player/windows_external_mpv_config.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('accepts structured arguments and rejects manager-owned options', () {
    final config = WindowsExternalMpvConfig(
      executablePath: r'C:\Tools\mpv\mpv.exe',
      arguments: const ['--profile=gpu-hq', '  --volume=80  ', ''],
    );

    expect(config.arguments, ['--profile=gpu-hq', '--volume=80']);
    expect(
      () => WindowsExternalMpvConfig(
        executablePath: 'mpv.exe',
        arguments: const ['--input-ipc-server=unmanaged'],
      ),
      throwsFormatException,
    );
    expect(
      () => WindowsExternalMpvConfig(
        executablePath: 'mpv.exe',
        arguments: const ['--start 12'],
      ),
      throwsFormatException,
    );
    expect(
      () => WindowsExternalMpvConfig(
        executablePath: 'mpv.exe',
        arguments: const ['--user-agent=Provider/2.0'],
      ),
      throwsFormatException,
    );
  });

  test('persists local config without adding it to app backups', () async {
    final store = WindowsExternalMpvConfigStore();
    await store.setExecutablePath(r'C:\Tools\mpv\mpv.exe');
    await store.setArguments(const ['--profile=gpu-hq']);

    final restored = WindowsExternalMpvConfigStore();
    await restored.restore();
    expect(restored.config.executablePath, r'C:\Tools\mpv\mpv.exe');
    expect(restored.config.arguments, ['--profile=gpu-hq']);

    final preferences = AppPreferences();
    await preferences.restore();
    final backup = jsonEncode(preferences.toBackupJson());
    final sync = jsonEncode(preferences.toSyncJson());
    expect(backup, isNot(contains('windows_external_mpv')));
    expect(backup, isNot(contains(r'C:\Tools\mpv\mpv.exe')));
    expect(sync, isNot(contains('windows_external_mpv')));
    preferences.dispose();
  });
}
