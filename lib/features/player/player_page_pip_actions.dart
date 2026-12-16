part of 'player_page.dart';

extension _PlayerPagePipActions on _PlayerPageState {
  Future<void> _enterPip() async {
    if (!mounted) return;
    _cancelTransientPlayerInteractions();
    _hideControlsTimer?.cancel();
    if (_isWindows) {
      await _setWindowsPlayerWindowMode(
        _windowsPlayerWindowMode == WindowsPlayerWindowMode.pictureInPicture
            ? WindowsPlayerWindowMode.main
            : WindowsPlayerWindowMode.pictureInPicture,
      );
      return;
    }
    _restoreControlsAfterPip = _showControls && !_controlsLocked;
    _updatePlayerState(() => _showControls = false);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    try {
      await _control('enterPip');
    } on Object {
      if (!mounted) return;
      _updatePlayerState(() {
        _showControls = _restoreControlsAfterPip;
        _restoreControlsAfterPip = false;
      });
      showCoveFeedback(
        context,
        context.l10n.text('无法进入画中画'),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }
}
