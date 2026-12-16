part of 'player_page.dart';

extension _PlayerPageSessionReporting on _PlayerPageState {
  void _startLocalProgressCheckpoint() {
    _localProgressCheckpoint ??= Timer.periodic(
      const Duration(seconds: 15),
      (_) => unawaited(_recordLocalProgress()),
    );
  }

  Future<void> _recordLocalProgress({bool completed = false}) {
    if (_source.offlineOnly) {
      if (!_primaryMediaOpened ||
          (_position <= Duration.zero &&
              !completed &&
              !_localPlaybackCompleted)) {
        return Future<void>.value();
      }
      if (completed) _localPlaybackCompleted = true;
      return OfflinePlaybackProgress.shared.record(
        _activeServer,
        _target.itemId,
        _position,
        completed: _localPlaybackCompleted,
      ).catchError((Object error) {
        OfflinePlaybackProgress.logFailure(
          'offline_progress_write_failed',
          error,
        );
      });
    }
    final session = widget.localSession;
    final resource = _localResource;
    if (session == null ||
        resource == null ||
        (!_primaryMediaOpened && !completed) ||
        (_switchingItem && !completed)) {
      return Future<void>.value();
    }
    if (completed) _localPlaybackCompleted = true;
    final progress = MediaPlaybackProgress(
      position: _position,
      duration: _duration == Duration.zero ? null : _duration,
      completed: _localPlaybackCompleted,
    );
    final write = _localProgressWrite.then((_) async {
      try {
        await session.source.recordPlayback(resource.ref, progress);
      } on Object {
        // Local metadata persistence must not interrupt an active player.
      }
    });
    _localProgressWrite = write;
    return write;
  }

