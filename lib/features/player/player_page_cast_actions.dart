part of 'player_page.dart';

const _playerCastControlChannel = MethodChannel(
  CovePlatformChannels.castControl,
);
const _playerCastEventsChannel = EventChannel(CovePlatformChannels.castEvents);

extension _PlayerPageCastActions on _PlayerPageState {
  Future<void> _startPlayerCast({
    bool forceTranscode = false,
    String? requestId,
  }) async {
    if (_castBusy || !_isAndroid || !_isServerPlayback || _isLeaving) return;
    final item = _currentItem;
    if (item == null) return;
    _castBusy = true;
    final playbackRun = _playbackRuns.run;
    try {
      if (requestId == null &&
          _subtitleTracksForPicker.any((track) => track.secondarySelected)) {
        showCoveFeedback(
          context,
          context.l10n.text('投屏仅传输主字幕，副字幕已自动隐藏'),
        );
      }
      if (!mounted ||
          _isLeaving ||
          playbackRun != _playbackRuns.run ||
          _currentItem?.id != item.id) {
        return;
      }

      final castRequestId =
          requestId ??
          'player-cast-${DateTime.now().microsecondsSinceEpoch}-${++_castRequestSerial}';
      if (requestId == null) _castTranscodeRetryAttempted = false;
      _activeCastRequestId = castRequestId;
      _activeCastPlaybackRun = playbackRun;
      _activeCastForceTranscode = forceTranscode;
      _castEventChanges ??= _playerCastEventsChannel
          .receiveBroadcastStream()
          .listen(
            _handlePlayerCastEvent,
            onError: (Object error) {
              if (mounted && _activeCastRequestId != null) {
                _activeCastRequestId = null;
                showCoveFeedback(
                  context,
                  context.l10n.text('无法连接投屏设备'),
                  severity: CoveFeedbackSeverity.error,
                );
              }
            },
          );

      try {
        final target = await _repository.playbackTarget(
          _activeServer,
          item.id,
          routeUrl: _playbackRouteUrl,
          preferences: _preferences,
          runtime: PlaybackRuntime.androidCast,
          mediaSourceId: _target.mediaSourceId,
          audioStreamIndex: _selectedStreamIndex(
            _audioTracks,
            _target.audioStreams,
          ),
          subtitleStreamIndex: _subtitleSelectionDisabled
              ? null
              : _selectedStreamIndex(_subtitleTracks, _target.subtitleStreams),
          startPosition: _position,
          subtitleMode: _subtitleMode,
          forceTranscode: forceTranscode,
        );
        if (!mounted ||
            _isLeaving ||
            playbackRun != _playbackRuns.run ||
            _currentItem?.id != item.id) {
          return;
        }
        if (!ExternalPlaybackPolicy.isSafeServerMediaUrl(
          _activeServer,
          target.source,
        )) {
          throw const PlaybackException('投屏只支持安全的服务器媒体链接');
        }
        if (forceTranscode && target.playMethod != 'Transcode') {
          throw const PlaybackException('服务器没有提供可用的投屏转码流');
        }

        final started =
            await _playerCastControlChannel.invokeMethod<bool>('start', {
              'url': target.source.toString(),
              'title': item.title,
              'subtitle': item.seriesName,
              'artworkUrl': _playerCastArtworkUrl(item),
              'startPositionMs': target.resumePosition.inMilliseconds,
              'requestId': castRequestId,
            }) ??
            false;
        if (!started) {
          throw const PlaybackException('无法打开投屏设备选择器');
        }
      } on MediaServerException catch (error) {
        if (mounted && !_isLeaving) {
          showCoveFeedback(
            context,
            error.message,
            severity: CoveFeedbackSeverity.error,
          );
        }
      } on PlaybackException catch (error) {
        if (mounted && !_isLeaving) {
          showCoveFeedback(
            context,
            context.l10n.text(error.message),
            severity: CoveFeedbackSeverity.error,
          );
        }
      } on Object {
        if (mounted && !_isLeaving) {
          showCoveFeedback(
            context,
            context.l10n.text('接收设备无法访问媒体地址、网络不可达或不支持该格式'),
            severity: CoveFeedbackSeverity.error,
          );
        }
      }
    } finally {
      _castBusy = false;
    }
  }

