part of 'player_page.dart';

class _AutomaticSubtitleDocument {
  const _AutomaticSubtitleDocument(this.subtitle, this.cues);
  final PlayerSubtitle subtitle;
  final List<MediaSubtitleCue> cues;
}

class _AutomaticSubtitleBinding {
  const _AutomaticSubtitleBinding({
    required this.original,
    required this.converted,
    required this.originalTrack,
    required this.direction,
    required this.playbackRun,
    required this.secondary,
    this.nativeId,
  });
  final PlayerSubtitle original;
  final PlayerSubtitle converted;
  final _Track originalTrack;
  final SubtitleChineseConversionPreference direction;
  final int playbackRun;
  final bool secondary;
  final String? nativeId;
}

class _AiTranslationWindow {
  const _AiTranslationWindow(this.start, this.end);

  final Duration start;
  final Duration end;

  bool contains(Duration position) => start <= position && position < end;
}

class _AiTranslationSession {
  _AiTranslationSession({
    required this.cues,
    required this.apiBaseUrl,
    required this.apiKey,
    required this.model,
    required this.targetLanguage,
    required this.bilingual,
    required this.batchSize,
    required this.customPrompt,
    required this.playbackRun,
    required this.itemId,
    required this.previousSubtitleStreamIndex,
    required this.previousSubtitleDisabled,
    required this.previousSubtitleTrack,
  });

  final List<MediaSubtitleCue> cues;
  Duration get lastCueEnd => cues.fold(
    Duration.zero,
    (latest, cue) => cue.end > latest ? cue.end : latest,
  );
  final Uri apiBaseUrl;
  final String apiKey;
  final String model;
  final String targetLanguage;
  final bool bilingual;
  final int batchSize;
  final String customPrompt;
  int playbackRun;
  final String itemId;
  final int? previousSubtitleStreamIndex;
  final bool previousSubtitleDisabled;
  final _Track? previousSubtitleTrack;
  final List<_AiTranslationWindow> windows = [];
  final Map<MediaSubtitleCue, MediaSubtitleCue> translated = {};
  bool active = false;
  bool busy = false;
  bool failed = false;

  bool matches(AppPreferences preferences) =>
      preferences.aiSubtitleApiBaseUrl == apiBaseUrl.toString() &&
      preferences.aiSubtitleApiKey == apiKey &&
      preferences.aiSubtitleModel == model &&
      preferences.aiSubtitleTargetLanguage == targetLanguage &&
      preferences.aiSubtitleBilingual == bilingual &&
      preferences.aiSubtitleBatchSize == batchSize &&
      preferences.aiSubtitleCustomPrompt == customPrompt;
}

extension _PlayerPageSubtitleActions on _PlayerPageState {
  void _resetAutomaticSubtitleSession() {
    if (_automaticSubtitleCacheRun == _playbackRuns.run) return;
    final previousOwner = _automaticSubtitleCacheOwner;
    final generatedUris = _automaticSubtitleBindings.values
        .map((binding) => binding.converted.url).toSet();
    if (generatedUris.isNotEmpty) {
      _source = _source.copyWith(externalSubtitles: _source.externalSubtitles
          .where((subtitle) => !generatedUris.contains(subtitle.url)).toList());
    }
    _automaticSubtitleCacheOwner = Object();
    _automaticSubtitleCacheRun = _playbackRuns.run;
    _nextAutomaticSubtitleGeneration(false);
    _nextAutomaticSubtitleGeneration(true);
    _automaticSubtitleOriginalPrimary = null;
    _automaticSubtitleOriginalSecondary = null;
    _automaticPrimaryPendingSelection = null;
    _automaticPrimaryRestoring = false;
    _automaticSubtitleAttempts.clear();
    _automaticSubtitleBindings.clear();
    if (_automaticSubtitleCommitting.contains('primary')) {
      _subtitleOperationGeneration++;
      _subtitleOperationInProgress = false;
    }
    _automaticSubtitleCommitting.clear();
    AutomaticSubtitleCache.shared.release(previousOwner);
  }

  bool _sameAutomaticSubtitleTrack(_Track left, _Track right) {
    if (identical(left, right)) return true;
    if (_usesMpv && left.id != null && right.id != null) {
      final leftUri = _mpvController.externalSubtitleUriForId(left.id);
      final rightUri = _mpvController.externalSubtitleUriForId(right.id);
      if (leftUri != null && rightUri != null) return leftUri == rightUri;
    }
    if (left.id != null && right.id != null) return left.id == right.id;
    if (left.streamIndex != null && right.streamIndex != null) {
      return left.streamIndex == right.streamIndex;
    }
    return left.groupIndex != null && left.trackIndex != null &&
        left.groupIndex == right.groupIndex && left.trackIndex == right.trackIndex;
  }

  bool _isAutomaticSubtitleTrack(_Track track) {
    if (_automaticSubtitleBindings[track.label]?.playbackRun == _playbackRuns.run) return true;
    return track.id != null && _automaticSubtitleBindings.values.any(
      (binding) => binding.playbackRun == _playbackRuns.run && binding.nativeId == track.id,
    );
  }

  PlayerSubtitle? _automaticSubtitleSourceForTrack(_Track track) {
    if (_isAutomaticSubtitleTrack(track)) return null;
    final id = track.id;
    if (id != null && id.startsWith('sidecar-') && !_usesNativeVideo) {
      final index = int.tryParse(id.substring('sidecar-'.length));
      final sidecars = _source.externalSubtitles.where((entry) => !entry.isVobSubSidecar).toList();
      if (index != null && index >= 0 && index < sidecars.length) return sidecars[index];
    }
    if (id != null && id.startsWith('external-') && _usesMdk) {
      final index = int.tryParse(id.substring('external-'.length));
      if (index != null && index >= 0 && index < _source.externalSubtitles.length) {
        return _source.externalSubtitles[index];
      }
    }
    if (_usesMpv && id != null) {
      final uri = _mpvController.externalSubtitleUriForId(id);
      if (uri != null) {
        final matches = _source.externalSubtitles.where((entry) => entry.url == uri).toList();
        if (matches.length == 1) return matches.single;
      }
    }
    final streamIndex = track.streamIndex;
    if (streamIndex != null) {
      final delivery = _target.subtitleDeliveryUrls[streamIndex];
      final stream = _target.subtitleStreams.where((entry) => entry.index == streamIndex).firstOrNull;
      if (delivery != null) {
        return PlayerSubtitle(url: delivery.url, label: delivery.label,
            codec: delivery.codec ?? stream?.codec);
      }
    }
    if (_isServerPlayback && track.selected &&
        _subtitleTracks.where((entry) => entry.label == track.label).length == 1) {
      final matches = _target.subtitleStreams.where((entry) => entry.label == track.label).toList();
      if (matches.length == 1) {
        final stream = matches.single;
        final delivery = _target.subtitleDeliveryUrls[stream.index];
        if (delivery != null && _source.externalSubtitles
            .where((entry) => entry.label == track.label)
            .every((entry) => entry.url == delivery.url)) {
          return PlayerSubtitle(url: delivery.url, label: delivery.label,
              codec: delivery.codec ?? stream.codec);
        }
      }
    }
    return null;
  }

  String? _automaticSubtitleCodec(PlayerSubtitle subtitle) {
    final declared = subtitle.codec?.trim().toLowerCase();
    if (_isAiReadableSubtitle(declared)) return declared;
    if (declared != null && declared.isNotEmpty) return null;
    final name = subtitle.url.pathSegments.lastOrNull ?? '';
    final extension = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    return _isAiReadableSubtitle(extension) ? extension : null;
  }

  int _nextAutomaticSubtitleGeneration(bool secondary) {
    final abort = secondary ? _automaticSecondarySubtitleAbort : _automaticPrimarySubtitleAbort;
    if (abort != null && !abort.isCompleted) abort.complete();
    if (secondary) {
      _automaticSecondarySubtitleAbort = null;
      return ++_automaticSecondarySubtitleGeneration;
    }
    _automaticPrimarySubtitleAbort = null;
    return ++_automaticPrimarySubtitleGeneration;
  }

  int _currentAutomaticSubtitleGeneration(bool secondary) => secondary
      ? _automaticSecondarySubtitleGeneration
      : _automaticPrimarySubtitleGeneration;

  void _scheduleAutomaticSubtitleConversion(_Track track, {required bool secondary}) {
    final preference = widget.preferences.subtitleChineseConversion;
    if (kIsWeb || preference == SubtitleChineseConversionPreference.off ||
        (_usesMpv && _mpvController.preferredExternalSubtitlePending) ||
        _isLeaving || _subtitleOperationInProgress || _aiTranslationSession != null || _isAutomaticSubtitleTrack(track) ||
        _switchingItem || _switchingEngine || _refreshingStream ||
        _automaticSubtitleCommitting.isNotEmpty) {
      return;
    }
    final id = '${_playbackRuns.run}|${secondary ? 'secondary' : 'primary'}|${track.streamIndex}|${track.id}|${track.groupIndex}|${track.trackIndex}|${track.label}|${preference.name}';
    if (!_automaticSubtitleAttempts.add(id)) return;
    final generation = _nextAutomaticSubtitleGeneration(secondary);
    unawaited(_applyAutomaticSubtitleConversion(track,
        secondary: secondary, preference: preference, generation: generation));
  }

