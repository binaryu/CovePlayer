import 'package:cove_player/features/player/player_shortcuts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('每个展示的播放器快捷键均能解析为唯一命令', () {
    final seenKeys = <LogicalKeyboardKey>{};
    final seenCommands = <PlayerShortcutCommand>{};

    for (final shortcut in playerShortcuts) {
      expect(seenCommands.add(shortcut.command), isTrue);
      expect(shortcut.label, isNotEmpty);
      expect(shortcut.keysLabel, isNotEmpty);
      expect(shortcut.keys, isNotEmpty);
      for (final key in shortcut.keys) {
        expect(seenKeys.add(key), isTrue);
        expect(playerShortcutCommandForKey(key), shortcut.command);
      }
    }
  });

  test('未注册按键不会被播放器快捷键处理', () {
    expect(playerShortcutCommandForKey(LogicalKeyboardKey.keyQ), isNull);
  });

  test('F11 is reserved for player fullscreen', () {
    expect(
      playerShortcutCommandForKey(LogicalKeyboardKey.f11),
      PlayerShortcutCommand.toggleFullscreen,
    );
  });
}
