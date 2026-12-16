part of 'media_detail_page.dart';

extension _MediaDetailMediaActions on _MediaDetailPageState {
  Future<void> _showEpisodeJump(
    List<MediaItem> queue, {
    MediaItem? current,
  }) async {
    if (queue.length < 2) return;
    final currentIndex = current == null
        ? -1
        : queue.indexWhere((item) => item.id == current.id);
    final controller = TextEditingController(
      text: '${currentIndex < 0 ? 1 : currentIndex + 1}',
    );
    String? validationError;
    final target = await showCoveDialog<int>(
      context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => CoveDialog(
          title: Text(context.l10n.text('跳转到')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                currentIndex < 0
                    ? context.l10n.isEnglish
                          ? '${queue.length} episodes'
                          : '共 ${queue.length} 集'
                    : context.l10n.isEnglish
                    ? 'Current ${currentIndex + 1} / ${queue.length}'
                    : '当前第 ${currentIndex + 1} 集 / 共 ${queue.length} 集',
              ),
              const SizedBox(height: 14),
              CoveTextField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                label: context.l10n.text('集数'),
                errorText: validationError,
                onSubmitted: (_) {
                  final value = int.tryParse(controller.text);
                  if (value == null || value < 1 || value > queue.length) {
                    setDialogState(
                      () => validationError = context.l10n.isEnglish
                          ? 'Enter 1-${queue.length}'
                          : '请输入 1-${queue.length}',
                    );
                    return;
                  }
                  Navigator.of(context).pop(value - 1);
                },
              ),
            ],
          ),
          actions: [
            CoveDialogAction(
              label: context.l10n.text('取消'),
              onPressed: () => Navigator.of(context).pop(),
            ),
            CoveDialogAction(
              label: context.l10n.text('跳转'),
              tone: CoveButtonTone.filled,
              onPressed: () {
                final value = int.tryParse(controller.text);
                if (value == null || value < 1 || value > queue.length) {
                  setDialogState(
                    () => validationError = context.l10n.isEnglish
                        ? 'Enter 1-${queue.length}'
                        : '请输入 1-${queue.length}',
                  );
                  return;
                }
                Navigator.of(context).pop(value - 1);
              },
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (target == null || !mounted || target == currentIndex) return;
    _selectEpisodeInPlace(queue[target], playbackQueue: queue);
  }

  Future<void> _toggleFavorite() async {
    if (_isUpdatingFavorite) return;
    final nextValue = !_isFavorite;
    _updateState(() => _isUpdatingFavorite = true);
    try {
      await _repository.setFavorite(_server, _activeItem.id, nextValue);
      if (mounted) _updateState(() => _isFavorite = nextValue);
    } on MediaServerException catch (error) {
      if (mounted) _showError(error.message);
    } finally {
      if (mounted) _updateState(() => _isUpdatingFavorite = false);
    }
  }

  Future<void> _setPlayed(bool played) async {
    if (_isUpdatingPlayed) return;
    final previous = _playedOverride;
    _updateState(() {
      _isUpdatingPlayed = true;
      _playedOverride = played;
    });
    try {
      await _repository.setPlayed(_server, _activeItem.id, played);
    } on MediaServerException catch (error) {
      if (mounted) {
        _updateState(() => _playedOverride = previous);
        _showError(error.message);
      }
    } finally {
      if (mounted) _updateState(() => _isUpdatingPlayed = false);
    }
  }

  Future<bool> _setCupertinoItemFavorite(MediaItem item, bool favorite) async {
    try {
      await _repository.setFavorite(_server, item.id, favorite);
      return true;
    } on MediaServerException catch (error) {
      if (mounted) _showError(error.message);
      return false;
    }
  }

  Future<bool> _setCupertinoItemPlayed(MediaItem item, bool played) async {
    try {
      await _repository.setPlayed(_server, item.id, played);
      return true;
    } on MediaServerException catch (error) {
      if (mounted) _showError(error.message);
      return false;
    }
  }

  Future<({int succeeded, int failed, Set<String> failedIds})>
  _batchSetCupertinoPlayed(
    List<MediaItem> episodes,
    bool played, {
    required void Function(int completed, int total) onProgress,
  }) async {
    final total = episodes.length;
    if (total == 0) {
      return (succeeded: 0, failed: 0, failedIds: <String>{});
    }
    var nextIndex = 0;
    var completed = 0;
    var succeeded = 0;
    final failedIds = <String>{};
    final workerCount = total < 4 ? total : 4;

    Future<void> worker() async {
      while (true) {
        final index = nextIndex++;
        if (index >= total) return;
        final episode = episodes[index];
        try {
          await _repository.setPlayed(_server, episode.id, played);
          succeeded++;
        } on Object {
          failedIds.add(episode.id);
        }
        completed++;
        if (mounted) onProgress(completed, total);
      }
    }

    await Future.wait([for (var i = 0; i < workerCount; i++) worker()]);
    return (
      succeeded: succeeded,
      failed: failedIds.length,
      failedIds: failedIds,
    );
  }

  Future<void> _selectPlayerEngine(PlayerEnginePreference engine) async {
    await widget.preferences.setPlayerEngine(engine);
    if (!mounted) return;
    _updateState(() {});
    final label = switch (engine) {
      PlayerEnginePreference.automatic => context.l10n.text('自动'),
      PlayerEnginePreference.mpv => 'MPV',
      PlayerEnginePreference.mdk => 'MDK',
      PlayerEnginePreference.exoPlayer => 'EXO',
    };
    showCoveFeedback(
      context,
      context.l10n.format('已切换播放引擎：{engine}', {'engine': label}),
      severity: CoveFeedbackSeverity.success,
    );
  }

  Future<void> _switchServerRoute() async {
    final controller = widget.sessionController;
    if (controller == null) return;
    final Server? updated;
    if (isWindowsDesktop) {
      updated = await showCoveDialog<Server>(
        context,
        builder: (_) => ServerRoutesPage(
          server: _server,
          sessionController: controller,
          dialog: true,
        ),
      );
    } else if (CoveDesignSystemScope.of(context) ==
        CoveInterfaceStyle.cupertino) {
      updated = await showCoveAdaptiveSheet<Server>(
        context,
        builder: (_) => ServerRoutesPage(
          server: _server,
          sessionController: controller,
          sheet: true,
        ),
      );
    } else {
      updated = await Navigator.of(context).push<Server>(
        CoveRoute<Server>(
          preference: widget.preferences.motionPreference,
          pageTransition: widget.preferences.pageTransition,
          builder: (_) =>
              ServerRoutesPage(server: _server, sessionController: controller),
        ),
      );
    }
    if (!mounted || updated == null || updated.url == _server.url) return;
    final switched = updated;
    _updateState(() => _server = switched);
    _reload();
    showCoveFeedback(
      context,
      context.l10n.format('已切换线路：{route}', {'route': switched.routeName}),
      severity: CoveFeedbackSeverity.success,
    );
  }

  Future<void> _hideFromResume(MediaDetail detail) async {
    if (_isUpdatingResume) return;
    final item = detail.playableItem;
    if (item == null) return;
    _updateState(() {
      _isUpdatingResume = true;
      _resumeHidden = true;
    });
    try {
      await _repository.hideFromResume(_server, item.id);
      if (mounted) {
        showCoveFeedback(context, context.l10n.text('已从继续观看中移除'));
      }
    } on MediaServerException catch (error) {
      if (mounted) {
        _updateState(() => _resumeHidden = false);
        _showError(error.message);
      }
    } finally {
      if (mounted) _updateState(() => _isUpdatingResume = false);
    }
  }
}

String? _episodeSubtitle(
  BuildContext context,
  MediaItem item,
  List<MediaItem> queue,
) {
  final text = context.l10n;
  if (item.isAudio) {
    final index = queue.indexWhere((entry) => entry.id == item.id);
    return text.format('第 {index} 首 / 共 {total} 首', {
      'index': index + 1,
      'total': queue.length,
    });
  }
  if (queue.length < 2) return item.seriesName;
  final index = queue.indexWhere((entry) => entry.id == item.id);
  return text.format('第 {index} 集 / 共 {total} 集', {
    'index': index + 1,
    'total': queue.length,
  });
}
