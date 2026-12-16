part of 'player_page.dart';

extension _PlayerPageInteractions on _PlayerPageState {
  void _saveMediaDisplayPreference(Future<void> write) {
    unawaited(
      write.catchError((Object error) {
        if (mounted && !_isLeaving) {
          showCoveFeedback(
            context,
            context.l10n.text('媒体显示设置保存失败'),
            severity: CoveFeedbackSeverity.error,
          );
        }
      }),
    );
  }

  Future<void> _seekBy(
    int milliseconds, {
    bool propagateFailure = false,
  }) async {
    final maximum = _duration.inMilliseconds;
    if (maximum <= 0) {
      if (propagateFailure) throw StateError('当前媒体不支持定位');
      return;
    }
    final position = (_position.inMilliseconds + milliseconds).clamp(
      0,
      maximum,
    );
    await _commitSeek(position.toDouble(), propagateFailure: propagateFailure);
    _revealControls();
  }

  void _startRemoteSeekRepeat(LogicalKeyboardKey key, int milliseconds) {
    if (_remoteSeekRepeatKey == key && _remoteSeekRepeatTimer != null) return;
    _stopRemoteSeekRepeat();
    _remoteSeekRepeatKey = key;
    _remoteSeekRepeatDelta = milliseconds;
    _dispatchRemoteSeekRepeat();
    _remoteSeekRepeatTimer = Timer.periodic(
      const Duration(milliseconds: 300),
      (_) => _dispatchRemoteSeekRepeat(),
    );
  }

  void _dispatchRemoteSeekRepeat() {
    if (_remoteSeekRepeatInFlight || _remoteSeekRepeatKey == null) return;
    _remoteSeekRepeatInFlight = true;
    unawaited(
      _seekBy(_remoteSeekRepeatDelta)
          .whenComplete(() => _remoteSeekRepeatInFlight = false),
    );
  }

  void _stopRemoteSeekRepeat([LogicalKeyboardKey? key]) {
    if (key != null && _remoteSeekRepeatKey != key) return;
    _remoteSeekRepeatTimer?.cancel();
    _remoteSeekRepeatTimer = null;
    _remoteSeekRepeatKey = null;
    _remoteSeekRepeatDelta = 0;
  }

