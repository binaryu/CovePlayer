part of 'media_detail_page.dart';

extension _MediaDetailCastActions on _MediaDetailPageState {
  Future<void> _openExternalPlayer(MediaDetail detail) async {
    if (_isStartingPlayback) return;
    final item = detail.playableItem ?? detail;
    _updateState(() => _isStartingPlayback = true);
    try {
      final resumePosition =
          !kIsWeb && defaultTargetPlatform == TargetPlatform.windows
          ? await resolveExternalMpvResumePosition(
              context,
              server: _server,
              item: item,
              series: detail.isSeries ? detail : null,
              serverPosition: _resumePositionFor(item),
            )
          : _resumePositionFor(item);
      if (!mounted) return;
      final target = await _repository.playbackTarget(
        _server,
        item.id,
        preferences: widget.preferences.playbackPreferences(),
        runtime: resolveCurrentPlaybackRuntime(widget.preferences.playerEngine)
            .runtime,
        mediaSourceId: _selectedMediaSourceId,
        audioStreamIndex: _selectedAudioStreamIndex,
        subtitleStreamIndex: _selectedSubtitleStreamIndex,
        startPosition: resumePosition,
      );
      if (!isSafeExternalPlaybackUrl(_server, target.source)) {
        throw const PlaybackException('外部播放器只支持安全的服务器媒体链接');
      }
      final opened = !kIsWeb && defaultTargetPlatform == TargetPlatform.windows
          ? await WindowsExternalMpvSessionManager.shared
                .launch(
                  server: _server,
                  target: target,
                  playbackPreferences: widget.preferences.playbackPreferences(),
                  ignoreInvalidCertificates:
                      widget.preferences.ignoreInvalidCertificates,
                  title: item.name,
                  historyItem: item,
                  historySeries: detail.isSeries ? detail : null,
                )
                .then((_) => true)
          : !kIsWeb && defaultTargetPlatform == TargetPlatform.android
          ? await _MediaDetailPageState._externalPlayerChannel
                    .invokeMethod<bool>('openVideo', {
                      'url': target.source.toString(),
                    }) ??
                false
          : await launchUrl(
              target.source,
              mode: LaunchMode.externalApplication,
            );
      if (!opened) {
        throw const PlaybackException('无法打开外部播放器');
      }
      _recordServerPlayback(_server);
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('已发起外部播放器交接'),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on MediaServerException catch (error) {
      if (mounted) _showError(error.message);
    } on PlaybackException catch (error) {
      if (mounted) _showError(error.message);
    } on WindowsExternalMpvException catch (error) {
      if (mounted) _showError(error.message);
    } on Object {
      if (mounted) _showError('无法打开外部播放器');
    } finally {
      if (mounted) _updateState(() => _isStartingPlayback = false);
    }
  }

  Future<void> _castToDevice(
    MediaDetail detail, {
    bool forceTranscode = false,
    String? requestId,
  }) async {
    if (_isStartingPlayback) return;
    final item = detail.playableItem ?? detail;
    final castRequestId =
        requestId ??
        'cast-${DateTime.now().microsecondsSinceEpoch}-${++_castRequestSerial}';
    if (requestId == null) _castTranscodeRetryAttempted = false;
    _activeCastRequestId = castRequestId;
    _activeCastDetail = detail;
    _activeCastForceTranscode = forceTranscode;
    _updateState(() => _isStartingPlayback = true);
    try {
      final target = await _repository.playbackTarget(
        _server,
        item.id,
        preferences: widget.preferences.playbackPreferences(),
        runtime: PlaybackRuntime.androidCast,
        mediaSourceId: _selectedMediaSourceId,
        audioStreamIndex: _selectedAudioStreamIndex,
        subtitleStreamIndex: _selectedSubtitleStreamIndex,
        startPosition: _resumePositionFor(item),
        forceTranscode: forceTranscode,
      );
      if (forceTranscode && target.playMethod != 'Transcode') {
        throw const PlaybackException('服务器没有提供可用的投屏转码流');
      }
      if (!isSafeExternalPlaybackUrl(_server, target.source)) {
        throw const PlaybackException('投屏只支持安全的服务器媒体链接');
      }
      if (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.windows ||
              defaultTargetPlatform == TargetPlatform.linux ||
              defaultTargetPlatform == TargetPlatform.android)) {
        final devices = await WindowsDlnaCastService.discover();
        if (!mounted) return;
        if (devices.isEmpty &&
            (defaultTargetPlatform == TargetPlatform.windows ||
                defaultTargetPlatform == TargetPlatform.linux)) {
          throw const PlaybackException('未发现可用的投屏设备');
        }
        if (devices.isNotEmpty) {
          final selected = await showCoveChoiceDialog<WindowsDlnaDevice>(
            context,
            title: context.l10n.text('选择投屏设备'),
            subtitle: context.l10n.text('局域网 DLNA 播放器'),
            value: devices.first,
            choices: [
              for (final device in devices)
                CoveChoiceOption(
                  value: device,
                  label: device.name,
                  description: context.l10n.text('局域网设备'),
                  icon: Icons.tv_outlined,
                ),
            ],
          );
          if (selected == null) {
            _showCastFeedback('已取消选择投屏设备', warning: true);
            return;
          }
          final source = _dlnaCastSource(target.source);
          if (source.host == 'localhost' ||
              source.host == '127.0.0.1' ||
              source.host == '::1') {
            throw const PlaybackException('接收设备无法访问仅限本机的播放地址');
          }
          await WindowsDlnaCastService.play(
            device: selected,
            source: source,
            title: item.title,
            subtitle: item.seriesName,
            startPosition: target.resumePosition,
          );
          _recordServerPlayback(_server);
          _showCastFeedback('投屏已开始', success: true);
          if (mounted) {
            await showCoveAdaptiveSheet<void>(
              context,
              builder: (_) => _DlnaControlPanel(device: selected),
            );
          }
          return;
        }
      }
      final started =
          await _MediaDetailPageState._castControlChannel.invokeMethod<bool>(
            'start',
            {
              'url': target.source.toString(),
              'title': item.title,
              'subtitle': item.seriesName,
              'artworkUrl': _castArtworkUrl(item),
              'startPositionMs': target.resumePosition.inMilliseconds,
              'requestId': castRequestId,
            },
          ) ??
          false;
      if (!started) {
        throw const PlaybackException('无法打开投屏设备选择器');
      }
    } on MediaServerException catch (error) {
      if (mounted) _showError(error.message);
    } on PlaybackException catch (error) {
      if (mounted) _showError(error.message);
    } on Object {
      if (mounted) _showError('接收设备无法访问媒体地址、网络不可达或不支持该格式');
    } finally {
      if (mounted) _updateState(() => _isStartingPlayback = false);
    }
  }

