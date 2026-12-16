import 'package:flutter/services.dart';

/// Commands available from a desktop keyboard or TV remote while a player is
/// focused. Keep labels with their registered keys so the in-player reference
/// cannot drift away from the actual handler.
enum PlayerShortcutCommand {
  leave,
  togglePlayback,
  rewind,
  fastForward,
  frameBackward,
  frameForward,
  slower,
  faster,
  resetSpeed,
  doubleSpeed,
  toggleOrientationLock,
  toggleFullscreen,
  revealControls,
}

class PlayerShortcut {
  const PlayerShortcut({
    required this.command,
    required this.label,
    required this.keysLabel,
    required this.keys,
  });

  final PlayerShortcutCommand command;
  final String label;
  final String keysLabel;
  final List<LogicalKeyboardKey> keys;
}

const playerShortcuts = <PlayerShortcut>[
  PlayerShortcut(
    command: PlayerShortcutCommand.leave,
    label: '退出播放器',
    keysLabel: 'Esc / Back',
    keys: <LogicalKeyboardKey>[
      LogicalKeyboardKey.goBack,
      LogicalKeyboardKey.escape,
    ],
  ),
  PlayerShortcut(
    command: PlayerShortcutCommand.togglePlayback,
    label: '播放或暂停',
    keysLabel: 'Enter / Space',
    keys: <LogicalKeyboardKey>[
      LogicalKeyboardKey.select,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.mediaPlayPause,
      LogicalKeyboardKey.mediaPlay,
      LogicalKeyboardKey.mediaPause,
    ],
  ),
  PlayerShortcut(
    command: PlayerShortcutCommand.rewind,
    label: '后退',
    keysLabel: 'Left / J',
    keys: <LogicalKeyboardKey>[
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.keyJ,
      LogicalKeyboardKey.mediaRewind,
    ],
  ),
  PlayerShortcut(
    command: PlayerShortcutCommand.fastForward,
    label: '前进',
    keysLabel: 'Right / L',
    keys: <LogicalKeyboardKey>[
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.keyL,
      LogicalKeyboardKey.mediaFastForward,
    ],
  ),
  PlayerShortcut(
    command: PlayerShortcutCommand.frameBackward,
    label: '后退一帧',
    keysLabel: ',',
    keys: <LogicalKeyboardKey>[LogicalKeyboardKey.comma],
  ),
  PlayerShortcut(
    command: PlayerShortcutCommand.frameForward,
    label: '前进一帧',
    keysLabel: '.',
    keys: <LogicalKeyboardKey>[LogicalKeyboardKey.period],
  ),
  PlayerShortcut(
    command: PlayerShortcutCommand.slower,
    label: '降低速度',
    keysLabel: 'A / [',
    keys: <LogicalKeyboardKey>[
      LogicalKeyboardKey.keyA,
      LogicalKeyboardKey.bracketLeft,
    ],
  ),
  PlayerShortcut(
    command: PlayerShortcutCommand.faster,
    label: '提高速度',
    keysLabel: 'D / ]',
    keys: <LogicalKeyboardKey>[
      LogicalKeyboardKey.keyD,
      LogicalKeyboardKey.bracketRight,
    ],
  ),
  PlayerShortcut(
    command: PlayerShortcutCommand.resetSpeed,
    label: '恢复 1x',
    keysLabel: 'S / 1',
    keys: <LogicalKeyboardKey>[
      LogicalKeyboardKey.keyS,
      LogicalKeyboardKey.digit1,
    ],
  ),
  PlayerShortcut(
    command: PlayerShortcutCommand.doubleSpeed,
    label: '切换至 2x',
    keysLabel: '2',
    keys: <LogicalKeyboardKey>[LogicalKeyboardKey.digit2],
  ),
  PlayerShortcut(
    command: PlayerShortcutCommand.toggleOrientationLock,
    label: '锁定横屏',
    keysLabel: 'F',
    keys: <LogicalKeyboardKey>[LogicalKeyboardKey.keyF],
  ),
  PlayerShortcut(
    command: PlayerShortcutCommand.toggleFullscreen,
    label: '切换全屏',
    keysLabel: 'F11',
    keys: <LogicalKeyboardKey>[LogicalKeyboardKey.f11],
  ),
  PlayerShortcut(
    command: PlayerShortcutCommand.revealControls,
    label: '显示控制栏',
    keysLabel: 'Up / Down',
    keys: <LogicalKeyboardKey>[
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowDown,
    ],
  ),
];

PlayerShortcutCommand? playerShortcutCommandForKey(LogicalKeyboardKey key) {
  for (final shortcut in playerShortcuts) {
    if (shortcut.keys.contains(key)) return shortcut.command;
  }
  return null;
}