  KeyEventResult _onTvTimelineKey(FocusNode _, KeyEvent event) {
    if (!DeviceLayout.isTv(context) ||
        !_canSeek ||
        _duration <= Duration.zero) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      if (event is KeyDownEvent || event is KeyRepeatEvent) {
        final ui = widget.preferences.playerUiPreferences;
        final delta =
            (key == LogicalKeyboardKey.arrowLeft
                ? ui.rewindSeconds
                : ui.forwardSeconds) *
            1000;
        final maximum = _duration.inMilliseconds.toDouble();
        final base = _seekPreview ?? _position.inMilliseconds.toDouble();
        _remoteSeekPreviewActive = true;
        _hideControlsTimer?.cancel();
        _updateSeekPreview(
          (base + (key == LogicalKeyboardKey.arrowLeft ? -delta : delta))
              .clamp(0, maximum)
              .toDouble(),
        );
      }
      return KeyEventResult.handled;
    }
    if (isCoveActivationKey(event) && _remoteSeekPreviewActive) {
      final preview = _seekPreview;
      _remoteSeekPreviewActive = false;
      if (preview != null) unawaited(_commitSeek(preview));
      _scheduleControlHide();
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent &&
        (key == LogicalKeyboardKey.goBack ||
            key == LogicalKeyboardKey.escape) &&
        _remoteSeekPreviewActive) {
      _cancelRemoteSeekPreview();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _cancelRemoteSeekPreview() {
    if (!_remoteSeekPreviewActive) return;
    _remoteSeekPreviewActive = false;
    _clearSeekPreview();
    _scheduleControlHide();
  }

  void _onTvTimelineFocusChange(bool focused) {
    if (!focused) _cancelRemoteSeekPreview();
  }

  bool _isDirectionalNavigationKey(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.arrowLeft ||
      key == LogicalKeyboardKey.arrowRight ||
      key == LogicalKeyboardKey.arrowUp ||
      key == LogicalKeyboardKey.arrowDown;

  KeyEventResult _onRemoteKey(FocusNode _, KeyEvent event) {
    if (DeviceLayout.isTv(context) &&
        event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.contextMenu) {
      _revealControls();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) FocusScope.of(context).nextFocus();
      });
      return KeyEventResult.handled;
    }
    final releasedCommand = event is KeyUpEvent
        ? playerShortcutCommandForKey(event.logicalKey)
        : null;
    if (_isWindows &&
        event is KeyUpEvent &&
        event.logicalKey == LogicalKeyboardKey.arrowRight &&
        (_rightArrowHoldTimer != null || _keyboardTempSpeedActive)) {
      final wasTempSpeed = _keyboardTempSpeedActive;
      _rightArrowHoldTimer?.cancel();
      _rightArrowHoldTimer = null;
      _keyboardTempSpeedActive = false;
      if (wasTempSpeed) {
        _endLongPressSpeed();
      } else if (_canSeek) {
        unawaited(
          _seekBy(widget.preferences.playerUiPreferences.forwardSeconds * 1000),
        );
      }
      return KeyEventResult.handled;
    }
    if (releasedCommand == PlayerShortcutCommand.rewind ||
        releasedCommand == PlayerShortcutCommand.fastForward) {
      _stopRemoteSeekRepeat(event.logicalKey);
      return KeyEventResult.handled;
    }
    final primaryFocus = FocusManager.instance.primaryFocus;
    final focusIsInsidePlayer =
        primaryFocus == _remoteFocusNode ||
        (primaryFocus?.ancestors.contains(_remoteFocusNode) ?? false);
    if (_openControlPanels > 0) {
      return focusIsInsidePlayer
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (_isWindows && _hasTextInputFocus()) return KeyEventResult.ignored;
    if (_isWindows && !focusIsInsidePlayer) return KeyEventResult.ignored;
    if (DeviceLayout.isTv(context) &&
        event is KeyDownEvent &&
        !_controlsHaveFocus &&
        _showControls &&
        _isDirectionalNavigationKey(event.logicalKey)) {
      FocusScope.of(context).nextFocus();
      return KeyEventResult.handled;
    }
    if (DeviceLayout.isTv(context) &&
        _controlsHaveFocus &&
        _isDirectionalNavigationKey(event.logicalKey)) {
      return KeyEventResult.ignored;
    }
    final command = playerShortcutCommandForKey(event.logicalKey);
    if (command == null) return KeyEventResult.ignored;
    if ((command == PlayerShortcutCommand.frameBackward ||
            command == PlayerShortcutCommand.frameForward) &&
        !_playerCapabilities.supportsFrameStep) {
      return KeyEventResult.ignored;
    }
    if (event is KeyRepeatEvent) {
      if (_isWindows &&
          event.logicalKey == LogicalKeyboardKey.arrowRight &&
          (_rightArrowHoldTimer != null || _keyboardTempSpeedActive)) {
        return KeyEventResult.handled;
      }
      return KeyEventResult.handled;
    }
    if (_isWindows &&
        event.logicalKey == LogicalKeyboardKey.arrowRight &&
        _canSeek &&
        _preferences.longPressSpeedEnabled) {
      _rightArrowHoldTimer?.cancel();
      _keyboardTempSpeedActive = false;
      final boostSpeed = _preferences.longPressSpeed;
      _rightArrowHoldTimer = Timer(const Duration(milliseconds: 320), () {
        _rightArrowHoldTimer = null;
        if (!mounted || _isLeaving || _controlsLocked) return;
        _keyboardTempSpeedActive = true;
        _updatePlayerState(() {
          _longPressSpeedActive = true;
          _showLongPressSpeedHint = true;
          _longPressSpeedStart = boostSpeed;
          _longPressSpeedValue = boostSpeed;
        });
        unawaited(_applyLongPressSpeed(boostSpeed));
      });
      return KeyEventResult.handled;
    }
    switch (command) {
      case PlayerShortcutCommand.leave:
        if (_isWindows && _windowsFullscreen) {
          _toggleWindowsFullscreen();
        } else {
          _leavePlayer();
        }
      case PlayerShortcutCommand.togglePlayback:
        _togglePlayback();
      case PlayerShortcutCommand.rewind:
        _startRemoteSeekRepeat(
          event.logicalKey,
          -widget.preferences.playerUiPreferences.rewindSeconds * 1000,
        );
      case PlayerShortcutCommand.fastForward:
        _startRemoteSeekRepeat(
          event.logicalKey,
          widget.preferences.playerUiPreferences.forwardSeconds * 1000,
        );
      case PlayerShortcutCommand.frameBackward:
        unawaited(_stepFrame(backward: true));
      case PlayerShortcutCommand.frameForward:
        unawaited(_stepFrame(backward: false));
      case PlayerShortcutCommand.slower:
        _setSpeed(
          (_speed - .25)
              .clamp(playerMinimumSpeed, playerMaximumSpeed)
              .toDouble(),
        );
      case PlayerShortcutCommand.faster:
        _setSpeed(
          (_speed + .25)
              .clamp(playerMinimumSpeed, playerMaximumSpeed)
              .toDouble(),
        );
      case PlayerShortcutCommand.resetSpeed:
        _setSpeed(1);
      case PlayerShortcutCommand.doubleSpeed:
        _setSpeed(2);
      case PlayerShortcutCommand.toggleOrientationLock:
        _toggleOrientationLock();
      case PlayerShortcutCommand.toggleFullscreen:
        _toggleWindowsFullscreen();
      case PlayerShortcutCommand.revealControls:
        _revealControls();
        if (DeviceLayout.isTv(context)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) FocusScope.of(context).nextFocus();
          });
        }
    }
    return KeyEventResult.handled;
  }

  void _onDoubleTapDown(TapDownDetails details, double width) {
    if (!_canUseTouchGestures || !_isTouchGestureInput) return;
    final fraction = width <= 0 ? .5 : details.localPosition.dx / width;
    if (fraction >= 1 / 3 && fraction <= 2 / 3) {
      if (_preferences.centerDoubleTapEnabled) _togglePlayback();
      return;
    }
    if (!_preferences.sideDoubleTapSeekEnabled) return;
    final offset = _preferences.seekStepSeconds * 1000;
    _hapticFeedback();
    _seekBy(fraction < .5 ? -offset : offset);
  }

  void _onGestureSeekStart() {
    if (!_canUseTouchGestures) return;
    _endLongPressSpeed();
    if (!_canSeek || _duration <= Duration.zero) return;
    _gestureSeekStart = _position.inMilliseconds.toDouble();
    _gestureSeekDelta = 0;
    _seekPreview = _gestureSeekStart;
    _seekGestureLabel = _clock(Duration(milliseconds: _seekPreview!.round()));
    _hideControlsTimer?.cancel();
  }

  void _onGestureSeekUpdate(double deltaX, double width) {
    if (!_canUseTouchGestures) return;
    final start = _gestureSeekStart;
    final maximum = _duration.inMilliseconds.toDouble();
    if (start == null || maximum <= 0 || width <= 0) return;
    _gestureSeekDelta += deltaX;
    final span = math.min(maximum, const Duration(seconds: 90).inMilliseconds);
    final delta = span * _gestureSeekDelta / width;
    final preview = (start + delta).clamp(0, maximum).toDouble();
    _updateSeekPreview(preview);
  }

  void _updateSeekPreview(double value) {
    final showThumbnail =
        widget.preferences.playerUiPreferences.showSeekThumbnail;
    final useLocalThumbnail =
        showThumbnail && _canLoadLocalSeekThumbnail(_target);
    final useNativeThumbnail =
        useLocalThumbnail || _canLoadServerSeekThumbnail(_target);
    if (!useLocalThumbnail) _cancelSeekThumbnail();
    final origin =
        _gestureSeekStart ?? _seekSliderStart ?? _position.inMilliseconds;
    final delta = value - origin;
    _updatePlayerState(() {
      _seekPreview = value;
      _seekGestureLabel =
          '${delta >= 0 ? '+' : '-'}${(delta.abs() / 1000).round()} s  '
          '${_clock(Duration(milliseconds: value.round()))}';
      if (!showThumbnail ||
          (!useLocalThumbnail && _seekThumbnailPositionMs != value.round()) ||
          (_usesNativeVideo && !useNativeThumbnail) ||
          _source.offlineOnly) {
        _seekThumbnail = null;
        _seekThumbnailPositionMs = null;
      }
    });
    if (!showThumbnail ||
        (_usesNativeVideo && !useNativeThumbnail) ||
        _source.offlineOnly) {
      return;
    }
    if (useLocalThumbnail) {
      if (_localThumbnailGeneration != _thumbnailGeneration) {
        unawaited(_loadLocalDragThumbnails());
      }
      return;
    }
    final generation = _thumbnailGeneration;
    final playbackContext = _playbackRuns.snapshot();
    final target = _target;
    _thumbnailTimer = Timer(const Duration(milliseconds: 120), () async {
      if (!mounted ||
          _isLeaving ||
          generation != _thumbnailGeneration ||
          !_playbackRuns.isCurrent(playbackContext)) {
        return;
      }
      final positionMs = value.round();
      try {
        final bytes = await _loadSeekThumbnailForTarget(
          target,
          Duration(milliseconds: positionMs),
          isCurrent: () =>
              mounted &&
              !_isLeaving &&
              generation == _thumbnailGeneration &&
              _playbackRuns.isCurrent(playbackContext),
        );
        if (mounted &&
            !_isLeaving &&
            generation == _thumbnailGeneration &&
            _playbackRuns.isCurrent(playbackContext) &&
            widget.preferences.playerUiPreferences.showSeekThumbnail &&
            _seekPreview?.round() == positionMs &&
            bytes != null) {
          _updatePlayerState(() {
            _seekThumbnail = bytes;
            _seekThumbnailPositionMs = positionMs;
          });
        }
      } on PlatformException {
        // 预览帧不可用时仍允许正常定位。
      }
    });
  }

  Future<void> _loadLocalDragThumbnails() async {
    final generation = _thumbnailGeneration;
    final playbackContext = _playbackRuns.snapshot();
    final target = _target;
    _localThumbnailGeneration = generation;

    bool isCurrent() =>
        mounted &&
        !_isLeaving &&
        generation == _thumbnailGeneration &&
        _playbackRuns.isCurrent(playbackContext) &&
        widget.preferences.playerUiPreferences.showSeekThumbnail &&
        _seekPreview != null;

    // 拖动中保留最近一张预览，每次取帧完成后只读取最新位置。
    const intervalMs = 250;
    int previewPosition() => (_seekPreview! ~/ intervalMs) * intervalMs;
    try {
      while (isCurrent()) {
        final positionMs = previewPosition();
        if (positionMs == _seekThumbnailPositionMs) return;
        final bytes = await _loadSeekThumbnailForTarget(
          target,
          Duration(milliseconds: positionMs),
          isCurrent: isCurrent,
        );
        if (!isCurrent()) return;
        if (bytes != null) {
          _updatePlayerState(() {
            _seekThumbnail = bytes;
            _seekThumbnailPositionMs = positionMs;
          });
        }
        if (positionMs == previewPosition()) return;
      }
    } finally {
      if (_localThumbnailGeneration == generation) {
        _localThumbnailGeneration = null;
      }
    }
  }

  void _cancelSeekThumbnail() {
    _thumbnailGeneration += 1;
    _thumbnailTimer?.cancel();
    _thumbnailTimer = null;
  }

  void _clearSeekPreview({bool notify = true}) {
    _cancelSeekThumbnail();

    void clear() {
      _gestureSeekStart = null;
      _seekSliderStart = null;
      _gestureSeekDelta = 0;
      _seekPreview = null;
      _seekGestureLabel = null;
      _seekThumbnail = null;
      _seekThumbnailPositionMs = null;
    }

    if (notify && mounted) {
      _updatePlayerState(clear);
    } else {
      clear();
    }
  }

  void _persistPendingBrightness() {
    final brightness = _pendingMediaBrightness;
    _pendingMediaBrightness = null;
    if (brightness == null || !_isAndroid || _usesMpv) return;
    final current = widget.preferences.mediaDisplayPreference(
      _activeServer.id,
      _target.itemId,
    );
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(brightness: brightness),
      ),
    );
  }

  void _cancelTransientPlayerInteractions({bool notify = true}) {
    _rightArrowHoldTimer?.cancel();
    _rightArrowHoldTimer = null;
    _keyboardTempSpeedActive = false;
    _endLongPressSpeed(updateUi: false);
    _stopRemoteSeekRepeat();
    _verticalGestureGeneration++;
    _persistPendingBrightness();
    _systemLevelTimer?.cancel();
    _clearSeekPreview(notify: false);
    _remoteSeekPreviewActive = false;
    if (_playerTouchPointers.isEmpty) {
      _gestureStartedInSystemEdge = false;
    } else {
      _gestureCancelled = true;
    }

    void clear() {
      _showLongPressSpeedHint = false;
      _verticalGesture = null;
      _verticalGestureStart = null;
      _episodeSwipe = false;
      _verticalGestureDelta = 0;
      _systemLevel = null;
      _pinchZoomStart = null;
      _pinchZoomActive = false;
      _singlePointerGesture = null;
      _singlePointerMovement = Offset.zero;
    }

    if (notify && mounted) {
      _updatePlayerState(clear);
    } else {
      clear();
    }
  }

  Future<void> _onGestureSeekEnd() async {
    if (!_canUseTouchGestures) return;
    final preview = _seekPreview;
    if (_gestureSeekStart == null || preview == null) return;
    _gestureSeekStart = null;
    _gestureSeekDelta = 0;
    await _commitSeek(preview);
    _hapticFeedback();
    _revealControls();
  }

  void _onSliderSeekStart() {
    _hideControlsTimer?.cancel();
    _seekSliderStart = _position.inMilliseconds.toDouble();
    _updatePlayerState(() {
      _seekPreview = _seekSliderStart;
      _seekGestureLabel = _clock(_position);
    });
  }

  Future<void> _onSliderSeekEnd(double value) async {
    _seekSliderStart = null;
    await _commitSeek(value);
    _hapticFeedback();
    _revealControls();
  }

  Future<void> _commitSeek(double value, {bool propagateFailure = false}) async {
    final usesMdk = _usesMdk;
    if (usesMdk &&
        (_isLeaving ||
            _refreshingStream ||
            _switchingItem ||
            _switchingEngine ||
            _mdkController?.textureId.value == null)) {
      if (mounted) {
        _clearSeekPreview();
        showCoveFeedback(context, context.l10n.text('播放器正在准备，请稍后重试'));
      }
      if (propagateFailure) throw StateError('播放器正在准备，请稍后重试');
      return;
    }
    _cancelSeekThumbnail();
    final previousPosition = _position;
    final playbackContext = _playbackRuns.snapshot();
    final seekGeneration = ++_seekGeneration;
    final positionMs = value.round();
    final targetPosition = Duration(milliseconds: positionMs);
    if (targetPosition < _position) {
      for (final segment in _effectiveMediaSegments) {
        if (targetPosition < segment.end) {
          _skippedSegmentIds.remove(_segmentId(segment));
        }
      }
    }
    // The native event channel can still have a periodic snapshot for the
    // previous position queued when seekTo returns. Register the target first
    // so such a snapshot cannot visually undo a completed seek.
    _seekOverridePositionMs = positionMs;
    _seekOverrideUntil = DateTime.now().add(const Duration(seconds: 5));
    if (mounted) {
      _updatePlayerState(() {
        _position = targetPosition;
        _seekPreview = null;
        _seekThumbnail = null;
        _seekThumbnailPositionMs = null;
      });
    }
    try {
      await _control('seekTo', {'positionMs': positionMs});
      if (_playbackRuns.isCurrent(playbackContext) &&
          seekGeneration == _seekGeneration) {
        _localPlaybackCompleted = false;
      }
    } on PlatformException {
      if (mounted &&
          !_isLeaving &&
          _playbackRuns.isCurrent(playbackContext) &&
          seekGeneration == _seekGeneration) {
        _seekOverridePositionMs = null;
        _seekOverrideUntil = null;
        _updatePlayerState(() => _position = previousPosition);
        showCoveFeedback(
          context,
          context.l10n.text('跳转失败，请重试'),
          severity: CoveFeedbackSeverity.error,
        );
      }
      if (propagateFailure) rethrow;
    } on StateError catch (error) {
      if (!usesMdk) rethrow;
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'mdk_seek_failed',
        fields: {
          'position_ms': positionMs,
          'error': PlaybackDiagnostic.redact(
            error.toString(),
            sensitiveValues: _diagnosticSensitiveValues,
          ),
        },
      );
      if (mounted &&
          !_isLeaving &&
          _playbackRuns.isCurrent(playbackContext) &&
          seekGeneration == _seekGeneration) {
        _seekOverridePositionMs = null;
        _seekOverrideUntil = null;
        _updatePlayerState(() => _position = previousPosition);
        showCoveFeedback(
          context,
          context.l10n.text('跳转失败，请重试'),
          severity: CoveFeedbackSeverity.error,
        );
      }
      if (propagateFailure) rethrow;
    }
  }

  Future<void> _onVerticalGestureStart(
    DragStartDetails details,
    double width,
  ) async {
    if (!_canUseTouchGestures) return;
    _endLongPressSpeed();
    _hideControlsTimer?.cancel();
    if (widget.preferences.playerUiPreferences.swipeEpisodes &&
        _queue.length > 1 && !_target.isLive &&
        details.localPosition.dx > width / 3 &&
        details.localPosition.dx < width * 2 / 3) {
      _episodeSwipe = true;
      _verticalGestureDelta = 0;
      return;
    }
    final gesture = details.localPosition.dx < width / 2
        ? _VerticalGesture.brightness
        : _VerticalGesture.volume;
    if (gesture == _VerticalGesture.brightness &&
        !_preferences.brightnessGestureEnabled) {
      return;
    }
    if (gesture == _VerticalGesture.volume &&
        !_preferences.volumeGestureEnabled) {
      return;
    }
    final generation = ++_verticalGestureGeneration;
    _verticalGesture = gesture;
    _verticalGestureStart = null;
    _verticalGestureDelta = 0;
    try {
      final level = await Media3Video.control.invokeMethod<double>(
        gesture == _VerticalGesture.brightness ? 'brightness' : 'volume',
      );
      if (!mounted ||
          !_canUseTouchGestures ||
          generation != _verticalGestureGeneration ||
          _singlePointerGesture != _SinglePointerGesture.vertical) {
        return;
      }
      _updatePlayerState(() {
        _verticalGestureStart = level ?? .5;
      });
      _onVerticalGestureUpdate(0, MediaQuery.sizeOf(context).height);
    } on PlatformException {
      // The system-level controls are only available through the Android bridge.
    }
  }

  void _onVerticalGestureUpdate(double deltaY, double height) {
    if (!_canUseTouchGestures) return;
    if (_episodeSwipe) {
      _verticalGestureDelta += deltaY;
      return;
    }
    final gesture = _verticalGesture;
    final start = _verticalGestureStart;
    if (gesture == null || height <= 0) return;
    _verticalGestureDelta += deltaY;
    if (start == null) return;
    final level = (start - _verticalGestureDelta / (height * .72))
        .clamp(0.0, 1.0)
        .toDouble();
    _updatePlayerState(() => _systemLevel = level);
    if (gesture == _VerticalGesture.brightness) {
      _pendingMediaBrightness = level;
    }
    Media3Video.control.invokeMethod<double>(
      gesture == _VerticalGesture.brightness ? 'setBrightness' : 'setVolume',
      {'value': level},
    );
  }

  void _onVerticalGestureEnd() {
    _episodeSwipe = false;
    _verticalGestureGeneration++;
    _persistPendingBrightness();
    _verticalGesture = null;
    _verticalGestureStart = null;
    _verticalGestureDelta = 0;
    _systemLevelTimer?.cancel();
    _systemLevelTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) _updatePlayerState(() => _systemLevel = null);
    });
    _scheduleControlHide();
  }

  void _setSpeed(double speed) {
    final parsed = parsePlayerSpeed(speed.toString());
    if (parsed == null) {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('请输入 0.25 至 8.0 之间的数字'),
          severity: CoveFeedbackSeverity.warning,
        );
      }
      return;
    }
    _endLongPressSpeed();
    final generation = ++_speedChangeGeneration;
    _updatePlayerState(() => _speed = parsed);
    if (_isWindows) {
      _showWindowsPlayerOsd(
        '${context.l10n.text('倍速')} ${_speedLabel(parsed)}',
        duration: const Duration(milliseconds: 1400),
      );
    }
    unawaited(_applyManualSpeed(parsed, generation));
    _revealControls();
  }

  Future<void> _applyManualSpeed(double speed, int generation) async {
    if (!await _dispatchSpeed(speed)) {
      if (mounted && generation == _speedChangeGeneration && _speed == speed) {
        _updatePlayerState(() => _speed = _lastAppliedManualSpeed);
      }
      return;
    }
    _lastAppliedManualSpeed = speed;
    if (!mounted || generation != _speedChangeGeneration || _speed != speed) {
      return;
    }
    final ui = widget.preferences.playerUiPreferences;
    if (ui.speedCarryMode == SpeedCarryMode.always) {
      try {
        await widget.preferences.setPlayerUiPreferences(
          ui.copyWith(lastManualSpeed: speed),
        );
      } on Object {
        if (mounted && !_isLeaving && generation == _speedChangeGeneration) {
          showCoveFeedback(
            context,
            context.l10n.text('倍速记忆保存失败'),
            severity: CoveFeedbackSeverity.error,
          );
        }
      }
    }
  }

  void _setPlayerVolume(double value) {
    if (!_isWindows || !_playerCapabilities.supportsVolume || _isLeaving) {
      return;
    }
    final volume = value.clamp(0.0, 100.0).toDouble();
    _updatePlayerState(() {
      _volume = volume;
      if (volume > 0) _lastAudibleVolume = volume;
    });
    unawaited(_dispatchPlayerVolume(volume));
    _revealControls();
  }

  void _togglePlayerMute() {
    _setPlayerVolume(_volume <= 0 ? _lastAudibleVolume : 0);
  }

  Future<void> _dispatchPlayerVolume(double volume) async {
    try {
      await _control('setVolume', {'volume': volume});
    } on Object {
      if (mounted && !_isLeaving) {
        showCoveFeedback(
          context,
          context.l10n.text('音量设置失败'),
          severity: CoveFeedbackSeverity.warning,
        );
      }
    }
  }

  Future<bool> _dispatchSpeed(double speed) async {
    final request = ++_speedRequestGeneration;
    final operation = _speedDispatchTail.then((_) async {
      if (_isLeaving || request != _speedRequestGeneration) return false;
      try {
        await _control('setSpeed', {'speed': speed});
        return true;
      } on Object {
        if (mounted && !_isLeaving && request == _speedRequestGeneration) {
          showCoveFeedback(
            context,
            context.l10n.text('播放速度设置失败'),
            severity: CoveFeedbackSeverity.warning,
          );
        }
        return false;
      }
    });
    _speedDispatchTail = operation.then<void>((_) {});
    return operation;
  }

  Future<void> _selectPlaybackMediaSource(PlaybackMediaSource source) async {
    if (_isLocalPlayback || source.id == _target.mediaSourceId) return;
    final succeeded = await _refreshPlaybackTarget(
      mediaSourceIdOverride: source.id,
      retryReason: '切换媒体源',
      preserveCurrentOnFailure: true,
    );
    if (!succeeded || !mounted) return;
    _mediaSourceLocked = true;
    _attemptedMediaSourceIds
      ..clear()
      ..add(_target.mediaSourceId);
    _preferredSourceFingerprint = _target.mediaSourceFingerprint;
    final item = _currentItem;
    final fingerprint = _preferredSourceFingerprint;
    if (item != null && fingerprint != null) {
      unawaited(
        _rememberPlaybackSelection(
          item,
          PlaybackSelectionPreference(source: fingerprint),
        ),
      );
    }
  }

  Future<void> _selectPlaybackBitrate(int? maxMbps) async {
    if (_isLocalPlayback || maxMbps == _sessionMaxStreamingBitrateMbps) {
      return;
    }
    final succeeded = await _refreshPlaybackTarget(
      maxStreamingBitrateMbps: maxMbps,
      useNetworkBitrateLimit: maxMbps == null,
      retryReason: '切换码率上限',
      preserveCurrentOnFailure: true,
    );
    if (succeeded && _currentItem != null) {
      await _rememberPlaybackSelection(
        _currentItem!,
        PlaybackSelectionPreference(maxStreamingBitrateMbps: maxMbps ?? 0),
      );
    }
  }

  Future<void> _selectSubtitleMode(PlaybackSubtitleMode mode) async {
    if (_isLocalPlayback || mode == _subtitleMode) return;
    if (mode == PlaybackSubtitleMode.burn && _target.subtitleStreams.isEmpty) {
      showCoveFeedback(context, context.l10n.text('当前媒体没有可烧录的字幕'));
      return;
    }
    await _refreshPlaybackTarget(
      subtitleMode: mode,
      retryReason: '切换字幕烧录',
      preserveCurrentOnFailure: true,
    );
  }

  bool get _isWindowsMouseGesture =>
      _isWindows &&
      (_lastPlayerPointerKind == PointerDeviceKind.mouse ||
          _lastPlayerPointerKind == PointerDeviceKind.trackpad);

  void _startLongPressSpeed(LongPressStartDetails details) {
    final preferences = _preferences;
    if (!_canUseTouchGestures ||
        (!_isTouchGestureInput && !_isWindowsMouseGesture) ||
        !preferences.longPressSpeedEnabled ||
        _gestureSeekStart != null) {
      return;
    }
    final ui = widget.preferences.playerUiPreferences;
    final speed =
        !_isWindowsMouseGesture &&
            ui.leftLongPressSlowEnabled &&
            details.localPosition.dx < MediaQuery.sizeOf(context).width / 2
        ? ui.leftLongPressSlowSpeed
        : preferences.longPressSpeed;
    _updatePlayerState(() {
      _longPressSpeedActive = true;
      _showLongPressSpeedHint = true;
      _longPressSpeedStart = speed;
      _longPressSpeedValue = speed;
    });
    _hapticFeedback();
    unawaited(_applyLongPressSpeed(speed));
  }

  void _updateLongPressSpeed(LongPressMoveUpdateDetails details) {
    if (!_longPressSpeedActive ||
        !_canUseTouchGestures ||
        (!_isTouchGestureInput && !_isWindowsMouseGesture) ||
        !widget.preferences.playerUiPreferences.longPressSwipeSpeedEnabled) {
      return;
    }
    final width = MediaQuery.sizeOf(context).width;
    if (width <= 0) return;
    final steps = (details.offsetFromOrigin.dx / width * 10).round();
    final speed = (((_longPressSpeedStart * 100).round() + steps * 10) / 100)
        .clamp(playerMinimumSpeed, playerMaximumSpeed)
        .toDouble();
    if (speed == _longPressSpeedValue) return;
    _updatePlayerState(() => _longPressSpeedValue = speed);
    unawaited(_applyLongPressSpeed(speed));
  }

  Future<void> _applyLongPressSpeed(double speed) async {
    final request = _speedRequestGeneration + 1;
    if (await _dispatchSpeed(speed) ||
        !mounted ||
        !_longPressSpeedActive ||
        request != _speedRequestGeneration ||
        _longPressSpeedValue != speed) {
      return;
    }
    _endLongPressSpeed();
  }

  void _hapticFeedback() {
    if (_isAndroid) unawaited(HapticFeedback.selectionClick());
  }

  void _endLongPressSpeed({bool updateUi = true}) {
    if (!_longPressSpeedActive) return;
    _longPressSpeedActive = false;
    if (updateUi) _hapticFeedback();
    if (updateUi && mounted) {
      _updatePlayerState(() {
        _showLongPressSpeedHint = false;
        _longPressSpeedValue = _speed;
      });
    }
    unawaited(_dispatchSpeed(_speed));
  }

  String _speedLabel(double speed) =>
      '${speed.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}x';

  Future<bool> _setResizeMode(String mode) async {
    final generation = ++_resizeModeChangeGeneration;
    final playbackRun = _playbackRuns.run;
    final serverId = _activeServer.id;
    final itemId = _target.itemId;
    try {
      if (!_usesNativeVideo) {
        await _control('setResizeMode', {'mode': mode});
      }
      if (!mounted ||
          _isLeaving ||
          playbackRun != _playbackRuns.run ||
          generation != _resizeModeChangeGeneration) {
        return false;
      }
      _updatePlayerState(() {
        _resizeMode = mode;
        _videoZoom = 1;
      });
      if (_isWindows && mounted) {
        final modeLabel = switch (mode) {
          'fill' => context.l10n.text('填充'),
          'original' => context.l10n.text('原始比例'),
          'stretch' => context.l10n.text('拉伸'),
          _ => context.l10n.text('适应'),
        };
        _showWindowsPlayerOsd(
          '${context.l10n.text('画面比例')}: $modeLabel',
          duration: const Duration(milliseconds: 1400),
        );
      }
    } on Object {
      if (mounted && !_isLeaving && generation == _resizeModeChangeGeneration) {
        showCoveFeedback(
          context,
          context.l10n.text('画面比例设置失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
      return false;
    }
    final current = widget.preferences.mediaDisplayPreference(serverId, itemId);
    try {
      await widget.preferences.setMediaDisplayPreference(
        serverId,
        itemId,
        current.copyWith(resizeMode: mode, clearVideoZoom: true),
      );
    } on Object {
      if (mounted && !_isLeaving && playbackRun == _playbackRuns.run) {
        showCoveFeedback(
          context,
          context.l10n.text('画面比例已应用到本次播放，但保存失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
    if (!mounted ||
        _isLeaving ||
        playbackRun != _playbackRuns.run ||
        generation != _resizeModeChangeGeneration) {
      return false;
    }
    _revealControls();
    return true;
  }

  void _previewVideoZoom(double value) {
    _updatePlayerState(() => _videoZoom = value.clamp(.5, 3.0).toDouble());
  }

  void _setVideoZoom(double value) {
    final zoom = value.clamp(.5, 3.0).toDouble();
    _previewVideoZoom(zoom);
    final current = _mediaDisplayPreference;
    unawaited(
      widget.preferences
          .setMediaDisplayPreference(
            _activeServer.id,
            _target.itemId,
            current.copyWith(videoZoom: zoom, clearVideoZoom: zoom == 1),
          )
          .catchError((Object error) {
            if (mounted && !_isLeaving) {
              showCoveFeedback(
                context,
                context.l10n.text('缩放已应用到本次播放，但保存失败'),
                severity: CoveFeedbackSeverity.error,
              );
            }
          }),
    );
  }

  void _setAudioDelay(int milliseconds) {
    if (!_usesMpv || milliseconds < -10000 || milliseconds > 10000) return;
    final generation = ++_audioDelayChangeGeneration;
    final playbackRun = _playbackRuns.run;
    final itemId = _target.itemId;
    _audioDelayChange = _audioDelayChange.then((_) async {
      if (!mounted ||
          _isLeaving ||
          !_usesMpv ||
          playbackRun != _playbackRuns.run ||
          generation != _audioDelayChangeGeneration) {
        return;
      }
      try {
        await _mpvController.setAudioDelay(milliseconds);
        if (!mounted ||
            _isLeaving ||
            !_usesMpv ||
            playbackRun != _playbackRuns.run ||
            generation != _audioDelayChangeGeneration) {
          return;
        }
        final current = widget.preferences.mediaDisplayPreference(
          _activeServer.id,
          itemId,
        );
        await widget.preferences.setMediaDisplayPreference(
          _activeServer.id,
          itemId,
          current.copyWith(audioDelayMilliseconds: milliseconds),
        );
      } on Object {
        if (mounted &&
            !_isLeaving &&
            generation == _audioDelayChangeGeneration) {
          showCoveFeedback(
            context,
            context.l10n.text('音频延迟设置失败'),
            severity: CoveFeedbackSeverity.error,
          );
        }
      }
    });
  }

  void _setSubtitleDelay(int milliseconds) {
    if (milliseconds < -10000 || milliseconds > 10000) return;
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(subtitleDelayMilliseconds: milliseconds),
      ),
    );
  }

  void _setSecondarySubtitleDelay(int milliseconds) {
    if (milliseconds < -10000 || milliseconds > 10000 || _usesMpv) return;
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(
          secondarySubtitleScale: _secondarySubtitleScale,
          secondarySubtitlePosition: _secondarySubtitlePosition,
          secondarySubtitleBold: _secondarySubtitleBold,
          secondarySubtitleColor: _secondarySubtitleColor,
          secondarySubtitleDelayMilliseconds: milliseconds,
        ),
      ),
    );
    _syncEmbeddedSecondarySubtitle(force: true);
  }

  void _setPrimarySubtitleInheritance(bool inherit) {
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(
          subtitleScale: inherit ? null : _subtitleScale,
          subtitleBottomPadding: inherit ? null : _subtitleBottomPadding,
          subtitleBold: inherit ? null : _subtitleBold,
          subtitleDelayMilliseconds: inherit
              ? null
              : _subtitleDelayMilliseconds,
          clearSubtitleScale: inherit,
          clearSubtitleBottomPadding: inherit,
          clearSubtitleBold: inherit,
          clearSubtitleDelay: inherit,
        ),
      ),
    );
  }

  void _setSecondarySubtitleInheritance(bool inherit) {
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(
          secondarySubtitleScale: inherit ? null : _secondarySubtitleScale,
          secondarySubtitlePosition: inherit
              ? null
              : _secondarySubtitlePosition,
          secondarySubtitleBold: _usesMpv
              ? current.secondarySubtitleBold
              : inherit
              ? null
              : _secondarySubtitleBold,
          secondarySubtitleColor: _usesMpv
              ? current.secondarySubtitleColor
              : inherit
              ? null
              : _secondarySubtitleColor,
          secondarySubtitleDelayMilliseconds: _usesMpv
              ? current.secondarySubtitleDelayMilliseconds
              : inherit
              ? null
              : _secondarySubtitleDelayMilliseconds,
          clearSecondarySubtitleScale: inherit,
          clearSecondarySubtitlePosition: inherit,
          clearSecondarySubtitleBold: inherit && !_usesMpv,
          clearSecondarySubtitleColor: inherit && !_usesMpv,
          clearSecondarySubtitleDelay: inherit && !_usesMpv,
        ),
      ),
    );
  }

  void _setMediaSubtitleScale(double scale) {
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(
          subtitleScale: scale,
          subtitleBottomPadding: _subtitleBottomPadding,
        ),
      ),
    );
  }

  void _setMediaSecondarySubtitleScale(double scale) {
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(
          secondarySubtitleScale: scale,
          secondarySubtitlePosition: _secondarySubtitlePosition,
          secondarySubtitleBold: _usesMpv
              ? current.secondarySubtitleBold
              : _secondarySubtitleBold,
          secondarySubtitleColor: _usesMpv
              ? current.secondarySubtitleColor
              : _secondarySubtitleColor,
          secondarySubtitleDelayMilliseconds: _usesMpv
              ? current.secondarySubtitleDelayMilliseconds
              : _secondarySubtitleDelayMilliseconds,
        ),
      ),
    );
  }

  void _setMediaSecondarySubtitlePosition(int position) {
    if (position < 0 || position > 150) return;
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(
          secondarySubtitleScale: _secondarySubtitleScale,
          secondarySubtitlePosition: position,
          secondarySubtitleBold: _usesMpv
              ? current.secondarySubtitleBold
              : _secondarySubtitleBold,
          secondarySubtitleColor: _usesMpv
              ? current.secondarySubtitleColor
              : _secondarySubtitleColor,
          secondarySubtitleDelayMilliseconds: _usesMpv
              ? current.secondarySubtitleDelayMilliseconds
              : _secondarySubtitleDelayMilliseconds,
        ),
      ),
    );
  }

  void _setMediaSecondarySubtitleBold(bool bold) {
    if (_usesMpv) return;
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(
          secondarySubtitleScale: _secondarySubtitleScale,
          secondarySubtitlePosition: _secondarySubtitlePosition,
          secondarySubtitleDelayMilliseconds:
              _secondarySubtitleDelayMilliseconds,
          secondarySubtitleBold: bold,
          secondarySubtitleColor: _secondarySubtitleColor,
        ),
      ),
    );
  }

  void _setMediaSecondarySubtitleColor(int color) {
    if (_usesMpv) return;
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(
          secondarySubtitleScale: _secondarySubtitleScale,
          secondarySubtitlePosition: _secondarySubtitlePosition,
          secondarySubtitleDelayMilliseconds:
              _secondarySubtitleDelayMilliseconds,
          secondarySubtitleBold: _secondarySubtitleBold,
          secondarySubtitleColor: color,
        ),
      ),
    );
  }

  void _setMediaSubtitleBottomPadding(double padding) {
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(
          subtitleScale: _subtitleScale,
          subtitleBottomPadding: padding,
        ),
      ),
    );
  }

  void _setMediaSubtitleBold(bool bold) {
    final current = _mediaDisplayPreference;
    _saveMediaDisplayPreference(
      widget.preferences.setMediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
        current.copyWith(subtitleBold: bold),
      ),
    );
  }

  Future<void> _resetPlaybackSubtitleStyle() async {
    final current = _mediaDisplayPreference;
    await widget.preferences.setMediaDisplayPreference(
      _activeServer.id,
      _target.itemId,
      current.copyWith(
        clearSubtitleScale: true,
        clearSecondarySubtitleScale: true,
        clearSecondarySubtitlePosition: true,
        clearSecondarySubtitleBold: true,
        clearSecondarySubtitleColor: true,
        clearSecondarySubtitleDelay: true,
        clearSubtitleBottomPadding: true,
        clearSubtitleBold: true,
        clearSubtitleDelay: true,
      ),
    );
  }

  void _onPinchZoomStart(ScaleStartDetails details) {
    if (!_canUseTouchGestures) return;
    _endLongPressSpeed();
    _hideControlsTimer?.cancel();
    _pinchZoomStart = _videoZoom;
    _pinchZoomActive = false;
  }

  void _onPinchZoomUpdate(ScaleUpdateDetails details) {
    if (!_canUseTouchGestures) return;
    if (details.pointerCount < 2) return;
    final start = _pinchZoomStart;
    if (start == null) return;
    final zoom = (start * details.scale).clamp(.5, 3.0).toDouble();
    if ((zoom - _videoZoom).abs() < .005) return;
    _updatePlayerState(() {
      _videoZoom = zoom;
      _pinchZoomActive = true;
    });
  }

  void _onPinchZoomEnd(ScaleEndDetails details) {
    if (!_canUseTouchGestures) return;
    final changed = _pinchZoomActive;
    _pinchZoomStart = null;
    _pinchZoomActive = false;
    if (changed) {
      final current = widget.preferences.mediaDisplayPreference(
        _activeServer.id,
        _target.itemId,
      );
      _saveMediaDisplayPreference(
        widget.preferences.setMediaDisplayPreference(
          _activeServer.id,
          _target.itemId,
          current.copyWith(videoZoom: _videoZoom),
        ),
      );
      _hapticFeedback();
    }
    _scheduleControlHide();
  }

  void _onUnifiedScaleStart(ScaleStartDetails details) {
    final isWindowsMouse = _isWindowsMouseGesture;
    if (!_canUseTouchGestures || (!_isTouchGestureInput && !isWindowsMouse)) {
      return;
    }
    _singlePointerGesture = null;
    _singlePointerMovement = Offset.zero;
    _singlePointerStart = details.localFocalPoint;
    if (isWindowsMouse) return;
    if (details.kind != PointerDeviceKind.touch) {
      _gestureStartedInSystemEdge = _isInSystemGestureEdge(
        details.localFocalPoint,
      );
    }
    if (_gestureStartedInSystemEdge) return;
    _onPinchZoomStart(details);
  }

  void _onUnifiedScaleUpdate(ScaleUpdateDetails details) {
    final isWindowsMouse = _isWindowsMouseGesture;
    if (!_canUseTouchGestures || (!_isTouchGestureInput && !isWindowsMouse)) {
      return;
    }
    if (_gestureStartedInSystemEdge) return;
    if (isWindowsMouse) {
      if (details.pointerCount > 1 || _longPressSpeedActive) return;
      var gesture = _singlePointerGesture;
      var delta = details.focalPointDelta;
      if (gesture == null) {
        _singlePointerMovement += delta;
        final movement = _singlePointerMovement;
        if (movement.dx.abs() < 12 ||
            movement.dx.abs() < movement.dy.abs() * 1.4 ||
            !_preferences.horizontalSeekGestureEnabled) {
          return;
        }
        gesture = _SinglePointerGesture.seek;
        _onGestureSeekStart();
        _singlePointerGesture = gesture;
        delta = movement;
      }
      _onGestureSeekUpdate(delta.dx, MediaQuery.sizeOf(context).width);
      return;
    }
    if (details.pointerCount >= 2) {
      final gesture = _singlePointerGesture;
      if (gesture == _SinglePointerGesture.seek) {
        _clearSeekPreview();
      } else if (gesture == _SinglePointerGesture.vertical) {
        _onVerticalGestureEnd();
      }
      _singlePointerGesture = null;
      _onPinchZoomUpdate(details);
      return;
    }
    if (_gestureHadMultiplePointers) return;

    var gesture = _singlePointerGesture;
    var delta = details.focalPointDelta;
    if (gesture == null) {
      _singlePointerMovement += delta;
      final movement = _singlePointerMovement;
      final horizontal = movement.dx.abs() >= movement.dy.abs();
      final major = horizontal ? movement.dx.abs() : movement.dy.abs();
      final minor = horizontal ? movement.dy.abs() : movement.dx.abs();
      if (movement.distance < 8 ||
          (major < minor * 1.25 && movement.distance < 32)) {
        return;
      }
      final preferences = _preferences;
      if (horizontal && preferences.horizontalSeekGestureEnabled) {
        gesture = _SinglePointerGesture.seek;
        _onGestureSeekStart();
      } else if (!horizontal &&
          !_isWindows &&
          (preferences.brightnessGestureEnabled ||
              preferences.volumeGestureEnabled ||
              widget.preferences.playerUiPreferences.swipeEpisodes)) {
        gesture = _SinglePointerGesture.vertical;
        unawaited(
          _onVerticalGestureStart(
            DragStartDetails(localPosition: _singlePointerStart),
            MediaQuery.sizeOf(context).width,
          ),
        );
      } else {
        return;
      }
      _singlePointerGesture = gesture;
      delta = movement;
    }

    switch (gesture) {
      case _SinglePointerGesture.seek:
        _onGestureSeekUpdate(
          delta.dx,
          MediaQuery.sizeOf(context).width,
        );
      case _SinglePointerGesture.vertical:
        _onVerticalGestureUpdate(
          delta.dy,
          MediaQuery.sizeOf(context).height,
        );
    }
  }

  Future<void> _onUnifiedScaleEnd(ScaleEndDetails details) async {
    final isWindowsMouse = _isWindowsMouseGesture;
    if (!_isTouchGestureInput && !isWindowsMouse) return;
    if (isWindowsMouse) {
      final gesture = _singlePointerGesture;
      _singlePointerGesture = null;
      _singlePointerMovement = Offset.zero;
      if (gesture == _SinglePointerGesture.seek) {
        if (_gestureCancelled) {
          _clearSeekPreview();
        } else {
          await _onGestureSeekEnd();
        }
      }
      return;
    }
    final excluded = _gestureStartedInSystemEdge;
    if (details.pointerCount == 0) _gestureStartedInSystemEdge = false;
    if (excluded) return;
    final gesture = _singlePointerGesture;
    _singlePointerGesture = null;
    _singlePointerMovement = Offset.zero;
    switch (gesture) {
      case _SinglePointerGesture.seek:
        if (_gestureCancelled ||
            _gestureHadMultiplePointers ||
            details.pointerCount > 0) {
          _clearSeekPreview();
        } else {
          _onPinchZoomEnd(details);
          await _onGestureSeekEnd();
          return;
        }
      case _SinglePointerGesture.vertical:
        final changeEpisode = _episodeSwipe && !_gestureCancelled &&
            !_gestureHadMultiplePointers && details.pointerCount == 0 &&
            _canUseTouchGestures && !_switchingItem;
        final distance = _verticalGestureDelta;
        _onVerticalGestureEnd();
        if (changeEpisode && distance <= -72 && _hasNext) {
          unawaited(_playNext());
        } else if (changeEpisode && distance >= 72 && _hasPrevious) {
          unawaited(_playPrevious());
        }
      case null:
        break;
    }
    _onPinchZoomEnd(details);
  }

  bool _isInSystemGestureEdge(Offset position) {
    final media = MediaQuery.of(context);
    final insets = media.systemGestureInsets;
    final size = media.size;
    final left = insets.left.clamp(24.0, 48.0);
    final right = insets.right.clamp(24.0, 48.0);
    final top = insets.top.clamp(16.0, 32.0);
    final bottom = insets.bottom.clamp(24.0, 48.0);
    return position.dx <= left ||
        position.dx >= size.width - right ||
        position.dy <= top ||
        position.dy >= size.height - bottom;
  }
}