  String? _playerCastArtworkUrl(MediaItem item) {
    if (item.primaryImageTag?.trim().isNotEmpty != true) return null;
    final image = MediaImageRequest.primary(
      _activeServer,
      item,
      role: MediaImageRole.episode,
      quality: ImageQuality.standard,
    );
    final tokenParameter = _activeServer.kind == ServerKind.jellyfin
        ? 'ApiKey'
        : 'api_key';
    return image.uri
        .replace(
          queryParameters: {
            ...image.uri.queryParameters,
            tokenParameter: _activeServer.token,
          },
        )
        .toString();
  }

  void _handlePlayerCastEvent(dynamic value) {
    if (!mounted || value is! Map) return;
    final event = Map<Object?, Object?>.from(value);
    if (event['requestId']?.toString() != _activeCastRequestId) return;

    switch (event['type']) {
      case 'selecting':
        _showPlayerCastFeedback('请选择投屏设备');
      case 'no_targets':
        _showPlayerCastFeedback('未发现可用的投屏设备', warning: true);
      case 'connecting':
        _showPlayerCastFeedback('正在连接投屏设备');
      case 'connected':
      case 'loading':
        _showPlayerCastFeedback('投屏设备已连接，正在载入媒体');
      case 'loaded':
        _showPlayerCastFeedback('投屏已开始', success: true);
        if (_activeCastPlaybackRun == _playbackRuns.run && !_isLeaving) {
          unawaited(_leavePlayer());
        } else {
          _activeCastRequestId = null;
        }
      case 'cancelled':
        _activeCastRequestId = null;
        _showPlayerCastFeedback('已取消选择投屏设备', warning: true);
      case 'reconnecting':
        _showPlayerCastFeedback('投屏连接中断，正在尝试重连', warning: true);
      case 'disconnected':
        _showPlayerCastFeedback('投屏已断开', warning: true);
      case 'connect_failed':
        showCoveFeedback(
          context,
          context.l10n.text('无法连接投屏设备'),
          severity: CoveFeedbackSeverity.warning,
          action: CoveFeedbackAction(
            label: context.l10n.text('重新连接'),
            onPressed: () => _retryPlayerCast(),
          ),
          duration: const Duration(seconds: 8),
        );
      case 'resume_failed':
        showCoveFeedback(
          context,
          context.l10n.text('投屏重连失败'),
          severity: CoveFeedbackSeverity.warning,
          action: CoveFeedbackAction(
            label: context.l10n.text('重新连接'),
            onPressed: () => _retryPlayerCast(),
          ),
          duration: const Duration(seconds: 8),
        );
      case 'authentication_failed':
        _activeCastRequestId = null;
        _showPlayerCastFeedback('投屏认证失败，请重新登录后重试', error: true);
      case 'load_failed':
        final canRetry = !_castTranscodeRetryAttempted;
        showCoveFeedback(
          context,
          context.l10n.text(canRetry ? '投屏载入失败，可改用服务器转码重试' : '投屏转码载入失败'),
          severity: CoveFeedbackSeverity.error,
          action: canRetry
              ? CoveFeedbackAction(
                  label: context.l10n.text('使用转码重试'),
                  onPressed: () {
                    _castTranscodeRetryAttempted = true;
                    _retryPlayerCast(forceTranscode: true);
                  },
                )
              : null,
          duration: const Duration(seconds: 10),
        );
    }
  }

  void _retryPlayerCast({bool forceTranscode = false}) {
    final requestId = _activeCastRequestId;
    if (requestId == null) return;
    unawaited(
      _startPlayerCast(
        forceTranscode: forceTranscode || _activeCastForceTranscode,
        requestId: requestId,
      ),
    );
  }

  void _showPlayerCastFeedback(
    String message, {
    bool success = false,
    bool warning = false,
    bool error = false,
  }) {
    if (!mounted) return;
    showCoveFeedback(
      context,
      context.l10n.text(message),
      severity: error
          ? CoveFeedbackSeverity.error
          : warning
          ? CoveFeedbackSeverity.warning
          : success
          ? CoveFeedbackSeverity.success
          : CoveFeedbackSeverity.info,
    );
  }
}
