import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/material.dart';

import '../../app/cove_fluent.dart';
import '../../app/cove_localizations.dart';
import '../../app/windows_window_controls.dart';

/// Controls the native Windows frame while a player route is active.
///
/// The runner owns the saved placement, so leaving a player restores its prior
/// normal or maximized window instead of persisting fullscreen bounds.
abstract final class WindowsPlayerWindow {
  static Future<bool> setFullscreen(bool enabled) =>
      CoveWindowsWindowControls.setFullscreen(enabled);

  static Future<bool> setMode(WindowsPlayerWindowMode mode) =>
      CoveWindowsWindowControls.setPlayerWindowMode(mode);

  static Future<bool> setAlwaysOnTop(bool enabled) =>
      CoveWindowsWindowControls.setPlayerWindowAlwaysOnTop(enabled);

  static Future<bool> setDimSecondaryDisplays(bool enabled) =>
      CoveWindowsWindowControls.setDimSecondaryDisplays(enabled);

  static Future<bool> setTaskbarPlaybackState({
    required bool visible,
    required bool playing,
    required bool hasPrevious,
    required bool hasNext,
  }) => CoveWindowsWindowControls.setTaskbarPlaybackState(
    visible: visible,
    playing: playing,
    hasPrevious: hasPrevious,
    hasNext: hasNext,
  );
}

/// Native window controls embedded in the player's visible top overlay.
class WindowsPlayerChrome extends StatelessWidget {
  const WindowsPlayerChrome({
    super.key,
    required this.title,
    this.leading,
    this.trailing = const [],
  });

  final String title;
  final Widget? leading;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final titleText = title.trim().isEmpty
        ? text.text('CovePlayer')
        : title.trim();
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          ?leading,
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTap: CoveWindowsWindowControls.toggleMaximize,
              onPanStart: (_) => CoveWindowsWindowControls.startDrag(),
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 8, end: 12),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: fluent.Tooltip(
                    message: titleText,
                    child: Text(
                      titleText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          ...trailing,
          CoveWindowsWindowButton(
            icon: Icons.remove_rounded,
            label: text.text('最小化'),
            onPressed: CoveWindowsWindowControls.minimize,
            height: 44,
            darkSurface: true,
          ),
          ValueListenableBuilder<bool>(
            valueListenable: CoveWindowsWindowControls.maximizedState,
            builder: (context, maximized, _) => CoveWindowsWindowButton(
              icon: maximized
                  ? Icons.filter_none_rounded
                  : Icons.crop_square_rounded,
              iconSize: maximized ? 12 : 14,
              label: text.text(maximized ? '还原' : '最大化'),
              onPressed: CoveWindowsWindowControls.toggleMaximize,
              height: 44,
              darkSurface: true,
            ),
          ),
          CoveWindowsWindowButton(
            icon: Icons.close_rounded,
            iconSize: 16,
            label: text.text('关闭'),
            onPressed: CoveWindowsWindowControls.close,
            height: 44,
            destructive: true,
            darkSurface: true,
          ),
        ],
      ),
    );
  }
}