  Future<void> _applyAutomaticSubtitleConversion(
    _Track track, {
    required bool secondary,
    required SubtitleChineseConversionPreference preference,
    required int generation,
  }) async {
    final playback = _playbackRuns.snapshot();
    final cacheOwner = _automaticSubtitleCacheOwner;
    bool ownsSelection() {
      if (!mounted || _isLeaving || !_acceptsPlaybackEvents ||
          !_playbackRuns.isCurrent(playback) ||
          _currentAutomaticSubtitleGeneration(secondary) != generation ||
          widget.preferences.subtitleChineseConversion != preference ||
          (_subtitleOperationInProgress &&
              !_automaticSubtitleCommitting.contains(secondary ? 'secondary' : 'primary')) ||
          _aiTranslationSession != null) {
        return false;
      }
      if (secondary && !_usesMpv) {
        final current = _nonMpvSecondaryTrack;
        return current != null && _sameAutomaticSubtitleTrack(current, track);
      }
      return _subtitleTracks.any((current) =>
          _sameAutomaticSubtitleTrack(current, track) &&
          (secondary ? current.secondarySelected : current.selected));
    }
    if (!ownsSelection()) return;
    final burned = !secondary && _isServerPlayback &&
        _target.burnedSubtitleStreamIndex(_preferredSubtitleStreamIndex, _subtitleMode,
            subtitlesDisabled: _subtitleSelectionDisabled) != null;
    final original = burned ? null : _automaticSubtitleSourceForTrack(track);
    final codec = original == null ? null : _automaticSubtitleCodec(original);
    if (original == null || codec == null ||
        (!secondary && !_usesNativeVideo &&
            (track.id == null || _subtitleTracks.where((entry) => entry.id == track.id).length != 1))) {
      if (mounted && ownsSelection()) {
        showCoveFeedback(context, context.l10n.text('自动字幕转换不可用，请检查当前字幕'),
            severity: CoveFeedbackSeverity.warning);
      }
      return;
    }
    final direction = preference == SubtitleChineseConversionPreference.simplified
        ? SubtitleChineseConversion.simplified : SubtitleChineseConversion.traditional;
    final abort = Completer<void>();
    if (secondary) {
      _automaticSecondarySubtitleAbort = abort;
    } else {
      _automaticPrimarySubtitleAbort = abort;
    }
    final source = AiSubtitleSource();
    String? pendingBindingLabel;
    try {
      final fromServer = _isServerPlayback &&
          _target.subtitleDeliveryUrls.values.any((entry) => entry.url == original.url);
      final originalText = await source.readTextDocument(
        PlayerSubtitle(url: original.url, label: original.label, codec: codec),
        headers: fromServer ? _target.headers : _source.requestHeaders,
        mediaUri: fromServer ? Uri.parse(_serverForTarget(_target).url) : _source.url,
        abortTrigger: abort.future,
      );
      if (!ownsSelection()) throw const AiSubtitleException('字幕转换已取消');
      final (convertedText, cues) = await convertAutomaticSubtitle(
        document: originalText,
        codec: codec,
        direction: direction,
        abortTrigger: abort.future,
      );
      if (!ownsSelection()) throw const AiSubtitleException('字幕转换已取消');
      final cached = await AutomaticSubtitleCache.shared.acquire(
        owner: cacheOwner,
        sourceIdentity: '${secondary ? 'secondary' : 'primary'}|${original.url}',
        original: originalText,
        converted: convertedText,
        codec: codec,
        direction: direction,
        label: 'CoveAuto',
        isCurrent: ownsSelection,
      );
      final document = _AutomaticSubtitleDocument(cached, cues);
      if (!ownsSelection()) return;
      final existing = _automaticSubtitleBindings.values.where((binding) =>
          binding.playbackRun == _playbackRuns.run &&
          binding.secondary == secondary && binding.direction == preference &&
          binding.original.url == original.url &&
          binding.converted.url == document.subtitle.url).firstOrNull;
      var serial = _automaticSubtitleBindings.length + 1;
      String convertedLabel(int number) => context.l10n.format(
        '{label} · {direction}（自动 {number}）',
        {'label': original.label, 'direction': context.l10n.text(
          direction == SubtitleChineseConversion.simplified ? '简体' : '繁体'),
         'number': number},
      );
      var label = existing?.converted.label ?? convertedLabel(serial);
      while (existing == null &&
          (_subtitleTracks.any((entry) => entry.label == label) ||
           _source.externalSubtitles.any((entry) => entry.label == label))) {
        label = convertedLabel(++serial);
      }
      final converted = PlayerSubtitle(
        url: document.subtitle.url,
        label: label,
        codec: document.subtitle.codec,
        cues: document.cues,
      );
      final nativeId = existing?.nativeId ?? (secondary && !_usesMpv
          ? null
          : _usesMdk
          ? 'cove-auto-$serial'
          : (!_usesNativeVideo
              ? 'sidecar-${_source.externalSubtitles.where((entry) => !entry.isVobSubSidecar).length}'
              : null));
      final binding = _AutomaticSubtitleBinding(
        original: original, converted: converted, originalTrack: track, direction: preference,
        playbackRun: _playbackRuns.run, secondary: secondary, nativeId: nativeId,
      );
      _automaticSubtitleBindings[label] = binding;
      if (!secondary) _automaticPrimaryPendingSelection = binding;
      if (existing == null) pendingBindingLabel = label;
      if (secondary) {
        _automaticSubtitleOriginalSecondary = track;
      } else {
        _automaticSubtitleOriginalPrimary = track;
      }
      _automaticSubtitleCommitting.add(secondary ? 'secondary' : 'primary');
      final operationGeneration = !secondary ? ++_subtitleOperationGeneration : null;
      if (!secondary) _updatePlayerState(() => _subtitleOperationInProgress = true);
      try {
        if (secondary && !_usesMpv) {
          final cues = document.cues;
          _updatePlayerState(() {
            _nonMpvSecondaryCues = cues;
            _nonMpvSecondaryLongestCue = cues.fold(Duration.zero, (longest, cue) =>
                cue.end - cue.start > longest ? cue.end - cue.start : longest);
          });
        } else {
          await _attachAutomaticConvertedSubtitle(binding,
              secondary: secondary, alreadyAttached: existing != null,
              isCurrent: ownsSelection);
          if (mounted && !_isLeaving && _playbackRuns.isCurrent(playback) &&
              !_source.externalSubtitles.any((entry) => entry.url == converted.url)) {
            _updatePlayerState(() {
              _source = _source.copyWith(
                externalSubtitles: [..._source.externalSubtitles, converted],
              );
            });
          }
        }
      } finally {
        _automaticSubtitleCommitting.remove(secondary ? 'secondary' : 'primary');
        if (mounted && operationGeneration != null &&
            operationGeneration == _subtitleOperationGeneration) {
          _updatePlayerState(() => _subtitleOperationInProgress = false);
        }
        if (mounted && !_isLeaving) scheduleMicrotask(_observeAutomaticSubtitleTracks);
      }
      if (!mounted || _isLeaving || !_playbackRuns.isCurrent(playback) ||
          _currentAutomaticSubtitleGeneration(secondary) != generation) {
        return;
      }
    } on Object {
      if (!secondary && _automaticPrimarySubtitleGeneration == generation) {
        _automaticPrimaryPendingSelection = null;
      }
      if (pendingBindingLabel != null) _automaticSubtitleBindings.remove(pendingBindingLabel);
      if (mounted && ownsSelection()) {
        showCoveFeedback(context, context.l10n.text('自动字幕转换不可用，请检查当前字幕'),
            severity: CoveFeedbackSeverity.warning);
      }
    } finally {
      if (secondary && identical(_automaticSecondarySubtitleAbort, abort)) {
        _automaticSecondarySubtitleAbort = null;
      } else if (!secondary && identical(_automaticPrimarySubtitleAbort, abort)) {
        _automaticPrimarySubtitleAbort = null;
      }
      source.dispose();
    }
  }

  Future<void> _attachAutomaticConvertedSubtitle(
    _AutomaticSubtitleBinding binding, {
    required bool secondary,
    required bool alreadyAttached,
    required bool Function() isCurrent,
  }) async {
    final subtitle = binding.converted;
    if (_usesMpv) {
      await _mpvController.applyAutomaticSubtitle(
        subtitle, secondary: secondary, isCurrent: isCurrent,
      );
    } else if (_usesMdk) {
      if (alreadyAttached) {
        await _control('selectTrack', {'type': 'subtitle', 'id': binding.nativeId});
      } else {
        await _control('addSubtitle', {
          'subtitle': subtitle,
          'select': true,
          'id': binding.nativeId,
        });
      }
    } else {
      await _control('addSubtitle', {
        'url': subtitle.url.toString(),
        'label': subtitle.label,
        'codec': subtitle.codec,
        'selectedByDefault': true,
        'automatic': true,
      });
    }
  }

  void _observeAutomaticSubtitleTracks() {
    if (_automaticSubtitleCommitting.isNotEmpty || _subtitleOperationInProgress) return;
    _automaticSubtitleBindings.removeWhere((_, binding) => binding.playbackRun != _playbackRuns.run);
    final primary = _subtitleTracks.where((track) => track.selected).firstOrNull;
    if (_automaticPrimaryRestoring && primary != null &&
        _automaticSubtitleOriginalPrimary != null &&
        _sameAutomaticSubtitleTrack(primary, _automaticSubtitleOriginalPrimary!)) {
      _automaticPrimaryRestoring = false;
    }
    if (primary != null && _isAutomaticSubtitleTrack(primary)) {
      _automaticPrimaryPendingSelection = null;
    }
    if (primary != null && !_subtitleSelectionDisabled && !_automaticPrimaryRestoring) {
      final desired = _automaticSubtitleOriginalPrimary;
      if (desired == null || _isAutomaticSubtitleTrack(primary) ||
          _sameAutomaticSubtitleTrack(desired, primary)) {
        _scheduleAutomaticSubtitleConversion(
          desired != null && _sameAutomaticSubtitleTrack(desired, primary)
              ? desired : primary,
          secondary: false,
        );
      }
    }
    if (_usesMpv) {
      final secondary = _subtitleTracks.where((track) => track.secondarySelected).firstOrNull;
      if (secondary != null) {
        final desired = _automaticSubtitleOriginalSecondary;
        if (desired == null || _isAutomaticSubtitleTrack(secondary) ||
            _sameAutomaticSubtitleTrack(desired, secondary)) {
          _scheduleAutomaticSubtitleConversion(
            desired != null && _sameAutomaticSubtitleTrack(desired, secondary)
                ? desired : secondary,
            secondary: true,
          );
        }
      }
    } else if (_nonMpvSecondaryTrack case final secondary?) {
      _scheduleAutomaticSubtitleConversion(secondary, secondary: true);
    }
  }

  void _cancelPendingAutomaticSubtitleSelection({
    bool restore = false,
    _AutomaticSubtitleBinding? activeBinding,
  }) {
    final binding = _automaticPrimaryPendingSelection ?? activeBinding;
    if (binding == null) return;
    _automaticPrimaryPendingSelection = null;
    if (!_usesNativeVideo && _isAndroid) {
      _automaticPrimaryRestoring = restore;
      unawaited(Media3Video.control.invokeMethod<bool>('cancelPendingSubtitleSelection', {
        'sessionId': _media3SessionId,
        'restore': restore,
        'restoreTrackId': binding.originalTrack.id,
      }).then<void>((_) {}, onError: (Object _) {}));
    }
  }

