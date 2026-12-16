part of 'player_page.dart';

extension _PlayerPageSubtitleSearch on _PlayerPageState {
  Future<void> _showSubtitleDialogueSearch() async {
    if (!mounted || _isLeaving) return;
    if (_duration <= Duration.zero ||
        _switchingItem ||
        _switchingEngine ||
        _refreshingStream) {
      showCoveFeedback(context, context.l10n.text('播放器正在准备，请稍后重试'));
      return;
    }

    final track = _subtitleTracks
        .where((track) => track.selected && !track.secondaryOnly)
        .firstOrNull;
    final binding = _automaticSubtitleBindings.values
        .where(
          (binding) =>
              !binding.secondary &&
              binding.playbackRun == _playbackRuns.run &&
              (binding.converted.label == track?.label ||
                  (binding.nativeId != null && binding.nativeId == track?.id)),
        )
        .firstOrNull;
    final burned =
        _isServerPlayback &&
        _target.burnedSubtitleStreamIndex(
              _preferredSubtitleStreamIndex,
              _subtitleMode,
              subtitlesDisabled: _subtitleSelectionDisabled,
            ) !=
            null;
    final subtitle =
        binding?.converted ??
        (track == null ? null : _automaticSubtitleSourceForTrack(track));
    final codec = subtitle == null ? null : _automaticSubtitleCodec(subtitle);
    if (burned || track == null || subtitle == null || codec == null) {
      showCoveFeedback(context, context.l10n.text('当前字幕无法搜索对白'));
      return;
    }

    final playback = _playbackRuns.snapshot();
    final delay = Duration(milliseconds: _subtitleDelayMilliseconds);
    final fromServer =
        _isServerPlayback &&
        _target.subtitleDeliveryUrls.values.any(
          (entry) => entry.url == subtitle.url,
        );
    final headers = fromServer ? _target.headers : _source.requestHeaders;
    final mediaUri = fromServer
        ? Uri.parse(_serverForTarget(_target).url)
        : _source.url;
    final reader = AiSubtitleSource();
    final abort = Completer<void>();
    Future<List<MediaSubtitleCue>>? cues;
    Duration? position;
    try {
      position = await showCoveAdaptiveSheet<Duration>(
        context,
        interfaceStyle: _playerModalStyle(context),
        builder: (sheetContext) => _SubtitleDialogueSearchSheet(
          trackLabel: track.label,
          cues: cues ??= reader.loadCompleteCues(
            PlayerSubtitle(
              url: subtitle.url,
              label: subtitle.label,
              codec: codec,
            ),
            headers: headers,
            mediaUri: mediaUri,
            abortTrigger: abort.future,
          ),
          delay: delay,
        ),
      );
    } finally {
      abort.complete();
      reader.dispose();
    }
    if (position == null || !mounted || _isLeaving) return;
    if (!_playbackRuns.isCurrent(playback) ||
        _switchingItem ||
        _switchingEngine ||
        _refreshingStream ||
        _subtitleDelayMilliseconds != delay.inMilliseconds ||
        !_subtitleTracks.any(
          (current) =>
              current.selected && _sameAutomaticSubtitleTrack(current, track),
        )) {
      showCoveFeedback(context, context.l10n.text('播放状态已变化，请重新搜索字幕'));
      return;
    }
    await _commitSeek(
      position.inMilliseconds.clamp(0, _duration.inMilliseconds).toDouble(),
    );
    if (mounted && !_isLeaving) _revealControls();
  }
}

class _SubtitleDialogueSearchSheet extends StatefulWidget {
  const _SubtitleDialogueSearchSheet({
    required this.trackLabel,
    required this.cues,
    required this.delay,
  });

  final String trackLabel;
  final Future<List<MediaSubtitleCue>> cues;
  final Duration delay;

  @override
  State<_SubtitleDialogueSearchSheet> createState() =>
      _SubtitleDialogueSearchSheetState();
}

class _SubtitleDialogueSearchSheetState
    extends State<_SubtitleDialogueSearchSheet> {
  static const _pageSize = 50;
  final _controller = TextEditingController();
  String _query = '';
  int _visibleCount = _pageSize;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    return FutureBuilder<List<MediaSubtitleCue>>(
      future: widget.cues,
      builder: (context, snapshot) {
        final matches = _query.isEmpty
            ? const <MediaSubtitleCue>[]
            : (snapshot.data ?? const <MediaSubtitleCue>[])
                  .where((cue) => cue.text.toLowerCase().contains(_query))
                  .take(_visibleCount + 1)
                  .toList();
        final searchResults = matches.take(_visibleCount).map((cue) {
          final delayed = cue.start + widget.delay;
          final position = delayed.isNegative ? Duration.zero : delayed;
          return _PlayerOverlayPanelAction(
            icon: Icons.play_arrow_rounded,
            label: cue.text,
            detail: _formatTimelineDuration(position),
            onTap: () => _popPlayerPanel(context, position),
          );
        });
        return _PlayerOverlayPanel(
          title: text.text('搜索字幕对白'),
          subtitle: widget.trackLabel,
          children: [
            if (snapshot.connectionState == ConnectionState.waiting)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else if (snapshot.hasError || snapshot.data?.isEmpty != false)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(text.text('无法读取当前字幕的对白')),
              )
            else ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: CoveTextField(
                  controller: _controller,
                  label: text.text('输入对白关键词'),
                  textInputAction: TextInputAction.search,
                  onChanged: (value) => setState(() {
                    _query = value.trim().toLowerCase();
                    _visibleCount = _pageSize;
                  }),
                ),
              ),
              if (_query.isNotEmpty && matches.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(text.text('没有匹配的对白')),
                ),
              ...searchResults,
              if (matches.length > _visibleCount)
                _PlayerOverlayPanelAction(
                  label: text.text('显示更多对白'),
                  onTap: () => setState(() => _visibleCount += _pageSize),
                ),
            ],
          ],
        );
      },
    );
  }
}