  Future<void> _ignoreReportError(Future<void> report) async {
    try {
      await report;
    } on Object catch (error) {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'playback_report_failed',
        fields: {'error': error},
      );
      // Playback reporting must not make a local MPV session unusable.
    }
  }

  PlaybackSessionSnapshot _nativeReportingSnapshot({
    PlaybackVideoSnapshot? snapshot,
    Duration? position,
  }) => PlaybackSessionSnapshot(
    position: position ?? snapshot?.position ?? _position,
    isPaused: !(snapshot?.playing ?? _playing),
    audioStreamIndex: _selectedStreamIndex(_audioTracks, _target.audioStreams),
    subtitleStreamIndex: _selectedStreamIndex(
      _subtitleTracks,
      _target.subtitleStreams,
    ),
  );

  int? _selectedStreamIndex(List<_Track> tracks, List<MediaStream> streams) {
    return _selectedMediaStream(tracks, streams)?.index;
  }

  Future<void> _reportStopped(Duration position) async {
    if (!_usesNativeVideo) return;
    final reporter = _nativeReporter;
    _nativeReporter = null;
    if (reporter != null) {
      await _stopNativeReporter(
        reporter,
        _nativeReportingSnapshot(position: position),
      );
    }
  }

  Future<void> _stopNativeReporter(
    PlaybackSessionReporter reporter,
    PlaybackSessionSnapshot snapshot,
  ) async {
    final stop = reporter.stop(snapshot: snapshot);
    _pendingNativeStops.add(stop);
    try {
      await stop;
    } finally {
      _pendingNativeStops.remove(stop);
    }
  }

  Future<void> _releaseActiveLocalPlayback() async {
    final playbacks = List<MediaPlayback>.of(_ownedPlaybackPlans);
    _ownedPlaybackPlans.clear();
    for (final playback in playbacks) {
      await _releasePlayback(playback);
    }
  }

  Future<void> _releasePlayback(MediaPlayback playback) async {
    try {
      await playback.release();
    } on Object {
      // Releasing a source-owned helper must not block player shutdown.
    }
  }

  Future<void> _endCurrentPlayback(Duration position) async {
    _sessionDiagnostics.recordEvent(PlaybackSessionEventKind.stopped);
    _updateTraktPlayback(pause: true);
    _simklPlaybackReporter.stop(position: position, duration: _duration);
    await _control('stop');
    await _reportStopped(position);
    await _stopActiveServerEncoding();
    await _releaseActiveLocalPlayback();
  }

  Future<bool> _endCurrentPlaybackForReplacement(
    PlaybackRunToken replacement,
    Duration position, {
    bool retainLocalPlayback = false,
  }) async {
    if (!_ownsPlaybackReplacement(replacement)) return false;
    final operation = _endPlaybackForReplacement(
      replacement,
      position,
      retainLocalPlayback: retainLocalPlayback,
    );
    final tracked = operation.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );
    _pendingReplacementStops.add(tracked);
    try {
      return await operation;
    } finally {
      _pendingReplacementStops.remove(tracked);
    }
  }

  Future<bool> _endPlaybackForReplacement(
    PlaybackRunToken replacement,
    Duration position, {
    required bool retainLocalPlayback,
  }) async {
    final reporter = _usesNativeVideo ? _nativeReporter : null;
    final snapshot = reporter == null
        ? null
        : _nativeReportingSnapshot(position: position);
    final server = _activeServer;
    final target = _target;
    final pinToServerUrl = _playbackRouteUrl != null;
    final serverPlayback = _isServerPlayback;
    final localPlayback = _isLocalPlayback && !retainLocalPlayback;
    final localPlaybacks = localPlayback
        ? List<MediaPlayback>.of(_ownedPlaybackPlans)
        : const <MediaPlayback>[];
    _sessionDiagnostics.recordEvent(PlaybackSessionEventKind.stopped);
    _updateTraktPlayback(pause: true);
    await _control('stop');
    if (reporter != null) {
      if (identical(_nativeReporter, reporter)) _nativeReporter = null;
      await _stopNativeReporter(reporter, snapshot!);
    }
    final ambiguousEncoding =
        serverPlayback &&
        target.playMethod != 'DirectPlay' &&
        mounted &&
        !_isLeaving &&
        _playbackRuns.run != replacement.run &&
        _isServerPlayback &&
        _activeServer.id == server.id &&
        _activeServer.deviceId == server.deviceId &&
        (target.playSessionId.trim().isEmpty ||
            target.playSessionId.trim() == _target.playSessionId.trim());
    if (ambiguousEncoding) {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'active_encoding_stop_skipped_ambiguous_session',
      );
    } else {
      await _stopActiveServerEncoding(
        server: server,
        target: target,
        serverPlayback: serverPlayback,
        pinToServerUrl: pinToServerUrl,
      );
    }
    if (localPlayback && _playbackRuns.run == replacement.run) {
      await _releaseActiveLocalPlayback();
    } else {
      for (final playback in localPlaybacks) {
        if (_ownedPlaybackPlans.remove(playback)) {
          await _releasePlayback(playback);
        }
      }
    }
    return _ownsPlaybackReplacement(replacement);
  }

  Future<void> _stopActiveServerEncoding({
    Server? server,
    PlaybackTarget? target,
    bool? serverPlayback,
    bool? pinToServerUrl,
  }) async {
    final activeTarget = target ?? _target;
    if (!(serverPlayback ?? _isServerPlayback) ||
        activeTarget.playMethod == 'DirectPlay') {
      return;
    }
    try {
      final pinned = pinToServerUrl ?? (_playbackRouteUrl != null);
      final activeServer = server ?? _activeServer;
      await _repository.stopActiveEncoding(
        pinned && activeTarget.reportServerUrl.isNotEmpty
            ? activeServer.copyWith(url: activeTarget.reportServerUrl)
            : activeServer,
        activeTarget.playSessionId,
        pinToServerUrl: pinned,
      );
    } on Object catch (error) {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'active_encoding_stop_failed',
        fields: {'error_type': error.runtimeType},
      );
    }
  }

  void _updateTraktPlayback({bool pause = false}) {
    if (!pause) _updateSimklPlayback();
    final item = _currentItem;
    if (!_isServerPlayback ||
        item == null ||
        _traktCompletedItems.contains(item.id)) {
      return;
    }
    _traktPlaybackReporter.update(
      item: item,
      playing: !pause && _playing,
      buffering: !pause && _buffering,
      position: _position,
      duration: _duration,
    );
  }

  void _updateSimklPlayback() {
    final item = _currentItem;
    final selection = _simklPlayback;
    if (!_isServerPlayback ||
        item == null ||
        selection?.media == null ||
        selection?.syncRevision == null ||
        _isLeaving ||
        _switchingItem ||
        _switchingEngine ||
        _refreshingStream ||
        _seekPreview != null ||
        !_acceptsPlaybackEvents) {
      return;
    }
    final server = _serverForTarget(_target);
    _simklPlaybackReporter.update(
      item: item,
      serverId: server.id,
      playing: _playing,
      buffering: _buffering,
      position: _position,
      duration: _duration,
      media: selection!.media!,
      syncRevision: selection.syncRevision!,
    );
  }

  Future<TraktShowIds> _resolveTraktShowIds(MediaItem item) async {
    MediaItem? series = _programDetailItem;
    if (series?.id != item.seriesId) {
      final ancestors = await _repository.ancestors(
        _serverForTarget(_target),
        item.id,
      );
      series = ancestors
          .where((ancestor) => ancestor.id == item.seriesId)
          .firstOrNull;
    }
    return (
      tmdbId: int.tryParse(series?.tmdbId ?? ''),
      imdbId: series?.imdbId?.trim().isNotEmpty == true
          ? series!.imdbId!.trim()
          : null,
      tvdbId: int.tryParse(series?.tvdbId ?? ''),
    );
  }

  Future<bool> _finishFailedPlaybackReplacement(
    PlaybackRunToken replacement,
    Duration position, {
    bool alreadyStopped = false,
  }) async {
    final stopped =
        alreadyStopped ||
        await _endCurrentPlaybackForReplacement(replacement, position);
    if (!stopped || !_ownsPlaybackReplacement(replacement)) return false;
    _simklPlaybackReporter.stop(position: position, duration: _duration);
    _updatePlayerState(() {
      _terminalPlaybackRun = replacement.run;
      _playing = false;
      _buffering = false;
      _inspectorSnapshot = _inspectorSnapshot.copyWith(
        isPlaying: false,
        isBuffering: false,
        engineStage: 'failed',
      );
    });
    return true;
  }
}