  void _onAutomaticSubtitlePreferenceChanged() {
    final primary = _subtitleTracks.where((track) => track.selected).firstOrNull;
    final activeBinding = primary == null ? null : _automaticSubtitleBindings[primary.label];
    final wasPending = _automaticPrimaryPendingSelection != null;
    final restoringMedia3 = !_usesNativeVideo && (wasPending || activeBinding != null);
    _cancelPendingAutomaticSubtitleSelection(restore: true, activeBinding: activeBinding);
    _nextAutomaticSubtitleGeneration(false);
    _nextAutomaticSubtitleGeneration(true);
    _automaticSubtitleAttempts.clear();
    if (restoringMedia3) {
      final original = activeBinding?.originalTrack ?? _automaticSubtitleOriginalPrimary;
      _automaticSubtitleOriginalPrimary = original;
      if (original?.id == null && mounted) {
        showCoveFeedback(context,
            context.l10n.text('原字幕轨道已不可用，请手动重新选择'),
            severity: CoveFeedbackSeverity.warning);
      }
    } else if (wasPending || (primary != null && _isAutomaticSubtitleTrack(primary))) {
      final binding = primary == null ? null : _automaticSubtitleBindings[primary.label];
      final original = binding?.originalTrack ?? _automaticSubtitleOriginalPrimary;
      final current = original == null ? null : _subtitleTracksForPicker
          .where((track) => _sameAutomaticSubtitleTrack(track, original)).firstOrNull;
      if (current != null) {
        _selectTrack('subtitle', current, revealControls: false);
      } else {
        _selectTrack('subtitle', null, revealControls: false);
        if (mounted) {
          showCoveFeedback(context,
              context.l10n.text('原字幕轨道已不可用，请手动重新选择'),
              severity: CoveFeedbackSeverity.warning);
        }
      }
    }
    if (_usesMpv && _automaticSubtitleOriginalSecondary != null) {
      final original = _automaticSubtitleOriginalSecondary!;
      final current = _subtitleTracksForPicker
          .where((track) => _sameAutomaticSubtitleTrack(track, original)).firstOrNull;
      if (current != null) {
        _selectTrack('secondarySubtitle', current, revealControls: false);
      } else {
        _selectTrack('secondarySubtitle', null, revealControls: false);
        if (mounted) {
          showCoveFeedback(context,
              context.l10n.text('原字幕轨道已不可用，请手动重新选择'),
              severity: CoveFeedbackSeverity.warning);
        }
      }
    } else if (!_usesMpv) {
      final secondary = _nonMpvSecondaryTrack;
      if (secondary != null) {
        unawaited(_selectNonMpvSecondarySubtitle(secondary, remember: false).whenComplete(() {
          if (mounted && !_isLeaving) _observeAutomaticSubtitleTracks();
        }));
        return;
      }
    }
    _observeAutomaticSubtitleTracks();
  }

