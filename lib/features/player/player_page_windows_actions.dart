part of 'player_page.dart';

extension _PlayerPageWindowsActions on _PlayerPageState {
  Future<void> _continueInExternalMpv() async {
    if (!isWindowsOnly || _isLocalPlayback || _isLeaving) return;
    final item = _currentItem;
    if (item == null) return;
    final resumePosition = await resolveExternalMpvResumePosition(
      context,
      server: _activeServer,
      item: item,
      series: _programDetailItem,
      serverPosition: _position,
    );
    if (!mounted || _isLeaving) return;
    final target = _target.copyWith(resumePosition: resumePosition);
    if (!ExternalPlaybackPolicy.isSafeServerMediaUrl(
      _activeServer,
      target.source,
    )) {
      showCoveFeedback(
        context,
        context.l10n.text('外部播放器只支持安全的服务器媒体链接'),
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }

    WindowsExternalMpvSession? externalSession;
    try {
      externalSession = await WindowsExternalMpvSessionManager.shared.launch(
        server: _activeServer,
        target: target,
        playbackPreferences: _preferences,
        ignoreInvalidCertificates: widget.preferences.ignoreInvalidCertificates,
        title: _currentItem?.name ?? _source.title,
        historyItem: item,
        historySeries: _programDetailItem,
        danmakuComments: _sessionDanmakuEnabled
            ? _activeDanmakuComments
            : const <DanmakuComment>[],
        startPaused: true,
      );
      if (!mounted) {
        await externalSession.resume();
        return;
      }

      _cancelNextEpisode();
      _cancelTransientPlayerInteractions();
      _sleepTimer.cancel();
      _cancelEmbyDanmakuLoad();
      _isLeaving = true;
      _playbackRuns.invalidatePendingReplacements();
      await _endCurrentPlayback(_position);
      await _setWindowsFullscreen(false);
      await WindowsPlayerWindow.setMode(WindowsPlayerWindowMode.main);
      await externalSession.resume();
      if (mounted) Navigator.of(context).pop();
    } on WindowsExternalMpvException catch (error) {
      _isLeaving = false;
      if (externalSession != null && !externalSession.isFinished) {
        await externalSession.cancelPreparedLaunch();
      }
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text(error.message),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } on Object {
      _isLeaving = false;
      if (externalSession != null && !externalSession.isFinished) {
        await externalSession.cancelPreparedLaunch();
      }
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('无法交接到外部 mpv'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _setWindowsFullscreen(bool enabled) async {
    if (!_isWindows) return;
    final fullscreen = await WindowsPlayerWindow.setFullscreen(enabled);
    if (mounted && _windowsFullscreen != fullscreen) {
      _updatePlayerState(() => _windowsFullscreen = fullscreen);
    }
  }

  void _onWindowsFullscreenChanged() {
    final fullscreen = CoveWindowsWindowControls.fullscreenState.value;
    if (mounted && _windowsFullscreen != fullscreen) {
      _updatePlayerState(() => _windowsFullscreen = fullscreen);
    }
  }

  void _toggleWindowsFullscreen() =>
      unawaited(_setWindowsFullscreen(!_windowsFullscreen));

  void _onWindowsPlayerWindowChanged() {
    final mode = CoveWindowsWindowControls.playerWindowMode.value;
    final alwaysOnTop = CoveWindowsWindowControls.playerWindowAlwaysOnTop.value;
    if (!mounted ||
        (_windowsPlayerWindowMode == mode &&
            _windowsPlayerWindowAlwaysOnTop == alwaysOnTop)) {
      return;
    }
    _updatePlayerState(() {
      _windowsPlayerWindowMode = mode;
      _windowsPlayerWindowAlwaysOnTop = alwaysOnTop;
    });
  }

  void _onWindowsPlayerWindowCloseRequested() {
    if (mounted && !_isLeaving) unawaited(_leavePlayer());
  }

  Future<void> _setWindowsPlayerWindowMode(WindowsPlayerWindowMode mode) async {
    if (!isWindowsOnly || _isLeaving) return;
    if (_windowsFullscreen) await _setWindowsFullscreen(false);
    final changed = await WindowsPlayerWindow.setMode(mode);
    if (!mounted || !changed) return;
    _updatePlayerState(() {
      _windowsPlayerWindowMode = mode;
      _windowsPlayerWindowAlwaysOnTop =
          CoveWindowsWindowControls.playerWindowAlwaysOnTop.value;
    });
    _revealControls();
  }

  void _toggleWindowsPlayerWindow() => unawaited(
    _setWindowsPlayerWindowMode(
      _windowsPlayerWindowMode == WindowsPlayerWindowMode.detached
          ? WindowsPlayerWindowMode.main
          : WindowsPlayerWindowMode.detached,
    ),
  );

  Future<void> _toggleWindowsAlwaysOnTop() async {
    if (_windowsPlayerWindowMode == WindowsPlayerWindowMode.main) return;
    final enabled = !_windowsPlayerWindowAlwaysOnTop;
    final changed = await WindowsPlayerWindow.setAlwaysOnTop(enabled);
    if (mounted && changed) {
      _updatePlayerState(() => _windowsPlayerWindowAlwaysOnTop = enabled);
      _revealControls();
    }
  }

  Future<void> _toggleDimSecondaryDisplays() async {
    if (!isWindowsOnly || _isLeaving) return;
    final target = !_dimSecondaryDisplays;
    await WindowsPlayerWindow.setDimSecondaryDisplays(target);
    if (!mounted) return;
    _updatePlayerState(() => _dimSecondaryDisplays = target);
    showCoveFeedback(
      context,
      context.l10n.text(target ? '已开启全屏副屏遮黑' : '已关闭全屏副屏遮黑'),
    );
  }

  Future<void> _toggleDynamicBlackBarCrop() async {
    if (!_usesMpv || _isLeaving) return;
    final target = !_dynamicBlackBarCropEnabled;
    final applied = await _mpvController.setDynamicBlackBarCrop(target);
    if (!mounted) return;
    _updatePlayerState(() => _dynamicBlackBarCropEnabled = applied);
    if (target && !applied) {
      _showWindowsPlayerOsd(
        context.l10n.text('当前视频暂不支持动态去黑边'),
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    _showWindowsPlayerOsd(
      context.l10n.text(applied ? '已开启动态去黑边' : '已关闭动态去黑边'),
      duration: const Duration(milliseconds: 1600),
    );
  }

  void _syncWindowsTaskbarPlaybackState({bool force = false}) {
    if (!isWindowsOnly || _isLeaving) return;
    if (!force &&
        _lastTaskbarVisible == true &&
        _lastTaskbarPlaying == _playing &&
        _lastTaskbarHasPrevious == _hasPrevious &&
        _lastTaskbarHasNext == _hasNext) {
      return;
    }
    _lastTaskbarVisible = true;
    _lastTaskbarPlaying = _playing;
    _lastTaskbarHasPrevious = _hasPrevious;
    _lastTaskbarHasNext = _hasNext;
    unawaited(
      WindowsPlayerWindow.setTaskbarPlaybackState(
        visible: true,
        playing: _playing,
        hasPrevious: _hasPrevious,
        hasNext: _hasNext,
      ),
    );
  }

  void _clearWindowsTaskbarPlaybackState() {
    if (!isWindowsOnly || _lastTaskbarVisible == false) return;
    _lastTaskbarVisible = false;
    unawaited(
      WindowsPlayerWindow.setTaskbarPlaybackState(
        visible: false,
        playing: false,
        hasPrevious: false,
        hasNext: false,
      ),
    );
  }

  void _startLinuxMpris() {
    if (!isLinuxDesktop) return;
    final service = LinuxMprisService(
      onPlay: () {
        if (mounted && !_playing) _togglePlayback();
      },
      onPause: () {
        if (mounted && _playing) _togglePlayback();
      },
      onPlayPause: () {
        if (mounted) _togglePlayback();
      },
      onStop: () {
        if (mounted && !_isLeaving) unawaited(_leavePlayer());
      },
      onNext: () {
        if (mounted && _hasNext) _playNext();
      },
      onPrevious: () {
        if (mounted && _hasPrevious) _playPrevious();
      },
      onSeek: (target) {
        if (mounted && _canSeek) {
          unawaited(_commitSeek(target.inMilliseconds.toDouble()));
        }
      },
    );
    _linuxMpris = service;
    unawaited(service.start());
    _syncLinuxMpris();
  }

  void _syncLinuxMpris() {
    final service = _linuxMpris;
    if (service == null || !mounted || _isLeaving) return;
    service.update(
      LinuxMprisSnapshot(
        title: _currentItem?.name ?? _source.title,
        subtitle: _source.subtitle ?? '',
        artworkUrl: _source.artworkUri?.toString(),
        playing: _playing,
        position: _position,
        duration: _duration,
        canGoNext: _hasNext,
        canGoPrevious: _hasPrevious,
        canSeek: _canSeek,
        speed: _speed,
      ),
    );
  }

  void _disposeLinuxMpris() {
    final service = _linuxMpris;
    _linuxMpris = null;
    if (service != null) unawaited(service.dispose());
  }
}
