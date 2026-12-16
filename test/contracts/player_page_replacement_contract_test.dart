import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'player_library_source.dart';

void main() {
  final playerPage = readPlayerLibrary();

  test('the active player control layer separates direct and more actions', () {
    final controls = _classBody(playerPage, '_PlayerControlLayer');

    expect(controls, contains('_showMorePanel(context)'));
    expect(controls, contains('_showSpeedPicker(context)'));
    expect(controls, contains('_showResizeModePicker(context)'));
    expect(controls, contains('showCoveAdaptiveSheet<void>'));
    expect(controls, contains('Icons.audiotrack_rounded'));
    expect(controls, contains('Icons.subtitles_outlined'));
    expect(controls, contains('Icons.replay_10_rounded'));
    expect(controls, contains('Icons.forward_10_rounded'));
    expect(controls, contains('Icons.memory_outlined'));
    expect(controls, isNot(contains('PopupMenuButton')));
  });

  test(
    'every asynchronous source replacement is guarded before it mutates playback',
    () {
      for (final method in [
        '_refreshPlaybackTarget',
        '_switchTo',
        '_switchPlaybackEngine',
      ]) {
        final body = _methodBody(playerPage, method);
        final abandon = method == '_refreshPlaybackTarget' ? 'return false;' : 'return;';
        expect(
          body,
          contains('final replacement = _playbackRuns.beginReplacement();'),
          reason: '$method must own a new playback replacement token.',
        );
        expect(
          body,
          contains('if (!_ownsPlaybackReplacement(replacement)) $abandon'),
          reason: '$method must abandon stale negotiation results.',
        );
        expect(
          body,
          contains('if (!_playbackRuns.commit(replacement)) $abandon'),
          reason:
              '$method must advance the render session only after a current commit.',
        );
      }
    },
  );

  test('source replacements carry the active track selection', () {
    for (final method in ['_refreshPlaybackTarget', '_switchPlaybackEngine']) {
      final body = _methodBody(playerPage, method);
      expect(body, contains('audioStreamIndex:'));
      expect(body, contains('subtitleStreamIndex:'));
    }
    final queueSwitch = _methodBody(playerPage, '_switchTo');
    expect(queueSwitch, contains('playbackSelection('));
    expect(queueSwitch, contains('_streamIndexForFingerprint'));
    expect(queueSwitch, contains('mediaSourceFingerprint:'));
    expect(queueSwitch, isNot(contains('audioStreamIndex:')));
    expect(queueSwitch, isNot(contains('subtitleStreamIndex:')));
    expect(playerPage, contains('_preferredAudioStreamIndex'));
    expect(playerPage, contains('_preferredSubtitleStreamIndex'));
    expect(playerPage, contains('_preferredSecondarySubtitleStreamIndex'));
    expect(playerPage, contains('_subtitleSelectionDisabled'));
    for (final method in [
      '_refreshPlaybackTarget',
      '_switchTo',
      '_switchPlaybackEngine',
    ]) {
      expect(
        _methodBody(playerPage, method),
        contains('_externalSubtitlesForTarget('),
        reason: '$method must preserve a saved secondary subtitle.',
      );
    }
  });

  test('remote STRM failure retries once through the server stream', () {
    final fallback = _methodBody(playerPage, '_fallbackRemoteDirectSource');
    final refresh = _methodBody(playerPage, '_refreshPlaybackTarget');
    final media3Events = _methodBody(playerPage, '_handleEvent');

    expect(fallback, contains('_canFallbackRemoteDirectSource'));
    expect(fallback, contains('forceServerFallback: true'));
    expect(fallback, contains("retryReason: 'STRM 直连失败'"));
    expect(
      refresh,
      contains('enableDirectPlay: !_remoteDirectFallbackAttempted'),
    );
    expect(refresh, contains('forceTranscode:'));
    expect(refresh, contains('_isEmyaRedirectSource(_target.source)'));
    expect(
      media3Events,
      contains('if (_fallbackRemoteDirectSource()) return;'),
    );
    expect(
      _methodBody(playerPage, '_onPlaybackUnexpectedEnd'),
      contains(
        'if (!_isLocalPlayback && _fallbackRemoteDirectSource()) return;',
      ),
    );

    final switchToMpv = _methodBody(playerPage, '_switchPlaybackEngine');
    expect(switchToMpv, contains('startPosition: position'));
    expect(
      switchToMpv,
      contains('enableDirectPlay: !_remoteDirectFallbackAttempted'),
    );
  });

  test('source replacements keep artwork on the negotiated server base', () {
    expect(
      playerPage,
      contains('Server _serverForTarget(PlaybackTarget target)'),
    );
    expect(playerPage, contains('_artworkForTarget(target, _currentItem)'));
    expect(playerPage, contains('_artworkForTarget(target, item)'));
    expect(playerPage, contains('target.reportServerUrl.trim()'));
  });

  test(
    'stopping a replaced session and leaving the player invalidate stale work',
    () {
      final stopForReplacement = _methodBody(
        playerPage,
        '_endCurrentPlaybackForReplacement',
      );
      expect(
        stopForReplacement,
        contains('if (!_ownsPlaybackReplacement(replacement)) return false;'),
      );
      expect(stopForReplacement, contains('await _reportStopped(position);'));
      expect(stopForReplacement, contains("await _control('stop');"));

      for (final method in ['dispose', '_leavePlayer']) {
        expect(
          _methodBody(playerPage, method),
          contains('_playbackRuns.invalidatePendingReplacements();'),
          reason:
              '$method must invalidate an in-flight negotiation before exit.',
        );
      }
    },
  );

  test('playback errors are owned and dismissed with their player session', () {
    expect(playerPage, contains('CoveFeedbackHandle? _playbackErrorFeedback;'));
    expect(playerPage, contains('_playbackFeedbackMessengerKey'));
    expect(playerPage, contains('child: ScaffoldMessenger('));
    final dismiss = _methodBody(playerPage, '_dismissPlaybackErrorFeedback');
    expect(dismiss, contains('_playbackErrorFeedback = null;'));
    expect(dismiss, contains('feedback?.dismiss();'));

    final feedback = _methodBody(playerPage, '_showPlaybackError');
    expect(feedback, contains('_dismissPlaybackErrorFeedback();'));
    expect(feedback, contains('_playbackErrorFeedback = showCoveFeedback('));
    expect(
      feedback,
      contains('scaffoldMessenger: _playbackFeedbackMessengerKey.currentState'),
    );

    for (final method in [
      '_refreshPlaybackTarget',
      '_switchTo',
      '_switchPlaybackEngine',
      '_leavePlayerNow',
      'dispose',
    ]) {
      expect(
        _methodBody(playerPage, method),
        contains('_dismissPlaybackErrorFeedback();'),
        reason: '$method must not leave a player error on another route.',
      );
    }
  });

  test('failed renegotiation ends the active playback run', () {
    final refresh = _methodBody(playerPage, '_refreshPlaybackTarget');
    final finishFailure = _methodBody(
      playerPage,
      '_finishFailedPlaybackReplacement',
    );

    expect(
      RegExp(r'await _finishFailedPlaybackReplacement\(').allMatches(refresh),
      hasLength(2),
    );
    expect(finishFailure, contains('_endCurrentPlaybackForReplacement('));
    expect(finishFailure, contains('_terminalPlaybackRun = replacement.run'));
    expect(finishFailure, contains('_playing = false'));
    expect(finishFailure, contains('_buffering = false'));
    expect(finishFailure, contains('isPlaying: false'));
    expect(finishFailure, contains('isBuffering: false'));
    expect(finishFailure, isNot(contains('_playbackRuns.commit')));

    for (final method in [
      '_handleEvent',
      '_onPlaybackVideoSnapshot',
      '_onMpvTracks',
      '_onMpvCompleted',
      '_onPlaybackUnexpectedEnd',
      '_finishMpvCompletion',
      '_onNativeError',
    ]) {
      expect(
        _methodBody(playerPage, method),
        contains('_acceptsPlaybackEvents'),
        reason: '$method must ignore events from a terminal playback run.',
      );
    }

    final togglePlayback = _methodBody(playerPage, '_togglePlayback');
    expect(togglePlayback, contains('if (!_acceptsPlaybackEvents)'));
    expect(
      togglePlayback,
      contains("_refreshPlaybackTarget(retryReason: '播放失败')"),
    );
  });

  test('final playback errors expose one bounded recovery action', () {
    final media3Events = _methodBody(playerPage, '_handleEvent');
    expect(media3Events, contains('_terminalPlaybackRun = _playbackRuns.run'));
    expect(
      media3Events,
      contains('_showPlaybackError(diagnostic.message, category: category)'),
    );

    final mpvError = _methodBody(playerPage, '_onNativeError');
    expect(mpvError, contains('MpvNetworkPolicy.classifyOpenFailure('));
    expect(mpvError, contains('playMethod: _target.playMethod'));
    expect(mpvError, contains("failure.category == 'stream_expired'"));
    expect(mpvError, contains("event: 'mpv_source_open_failed'"));
    expect(mpvError, contains("'emya_redirect_source'"));
    expect(mpvError, contains("'error': PlaybackDiagnostic.redact("));
    expect(mpvError, contains('shouldRenegotiateBeforeReady(failure)'));
    expect(mpvError, contains('!_refreshedCurrentStream'));
    expect(mpvError, contains('_playbackRuns.beginReplacement()'));
    expect(mpvError, contains('_finishNativeError('));
    final prematureEnd = _methodBody(playerPage, '_onPlaybackUnexpectedEnd');
    expect(prematureEnd, contains("event: 'mpv_premature_end'"));
    expect(prematureEnd, contains("retryReason: 'MPV 媒体流提前结束'"));
    expect(prematureEnd, contains('MpvNetworkPolicy.prematureStreamEnd('));
    expect(prematureEnd, contains('_finishNativeError('));
    final finishMpvError = _methodBody(playerPage, '_finishNativeError');
    expect(
      finishMpvError,
      contains('_finishFailedPlaybackReplacement(replacement, _position)'),
    );
    expect(finishMpvError, contains('category: failure.category'));
    expect(finishMpvError, contains('failureStage: failure.stage'));

    final feedback = _methodBody(playerPage, '_showPlaybackError');
    expect(feedback, contains("category == 'authentication'"));
    expect(feedback, contains("category == 'forbidden'"));
    expect(feedback, contains("category == 'decoder'"));
    expect(feedback, contains("category == 'unknown'"));
    expect(feedback, contains("'stream_ended'"));
    expect(feedback, contains("context.l10n.text('改用 MPV 重试')"));
    expect(feedback, contains("context.l10n.text('重新协商播放地址')"));
    expect(feedback, contains('onPressed: _switchToMpv'));
    expect(feedback, contains('_refreshPlaybackTarget()'));
  });

  test('MPV subtitle load errors do not replace the primary playback run', () {
    final mpvError = _methodBody(playerPage, '_onNativeError');
    expect(mpvError, contains("failure.category == 'subtitle'"));
    expect(mpvError, contains('_mpvPrimaryMediaOpened'));
    expect(mpvError, contains("event: 'mpv_subtitle_load_failed'"));

    final mpvSnapshot = _methodBody(playerPage, '_onPlaybackVideoSnapshot');
    expect(mpvSnapshot, contains('hasMediaReadyEvidence'));
    expect(mpvSnapshot, contains('snapshot.mediaReady'));
    expect(mpvSnapshot, contains('snapshot.videoWidth ?? 0'));
    expect(mpvSnapshot, contains('snapshot.audioCodec?.isNotEmpty == true'));
    expect(mpvSnapshot, contains('_mpvDisplayDuration(snapshot.duration)'));
    expect(mpvSnapshot, contains('_duration = displayDuration'));
    expect(mpvSnapshot, contains('duration: displayDuration'));
  });

  test(
    'foreground recovery only retries the terminal network playback session',
    () {
      final lifecycle = _methodBody(playerPage, 'didChangeAppLifecycleState');
      final media3Events = _methodBody(playerPage, '_handleEvent');
      final mpvError = _methodBody(playerPage, '_finishNativeError');

      expect(lifecycle, contains('_cancelTransientPlayerInteractions();'));
      expect(lifecycle, contains('if (_isLocalPlayback)'));
      expect(lifecycle, contains('!_acceptsPlaybackEvents'));
      expect(
        lifecycle,
        contains('_networkFailurePlaybackRun == _playbackRuns.run'),
      );
      expect(
        lifecycle,
        contains("_refreshPlaybackTarget(retryReason: '网络恢复')"),
      );
      expect(lifecycle, isNot(contains("_control('pause')")));
      expect(
        media3Events,
        matches(
          RegExp(r"category == 'network'\s*\?\s*_playbackRuns\.run\s*:\s*null"),
        ),
      );
      expect(
        mpvError,
        matches(
          RegExp(
            r"failure\.category == 'network'\s*\?\s*_playbackRuns\.run\s*:\s*null",
          ),
        ),
      );
    },
  );

  test('the player control layer owns the three interaction zones', () {
    final controls = _classBody(playerPage, '_PlayerControlLayer');

    expect(controls, contains('_showMorePanel(context)'));
    expect(controls, contains('_showSpeedPicker(context)'));
    expect(controls, contains('_showResizeModePicker(context)'));
    expect(controls, contains('showCoveAdaptiveSheet<void>'));
    expect(controls, contains('Icons.audiotrack_rounded'));
    expect(controls, contains('Icons.replay_10_rounded'));
    expect(controls, contains('Icons.aspect_ratio_rounded'));
    expect(controls, isNot(contains('PopupMenuButton')));
    expect(controls, isNot(contains('required this.onStop')));
    expect(controls, isNot(contains('onPressed: onStop')));
    expect(playerPage, isNot(contains('onStop: _stopPlayback')));
    expect(playerPage, isNot(contains('Future<void> _stopPlayback')));
  });

  test(
    'the player control layer presents real progress and compact context',
    () {
      final controls = _classBody(playerPage, '_PlayerControlLayer');

      expect(controls, contains('_PlayerProgramDetailsButton('));
      expect(controls, contains('_PlayerDeviceStatusStrip('));
      expect(controls, contains('maximum > 0'));
      expect(
        controls,
        matches(RegExp(r'secondaryTrackValue:\s*bufferedPosition')),
      );
      expect(
        controls,
        matches(RegExp(r'onChangeEnd:\s*canSeek && !isTv\s*\?\s*onSeekEnd\s*:\s*null')),
      );
      expect(controls, contains('LinearProgressIndicator('));
      expect(controls, contains("text.text('总时长未知')"));
      expect(controls, contains("text.text('总时长未知，正在加载')"));
      expect(controls, isNot(contains('required this.title')));
    },
  );

  test('player transport controls keep a clear primary action', () {
    final controls = _classBody(playerPage, '_PlayerControlLayer');

    expect(controls, contains('Icons.skip_previous_rounded'));
    expect(controls, contains('Icons.replay_10_rounded'));
    expect(controls, contains('Icons.play_circle_fill_rounded'));
    expect(controls, contains('Icons.forward_10_rounded'));
    expect(
      controls,
      contains('iconSize: 32'),
      reason: 'Every transport icon is 32dp.',
    );
    expect(RegExp('iconSize: 32').allMatches(controls), hasLength(5));
    expect(controls, isNot(contains('iconSize: 56')));
  });

  test('player status uses the active network transport icon', () {
    final status = _classBody(playerPage, '_PlayerDeviceStatusStrip');

    expect(status, contains('PlayerNetworkType.wifi => Icons.wifi_rounded'));
    expect(
      status,
      contains(
        'PlayerNetworkType.cellular => Icons.signal_cellular_alt_rounded',
      ),
    );
  });

  test(
    'the player control layer keeps tracks and transport controls direct',
    () {
      final controls = _classBody(playerPage, '_PlayerControlLayer');

      expect(controls, contains('Icons.audiotrack_rounded'));
      expect(controls, contains('Icons.subtitles_outlined'));
      expect(controls, contains('Icons.replay_10_rounded'));
      expect(controls, contains('Icons.forward_10_rounded'));
      expect(controls, contains('Icons.memory_outlined'));
      expect(controls, contains('_showTrackPicker('));
      expect(controls, contains('_showMorePanel('));
    },
  );

  test('track picker separates cancel from explicit subtitle disable', () {
    final picker = _methodBody(playerPage, '_showTrackPicker');

    expect(picker, contains('showCoveAdaptiveSheet<_TrackPickerChoice>'));
    expect(picker, contains('_TrackPickerChoice.none()'));
    expect(picker, contains('_TrackPickerChoice.track(track)'));
    expect(picker, contains('if (choice != null) onSelect(choice.track)'));
    expect(picker, isNot(contains('choice != null || allowNone')));
  });

  test(
    'desktop player buttons expose a visible focus and keyboard activation',
    () {
      expect(
        playerPage,
        contains('class _PlayerOverlayIconButton extends StatefulWidget'),
      );
      expect(playerPage, contains('canRequestFocus: widget.onPressed != null'));
      expect(playerPage, contains('LogicalKeyboardKey.enter'));
      expect(playerPage, contains('LogicalKeyboardKey.space'));
      expect(playerPage, contains('Colors.transparent'));
    },
  );

  test(
    'desktop player keeps descendant shortcuts and focus order explicit',
    () {
      expect(
        playerPage,
        contains('primaryFocus?.ancestors.contains(_remoteFocusNode)'),
      );
      expect(playerPage, contains('_isWindows && _hasTextInputFocus()'));
      expect(playerPage, contains('FocusTraversalGroup('));
      expect(playerPage, contains('WidgetOrderTraversalPolicy()'));
      expect(
        playerPage,
        contains('class _PlayerProgramDetailsButton extends StatefulWidget'),
      );
      expect(
        playerPage,
        contains('defaultTargetPlatform == TargetPlatform.windows'),
      );
      expect(playerPage, contains("context.l10n.text('节目详情')"));
      expect(playerPage, contains('danmakuComments: danmakuComments'));
      expect(playerPage, contains('initialDanmakuEnabled'));
    },
  );

  test('gesture seek accumulates drag distance and protects the target', () {
    expect(playerPage, contains('_gestureSeekDelta += deltaX'));
    expect(playerPage, contains('Future<void> _commitSeek(double value, {bool propagateFailure = false})'));
    expect(
      playerPage,
      contains("DateTime.now().add(const Duration(seconds: 5))"),
    );
    expect(playerPage, contains('_seekGestureLabel'));
    expect(playerPage, contains('HapticFeedback.selectionClick()'));
  });

  test(
    'transient touch interactions are cancelled across player transitions',
    () {
      final cancellation = _methodBody(
        playerPage,
        '_cancelTransientPlayerInteractions',
      );
      expect(cancellation, contains('_endLongPressSpeed(updateUi: false)'));
      expect(cancellation, contains('_persistPendingBrightness()'));
      expect(cancellation, contains('_clearSeekPreview(notify: false)'));
      expect(cancellation, contains('_showLongPressSpeedHint = false'));
      expect(cancellation, contains('_pinchZoomActive = false'));

      for (final method in [
        '_enterPip',
        '_refreshPlaybackTarget',
        '_switchTo',
        '_switchPlaybackEngine',
        '_leavePlayer',
        'dispose',
      ]) {
        expect(
          _methodBody(playerPage, method),
          contains('_cancelTransientPlayerInteractions'),
          reason: '$method must not carry a gesture into another player state.',
        );
      }

      expect(
        _methodBody(playerPage, '_toggleControlsLock'),
        contains('if (locking) _cancelTransientPlayerInteractions()'),
      );
      expect(playerPage, contains('final touchGesturesEnabled ='));
      expect(playerPage, contains('!supportsDesktopPointerInteractions'));
    },
  );

  test('slider seek shows signed distance and ends with haptic feedback', () {
    expect(playerPage, contains('double? _seekSliderStart;'));
    expect(playerPage, contains('void _onSliderSeekStart()'));
    expect(playerPage, contains('Future<void> _onSliderSeekEnd(double value)'));
    expect(
      playerPage,
      contains("_seekSliderStart ?? _position.inMilliseconds"),
    );
    expect(playerPage, contains("onSeekStart: _onSliderSeekStart"));
    expect(playerPage, contains("onSeekEnd: _onSliderSeekEnd"));
    final start = _methodBody(playerPage, '_onSliderSeekStart');
    expect(start, contains('_seekPreview = _seekSliderStart'));
    expect(start, contains('setState(()'));
    final end = _methodBody(playerPage, '_onSliderSeekEnd');
    expect(end, contains('_hapticFeedback();'));
    expect(end, contains('await _commitSeek(value);'));
  });

  test('long press speed gives haptic feedback when it ends normally', () {
    final end = _methodBody(playerPage, '_endLongPressSpeed');

    expect(end, contains('if (updateUi) _hapticFeedback();'));
    expect(end, contains('if (updateUi && mounted)'));
    expect(end, contains("_control('setSpeed', {'speed': _speed})"));
    expect(playerPage, contains('onLongPressMoveUpdate:'));
    expect(
      _methodBody(playerPage, '_updateLongPressSpeed'),
      contains('details.offsetFromOrigin.dy'),
    );
    expect(
      _methodBody(playerPage, '_updateLongPressSpeed'),
      contains('playerMinimumSpeed'),
    );
  });

  test('precise speed input validates before mutating the active speed', () {
    final editor = _classBody(playerPage, '_PreciseSpeedEditorState');
    final save = _methodBody(playerPage, '_save');

    expect(editor, contains('String? _error;'));
    expect(save, contains('final value = parsePlayerSpeed(_controller.text)'));
    expect(save, contains('setState(() => _error ='));
    expect(save, contains('widget.onSaved(value)'));
    expect(save.indexOf('parsePlayerSpeed'), lessThan(save.indexOf('onSaved')));
  });

  test(
    'touch, keyboard, remote, and accessibility controls share commands',
    () {
      expect(playerPage, contains('onLongPressStart:'));
      expect(playerPage, contains('onSetSpeed: _setSpeed'));
      expect(playerPage, contains('case PlayerShortcutCommand.slower:'));
      expect(playerPage, contains('case PlayerShortcutCommand.frameForward:'));
      expect(
        playerPage,
        contains('onTap: () => unawaited(onFrameStepForward())'),
      );
      expect(
        _methodBody(playerPage, '_startLongPressSpeed'),
        contains('_dispatchSpeed(preferences.longPressSpeed)'),
      );
      expect(
        _methodBody(playerPage, '_stepFrame'),
        contains("_control('frameStep', {'backward': backward})"),
      );
    },
  );

  test('pinch zoom scales only the video surface and persists per media', () {
    expect(playerPage, contains('onScaleUpdate:'));
    expect(playerPage, contains('details.pointerCount < 2'));
    expect(playerPage, contains('Transform.scale('));
    expect(playerPage, contains('scale: _videoZoom'));
    expect(playerPage, contains('current.copyWith(videoZoom: _videoZoom)'));
    expect(playerPage, contains('clearVideoZoom: true'));
  });

  test('the player gives Android TV the initial remote focus', () {
    expect(playerPage, contains('focusNode: _remoteFocusNode'));
    expect(playerPage, contains('autofocus: isTv'));
  });

  test('danmaku API loading follows the first enabled endpoint priority', () {
    final method = _methodBody(playerPage, '_loadDanmakuFromApi');
    expect(method, contains('for (final endpoint in endpoints)'));
    expect(method, contains('break;'));
    expect(method, contains('} on Object {'));
    expect(method, isNot(contains('showCoveChoiceDialog<DanmuApiEndpoint>')));
  });

  test('subtitle picker falls back to server-declared subtitle streams', () {
    expect(playerPage, contains('List<_Track> get _subtitleTracksForPicker'));
    expect(playerPage, contains('subtitleTracks: _subtitleTracksForPicker'));
    expect(playerPage, contains('unawaited(_refreshPlaybackTarget());'));
    expect(playerPage, contains('stream.index == track.streamIndex'));
  });

  test('live external subtitles use guarded platform capabilities', () {
    expect(
      playerPage,
      contains('onAddExternalSubtitle: _addExternalSubtitleFromFile'),
    );
    expect(
      playerPage,
      contains('onRescanExternalSubtitles: _rescanExternalSubtitles'),
    );
    expect(playerPage, contains('final generation = operationGeneration ??'));
    expect(
      playerPage,
      contains('_ownsSubtitleOperation(generation, playbackRun)'),
    );
    expect(playerPage, contains("'addSubtitle'"));
    expect(playerPage, contains("subtitle.url.scheme == 'file'"));
    expect(playerPage, contains("subtitle.url.scheme == 'content'"));
    expect(
      playerPage,
      contains(
        'if (type == \'audio\' || track == null || selectedStream != null)',
      ),
    );
  });

  test(
    'external audio failures stay distinct and scoped to a playback run',
    () {
      final failure = _methodBody(playerPage, '_onMpvExternalAudioFailure');

      expect(failure, contains('playbackRun != _playbackRuns.run'));
      expect(failure, contains('playerAudioTrackFailureIdentity(failure)'));
      expect(playerPage, contains('playerAudioTrackFailureIdentity(failure)'));
      expect(
        RegExp(
          r'_externalAudioFailures = _source\.externalAudioFailures;',
        ).allMatches(playerPage).length,
        greaterThanOrEqualTo(3),
      );
    },
  );

  test('chapter picker rejects stale playback and restores remote focus', () {
    final picker = _methodBody(playerPage, '_showChapterPicker');

    expect(picker, contains('final playbackRun = _playbackRuns.run'));
    expect(picker, contains('playbackRun != _playbackRuns.run'));
    expect(picker, contains('!_acceptsPlaybackEvents'));
    expect(picker, contains('_restoreRemoteFocus()'));
    expect(picker, contains('autofocus: index == 0'));
    expect(
      picker.indexOf('playbackRun !='),
      lessThan(picker.indexOf('await _commitSeek')),
    );
  });

  test('device status polling follows PiP and page lifecycle', () {
    final start = _methodBody(playerPage, '_startDeviceStatusUpdates');
    final lifecycle = _methodBody(playerPage, 'didChangeAppLifecycleState');
    final dispose = _methodBody(playerPage, 'dispose');

    expect(start, contains('_deviceStatusTimer?.cancel()'));
    expect(start, contains('_isInPictureInPicture'));
    expect(start, contains('Timer.periodic('));
    expect(
      playerPage,
      matches(RegExp(r'if \(active\) \{\s*_stopDeviceStatusUpdates\(\);')),
    );
    expect(
      playerPage,
      matches(
        RegExp(r'_startDeviceStatusUpdates\(\);\s*_restoreRemoteFocus\(\);'),
      ),
    );
    expect(lifecycle, contains('_stopDeviceStatusUpdates()'));
    expect(lifecycle, contains('_startDeviceStatusUpdates()'));
    expect(dispose, contains('_stopDeviceStatusUpdates()'));
  });

  test('the in-player danmaku panel exposes live display controls', () {
    final controls = _classBody(playerPage, '_PlayerControlLayer');

    expect(controls, contains('_showDanmakuChoice<double>'));
    expect(controls, contains('preferences.setDanmakuArea'));
    expect(controls, contains('preferences.setDanmakuFontSize'));
    expect(controls, contains('preferences.setDanmakuDuration'));
    expect(controls, contains('preferences.setDanmakuOpacity'));
    expect(controls, contains('preferences.setDanmakuShowScroll'));
    expect(controls, contains(".25: '25%'"));
    expect(controls, contains("text.text('重新匹配弹幕')"));
    expect(controls, contains('unawaited(onRematchDanmaku())'));
  });

  test(
    'the player exposes advanced danmaku and live subtitle presentation',
    () {
      final controls = _classBody(playerPage, '_PlayerControlLayer');

      expect(controls, contains('_showAdvancedDanmakuPanel'));
      expect(controls, contains('preferences.setDanmakuMergeDuplicates'));
      expect(
        controls,
        contains('preferences.setDanmakuTimeOffsetMilliseconds'),
      );
      expect(controls, contains('_editDanmakuBlockedWords'));
      expect(controls, contains('_showSubtitlePanel'));
      expect(controls, contains('preferences.setSubtitleScale'));
      expect(controls, contains('preferences.setSubtitleBottomPadding'));
    },
  );

  test('Media3 emits current tracks after listener attachment and ready', () {
    final nativePlayer = File(
      'android/app/src/main/kotlin/com/coveplayer/app/Media3Playback.kt',
    ).readAsStringSync();

    expect(nativePlayer, contains('emitCurrentTracks()'));
    expect(
      nativePlayer,
      contains('emitTracks(player, session, player.currentTracks)'),
    );
  });
}