  void _handleCastEvent(dynamic value) {
    if (!mounted || value is! Map) return;
    final event = Map<Object?, Object?>.from(value);
    final requestId = event['requestId']?.toString();
    if (requestId == null || requestId != _activeCastRequestId) return;
    switch (event['type']) {
      case 'selecting':
        _showCastFeedback('请选择投屏设备');
      case 'no_targets':
        _showCastFeedback('未发现可用的投屏设备', warning: true);
      case 'connecting':
        _showCastFeedback('正在连接投屏设备');
      case 'connected':
      case 'loading':
        _showCastFeedback('投屏设备已连接，正在载入媒体');
      case 'loaded':
        _recordServerPlayback(_server);
        _showCastFeedback('投屏已开始', success: true);
      case 'cancelled':
        _showCastFeedback('已取消选择投屏设备', warning: true);
      case 'reconnecting':
        _showCastFeedback('投屏连接中断，正在尝试重连', warning: true);
      case 'disconnected':
        _showCastReconnectFeedback('投屏已断开');
      case 'connect_failed':
        _showCastReconnectFeedback('无法连接投屏设备');
      case 'resume_failed':
        _showCastReconnectFeedback('投屏重连失败');
      case 'authentication_failed':
        _showCastFeedback('投屏认证失败，请重新登录后重试', error: true);
      case 'load_failed':
        _showCastLoadFailure();
    }
  }

