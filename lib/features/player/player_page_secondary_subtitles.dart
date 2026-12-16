part of 'player_page.dart';

extension _PlayerPageSecondarySubtitles on _PlayerPageState {
  void _clearNonMpvSecondarySubtitle() {
    _nextAutomaticSubtitleGeneration(true);
    _automaticSubtitleOriginalSecondary = null;
    _nonMpvSecondarySelectionGeneration++;
    _nonMpvSecondaryCues = const [];
    _nonMpvSecondaryLongestCue = Duration.zero;
    _nonMpvSecondaryImages = const [];
    _embeddedSecondaryText = '';
    _embeddedSecondaryImages = const [];
    _embeddedSecondaryId = null;
    _nonMpvSecondaryTrack = null;
    _trackPanelRevision.value++;
    if (_isAndroid) {
      unawaited(
        const MethodChannel(CovePlatformChannels.secondarySubtitleData)
            .invokeMethod<void>('closeEmbedded'),
      );
    }
  }

  Future<void> _selectNonMpvSecondarySubtitle(
    _Track? track, {
    required bool remember,
  }) async {
    _nextAutomaticSubtitleGeneration(true);
    _automaticSubtitleAttempts.removeWhere((value) => value.contains('|secondary|'));
    _automaticSubtitleOriginalSecondary = track;
    final generation = ++_nonMpvSecondarySelectionGeneration;
    final playbackRun = _playbackRuns.run;
    final stream = _matchingStream(_target.subtitleStreams, track);
    if (track == null) {
      _clearNonMpvSecondarySubtitle();
      _updatePlayerState(() {
        _preferredSecondarySubtitleStreamIndex = null;
        _secondarySubtitleSelectionDisabled = true;
      });
      if (remember) _rememberTrackSelection('secondarySubtitle', null);
      return;
    }
    final delivery = _target.subtitleDeliveryUrls[stream?.index];
    final localTracks = _source.externalSubtitles
        .where((subtitle) => subtitle.label == track.label)
        .toList(growable: false);
    final externalIndex = switch (track.id) {
      final String id when id.startsWith('external-') => int.tryParse(
        id.substring('external-'.length),
      ),
      final String id when id.startsWith('sidecar-') => int.tryParse(
        id.substring('sidecar-'.length),
      ),
      _ => null,
    };
    final indexedSubtitles = !_usesMdk && track.id?.startsWith('sidecar-') == true
        ? _source.externalSubtitles.where((entry) => !entry.isVobSubSidecar).toList()
        : _source.externalSubtitles;
    final local =
        externalIndex != null &&
            externalIndex >= 0 &&
            externalIndex < indexedSubtitles.length
        ? indexedSubtitles[externalIndex]
        : stream?.isExternal == false
        ? null
        : track.id == null && localTracks.length == 1
        ? localTracks.single
        : null;
    final subtitle =
        externalIndex != null ||
            delivery == null ||
            !_supportsIndependentSecondarySubtitle(
              delivery.codec,
              url: delivery.url,
            )
        ? local
        : PlayerSubtitle(
            url: delivery.url,
            label: delivery.label,
            codec: delivery.codec,
          );
    if (subtitle == null) {
      if (!_isAndroid || stream?.isExternal == true || externalIndex != null) {
        if (remember && mounted) {
          showCoveFeedback(
            context,
            context.l10n.text('当前字幕没有独立的副字幕数据'),
            severity: CoveFeedbackSeverity.error,
          );
        }
        return;
      }
      if (widget.preferences.subtitleChineseConversion !=
          SubtitleChineseConversionPreference.off && mounted) {
        showCoveFeedback(context, context.l10n.text('自动字幕转换不可用，请检查当前字幕'),
            severity: CoveFeedbackSeverity.warning);
      }
      await _openEmbeddedSecondarySubtitle(
        track,
        stream,
        generation,
        playbackRun,
        remember: remember,
      );
      return;
    }
    try {
      final fromServer = _isServerPlayback &&
          _target.subtitleDeliveryUrls.values.any((entry) => entry.url == subtitle.url);
      final subtitleHeaders = fromServer ? _target.headers : _source.requestHeaders;
      final mediaUri = fromServer
          ? Uri.parse(_serverForTarget(_target).url) : _source.url;
      late final SecondarySubtitleContent content;
      if (subtitle.isVobSubSidecar) {
        final vobSubTracks = await listSecondaryVobSubTracks(
          subtitle,
          subtitleHeaders,
          mediaUri: mediaUri,
        );
        if (!mounted ||
            _isLeaving ||
            playbackRun != _playbackRuns.run ||
            generation != _nonMpvSecondarySelectionGeneration) {
          return;
        }
        if (vobSubTracks.isEmpty) {
          throw const FormatException('VobSub 索引中没有可用字幕语言');
        }
        final vobSubTrack = vobSubTracks.length == 1
            ? vobSubTracks.single
            : await showCoveChoiceDialog<SecondaryVobSubTrack>(
                context,
                title: context.l10n.text('选择 VobSub 字幕语言'),
                value: vobSubTracks.first,
                choices: [
                  for (final option in vobSubTracks)
                    CoveChoiceOption(
                      value: option,
                      label: option.label,
                    ),
                ],
              );
        if (vobSubTrack == null ||
            !mounted ||
            _isLeaving ||
            playbackRun != _playbackRuns.run ||
            generation != _nonMpvSecondarySelectionGeneration) {
          return;
        }
        content = await loadSecondarySubtitleContent(
          subtitle,
          subtitleHeaders,
          mediaUri: mediaUri,
          videoFrameRate: _inspectorSnapshot.videoFrameRate,
          vobSubTrackIndex: vobSubTrack.index,
        );
      } else {
        content = await loadSecondarySubtitleContent(
          subtitle,
          subtitleHeaders,
          mediaUri: mediaUri,
          videoFrameRate: _inspectorSnapshot.videoFrameRate,
        );
      }
      if (!mounted ||
          _isLeaving ||
          playbackRun != _playbackRuns.run ||
          generation != _nonMpvSecondarySelectionGeneration) {
        return;
      }
      _updatePlayerState(() {
        _nonMpvSecondaryCues = List.of(content.textCues)
          ..sort((left, right) => left.start.compareTo(right.start));
        _nonMpvSecondaryLongestCue = content.textCues.fold(
          Duration.zero,
          (longest, cue) =>
              cue.end - cue.start > longest ? cue.end - cue.start : longest,
        );
        _nonMpvSecondaryImages = content.imageFrames;
        _embeddedSecondaryId = null;
        _embeddedSecondaryText = '';
        _embeddedSecondaryImages = const [];
        _nonMpvSecondaryTrack = track;
        _preferredSecondarySubtitleStreamIndex = stream?.index;
        _secondarySubtitleSelectionDisabled = false;
      });
      unawaited(_loadFlutterSubtitleFont());
      _scheduleAutomaticSubtitleConversion(track, secondary: true);
      if (_isAndroid) {
        unawaited(
          const MethodChannel(CovePlatformChannels.secondarySubtitleData)
              .invokeMethod<void>('closeEmbedded'),
        );
      }
      if (remember && stream != null) {
        _rememberTrackSelection('secondarySubtitle', stream);
      }
    } on Object catch (error) {
      if (!mounted ||
          playbackRun != _playbackRuns.run ||
          generation != _nonMpvSecondarySelectionGeneration) {
        return;
      }
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'secondary_subtitle_load_failed',
        fields: {'error_type': error.runtimeType},
      );
      showCoveFeedback(
        context,
        context.l10n.text('副字幕无法独立加载：${error.toString()}'),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  Future<void> _openEmbeddedSecondarySubtitle(
    _Track track,
    MediaStream? stream,
    int generation,
    int playbackRun, {
    required bool remember,
  }) async {
    _embeddedSecondaryEvents ??= const EventChannel(
      CovePlatformChannels.secondarySubtitleEvents,
    ).receiveBroadcastStream().listen(_onEmbeddedSecondaryEvent);
    const channel = MethodChannel(CovePlatformChannels.secondarySubtitleData);
    final subtitlePosition =
        _position.inMilliseconds - _secondarySubtitleDelayMilliseconds;
    final media3Tracks = _subtitleTracks
        .where(
          (entry) =>
              entry.groupIndex != null &&
              entry.trackIndex != null &&
              entry.id?.startsWith('sidecar-') != true,
        )
        .toList(growable: false);
    final media3Ordinal = media3Tracks.indexWhere(
      (entry) =>
          entry.groupIndex == track.groupIndex &&
          entry.trackIndex == track.trackIndex,
    );
    try {
      final id = await channel.invokeMethod<int>('openEmbedded', {
        'id': generation,
        'url': _source.url.toString(),
        'headers': _source.requestHeaders,
        'mediaProxyRoute': CoveNetworkSecurity.routeFor(
          CoveNetworkService.mediaServer,
        ).toJson(),
        'ignoreInvalidCertificates':
            widget.preferences.ignoreInvalidCertificates,
        'offlineCacheKey': _source.offlineCacheKey,
        'offlineOnly': _source.offlineOnly,
        'label': track.label,
        'language': track.language,
        if (_usesMdk) ...{
          'nativeTrackIndex': int.tryParse(track.id ?? ''),
          'nativeTrackCount': _subtitleTracks
              .where((entry) => int.tryParse(entry.id ?? '') != null)
              .length,
        } else ...{
          'groupIndex': track.groupIndex,
          'trackIndex': track.trackIndex,
          'trackId': track.id,
          if (media3Ordinal >= 0) ...{
            'nativeTrackIndex': media3Ordinal,
            'nativeTrackCount': media3Tracks.length,
          },
        },
        'positionMs': math.max(0, subtitlePosition),
        'speed': _speed,
        'playing': _playing && !_buffering && subtitlePosition >= 0,
      });
      if (id == null) throw const FormatException('内封副字幕未返回轨道');
      if (!mounted ||
          _isLeaving ||
          playbackRun != _playbackRuns.run ||
          generation != _nonMpvSecondarySelectionGeneration) {
        unawaited(channel.invokeMethod<void>('closeEmbedded', {'id': id}));
        return;
      }
      _updatePlayerState(() {
        _nonMpvSecondaryCues = const [];
        _nonMpvSecondaryLongestCue = Duration.zero;
        _nonMpvSecondaryImages = const [];
        _embeddedSecondaryText = '';
        _embeddedSecondaryImages = const [];
        _embeddedSecondaryId = id;
        _nonMpvSecondaryTrack = track;
        _preferredSecondarySubtitleStreamIndex = stream?.index;
        _secondarySubtitleSelectionDisabled = false;
      });
      unawaited(_loadFlutterSubtitleFont());
      _syncEmbeddedSecondarySubtitle(force: true);
      if (remember && stream != null) {
        _rememberTrackSelection('secondarySubtitle', stream);
      }
    } on Object catch (error) {
      if (!mounted ||
          _isLeaving ||
          playbackRun != _playbackRuns.run ||
          generation != _nonMpvSecondarySelectionGeneration) {
        return;
      }
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'embedded_secondary_subtitle_failed',
        fields: {'error_type': error.runtimeType},
      );
      showCoveFeedback(
        context,
        context.l10n.text(
          '内封副字幕无法播放：${error is PlatformException ? error.message : error}',
        ),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  void _onEmbeddedSecondaryEvent(dynamic event) {
    if (event is! Map || event['id'] != _embeddedSecondaryId || !mounted) {
      return;
    }
    if (event['type'] == 'error') {
      _handleEmbeddedSecondaryFailure(
        event['id'] as int,
        event['message'] as String? ?? '内封副字幕读取失败',
      );
      return;
    }
    if (event['type'] != 'cues') return;
    _updatePlayerState(() {
      _embeddedSecondaryText = event['text'] as String? ?? '';
      _embeddedSecondaryImages = [
        for (final image in event['images'] as List)
          SecondarySubtitleImage(
            bytes: image['bytes'] as Uint8List,
            position: (image['position'] as num).toDouble(),
            line: (image['line'] as num).toDouble(),
            width: (image['width'] as num).toDouble(),
            height: (image['height'] as num).toDouble(),
            positionAnchor: (image['positionAnchor'] as num).toInt(),
            lineAnchor: (image['lineAnchor'] as num).toInt(),
          ),
      ];
    });
  }

  void _handleEmbeddedSecondaryFailure(int id, String message) {
    if (!mounted || _isLeaving || id != _embeddedSecondaryId) return;
    if (id == _nonMpvSecondarySelectionGeneration) {
      _clearNonMpvSecondarySubtitle();
      _updatePlayerState(() {
        _preferredSecondarySubtitleStreamIndex = null;
      });
    } else {
      _updatePlayerState(() {
        _embeddedSecondaryId = null;
        _embeddedSecondaryText = '';
        _embeddedSecondaryImages = const [];
        _nonMpvSecondaryTrack = null;
        _preferredSecondarySubtitleStreamIndex = null;
      });
    }
    showCoveFeedback(
      context,
      context.l10n.text(message),
      severity: CoveFeedbackSeverity.error,
    );
  }

  void _syncEmbeddedSecondarySubtitle({bool force = false}) {
    final id = _embeddedSecondaryId;
    if (id == null || !_isAndroid || _isLeaving) return;
    final now = DateTime.now();
    if (!force &&
        _lastEmbeddedSecondarySync != null &&
        now.difference(_lastEmbeddedSecondarySync!) <
            const Duration(milliseconds: 500)) {
      return;
    }
    _lastEmbeddedSecondarySync = now;
    final subtitlePosition =
        _position.inMilliseconds - _secondarySubtitleDelayMilliseconds;
    unawaited(
      const MethodChannel(CovePlatformChannels.secondarySubtitleData)
          .invokeMethod<void>('syncEmbedded', {
            'id': id,
            'positionMs': math.max(0, subtitlePosition),
            'speed': _speed,
            'playing': _playing && !_buffering && subtitlePosition >= 0,
            'forceSeek': force,
          })
          .catchError((Object error) {
            if (!mounted || _isLeaving || _embeddedSecondaryId != id) return;
            RuntimeDiagnosticLog.instance.record(
              level: RuntimeDiagnosticLevel.warning,
              category: RuntimeDiagnosticCategory.playback,
              event: 'embedded_secondary_subtitle_sync_failed',
              fields: {'error_type': error.runtimeType},
            );
            _handleEmbeddedSecondaryFailure(id, '副字幕同步失败，请重新选择');
          }),
    );
  }

  String get _nonMpvSecondaryText {
    if (_usesMpv) return '';
    if (_embeddedSecondaryId != null) {
      return _position.inMilliseconds < _secondarySubtitleDelayMilliseconds
          ? ''
          : _embeddedSecondaryText;
    }
    if (_nonMpvSecondaryCues.isEmpty) return '';
    final position =
        _position - Duration(milliseconds: _secondarySubtitleDelayMilliseconds);
    final cues = _nonMpvSecondaryCues;
    var low = 0;
    var high = cues.length;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (cues[middle].start <= position) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    final visible = <String>[];
    final earliestStart = position - _nonMpvSecondaryLongestCue;
    for (
      var index = low - 1;
      index >= 0 && cues[index].start >= earliestStart;
      index--
    ) {
      if (position < cues[index].end) visible.add(cues[index].text);
    }
    return visible.reversed.join('\n');
  }

  List<SecondarySubtitleImage> get _nonMpvSecondaryVisibleImages {
    if (_usesMpv) return const [];
    if (_embeddedSecondaryId != null) {
      return _position.inMilliseconds < _secondarySubtitleDelayMilliseconds
          ? const []
          : _embeddedSecondaryImages;
    }
    if (_nonMpvSecondaryImages.isEmpty) return const [];
    final position =
        _position - Duration(milliseconds: _secondarySubtitleDelayMilliseconds);
    final frames = _nonMpvSecondaryImages;
    var low = 0;
    var high = frames.length;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (frames[middle].time <= position) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low == 0 ? const [] : frames[low - 1].images;
  }
}