String _methodBody(String source, String name) {
  final declaration = RegExp(
    '(?:Future<[^>]+>|bool|void)\\s+${RegExp.escape(name)}\\s*\\(',
  ).firstMatch(source);
  if (declaration == null) {
    throw StateError('Missing PlayerPage method: $name');
  }
  final parametersEnd = _closingDelimiter(
    source,
    declaration.end - 1,
    '(',
    ')',
  );
  final bodyStart = source.indexOf('{', parametersEnd);
  if (bodyStart < 0) throw StateError('Missing PlayerPage body: $name');

  final bodyEnd = _closingDelimiter(source, bodyStart, '{', '}');
  return source.substring(bodyStart, bodyEnd + 1);
}

String _classBody(String source, String name) {
  final declaration = RegExp(
    'class\\s+${RegExp.escape(name)}\\b',
  ).firstMatch(source);
  if (declaration == null) {
    throw StateError('Missing PlayerPage class: $name');
  }
  final bodyStart = source.indexOf('{', declaration.end);
  if (bodyStart < 0) throw StateError('Missing PlayerPage class body: $name');

  final extensions = RegExp(
    'extension\\s+\\w+\\s+on\\s+${RegExp.escape(name)}\\s*\\{',
  );
  return [
    for (final start in [
      bodyStart,
      for (final match in extensions.allMatches(source)) match.end - 1,
    ])
      source.substring(start, _closingDelimiter(source, start, '{', '}') + 1),
  ].join('\n');
}

int _closingDelimiter(String source, int start, String open, String close) {
  var depth = 0;
  for (var index = start; index < source.length; index++) {
    final character = source[index];
    if (character == open) depth++;
    if (character == close) depth--;
    if (depth == 0) return index;
  }
  throw StateError('Unterminated delimiter: $open');
}