  void _showCastFeedback(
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

  void _showCastReconnectFeedback(String message) {
    if (!mounted) return;
    showCoveFeedback(
      context,
      context.l10n.text(message),
      severity: CoveFeedbackSeverity.warning,
      action: CoveFeedbackAction(
        label: context.l10n.text('重新连接'),
        onPressed: _restartActiveCast,
      ),
      duration: const Duration(seconds: 8),
    );
  }

  void _showCastLoadFailure() {
    if (!mounted) return;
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
                _restartActiveCast(forceTranscode: true);
              },
            )
          : null,
      duration: const Duration(seconds: 10),
    );
  }

  void _restartActiveCast({bool? forceTranscode}) {
    final detail = _activeCastDetail;
    final requestId = _activeCastRequestId;
    if (detail == null || requestId == null) return;
    unawaited(
      _castToDevice(
        detail,
        forceTranscode: forceTranscode ?? _activeCastForceTranscode,
        requestId: requestId,
      ),
    );
  }

  String? _castArtworkUrl(MediaItem item) {
    final tag = item.primaryImageTag?.trim();
    if (tag == null || tag.isEmpty) return null;
    final image = MediaImageRequest.primary(
      _server,
      item,
      role: MediaImageRole.episode,
      quality: ImageQuality.standard,
    );
    // Cast receivers cannot attach the Flutter-side authorization headers.
    final tokenParameter = _server.kind == ServerKind.jellyfin
        ? 'ApiKey'
        : 'api_key';
    return image.uri
        .replace(
          queryParameters: {
            ...image.uri.queryParameters,
            tokenParameter: _server.token,
          },
        )
        .toString();
  }

  Uri _dlnaCastSource(Uri source) {
    final token = _server.token.trim();
    if (token.isEmpty ||
        source.queryParameters.containsKey('ApiKey') ||
        source.queryParameters.containsKey('api_key')) {
      return source;
    }
    final tokenParameter = _server.kind == ServerKind.jellyfin
        ? 'ApiKey'
        : 'api_key';
    return source.replace(
      queryParameters: {...source.queryParameters, tokenParameter: token},
    );
  }
}

class _DlnaControlPanel extends StatefulWidget {
  const _DlnaControlPanel({required this.device});

  final WindowsDlnaDevice device;

  @override
  State<_DlnaControlPanel> createState() => _DlnaControlPanelState();
}

class _DlnaControlPanelState extends State<_DlnaControlPanel> {
  Timer? _pollTimer;
  DlnaPlaybackStatus? _status;
  String? _error;
  bool _busy = false;
  double? _seekCandidate;
  double? _volumeCandidate;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
    _pollTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => unawaited(_refresh()),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_busy) return;
    try {
      final value = await WindowsDlnaCastService.status(widget.device);
      if (mounted) {
        setState(() {
          _status = value;
          _error = null;
        });
      }
    } on Object {
      if (mounted) {
        setState(() => _error = '无法读取接收设备状态');
      }
    }
  }

  Future<void> _control(Future<void> Function() operation) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await operation();
      await _refreshAfterControl();
    } on Object {
      if (mounted) setState(() => _error = '接收设备不支持该控制或执行失败');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _refreshAfterControl() async {
    try {
      final value = await WindowsDlnaCastService.status(widget.device);
      if (mounted) setState(() => _status = value);
    } on Object {
      // 控制成功后状态查询仍可能不受设备支持，不伪造查询结果。
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final position = status?.position;
    final duration = status?.duration;
    final canSeek =
        position != null && duration != null && duration > Duration.zero;
    return CoveModalSheetContent(
      title: widget.device.name,
      subtitle: context.l10n.text('局域网 DLNA 控制'),
      content: Column(
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                context.l10n.text(_error!),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (canSeek)
            Slider(
              value:
                  _seekCandidate ??
                  position.inMilliseconds
                      .clamp(0, duration.inMilliseconds)
                      .toDouble(),
              max: duration.inMilliseconds.toDouble(),
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _seekCandidate = value),
              onChangeEnd: _busy
                  ? null
                  : (value) {
                      _seekCandidate = null;
                      _control(
                        () => WindowsDlnaCastService.seek(
                          widget.device,
                          Duration(milliseconds: value.round()),
                        ),
                      );
                    },
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: context.l10n.text(
                  status?.playing == true ? '暂停' : '播放',
                ),
                onPressed: _busy
                    ? null
                    : () => _control(
                        status?.playing == true
                            ? () => WindowsDlnaCastService.pause(widget.device)
                            : () =>
                                  WindowsDlnaCastService.resume(widget.device),
                      ),
                icon: Icon(
                  status?.playing == true
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                ),
              ),
              IconButton(
                tooltip: context.l10n.text('停止投屏'),
                onPressed: _busy
                    ? null
                    : () => _control(
                        () => WindowsDlnaCastService.stop(widget.device),
                      ),
                icon: const Icon(Icons.stop_rounded),
              ),
            ],
          ),
          if (widget.device.supportsVolume && status?.volume != null)
            Row(
              children: [
                const Icon(Icons.volume_up_outlined),
                Expanded(
                  child: Slider(
                    value: _volumeCandidate ?? status!.volume!.toDouble(),
                    max: 100,
                    onChanged: _busy
                        ? null
                        : (value) => setState(() => _volumeCandidate = value),
                    onChangeEnd: _busy
                        ? null
                        : (value) {
                            _volumeCandidate = null;
                            _control(
                              () => WindowsDlnaCastService.setVolume(
                                widget.device,
                                value.round(),
                              ),
                            );
                          },
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