  Future<void> _recognizeSpeech() async {
    if (_subtitleOperationInProgress || _isLeaving) return;
    if (!_usesMpv) {
      showCoveFeedback(
        context,
        '语音识别需要准确读取当前音轨，请先切换 MPV 内核',
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    final settings = widget.preferences;
    if (!settings.hasAiSpeechApiKey) {
      showCoveFeedback(
        context,
        '请先在设置中配置 AI 语音识别服务',
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    final translateAfterRecognition =
        settings.aiSpeechTranslateAfterRecognition;
    if (translateAfterRecognition && !settings.hasAiSubtitleApiKey) {
      showCoveFeedback(
        context,
        '请先配置 AI 翻译服务，或关闭识别后翻译',
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    if (_source.offlineOnly &&
        (_source.url.scheme == 'http' || _source.url.scheme == 'https')) {
      showCoveFeedback(
        context,
        '当前离线缓存无法作为语音识别音源',
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    final start = _position;
    final confirmedRun = _playbackRuns.run;
    final apiBaseUrl = settings.aiSpeechApiBaseUrl;
    final apiKey = settings.aiSpeechApiKey;
    final model = settings.aiSpeechModel;
    final language = settings.aiSpeechLanguage;
    final audioTrackId = _audioTracks
        .where((track) => track.selected)
        .firstOrNull
        ?.id;
    if (audioTrackId == null && _audioTracks.isNotEmpty) {
      showCoveFeedback(
        context,
        '无法确认当前音轨，请重新选择后再识别',
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    final requestedEnd = start + const Duration(minutes: 5);
    final end = _duration > start && _duration < requestedEnd
        ? _duration
        : requestedEnd;
    if (end - start < const Duration(seconds: 2)) {
      showCoveFeedback(context, '剩余播放时间不足以识别对白');
      return;
    }
    final confirmed = await showCoveDialog<bool>(
      context,
      interfaceStyle: _playerModalStyle(context),
      builder: (dialogContext) => CoveDialog(
        title: const Text('识别当前对白'),
        content: Text(
          '将重新读取当前媒体${audioTrackId == null ? '默认音轨' : '所选音轨'}从当前位置起 ${(end - start).inSeconds} 秒'
          '（最多 ${((end - start).inSeconds / 30).ceil()} 段），并发送到 '
          '${Uri.parse(apiBaseUrl).host}。'
          '服务商可能产生费用，也会增加流量。'
          '${translateAfterRecognition ? '识别后还会将字幕发送到 ${Uri.parse(settings.aiSubtitleApiBaseUrl).host} 翻译，可能额外计费。' : ''}'
          '若服务只返回文本而没有时间戳，字幕将按每段音频显示，无法逐句对齐。',
        ),
        actions: [
          CoveDialogAction(
            label: '取消',
            onPressed: () => Navigator.pop(dialogContext, false),
          ),
          CoveDialogAction(
            label: '开始识别',
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    if (confirmed != true ||
        !mounted ||
        _isLeaving ||
        confirmedRun != _playbackRuns.run) {
      return;
    }
    final generation = ++_subtitleOperationGeneration;
    final playbackRun = _playbackRuns.run;
    _updatePlayerState(() => _subtitleOperationInProgress = true);
    try {
      bool recognitionIsCurrent() =>
          _ownsSubtitleOperation(generation, playbackRun) &&
          settings.aiSpeechApiBaseUrl == apiBaseUrl &&
          settings.aiSpeechApiKey == apiKey &&
          settings.aiSpeechModel == model &&
          settings.aiSpeechLanguage == language &&
          settings.aiSpeechTranslateAfterRecognition ==
              translateAfterRecognition &&
          _audioTracks.where((track) => track.selected).firstOrNull?.id ==
              audioTrackId;
      final cues = <MediaSubtitleCue>[];
      for (var cursor = start; cursor < end;) {
        if (!recognitionIsCurrent()) return;
        final chunkEnd = cursor + AiSpeechRecognizer.maximumChunkDuration < end
            ? cursor + AiSpeechRecognizer.maximumChunkDuration
            : end;
        cues.addAll(
          await _aiSpeechRecognizer.recognize(
            mediaUri: _source.url,
            mediaHeaders: _source.requestHeaders,
            start: cursor,
            end: chunkEnd,
            apiBaseUrl: Uri.parse(apiBaseUrl),
            apiKey: apiKey,
            model: model,
            audioTrackId: audioTrackId,
            language: language.isEmpty ? null : language,
            isCurrent: recognitionIsCurrent,
          ),
        );
        cursor = chunkEnd;
      }
      if (!recognitionIsCurrent()) return;
      var outputCues = List<MediaSubtitleCue>.unmodifiable(cues);
      String? translationFailure;
      if (translateAfterRecognition && outputCues.isNotEmpty) {
        try {
          outputCues = await _aiSubtitleTranslator.translate(
            cues: outputCues,
            apiBaseUrl: Uri.parse(settings.aiSubtitleApiBaseUrl),
            apiKey: settings.aiSubtitleApiKey,
            model: settings.aiSubtitleModel,
            targetLanguage: settings.aiSubtitleTargetLanguage,
            bilingual: settings.aiSubtitleBilingual,
            batchSize: settings.aiSubtitleBatchSize,
            customPrompt: settings.aiSubtitleCustomPrompt,
            isCurrent: recognitionIsCurrent,
            onUsage: _recordAiUsage,
          );
        } on AiSubtitleException catch (error) {
          translationFailure = error.message;
        } on Object {
          translationFailure = '无法完成翻译请求';
        }
      }
      if (!recognitionIsCurrent()) return;
      final subtitle = await _aiSubtitleSource.createSubtitle(
        outputCues,
        label:
            '${translationFailure == null && translateAfterRecognition ? 'AI 识别翻译' : 'AI 识别'} · ${start.inMinutes} 分钟',
      );
      if (!_ownsSubtitleOperation(generation, playbackRun)) return;
      final attached = await _attachExternalSubtitle(
        subtitle,
        select: true,
        successMessage: translationFailure == null && translateAfterRecognition
            ? 'AI 识别与翻译字幕已应用'
            : 'AI 识别字幕已应用',
        operationGeneration: generation,
      );
      if (attached && translationFailure != null && mounted) {
        showCoveFeedback(
          context,
          '翻译失败，已保留识别字幕：$translationFailure',
          severity: CoveFeedbackSeverity.warning,
        );
      }
    } on AiSubtitleException catch (error) {
      if (mounted && _ownsSubtitleOperation(generation, playbackRun)) {
        showCoveFeedback(
          context,
          error.message,
          severity: CoveFeedbackSeverity.error,
        );
      }
    } on Object {
      if (mounted && _ownsSubtitleOperation(generation, playbackRun)) {
        showCoveFeedback(
          context,
          'AI 语音识别失败',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted && generation == _subtitleOperationGeneration) {
        _updatePlayerState(() => _subtitleOperationInProgress = false);
      }
    }
  }

  Future<void> _translateSubtitle() async {
    if (_subtitleOperationInProgress || _isLeaving) return;
    if (_aiTranslationSession?.active == true) {
      _stopAiTranslation(restoreTrack: true);
      return;
    }
    final settings = widget.preferences;
    final api = Uri.tryParse(settings.aiSubtitleApiBaseUrl);
    if (!settings.isAiSubtitleConfigured ||
        !AiSubtitleTranslator.isValidApiBaseUrl(api)) {
      showCoveFeedback(
        context,
        '请先在设置中配置 AI 字幕翻译服务',
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    final candidates = _readableTranslationCandidates();
    if (candidates.isEmpty) {
      showCoveFeedback(
        context,
        '当前没有可读取的文本字幕',
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    final selected = candidates.length == 1
        ? candidates.single
        : await showCoveChoiceDialog<PlayerSubtitle>(
            context,
            title: '选择要翻译的字幕',
            value:
                candidates
                    .where((entry) => entry.selectedByDefault)
                    .firstOrNull ??
                candidates.first,
            choices: [
              for (final subtitle in candidates)
                CoveChoiceOption(value: subtitle, label: subtitle.label),
            ],
          );
    if (selected == null || !mounted) return;
    final generation = ++_subtitleOperationGeneration;
    final playbackRun = _playbackRuns.run;
    _updatePlayerState(() => _subtitleOperationInProgress = true);
    try {
      final fromServer =
          _isServerPlayback &&
          _target.subtitleDeliveryUrls.values.any(
            (delivery) => delivery.url == selected.url,
          );
      final cues = await _aiSubtitleSource.loadCues(
        selected,
        headers: fromServer ? _target.headers : _source.requestHeaders,
        mediaUri: fromServer
            ? Uri.parse(_serverForTarget(_target).url)
            : _source.url,
      );
      if (!mounted || !_ownsSubtitleOperation(generation, playbackRun)) return;
      if (cues.isEmpty) {
        throw const AiSubtitleException('当前字幕没有可翻译的文本');
      }
      if (!await _confirmAiTranslationCost(
            settings: settings,
            api: api!,
            title: '开启滚动翻译',
            message:
                '从当前位置起每次翻译约 5 分钟，播放或跳播到未翻译区间时继续请求，'
                '最多涉及 ${cues.length} 条字幕。请求发送到 ${api.host}，服务商可能持续计费。',
          ) ||
          !_ownsSubtitleOperation(generation, playbackRun)) {
        return;
      }
      final session = _AiTranslationSession(
        cues: cues,
        apiBaseUrl: Uri.parse(settings.aiSubtitleApiBaseUrl),
        apiKey: settings.aiSubtitleApiKey,
        model: settings.aiSubtitleModel,
        targetLanguage: settings.aiSubtitleTargetLanguage,
        bilingual: settings.aiSubtitleBilingual,
        batchSize: settings.aiSubtitleBatchSize,
        customPrompt: settings.aiSubtitleCustomPrompt,
        playbackRun: playbackRun,
        itemId: _target.itemId,
        previousSubtitleStreamIndex: _preferredSubtitleStreamIndex,
        previousSubtitleDisabled: _subtitleSelectionDisabled,
        previousSubtitleTrack: _subtitleTracks
            .where((track) => track.selected)
            .firstOrNull,
      );
      _aiTranslationSession = session;
      await _translateAiWindow(session, _position);
      if (!_ownsAiTranslation(session) || session.failed) return;
      await _loadFlutterSubtitleFont();
      if (!await _disableSourceSubtitlesForAi(session)) return;
      if (!_ownsAiTranslation(session)) return;
      _updatePlayerState(() => session.active = true);
      if (!mounted) return;
      showCoveFeedback(
        context,
        'AI 滚动翻译已开启',
        severity: CoveFeedbackSeverity.success,
      );
    } on AiSubtitleException catch (error) {
      if (mounted && _ownsSubtitleOperation(generation, playbackRun)) {
        showCoveFeedback(
          context,
          error.message,
          severity: CoveFeedbackSeverity.error,
        );
      }
    } on Object {
      if (mounted && _ownsSubtitleOperation(generation, playbackRun)) {
        showCoveFeedback(
          context,
          'AI 字幕翻译失败',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (_aiTranslationSession case final session?
          when !session.active && session.failed) {
        _aiTranslationSession = null;
      }
      if (mounted && generation == _subtitleOperationGeneration) {
        _updatePlayerState(() => _subtitleOperationInProgress = false);
      }
    }
  }

  Future<void> _translateWholeSubtitle() async {
    if (_subtitleOperationInProgress || _isLeaving) return;
    if (_aiTranslationSession != null) {
      showCoveFeedback(context, context.l10n.text('请先关闭滚动翻译'));
      return;
    }
    final settings = widget.preferences;
    if (!settings.isAiSubtitleConfigured) {
      showCoveFeedback(
        context,
        context.l10n.text('请先在设置中配置 AI 字幕翻译服务'),
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    final playback = _playbackRuns.snapshot();
    final initialGeneration = _subtitleOperationGeneration;
    final candidates = _readableTranslationCandidates();
    if (candidates.isEmpty) {
      showCoveFeedback(context, context.l10n.text('当前没有可读取的文本字幕'));
      return;
    }
    final selected = candidates.length == 1
        ? candidates.single
        : await showCoveChoiceDialog<PlayerSubtitle>(
            context,
            title: context.l10n.text('选择要翻译的字幕'),
            value: candidates.where((entry) => entry.selectedByDefault).firstOrNull ??
                candidates.first,
            choices: [
              for (final subtitle in candidates)
                CoveChoiceOption(value: subtitle, label: subtitle.label),
            ],
          );
    if (selected == null ||
        !mounted ||
        _isLeaving ||
        _subtitleOperationInProgress ||
        initialGeneration != _subtitleOperationGeneration ||
        !_playbackRuns.isCurrent(playback)) {
      return;
    }
    final base = settings.aiSubtitleApiBaseUrl;
    final apiKey = settings.aiSubtitleApiKey;
    final model = settings.aiSubtitleModel;
    final language = settings.aiSubtitleTargetLanguage;
    final bilingual = settings.aiSubtitleBilingual;
    final batchSize = settings.aiSubtitleBatchSize;
    final prompt = settings.aiSubtitleCustomPrompt;
    final api = Uri.tryParse(base);
    if (!AiSubtitleTranslator.isValidApiBaseUrl(api) ||
        (AiSubtitleTranslator.requiresApiKey(api!) && apiKey.trim().isEmpty) ||
        model.trim().isEmpty) {
      showCoveFeedback(context, context.l10n.text('请先配置有效的 AI 翻译服务'));
      return;
    }
    final generation = ++_subtitleOperationGeneration;
    final abort = Completer<void>();
    final source = AiSubtitleSource();
    final translator = AiSubtitleTranslator();
    _wholeSubtitleAbort = abort;
    bool ownsOperation() =>
        mounted &&
        !_isLeaving &&
        !abort.isCompleted &&
        generation == _subtitleOperationGeneration &&
        _playbackRuns.isCurrent(playback) &&
        settings.aiSubtitleApiBaseUrl == base &&
        settings.aiSubtitleApiKey == apiKey &&
        settings.aiSubtitleModel == model &&
        settings.aiSubtitleTargetLanguage == language &&
        settings.aiSubtitleBilingual == bilingual &&
        settings.aiSubtitleBatchSize == batchSize &&
        settings.aiSubtitleCustomPrompt == prompt;
    _wholeSubtitleStillCurrent = ownsOperation;
    _updatePlayerState(() => _subtitleOperationInProgress = true);
    Future<void>? dialog;
    NavigatorState? dialogNavigator;
    Route<dynamic>? dialogRoute;
    ValueNotifier<({int processed, int total})>? progress;
    try {
      final fromServer = _isServerPlayback &&
          _target.subtitleDeliveryUrls.values.any((entry) => entry.url == selected.url);
      final cues = await source.loadCompleteCues(
        selected,
        headers: fromServer ? _target.headers : _source.requestHeaders,
        mediaUri: fromServer ? Uri.parse(_serverForTarget(_target).url) : _source.url,
        abortTrigger: abort.future,
      );
      if (!mounted || !ownsOperation()) return;
      final uniqueCount = cues.map((cue) => cue.text.trim()).toSet().length;
      if (!await _confirmAiTranslationCost(
            settings: settings,
            api: api,
            title: context.l10n.text('整轨翻译并保存'),
            message: context.l10n.format(
              '将向 {host} 发送 {count} 条字幕（{unique} 条不同文本），使用模型 {model} 翻译为 {language}。字幕内容会交给该服务商，可能产生费用；取消后已发送的请求仍可能计费。结果另存为 SRT，原字幕不会修改，ASS 等格式的样式将不保留。',
              {
                'host': api.host,
                'count': cues.length,
                'unique': uniqueCount,
                'model': model,
                'language': language,
              },
            ),
          ) ||
          !mounted ||
          !ownsOperation()) {
        return;
      }
      progress = ValueNotifier((processed: 0, total: cues.length));
      final activeProgress = progress;
      final ready = Completer<void>();
      dialog = showCoveDialog<void>(
        context,
        interfaceStyle: _playerModalStyle(context),
        barrierDismissible: false,
        builder: (dialogContext) {
          dialogNavigator = Navigator.of(dialogContext);
          dialogRoute = ModalRoute.of(dialogContext);
          if (!ready.isCompleted) ready.complete();
          return ValueListenableBuilder<({int processed, int total})>(
            valueListenable: activeProgress,
            builder: (dialogContext, value, _) => CoveDialog(
              title: Text(dialogContext.l10n.text('正在整轨翻译')),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LinearProgressIndicator(
                    value: value.total == 0 ? null : value.processed / value.total,
                  ),
                  const SizedBox(height: 12),
                  Text(dialogContext.l10n.format('已处理 {done} / {total} 条字幕',
                      {'done': value.processed, 'total': value.total})),
                ],
              ),
              actions: [
                CoveDialogAction(
                  label: dialogContext.l10n.text('取消'),
                  onPressed: () {
                    if (!abort.isCompleted) abort.complete();
                    Navigator.pop(dialogContext);
                  },
                ),
              ],
            ),
          );
        },
      );
      unawaited(dialog.then<void>((_) {
        if (!abort.isCompleted) abort.complete();
      }));
      await Future.any<void>([ready.future, dialog.then<void>((_) {})]);
      if (!ready.isCompleted || !ownsOperation()) return;
      final translated = <MediaSubtitleCue>[];
      for (var start = 0; start < cues.length; start += AiSubtitleTranslator.maximumCues) {
        if (!ownsOperation()) return;
        final part = cues.skip(start).take(AiSubtitleTranslator.maximumCues).toList();
        translated.addAll(await translator.translate(
          cues: part,
          apiBaseUrl: api,
          apiKey: apiKey,
          model: model,
          targetLanguage: language,
          bilingual: bilingual,
          batchSize: batchSize,
          customPrompt: prompt,
          isCurrent: ownsOperation,
          abortTrigger: abort.future,
          onUsage: _recordAiUsage,
          onProgress: (done, _) {
            if (ownsOperation()) {
              activeProgress.value = (processed: start + done, total: cues.length);
            }
          },
        ));
      }
      if (!ownsOperation() || translated.length != cues.length) return;
      final savedSubtitle = await source.saveTranslatedSubtitle(
        translated,
        isCurrent: ownsOperation,
        abortTrigger: abort.future,
      );
      if (!mounted || !ownsOperation()) return;
      await _attachExternalSubtitle(
        savedSubtitle,
        select: true,
        successMessage: '翻译字幕已保存并自动加载',
        operationGeneration: generation,
      );
    } on AiSubtitleException catch (error) {
      if (mounted && ownsOperation()) {
        showCoveFeedback(context, context.l10n.text(error.message),
            severity: CoveFeedbackSeverity.error);
      }
    } on Object {
      if (mounted && ownsOperation()) {
        showCoveFeedback(context, context.l10n.text('整轨字幕翻译失败'),
            severity: CoveFeedbackSeverity.error);
      }
    } finally {
      final route = dialogRoute;
      final navigator = dialogNavigator;
      if (route != null && navigator != null && route.isActive) {
        if (route.isCurrent) {
          navigator.pop();
        } else {
          navigator.removeRoute(route);
        }
      }
      if (dialog != null) await dialog;
      progress?.dispose();
      source.dispose();
      translator.dispose();
      if (identical(_wholeSubtitleAbort, abort)) {
        _wholeSubtitleAbort = null;
        _wholeSubtitleStillCurrent = null;
      }
      if (mounted && generation == _subtitleOperationGeneration) {
        _updatePlayerState(() => _subtitleOperationInProgress = false);
      }
    }
  }

  Future<void> _convertChineseSubtitle() async {
    if (_subtitleOperationInProgress || _isLeaving) return;
    final playback = _playbackRuns.snapshot();
    final initialGeneration = _subtitleOperationGeneration;
    final candidates = _readableTranslationCandidates(includeGenerated: true);
    if (candidates.isEmpty) {
      showCoveFeedback(context, context.l10n.text('当前没有可读取的文本字幕'));
      return;
    }
    final selected = candidates.length == 1
        ? candidates.single
        : await showCoveChoiceDialog<PlayerSubtitle>(
            context,
            title: context.l10n.text('选择要转换的字幕'),
            value: candidates.where((entry) => entry.selectedByDefault).firstOrNull ??
                candidates.first,
            choices: [for (final subtitle in candidates)
              CoveChoiceOption(value: subtitle, label: subtitle.label)],
          );
    if (selected == null || !mounted || _isLeaving ||
        _subtitleOperationInProgress || initialGeneration != _subtitleOperationGeneration ||
        !_playbackRuns.isCurrent(playback)) {
      return;
    }
    final direction = await showCoveChoiceDialog<SubtitleChineseConversion>(
      context,
      title: context.l10n.text('字幕简繁转换'),
      subtitle: context.l10n.text('仅支持可读取的 UTF-8 SRT、VTT、ASS 和 SSA；原文件不变，样式显示取决于播放器。'),
      value: null,
      choices: [
        CoveChoiceOption(value: SubtitleChineseConversion.simplified,
          label: context.l10n.text('转换为简体')),
        CoveChoiceOption(value: SubtitleChineseConversion.traditional,
          label: context.l10n.text('转换为繁体')),
      ],
    );
    if (direction == null || !mounted || _isLeaving ||
        _subtitleOperationInProgress || initialGeneration != _subtitleOperationGeneration ||
        !_playbackRuns.isCurrent(playback)) {
      return;
    }
    final generation = ++_subtitleOperationGeneration;
    final abort = Completer<void>();
    final source = AiSubtitleSource();
    _wholeSubtitleAbort = abort;
    bool ownsOperation() => mounted && !_isLeaving && !abort.isCompleted &&
        generation == _subtitleOperationGeneration && _playbackRuns.isCurrent(playback);
    _wholeSubtitleStillCurrent = ownsOperation;
    _updatePlayerState(() => _subtitleOperationInProgress = true);
    try {
      final fromServer = _isServerPlayback &&
          _target.subtitleDeliveryUrls.values.any((entry) => entry.url == selected.url);
      final document = await source.readTextDocument(
        selected,
        headers: fromServer ? _target.headers : _source.requestHeaders,
        mediaUri: fromServer ? Uri.parse(_serverForTarget(_target).url) : _source.url,
        abortTrigger: abort.future,
      );
      if (!ownsOperation()) return;
      final converted = await Future.any<String>([
        compute(convertChineseSubtitleTask, (document, selected.codec!, direction))
            .timeout(const Duration(seconds: 30),
                onTimeout: () => throw const AiSubtitleException('字幕转换超时')),
        abort.future.then<String>((_) => throw const AiSubtitleException('字幕转换已取消')),
      ]);
      if (!ownsOperation()) return;
      final savedSubtitle = await source.saveConvertedSubtitle(
        converted,
        codec: selected.codec!,
        simplified: direction == SubtitleChineseConversion.simplified,
        isCurrent: ownsOperation,
      );
      if (!mounted || !ownsOperation()) return;
      await _attachExternalSubtitle(
        savedSubtitle,
        select: true,
        successMessage: '简繁转换完成并已自动加载',
        operationGeneration: generation,
      );
    } on AiSubtitleException catch (error) {
      if (mounted && ownsOperation()) {
        showCoveFeedback(context, context.l10n.text(error.message),
            severity: CoveFeedbackSeverity.error);
      }
    } on FormatException catch (error) {
      if (mounted && ownsOperation()) {
        showCoveFeedback(context, context.l10n.text(error.message),
            severity: CoveFeedbackSeverity.error);
      }
    } on Object {
      if (mounted && ownsOperation()) {
        showCoveFeedback(context, context.l10n.text('字幕简繁转换失败'),
            severity: CoveFeedbackSeverity.error);
      }
    } finally {
      source.dispose();
      if (identical(_wholeSubtitleAbort, abort)) {
        _wholeSubtitleAbort = null;
        _wholeSubtitleStillCurrent = null;
      }
      if (mounted && generation == _subtitleOperationGeneration) {
        _updatePlayerState(() => _subtitleOperationInProgress = false);
      }
    }
  }

  Future<void> _showSavedTranslatedSubtitles() async {
    if (_subtitleOperationInProgress || _isLeaving) return;
    final playback = _playbackRuns.snapshot();
    final initialGeneration = _subtitleOperationGeneration;
    final source = AiSubtitleSource();
    try {
      final lists = await Future.wait([source.savedSubtitles(), source.convertedSubtitles()]);
      final subtitles = lists.expand((entries) => entries).toList();
      if (!mounted || _isLeaving || !_playbackRuns.isCurrent(playback) ||
          initialGeneration != _subtitleOperationGeneration) {
        return;
      }
      if (subtitles.isEmpty) {
        showCoveFeedback(context, context.l10n.text('没有已保存的字幕'));
        return;
      }
      final selected = await showCoveChoiceDialog<PlayerSubtitle>(
        context,
        title: context.l10n.text('已保存的字幕'),
        subtitle: context.l10n.text('请选择与当前媒体对应的字幕'),
        value: null,
        choices: [for (final subtitle in subtitles)
          CoveChoiceOption(value: subtitle, label: subtitle.label)],
      );
      if (selected == null || !mounted || _isLeaving ||
          _subtitleOperationInProgress ||
          initialGeneration != _subtitleOperationGeneration ||
          !_playbackRuns.isCurrent(playback)) {
        return;
      }
      final selectPrimary = await showCoveChoiceDialog<bool>(
        context,
        title: context.l10n.text('选择字幕使用方式'),
        value: null,
        choices: [
          CoveChoiceOption(value: true, label: context.l10n.text('加载为主字幕')),
          CoveChoiceOption(value: false, label: context.l10n.text('添加到列表以选择副字幕')),
        ],
      );
      if (selectPrimary == null || !mounted || _isLeaving ||
          _subtitleOperationInProgress || initialGeneration != _subtitleOperationGeneration ||
          !_playbackRuns.isCurrent(playback)) {
        return;
      }
      if (selectPrimary && _isServerPlayback &&
          _target.burnedSubtitleStreamIndex(_preferredSubtitleStreamIndex, _subtitleMode,
              subtitlesDisabled: _subtitleSelectionDisabled) != null) {
        showCoveFeedback(context, context.l10n.text('当前为烧录字幕，请先关闭烧录后再加载主字幕'),
            severity: CoveFeedbackSeverity.warning);
        return;
      }
      if (selectPrimary && _aiTranslationSession != null) _stopAiTranslation();
      await _attachExternalSubtitle(
        selected,
        select: selectPrimary,
        successMessage: selectPrimary ? '字幕已交给播放器加载' : '字幕已添加，请在副字幕中选择',
      );
    } on Object {
      if (mounted && !_isLeaving && _playbackRuns.isCurrent(playback)) {
        showCoveFeedback(context, context.l10n.text('无法读取已保存的字幕'),
            severity: CoveFeedbackSeverity.error);
      }
    } finally {
      source.dispose();
    }
  }

  bool _ownsAiTranslation(_AiTranslationSession session) =>
      mounted &&
      !_isLeaving &&
      identical(_aiTranslationSession, session) &&
      session.playbackRun == _playbackRuns.run &&
      session.matches(widget.preferences);

  Future<void> _recordAiUsage(int tokens) async {
    try {
      await widget.preferences.addAiSubtitleUsage(tokens);
    } on Object {
      if (mounted && !_aiUsageWarningShown) {
        _aiUsageWarningShown = true;
        showCoveFeedback(
          context,
          '翻译已返回，但无法保存本机用量',
          severity: CoveFeedbackSeverity.warning,
        );
      }
    }
  }

  Future<void> _loadFlutterSubtitleFont() async {
    final path = widget.preferences.subtitleFontPath;
    try {
      final loaded = await SubtitleFontRuntime.load(path);
      if (mounted && widget.preferences.subtitleFontPath == path) {
        _updatePlayerState(() => _flutterSubtitleFontLoaded = loaded);
      }
      if (mounted &&
          widget.preferences.subtitleFontPath == path &&
          path != null &&
          !loaded) {
        showCoveFeedback(
          context,
          '无法读取自定义字幕字体，已使用内置字体',
          severity: CoveFeedbackSeverity.warning,
        );
      }
    } on Object {
      if (mounted) {
        if (widget.preferences.subtitleFontPath != path) return;
        if (_flutterSubtitleFontLoaded) {
          _updatePlayerState(() => _flutterSubtitleFontLoaded = false);
        }
        showCoveFeedback(
          context,
          '无法读取自定义字幕字体，已使用内置字体',
          severity: CoveFeedbackSeverity.warning,
        );
      }
    }
  }

  void _updateAiTranslation(Duration position) {
    final session = _aiTranslationSession;
    if (session == null || !session.active) return;
    if (!_ownsAiTranslation(session)) {
      if (mounted) {
        _updatePlayerState(() => _aiTranslationSession = null);
      } else {
        _aiTranslationSession = null;
      }
      return;
    }
    if (session.busy || session.failed) return;
    final lastCueEnd = session.lastCueEnd;
    if (position >= lastCueEnd) return;
    final current = session.windows
        .where((window) => window.contains(position))
        .firstOrNull;
    if (current == null) {
      unawaited(_translateAiWindow(session, position));
    } else if (current.end < lastCueEnd &&
        current.end - position <= const Duration(minutes: 1) &&
        !session.windows.any((window) => window.contains(current.end))) {
      unawaited(_translateAiWindow(session, current.end));
    }
  }

  Future<void> _translateAiWindow(
    _AiTranslationSession session,
    Duration start,
  ) async {
    if (!_ownsAiTranslation(session) || session.busy || session.failed) return;
    final end = start + const Duration(minutes: 5);
    final window = _AiTranslationWindow(start, end);
    final selected = session.cues
        .where((cue) => cue.isValid && cue.end > start && cue.start < end)
        .toList(growable: false);
    session.busy = true;
    try {
      final translated = selected.isEmpty
          ? const <MediaSubtitleCue>[]
          : await _aiSubtitleTranslator.translate(
              cues: selected,
              apiBaseUrl: session.apiBaseUrl,
              apiKey: session.apiKey,
              model: session.model,
              targetLanguage: session.targetLanguage,
              bilingual: session.bilingual,
              batchSize: session.batchSize,
              customPrompt: session.customPrompt,
              isCurrent: () => _ownsAiTranslation(session),
              onUsage: _recordAiUsage,
            );
      if (!_ownsAiTranslation(session)) return;
      session.windows.add(window);
      for (var index = 0; index < selected.length; index++) {
        session.translated[selected[index]] = translated[index];
      }
      if (session.active) _updatePlayerState(() {});
    } on AiSubtitleException catch (error) {
      if (mounted && _ownsAiTranslation(session)) {
        session.failed = true;
        if (session.active) _stopAiTranslation(restoreTrack: true);
        showCoveFeedback(
          context,
          error.message,
          severity: CoveFeedbackSeverity.error,
        );
      }
    } on Object {
      if (mounted && _ownsAiTranslation(session)) {
        session.failed = true;
        if (session.active) _stopAiTranslation(restoreTrack: true);
        showCoveFeedback(
          context,
          'AI 字幕翻译失败，请重新开启',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      session.busy = false;
      if (session.active && _ownsAiTranslation(session)) {
        _updateAiTranslation(_position);
      }
    }
  }

  Future<bool> _disableSourceSubtitlesForAi(
    _AiTranslationSession session,
  ) async {
    if (!_ownsAiTranslation(session)) return false;
    final burned =
        _isServerPlayback &&
        _target.burnedSubtitleStreamIndex(
              _preferredSubtitleStreamIndex,
              _subtitleMode,
              subtitlesDisabled: _subtitleSelectionDisabled,
            ) !=
            null;
    _subtitleSelectionDisabled = true;
    _preferredSubtitleStreamIndex = null;
    _appliedSubtitleLanguage = true;
    try {
      if (burned) {
        final succeeded = await _refreshPlaybackTarget(
          retryReason: '关闭原字幕',
          preserveCurrentOnFailure: true,
        );
        if (!succeeded) {
          throw const AiSubtitleException('无法关闭烧录字幕');
        }
        session.playbackRun = _playbackRuns.run;
      } else {
        await _control(
          'selectTrack',
          _usesNativeVideo
              ? {'type': 'subtitle', 'id': null}
              : {'type': 'subtitle', 'groupIndex': -1, 'trackIndex': -1},
        );
      }
      if (!_ownsAiTranslation(session)) {
        if (mounted && !_isLeaving && _target.itemId == session.itemId) {
          _restoreAiSourceSubtitles(session);
        }
        return false;
      }
      return true;
    } on Object {
      _preferredSubtitleStreamIndex = session.previousSubtitleStreamIndex;
      _subtitleSelectionDisabled = session.previousSubtitleDisabled;
      _appliedSubtitleLanguage = false;
      if (identical(_aiTranslationSession, session)) {
        _aiTranslationSession = null;
      }
      if (mounted) {
        showCoveFeedback(
          context,
          '无法关闭原字幕，翻译未启用',
          severity: CoveFeedbackSeverity.error,
        );
      }
      return false;
    }
  }

  void _restoreAiSourceSubtitles(_AiTranslationSession session) {
    if (!mounted || _isLeaving || _target.itemId != session.itemId) return;
    _preferredSubtitleStreamIndex = session.previousSubtitleStreamIndex;
    _subtitleSelectionDisabled = session.previousSubtitleDisabled;
    _appliedSubtitleLanguage = true;
    final previous = session.previousSubtitleTrack;
    final track = _subtitleTracks
        .where(
          (entry) =>
              (previous?.id != null && entry.id == previous!.id) ||
              (session.previousSubtitleStreamIndex != null &&
                  entry.streamIndex == session.previousSubtitleStreamIndex),
        )
        .firstOrNull;
    if (session.previousSubtitleDisabled) {
      _selectTrack('subtitle', null, revealControls: false);
    } else if (track != null) {
      _selectTrack('subtitle', track, revealControls: false);
    } else if (previous != null) {
      showCoveFeedback(
        context,
        '原字幕轨道已不可用，请手动重新选择',
        severity: CoveFeedbackSeverity.warning,
      );
    }
  }

  void _cancelWholeSubtitleTranslation() {
    final abort = _wholeSubtitleAbort;
    if (abort != null && !abort.isCompleted) abort.complete();
  }

  void _stopAiTranslation({bool restoreTrack = false}) {
    _cancelWholeSubtitleTranslation();
    final session = _aiTranslationSession;
    if (session == null) return;
    if (mounted) {
      _updatePlayerState(() => _aiTranslationSession = null);
    } else {
      _aiTranslationSession = null;
    }
    if (!restoreTrack || !session.active || _isLeaving) return;
    _restoreAiSourceSubtitles(session);
    showCoveFeedback(context, 'AI 滚动翻译已关闭');
  }

  bool _isAiReadableSubtitle(String? codec) => const {
    'srt',
    'subrip',
    'vtt',
    'webvtt',
    'ass',
    'ssa',
  }.contains(codec?.trim().toLowerCase());

  List<PlayerSubtitle> _readableTranslationCandidates({bool includeGenerated = false}) {
    final candidates = <String, PlayerSubtitle>{};
    for (final subtitle in _source.externalSubtitles) {
      if (_isAiReadableSubtitle(subtitle.codec) &&
          (includeGenerated || !subtitle.label.startsWith('AI 翻译 · '))) {
        candidates[subtitle.url.toString()] = subtitle;
      }
    }
    if (_isServerPlayback) {
      for (final stream in _target.subtitleStreams) {
        final delivery = _target.subtitleDeliveryUrls[stream.index];
        if (delivery == null ||
            !_isAiReadableSubtitle(delivery.codec ?? stream.codec)) {
          continue;
        }
        candidates.putIfAbsent(
          delivery.url.toString(),
          () => PlayerSubtitle(
            url: delivery.url,
            label: '${stream.isExternal ? '外挂' : '内嵌'} #${stream.index} · ${stream.label}',
            codec: delivery.codec ?? stream.codec,
            selectedByDefault: stream.index == _preferredSubtitleStreamIndex || stream.isDefault,
          ),
        );
      }
    }
    return candidates.values.toList(growable: false);
  }

  Future<bool> _confirmAiTranslationCost({
    required AppPreferences settings,
    required Uri api,
    required String title,
    required String message,
  }) async {
    if (settings.skipAiSubtitleCostWarning ||
        !AiSubtitleTranslator.requiresApiKey(api)) {
      return true;
    }
    var dontAskAgain = false;
    final confirmed = await showCoveDialog<bool>(
      context,
      interfaceStyle: _playerModalStyle(context),
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => CoveDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(message),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(dialogContext.l10n.text('不再提示')),
                value: dontAskAgain,
                onChanged: (value) =>
                    setDialogState(() => dontAskAgain = value ?? false),
              ),
            ],
          ),
          actions: [
            CoveDialogAction(
              label: dialogContext.l10n.text('取消'),
              onPressed: () => Navigator.pop(dialogContext, false),
            ),
            CoveDialogAction(
              label: dialogContext.l10n.text('开始翻译'),
              tone: CoveButtonTone.filled,
              onPressed: () => Navigator.pop(dialogContext, true),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true && dontAskAgain) {
      unawaited(settings.setSkipAiSubtitleCostWarning(true));
    }
    return confirmed == true;
  }

  Future<void> _showRemoteSubtitleSearch() async {
    if ((!_isServerPlayback && kIsWeb) ||
        _subtitleOperationInProgress ||
        _isLeaving) {
      return;
    }
    if (_refreshingStream) {
      if (mounted) {
        showCoveFeedback(context, context.l10n.text('播放器正在准备，请稍后重试'));
      }
      return;
    }
    final playbackContext = _playbackRuns.snapshot();
    if (!_isServerPlayback) {
      await _showAssrtSubtitleSearch(playbackContext);
      return;
    }
    final initialSubtitleGeneration = _subtitleOperationGeneration;
    if (!kIsWeb) {
      final source = await showCoveChoiceDialog<String>(
        context,
        title: context.l10n.text('在线字幕来源'),
        value: 'server',
        choices: const [
          CoveChoiceOption(value: 'server', label: '媒体服务器'),
          CoveChoiceOption(value: 'assrt', label: '射手网'),
        ],
      );
      if (source == null || !mounted || _isLeaving) return;
      if (_subtitleOperationInProgress ||
          initialSubtitleGeneration != _subtitleOperationGeneration ||
          !_playbackRuns.isCurrent(playbackContext)) {
        showCoveFeedback(context, context.l10n.text('播放状态已变化，请重新搜索字幕'));
        return;
      }
      if (source == 'assrt') {
        await _showAssrtSubtitleSearch(playbackContext);
        return;
      }
    }
    final defaultLanguage = switch (_preferences.subtitleLanguage) {
      TrackLanguagePreference.chinese => 'chi',
      TrackLanguagePreference.english => 'eng',
      TrackLanguagePreference.japanese => 'jpn',
      TrackLanguagePreference.korean => 'kor',
      TrackLanguagePreference.system => 'chi',
    };
    final language = await showCoveChoiceDialog<String>(
      context,
      title: context.l10n.text('在线搜索字幕'),
      subtitle: context.l10n.text('选择要搜索的字幕语言'),
      value: defaultLanguage,
      choices: const [
        CoveChoiceOption(value: 'chi', label: '中文'),
        CoveChoiceOption(value: 'eng', label: 'English'),
        CoveChoiceOption(value: 'jpn', label: '日本語'),
        CoveChoiceOption(value: 'kor', label: '한국어'),
      ],
    );
    if (language == null || !mounted || _isLeaving) return;
    if (_subtitleOperationInProgress ||
        initialSubtitleGeneration != _subtitleOperationGeneration) {
      showCoveFeedback(context, context.l10n.text('字幕操作已变化，请重新搜索字幕'));
      return;
    }
    if (!_playbackRuns.isCurrent(playbackContext)) {
      showCoveFeedback(context, context.l10n.text('播放状态已变化，请重新搜索字幕'));
      return;
    }
    final generation = ++_subtitleOperationGeneration;
    _updatePlayerState(() => _subtitleOperationInProgress = true);
    try {
      final results = await _repository.searchRemoteSubtitles(
        _serverForTarget(_target),
        _target.itemId,
        language,
      );
      if (!mounted ||
          _isLeaving ||
          generation != _subtitleOperationGeneration) {
        return;
      }
      if (!_playbackRuns.isCurrent(playbackContext)) {
        showCoveFeedback(context, context.l10n.text('播放状态已变化，请重新搜索字幕'));
        return;
      }
      if (results.isEmpty) {
        showCoveFeedback(context, context.l10n.text('没有找到可用的在线字幕'));
        return;
      }
      _updatePlayerState(() => _subtitleOperationInProgress = false);
      final selected = await showCoveAdaptiveSheet<RemoteSubtitleResult>(
        context,
        interfaceStyle: _playerModalStyle(context),
        builder: (sheetContext) => _PlayerOverlayPanel(
          title: context.l10n.text('在线字幕'),
          children: [
            for (final result in results)
              _PlayerOverlayPanelAction(
                icon: result.isHashMatch
                    ? Icons.verified_rounded
                    : Icons.subtitles_outlined,
                label: result.name,
                detail: result.detail.isEmpty ? result.comment : result.detail,
                onTap: () => Navigator.of(sheetContext).pop(result),
              ),
          ],
        ),
      );
      if (selected == null ||
          !mounted ||
          _isLeaving ||
          generation != _subtitleOperationGeneration) {
        return;
      }
      if (!_playbackRuns.isCurrent(playbackContext)) {
        showCoveFeedback(context, context.l10n.text('播放状态已变化，请重新搜索字幕'));
        return;
      }
      await _downloadAndAttachRemoteSubtitle(selected, playbackContext);
    } on http.RequestAbortedException {
      if (mounted && !_isLeaving && generation == _subtitleOperationGeneration) {
        final message = _playbackRuns.isCurrent(playbackContext)
            ? '字幕请求已取消，请重试'
            : '播放状态已变化，请重新搜索字幕';
        showCoveFeedback(
          context,
          context.l10n.text(message),
          severity: CoveFeedbackSeverity.warning,
        );
      }
    } on MediaServerException catch (error) {
      if (mounted && !_isLeaving && generation == _subtitleOperationGeneration) {
        final message = _playbackRuns.isCurrent(playbackContext)
            ? context.l10n.text(error.message)
            : context.l10n.format('播放状态已变化；原字幕搜索失败：{error}', {
                'error': context.l10n.text(error.message),
              });
        showCoveFeedback(
          context,
          message,
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted && generation == _subtitleOperationGeneration) {
        _updatePlayerState(() => _subtitleOperationInProgress = false);
      }
    }
  }

  Future<void> _showAssrtSubtitleSearch(PlaybackRunToken playbackContext) async {
    final initialGeneration = _subtitleOperationGeneration;
    String token;
    try {
      token = await AssrtSubtitleService.readToken();
    } on Object {
      if (mounted && !_isLeaving) {
        showCoveFeedback(context, '无法读取射手网配置', severity: CoveFeedbackSeverity.error);
      }
      return;
    }
    if (!mounted || _isLeaving || !_playbackRuns.isCurrent(playbackContext)) return;
    if (token.isEmpty) {
      showCoveFeedback(context, '请先在设置的字幕选项中配置射手网 Token');
      return;
    }
    final item = _currentItem;
    final series = item?.seriesName?.trim() ?? '';
    final season = item?.parentIndexNumber;
    final episode = item?.indexNumber;
    final suggested = series.isNotEmpty && season != null && episode != null
        ? '$series S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}'
        : item?.name ?? _source.title;
    final service = AssrtSubtitleService();
    try {
      final file = await showCoveAdaptiveSheet<AssrtSubtitleFile>(
        context,
        interfaceStyle: _playerModalStyle(context),
        builder: (sheetContext) => _AssrtSubtitleSearchSheet(
          service: service,
          token: token,
          initialQuery: suggested,
        ),
      );
      if (file == null || !mounted || _isLeaving) return;
      if (_subtitleOperationInProgress ||
          initialGeneration != _subtitleOperationGeneration ||
          !_playbackRuns.isCurrent(playbackContext)) {
        showCoveFeedback(context, '播放状态已变化，请重新搜索字幕');
        return;
      }
      final generation = ++_subtitleOperationGeneration;
      _updatePlayerState(() => _subtitleOperationInProgress = true);
      bool ownsOperation() =>
          mounted &&
          !_isLeaving &&
          generation == _subtitleOperationGeneration &&
          _playbackRuns.isCurrent(playbackContext);
      try {
        final bytes = await service.download(file);
        if (!ownsOperation()) return;
        final original = MediaExternalSubtitle(
          uri: file.url,
          label: file.name,
          codec: file.codec,
          selectedByDefault: true,
        );
        final prepared = (await LocalSubtitleTextCache().normalize(
          [original],
          bytesLoader: (_) async => bytes,
        )).first;
        if (!ownsOperation()) return;
        if (prepared.uri.scheme != 'file') {
          throw const AssrtSubtitleException('字幕文件无法解码或保存');
        }
        await _attachExternalSubtitle(
          PlayerSubtitle(
            url: prepared.uri,
            label: prepared.label,
            codec: prepared.codec,
            selectedByDefault: true,
            cues: prepared.cues,
          ),
          select: true,
          successMessage: '射手网字幕已下载并交给播放器加载',
          operationGeneration: generation,
        );
      } finally {
        if (mounted && generation == _subtitleOperationGeneration) {
          _updatePlayerState(() => _subtitleOperationInProgress = false);
        }
      }
    } on AssrtSubtitleException catch (error) {
      if (mounted && !_isLeaving && _playbackRuns.isCurrent(playbackContext)) {
        showCoveFeedback(context, error.message, severity: CoveFeedbackSeverity.error);
      }
    } on Object {
      if (mounted && !_isLeaving && _playbackRuns.isCurrent(playbackContext)) {
        showCoveFeedback(context, '射手网字幕处理失败', severity: CoveFeedbackSeverity.error);
      }
    } finally {
      service.dispose();
    }
  }

  Future<void> _downloadAndAttachRemoteSubtitle(
    RemoteSubtitleResult result,
    PlaybackRunToken playbackContext,
  ) async {
    if (_subtitleOperationInProgress ||
        !_isServerPlayback ||
        !_playbackRuns.isCurrent(playbackContext)) {
      return;
    }
    final generation = ++_subtitleOperationGeneration;
    final existingUrls = _target.subtitleDeliveryUrls.values
        .map((subtitle) => subtitle.url.toString())
        .toSet();
    bool ownsDownload() {
      if (!mounted || _isLeaving || generation != _subtitleOperationGeneration) {
        return false;
      }
      if (!_playbackRuns.isCurrent(playbackContext)) {
        showCoveFeedback(context, context.l10n.text('播放状态已变化，请检查原媒体的字幕下载结果'));
        return false;
      }
      return true;
    }

    _updatePlayerState(() => _subtitleOperationInProgress = true);
    var downloadSubmitted = false;
    try {
      await _repository.downloadRemoteSubtitle(
        _serverForTarget(_target),
        _target.itemId,
        result.id,
      );
      downloadSubmitted = true;
      if (!ownsDownload()) return;
      const delays = <int>[
        300,
        300,
        500,
        700,
        1000,
        1000,
        1500,
        2000,
        2000,
        3000,
        3000,
        4000,
      ];
      ExternalSubtitle? downloaded;
      for (final delay in delays) {
        await Future<void>.delayed(Duration(milliseconds: delay));
        if (!ownsDownload()) return;
        final refreshed = await _repository.playbackTarget(
          _activeServer,
          _target.itemId,
          routeUrl: _playbackRouteUrl,
          preferences: _preferences,
          runtime: _runtime,
          mediaSourceId: _target.mediaSourceId,
          startPosition: _position,
        );
        if (!ownsDownload()) return;
        downloaded = refreshed.subtitleDeliveryUrls.values
            .where(
              (subtitle) => !existingUrls.contains(subtitle.url.toString()),
            )
            .firstOrNull;
        if (downloaded != null) break;
      }
      if (!ownsDownload()) return;
      if (downloaded == null) {
        throw const MediaServerException('字幕已提交下载，但服务器尚未完成媒体信息刷新');
      }
      final attached = await _attachExternalSubtitle(
        PlayerSubtitle(
          url: downloaded.url,
          label: result.name,
          codec: downloaded.codec ?? result.format,
          selectedByDefault: true,
          cues: const [],
        ),
        select: true,
        operationGeneration: generation,
      );
      if (!ownsDownload()) return;
      if (attached && mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('在线字幕已下载并应用'),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on http.RequestAbortedException {
      if (mounted && !_isLeaving && generation == _subtitleOperationGeneration) {
        final message = switch ((
          downloadSubmitted,
          _playbackRuns.isCurrent(playbackContext),
        )) {
          (true, true) => '服务器已接受字幕下载请求，后续刷新已取消，请先检查字幕列表',
          (false, true) => '字幕请求已取消，服务器可能已接收，请先检查字幕列表',
          (true, false) => '原媒体的字幕下载请求已被服务器接受，后续刷新已取消，请检查原媒体的字幕列表',
          (false, false) => '原媒体的字幕请求已取消，服务器可能已接收，请检查原媒体的字幕列表',
        };
        showCoveFeedback(
          context,
          context.l10n.text(message),
          severity: CoveFeedbackSeverity.warning,
        );
      }
    } on MediaServerException catch (error) {
      if (mounted && !_isLeaving && generation == _subtitleOperationGeneration) {
        final message = _playbackRuns.isCurrent(playbackContext)
            ? context.l10n.text(error.message)
            : context.l10n.format('播放状态已变化；原字幕请求失败：{error}', {
                'error': context.l10n.text(error.message),
              });
        showCoveFeedback(
          context,
          message,
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted && generation == _subtitleOperationGeneration) {
        _updatePlayerState(() => _subtitleOperationInProgress = false);
      }
    }
  }

  Future<void> _addExternalSubtitleFromFile() async {
    final file = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[_subtitleFileTypeGroup],
    );
    if (file == null || !mounted) return;
    final path = file.path.trim();
    if (path.isEmpty) {
      showCoveFeedback(
        context,
        context.l10n.text('无法读取所选字幕文件'),
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    final uri = _subtitleUriFromPath(path);
    if (uri == null) {
      showCoveFeedback(
        context,
        context.l10n.text('所选字幕文件地址无效'),
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    var codec = _subtitleCodecFromName(file.name);
    Uri? companionUri;
    final vobSubSecondary = codec == 'idx' && _isAndroid && !_usesMpv;
    if (codec == 'idx' && !_isAndroid && !_usesMpv) {
      showCoveFeedback(
        context,
        '当前播放器不能加载 VobSub 字幕',
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    if (vobSubSecondary) {
      final dataFile = await openFile(
        acceptedTypeGroups: const <XTypeGroup>[_vobSubDataFileTypeGroup],
      );
      if (dataFile == null || !mounted) return;
      if (_subtitleCodecFromName(dataFile.name) != 'sub' ||
          _subtitleStemFromName(dataFile.name).toLowerCase() !=
              _subtitleStemFromName(file.name).toLowerCase()) {
        showCoveFeedback(
          context,
          '请选择与 .idx 同名的 VobSub .sub 文件',
          severity: CoveFeedbackSeverity.error,
        );
        return;
      }
      final dataPath = dataFile.path.trim();
      if (dataPath.isEmpty) {
        showCoveFeedback(
          context,
          '无法读取所选 VobSub .sub 文件',
          severity: CoveFeedbackSeverity.error,
        );
        return;
      }
      companionUri = _subtitleUriFromPath(dataPath);
      if (companionUri == null) {
        showCoveFeedback(
          context,
          '无法读取所选 VobSub .sub 文件',
          severity: CoveFeedbackSeverity.error,
        );
        return;
      }
      codec = 'vobsub';
    }
    final subtitle = MediaExternalSubtitle(
      uri: uri,
      label: file.name.trim().isEmpty ? '外挂字幕' : file.name.trim(),
      codec: codec,
      companionUri: companionUri,
      selectedByDefault: !vobSubSecondary,
    );
    var prepared = subtitle;
    if (!vobSubSecondary) {
      try {
        final length = await file.length();
        if (length > 0 &&
            length <= SubtitlePlaybackPolicy.maximumSubtitleBytes) {
          prepared = await LocalSubtitleTextCache().prepareForTimeline(
            subtitle,
            bytesLoader: (_) => file.readAsBytes(),
          );
        }
      } on Object {
        // The player can still open the original URI when timeline parsing is
        // unavailable.
      }
    }
    final playerSubtitle = PlayerSubtitle(
      url: prepared.uri,
      label: prepared.label,
      codec: prepared.codec,
      companionUrl: prepared.companionUri,
      selectedByDefault: !vobSubSecondary,
      cues: prepared.cues,
    );
    if (vobSubSecondary) {
      final attached = await _attachExternalSubtitle(
        playerSubtitle,
        select: false,
        successMessage: 'VobSub 已添加，可在副字幕中选择',
      );
      if (!attached || !mounted) return;
      final index = _source.externalSubtitles.indexWhere(
        (entry) => entry.url == playerSubtitle.url,
      );
      if (index >= 0) {
        await _selectNonMpvSecondarySubtitle(
          _Track(
            id: 'external-$index',
            label: playerSubtitle.label,
            selected: false,
            secondaryOnly: true,
          ),
          remember: false,
        );
      }
      return;
    }
    await _attachExternalSubtitle(
      playerSubtitle,
      select: true,
      successMessage: '已添加外挂字幕',
    );
  }

  Future<void> _rescanExternalSubtitles() async {
    final session = widget.localSession;
    final item = _currentItem;
    if (session == null || item == null || _subtitleOperationInProgress) {
      return;
    }
    final generation = ++_subtitleOperationGeneration;
    final playbackRun = _playbackRuns.run;
    MediaPlayback? playback;
    var retainPlayback = false;
    _updatePlayerState(() => _subtitleOperationInProgress = true);
    try {
      playback = await session.source.resolvePlayback(
        MediaResourceRef(
          sourceId: session.source.descriptor.id,
          resourceId: item.id,
        ),
      );
      if (!_ownsSubtitleOperation(generation, playbackRun)) return;
      final known = _source.externalSubtitles
          .map((subtitle) => subtitle.url.toString())
          .toSet();
      var added = 0;
      for (final subtitle in playback.externalSubtitles) {
        if (!known.add(subtitle.uri.toString())) continue;
        final attached = await _attachExternalSubtitle(
          PlayerSubtitle(
            url: subtitle.uri,
            label: subtitle.label,
            codec: subtitle.codec,
            companionUrl: subtitle.companionUri,
            selectedByDefault: subtitle.selectedByDefault,
            cues: subtitle.cues,
          ),
          select: false,
          operationGeneration: generation,
        );
        if (!attached) break;
        added++;
        if (!_ownsSubtitleOperation(generation, playbackRun)) return;
      }
      if (!mounted || !_ownsSubtitleOperation(generation, playbackRun)) return;
      if (added > 0) {
        _ownedPlaybackPlans.add(playback);
        retainPlayback = true;
      }
      showCoveFeedback(
        context,
        added == 0 ? '未发现新的外挂字幕' : '已发现 $added 个外挂字幕',
        severity: added == 0
            ? CoveFeedbackSeverity.info
            : CoveFeedbackSeverity.success,
      );
    } on Object {
      if (mounted && _ownsSubtitleOperation(generation, playbackRun)) {
        showCoveFeedback(
          context,
          context.l10n.text('重新扫描外挂字幕失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (playback != null && !retainPlayback) {
        await _releasePlayback(playback);
      }
      if (mounted && generation == _subtitleOperationGeneration) {
        _updatePlayerState(() => _subtitleOperationInProgress = false);
      }
    }
  }

  Future<bool> _attachExternalSubtitle(
    PlayerSubtitle subtitle, {
    required bool select,
    String? successMessage,
    int? operationGeneration,
  }) async {
    if (_isLeaving) return false;
    final existing = _source.externalSubtitles.any(
      (value) => value.url.toString() == subtitle.url.toString(),
    );
    if (existing) {
      if (select && mounted) {
        showCoveFeedback(context, context.l10n.text('该字幕已经添加'));
      }
      return false;
    }
    final generation = operationGeneration ?? ++_subtitleOperationGeneration;
    final playbackRun = _playbackRuns.run;
    if (successMessage != null && mounted) {
      _updatePlayerState(() => _subtitleOperationInProgress = true);
    }
    try {
      final independentVobSub =
          _isAndroid && !_usesMpv && subtitle.isVobSubSidecar;
      if (!independentVobSub) {
        if (_usesNativeVideo) {
          await _control('addSubtitle', {
            'subtitle': subtitle,
            'select': select,
            if (_usesMdk) 'id': 'external-${_source.externalSubtitles.length}',
          });
        } else {
          await _control('addSubtitle', {
            'url': subtitle.url.toString(),
            'label': subtitle.label,
            'codec': subtitle.codec,
            'selectedByDefault': select,
          });
        }
      }
      if (!mounted || !_ownsSubtitleOperation(generation, playbackRun)) {
        return false;
      }
      _updatePlayerState(() {
        _source = _source.copyWith(
          externalSubtitles: [..._source.externalSubtitles, subtitle],
        );
        if (select) _subtitleSelectionDisabled = false;
      });
      if (successMessage != null) {
        showCoveFeedback(
          context,
          context.l10n.text(successMessage),
          severity: CoveFeedbackSeverity.success,
        );
      }
      return true;
    } on Object {
      if (successMessage != null && mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('无法添加外挂字幕'),
          severity: CoveFeedbackSeverity.error,
        );
      }
      return false;
    } finally {
      if (successMessage != null &&
          mounted &&
          generation == _subtitleOperationGeneration) {
        _updatePlayerState(() => _subtitleOperationInProgress = false);
      }
    }
  }

  bool _ownsSubtitleOperation(int generation, int playbackRun) =>
      mounted &&
      !_isLeaving &&
      generation == _subtitleOperationGeneration &&
      playbackRun == _playbackRuns.run;

  Uri? _subtitleUriFromPath(String path) {
    final isWindowsPath = RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(path);
    if (isWindowsPath) return Uri.file(path);
    final parsed = Uri.tryParse(path);
    if (parsed?.hasScheme == true) return parsed;
    return Uri.file(path);
  }

  String? _subtitleCodecFromName(String name) {
    final extension = name.contains('.')
        ? name.substring(name.lastIndexOf('.') + 1).toLowerCase()
        : '';
    return extension.isEmpty ? null : extension;
  }

  String _subtitleStemFromName(String name) {
    final separator = name.lastIndexOf('.');
    return separator <= 0 ? name : name.substring(0, separator);
  }
}

class _AssrtSubtitleSearchSheet extends StatefulWidget {
  const _AssrtSubtitleSearchSheet({
    required this.service,
    required this.token,
    required this.initialQuery,
  });

  final AssrtSubtitleService service;
  final String token;
  final String initialQuery;

  @override
  State<_AssrtSubtitleSearchSheet> createState() =>
      _AssrtSubtitleSearchSheetState();
}

class _AssrtSubtitleSearchSheetState extends State<_AssrtSubtitleSearchSheet> {
  late final TextEditingController _queryController;
  bool _loading = false;
  String? _error;
  List<AssrtSubtitleResult> _results = const [];
  AssrtSubtitleResult? _selectedResult;
  List<AssrtSubtitleFile> _files = const [];

  @override
  void initState() {
    super.initState();
    _queryController = TextEditingController(text: widget.initialQuery);
    if (widget.initialQuery.trim().isNotEmpty) {
      unawaited(_search());
    }
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _queryController.text.trim();
    if (query.isEmpty || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
      _selectedResult = null;
      _results = const [];
      _files = const [];
    });
    try {
      final results = await widget.service.search(widget.token, query);
      if (!mounted) return;
      setState(() {
        _results = results;
        if (results.isEmpty) _error = '射手网没有找到匹配的字幕';
      });
    } on AssrtSubtitleException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object {
      if (mounted) setState(() => _error = '射手网搜索失败，请重试');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openResult(AssrtSubtitleResult result) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      _selectedResult = result;
      _files = const [];
    });
    try {
      final files = await widget.service.files(widget.token, result.id);
      if (!mounted) return;
      if (files.length == 1) {
        Navigator.of(context).pop(files.single);
        return;
      }
      setState(() {
        _files = files;
        if (files.isEmpty) _error = '该字幕包内没有可用文件';
      });
    } on AssrtSubtitleException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object {
      if (mounted) setState(() => _error = '无法读取字幕文件列表');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedResult;
    return _PlayerOverlayPanel(
      title: selected == null ? '射手网字幕' : selected.name,
      subtitle: selected == null ? '可编辑关键词重新搜索并直接选择字幕文件' : '选择要下载的字幕文件',
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Row(
            children: [
              if (selected != null)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: IconButton(
                    tooltip: '返回搜索结果',
                    onPressed: () => setState(() {
                      _selectedResult = null;
                      _files = const [];
                      _error = null;
                    }),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                ),
              Expanded(
                child: CoveTextField(
                  controller: _queryController,
                  label: '关键词',
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => unawaited(_search()),
                ),
              ),
              const SizedBox(width: 8),
              CoveButton(
                onPressed: _loading ? null : () => unawaited(_search()),
                child: const Text('搜索'),
              ),
            ],
          ),
        ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
            child: Text(_error!, style: const TextStyle(color: Colors.white70)),
          )
        else if (selected == null)
          for (final result in _results)
            _PlayerOverlayPanelAction(
              icon: Icons.subtitles_outlined,
              label: result.name,
              detail: result.detail,
              onTap: () => unawaited(_openResult(result)),
            )
        else
          for (final file in _files)
            _PlayerOverlayPanelAction(
              icon: Icons.description_outlined,
              label: file.name,
              onTap: () => Navigator.of(context).pop(file),
            ),
      ],
    );
  }
}
