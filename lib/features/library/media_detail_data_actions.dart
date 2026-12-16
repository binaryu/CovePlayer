part of 'media_detail_page.dart';

extension _MediaDetailDataActions on _MediaDetailPageState {
  Future<MediaDetail> _loadDetail({required int generation}) async {
    try {
      final cached = await _snapshotStore.read(
        _server,
        'detail/${_activeItem.id}',
      );
      if (cached != null && mounted && generation == _detailGeneration) {
        final detail = MediaDetail.fromSnapshotJson(cached);
        _applyDetailData(
          detail,
          generation: generation,
          refreshHierarchy: false,
        );
        unawaited(_refreshDetail(detail, generation: generation));
        return detail;
      }
    } on Object {
      // An unreadable snapshot is a cache miss; the server remains authoritative.
    }
    return _fetchDetail(generation: generation);
  }

  Future<void> _refreshDetail(
    MediaDetail cached, {
    required int generation,
  }) async {
    try {
      final fresh = await _fetchDetail(generation: generation);
      if (!mounted || generation != _detailGeneration) return;
      _updateState(() => _detail = Future<MediaDetail>.value(fresh));
    } on Object {
      if (!mounted || generation != _detailGeneration) return;
      _updateState(() {
        _baseDetail ??= cached;
      });
    }
  }

  Future<MediaDetail> _fetchDetail({required int generation}) async {
    final detail = await _repository.detail(
      _server,
      _activeItem.id,
      versionPreference: widget.preferences.playbackVersionPreference,
    );
    await _applyResolvedServer(detail, generation: generation);
    if (!mounted || generation != _detailGeneration) return detail;
    _applyDetailData(detail, generation: generation);
    if (!_requiresDetailHierarchy(detail)) {
      unawaited(_writeDetailSnapshot(detail));
    }
    return detail;
  }

  void _applyDetailData(
    MediaDetail detail, {
    required int generation,
    bool refreshHierarchy = true,
  }) {
    if (!mounted || generation != _detailGeneration) return;
    final ancestorServer = _server;
    final rawSeriesId = detail.type == 'Episode'
        ? detail.seriesId?.trim()
        : null;
    final seriesId = rawSeriesId?.isEmpty == true ? null : rawSeriesId;
    final relatedItemId = seriesId ?? detail.id;
    final previousHierarchy = _hierarchyDetail;
    _updateState(() {
      _baseDetail = detail;
      if (_requiresDetailHierarchy(detail)) {
        _hierarchyDetail = previousHierarchy?.id == detail.id
            ? detail.withHierarchy(
                children: previousHierarchy!.children,
                seasons: previousHierarchy.seasons,
              )
            : detail.children.isNotEmpty || detail.seasons.isNotEmpty
            ? detail
            : null;
        if (refreshHierarchy) {
          _hierarchy = _loadHierarchy(
            ancestorServer,
            detail,
            generation: generation,
          );
        }
      }
      _ancestors ??= _repository
          .ancestors(ancestorServer, _activeItem.id)
          .catchError((_) => const <MediaItem>[]);
      if (_localExtras == null &&
          (detail.type == 'Movie' ||
              detail.type == 'Series' ||
              seriesId != null)) {
        _localExtras = _repository.localExtras(ancestorServer, relatedItemId);
      }
      if ((detail.type == 'Movie' ||
              detail.type == 'Series' ||
              seriesId != null) &&
          _similarItems == null) {
        _similarItems = MediaSwrController<List<MediaItem>>(
          ancestorServer,
          'detail/$relatedItemId/similar',
          () => _repository.similarItems(ancestorServer, relatedItemId),
          (items) => {
            'items': items.map((item) => item.toSnapshotJson()).toList(),
          },
          (payload) => (payload['items'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(MediaItem.fromSnapshotJson)
              .toList(),
        )..load();
      }
    });
    if (seriesId != null &&
        _seriesContextDetail?.id != seriesId &&
        _seriesContextRequest == null) {
      final request = _repository
          .detail(
            ancestorServer,
            seriesId,
            versionPreference: widget.preferences.playbackVersionPreference,
          )
          .then(
            (series) => _repository.detailHierarchy(ancestorServer, series),
          );
      _seriesContextRequest = request;
      unawaited(
        _applySeriesContext(
          request,
          seriesId: seriesId,
          generation: generation,
        ),
      );
    }
    if (detail.isSeries) {
      final requestKey =
          '${ancestorServer.id}\u0000${ancestorServer.url}\u0000${detail.id}';
      if (_seriesContinueEpisodesKey != requestKey) {
        final continueEpisodes = _loadContinueWatchingEpisodes(
          ancestorServer,
          detail,
        );
        _updateState(() {
          _seriesContinueEpisodesKey = requestKey;
          _seriesContinueEpisodes = continueEpisodes;
        });
      }
    } else {
      if (_seriesContinueEpisodes != null ||
          _seriesContinueEpisodesKey != null) {
        _updateState(() {
          _seriesContinueEpisodes = null;
          _seriesContinueEpisodesKey = null;
        });
      }
    }
    _startOtherSourceSearch(detail);
    unawaited(_loadEpisodeQueue(detail, generation: generation));
  }

  Future<List<MediaItem>> _loadContinueWatchingEpisodes(
    Server server,
    MediaDetail series,
  ) async {
    final episodes = series.children.isNotEmpty
        ? series.playableChildren
        : await _repository.playableEpisodesFor(server, series);
    if (episodes.isEmpty) return const [];

    final lastWatched = MediaDetail.lastWatchedEpisodeFor(episodes);
    var seasonId = lastWatched?.seasonId;
    var seasonNumber = lastWatched?.parentIndexNumber;

    if (seasonId == null && seasonNumber == null) {
      final normalSeasons =
          series.seasons
              .where((season) => (season.indexNumber ?? 0) > 0)
              .toList()
            ..sort(
              (left, right) =>
                  (left.indexNumber ?? 0).compareTo(right.indexNumber ?? 0),
            );
      final firstNormalSeason = normalSeasons.firstOrNull;
      seasonId = firstNormalSeason?.id;
      seasonNumber = firstNormalSeason?.indexNumber;
    }

    if (seasonId == null && seasonNumber == null) {
      final normalSeasonNumbers =
          episodes
              .map((episode) => episode.parentIndexNumber)
              .whereType<int>()
              .where((number) => number > 0)
              .toSet()
              .toList()
            ..sort();
      seasonNumber = normalSeasonNumbers.firstOrNull;
    }

    seasonId ??= episodes.first.seasonId;
    seasonNumber ??= episodes.first.parentIndexNumber;
    if (seasonId != null) {
      final seasonEpisodes = episodes
          .where((episode) => episode.seasonId == seasonId)
          .toList(growable: false);
      if (seasonEpisodes.isNotEmpty) return seasonEpisodes;
    }
    if (seasonNumber != null) {
      return episodes
          .where((episode) => episode.parentIndexNumber == seasonNumber)
          .toList(growable: false);
    }
    return List.unmodifiable(episodes);
  }

  void _retryContinueWatching() {
    final detail = _baseDetail;
    if (detail == null || !detail.isSeries) return;
    _updateState(() {
      _seriesContinueEpisodes = _loadContinueWatchingEpisodes(_server, detail);
    });
  }

  Future<void> _applySeriesContext(
    Future<MediaDetail> request, {
    required String seriesId,
    required int generation,
  }) async {
    try {
      final series = await request;
      if (!mounted ||
          generation != _detailGeneration ||
          series.id != seriesId ||
          !identical(_seriesContextRequest, request)) {
        return;
      }
      _updateState(() => _seriesContextDetail = series);
    } on Object {
      if (mounted &&
          generation == _detailGeneration &&
          identical(_seriesContextRequest, request)) {
        _seriesContextRequest = null;
      }
    }
  }

  Future<MediaDetail> _loadHierarchy(
    Server server,
    MediaDetail detail, {
    required int generation,
  }) async {
    final resolved = await _repository.detailHierarchy(server, detail);
    if (mounted && generation == _detailGeneration) {
      _updateState(() => _hierarchyDetail = resolved);
      unawaited(_writeDetailSnapshot(resolved));
    }
    return resolved;
  }

  Future<void> _writeDetailSnapshot(MediaDetail detail) async {
    try {
      await _snapshotStore.write(
        _server,
        'detail/${detail.id}',
        detail.toSnapshotJson(),
      );
    } on Object {
      // Persistent cache availability must not affect a loaded detail page.
    }
  }

  Future<void> _loadEpisodeQueue(
    MediaDetail detail, {
    required int generation,
  }) async {
    if (detail.type != 'Episode' || widget.playbackQueue.length >= 2) return;
    // Resume rows only carry lightweight item DTOs. The detail response is the
    // authoritative episode context and seeds the same-season queue in the
    // background, without delaying the detail Hero.
    try {
      final queue = await _repository.episodeQueue(_server, detail);
      if (mounted &&
          generation == _detailGeneration &&
          queue.any((item) => item.id == detail.id)) {
        _updateState(() => _episodeQueue = queue);
      }
    } on MediaServerException {
      // Queue enrichment must not turn a valid episode detail into an error.
    }
  }

  void _reloadLocalExtras() {
    if (!mounted || _baseDetail == null) return;
    final detail = _baseDetail!;
    final seriesId = detail.type == 'Episode' ? detail.seriesId?.trim() : null;
    final itemId = seriesId?.isNotEmpty == true ? seriesId! : detail.id;
    _updateState(() {
      _localExtras = _repository.localExtras(_server, itemId);
    });
  }

  Future<void> _applyResolvedServer(
    MediaDetail detail, {
    required int generation,
  }) async {
    final resolvedUrl = detail.imageBaseUrl;
    if (resolvedUrl == null || resolvedUrl == _server.url) return;
    final controller = widget.sessionController;
    final resolved = controller == null
        ? _server.copyWith(url: resolvedUrl)
        : await controller.resolveEmyaBasePath(_server, resolvedUrl);
    if (mounted && generation == _detailGeneration) {
      _updateState(() => _server = resolved);
    }
  }

  void _reload() {
    final generation = ++_detailGeneration;
    final currentQueue = _episodeQueue;
    _similarItems?.dispose();
    _otherSourceSearchKey = null;
    _otherSourceSearchResult = null;
    _otherSourceSearchError = null;
    unawaited(_otherSourceSearchSubscription?.cancel());
    _otherSourceSearchSubscription = null;
    _updateState(() {
      _episodeQueue = currentQueue;
      _baseDetail = null;
      _hierarchy = null;
      _hierarchyDetail = null;
      _seriesContextRequest = null;
      _seriesContextDetail = null;
      _seriesContinueEpisodes = null;
      _seriesContinueEpisodesKey = null;
      _detail = _loadDetail(generation: generation);
      _similarItems = null;
      _ancestors = null;
      _localExtras = null;
    });
  }

  void _retryHierarchy() {
    final detail = _baseDetail;
    if (detail == null || !_requiresDetailHierarchy(detail)) return;
    final generation = _detailGeneration;
    final server = _server;
    _updateState(() {
      _hierarchyDetail = null;
      _hierarchy = _loadHierarchy(server, detail, generation: generation);
    });
  }

  String get _offlineDownloadId =>
      OfflineDownloads.idFor(_server.id, _activeItem.id);

  Future<void> _loadOfflineDownload() async {
    final downloadId = _offlineDownloadId;
    try {
      final download = await OfflineDownloads.status(downloadId);
      if (mounted && downloadId == _offlineDownloadId) {
        _updateState(() => _offlineDownload = download);
      }
    } on MissingPluginException {
      // 离线下载仅由 Android 原生实现；其他平台保持不可用状态。
    } on PlatformException {
      // 离线下载仅由 Android 原生实现；其他平台保持不可用状态。
    }
  }

  Future<void> _toggleOfflineDownload(MediaDetail detail) async {
    if (_isUpdatingOfflineDownload) return;
    _updateState(() => _isUpdatingOfflineDownload = true);
    try {
      final item = detail.playableItem;
      if (item == null) {
        _showError('此剧集没有可下载的单集');
        return;
      }
      final downloadId = OfflineDownloads.idFor(_server.id, item.id);
      final current = await OfflineDownloads.status(downloadId);
      if (current.isDownloaded || current.isActive) {
        await OfflineDownloads.remove(downloadId);
        await OfflineDownloadManifestStore.shared.remove(downloadId);
        if (mounted) _showError('已取消离线下载');
        return;
      }
      if (current.state == OfflineDownloadState.paused) {
        await OfflineDownloads.resume(downloadId);
        if (mounted) _showError('已恢复离线下载');
        return;
      }
      if (current.state == OfflineDownloadState.failed) {
        await OfflineDownloads.retry(downloadId);
        if (mounted) _showError('正在重试离线下载');
        return;
      }
      final target = await _repository.downloadTarget(
        _server,
        item.id,
        itemCanDownload: item.canDownload,
      );
      await OfflineDownloadManifestStore.shared.put(
        OfflineDownloadManifestEntry(
          downloadId: downloadId,
          serverId: _server.id,
          userId: _server.userId,
          item: item,
        ),
      );
      try {
        await OfflineDownloads.enqueue(
          id: downloadId,
          source: target.source,
          // DownloadManager uses the official original-file endpoint. Keep
          // authentication in headers instead of adding a token to the URL.
          headers: target.headers,
          title: item.title,
          expectedBytes: target.contentLength,
        );
      } on Object {
        await OfflineDownloadManifestStore.shared.remove(downloadId);
        rethrow;
      }
      if (mounted) _showError('已开始下载');
    } on MediaServerException catch (error) {
      if (mounted) _showError(error.message);
    } on MissingPluginException {
      if (mounted) _showError('离线下载暂不可用');
    } on OfflineDownloadStorageException {
      if (mounted) _showError('设备剩余空间不足，请清理空间后重试下载');
    } on PlatformException {
      if (mounted) _showError('离线下载暂不可用');
    } finally {
      await _loadOfflineDownload();
      if (mounted) _updateState(() => _isUpdatingOfflineDownload = false);
    }
  }

  Future<void> _prepareOfflineDownloadPlan(List<MediaItem> episodes) async {
    if (_isPreparingOfflineDownloadPlan) return;
    final candidates = episodes
        .where((episode) => episode.isPlayable)
        .map(
          (episode) => OfflineDownloadPlanCandidate(
            id: OfflineDownloads.idFor(_server.id, episode.id),
            mediaItemId: episode.id,
            title: episode.title,
            canDownload: episode.canDownload,
          ),
        )
        .toList(growable: false);
    if (candidates.isEmpty) {
      _showError('此季没有可下载的单集');
      return;
    }

    _updateState(() => _isPreparingOfflineDownloadPlan = true);
    try {
      // Synchronize explicitly before the native storage snapshot. The app
      // normally keeps this in sync, but an explicit batch should always use
      // the policy visible in its confirmation dialog.
      await OfflineDownloads.configure(
        networkPolicy: widget.preferences.offlineDownloadNetworkPolicy,
        storageReserve: widget.preferences.offlineDownloadStorageReserve,
      );
      final downloads = await OfflineDownloads.list();
      final storage = await OfflineDownloads.storageStatus();
      const planner = OfflineDownloadPlanner();
      final plan = await planner.plan(
        candidates: candidates,
        existingDownloads: downloads,
        probe: _probeOfflineDownloadCandidate,
      );
      if (!mounted) return;

      final confirmed = await showCoveAdaptiveSheet<bool>(
        context,
        builder: (context) => _BatchDownloadPlanDialog(
          plan: plan,
          storage: storage,
          networkPolicy: widget.preferences.offlineDownloadNetworkPolicy,
        ),
      );
      if (confirmed != true || !mounted) return;

      final result = await planner.enqueue(
        plan: plan,
        hasManagedTask: (candidate) async {
          final current = await OfflineDownloads.status(candidate.id);
          return current.state != OfflineDownloadState.none;
        },
        resolveRequest: _resolveOfflineDownloadRequest,
        enqueue: (request) async {
          final item = episodes
              .where((episode) => episode.id == request.candidate.mediaItemId)
              .first;
          await OfflineDownloadManifestStore.shared.put(
            OfflineDownloadManifestEntry(
              downloadId: request.candidate.id,
              serverId: _server.id,
              userId: _server.userId,
              item: item,
            ),
          );
          try {
            await OfflineDownloads.enqueue(
              id: request.candidate.id,
              source: request.source,
              headers: request.headers,
              title: request.candidate.title,
              expectedBytes: request.expectedBytes,
            );
          } on Object {
            await OfflineDownloadManifestStore.shared.remove(
              request.candidate.id,
            );
            rethrow;
          }
        },
      );
      if (!mounted) return;
      final skipped = plan.skippedCount + result.skippedDuringExecution;
      if (result.stoppedForStorage) {
        _showError(
          context.l10n.format('空间不足，已加入 {count} 个下载任务', {
            'count': result.enqueuedCount,
          }),
        );
      } else if (result.enqueuedCount > 0) {
        _showError(
          context.l10n.format('已加入 {count} 个下载任务，跳过 {skipped} 项', {
            'count': result.enqueuedCount,
            'skipped': skipped + result.failedCount,
          }),
        );
      } else {
        _showError('没有可加入的离线下载任务');
      }
    } on MissingPluginException {
      if (mounted) _showError('离线下载暂不可用');
    } on PlatformException {
      if (mounted) _showError('离线下载暂不可用');
    } finally {
      if (mounted) {
        _updateState(() => _isPreparingOfflineDownloadPlan = false);
      }
    }
  }

  Future<OfflineDownloadPlanProbe> _probeOfflineDownloadCandidate(
    OfflineDownloadPlanCandidate candidate,
  ) async {
    if (candidate.canDownload == false) {
      return const OfflineDownloadPlanProbe.skipped(
        OfflineDownloadPlanSkipReason.downloadDisabled,
      );
    }
    try {
      final target = await _repository.downloadTarget(
        _server,
        candidate.mediaItemId,
        itemCanDownload: candidate.canDownload,
      );
      return OfflineDownloadPlanProbe.downloadable(
        expectedBytes: target.contentLength,
      );
    } on MediaServerException catch (error) {
      if (error.statusCode == 403) {
        return const OfflineDownloadPlanProbe.skipped(
          OfflineDownloadPlanSkipReason.downloadDisabled,
        );
      }
      rethrow;
    }
  }

  Future<OfflineDownloadBatchRequest?> _resolveOfflineDownloadRequest(
    OfflineDownloadPlanCandidate candidate,
  ) async {
    if (candidate.canDownload == false) return null;
    late final MediaDownloadTarget target;
    try {
      target = await _repository.downloadTarget(
        _server,
        candidate.mediaItemId,
        itemCanDownload: candidate.canDownload,
      );
    } on MediaServerException catch (error) {
      if (error.statusCode == 403) return null;
      rethrow;
    }
    return OfflineDownloadBatchRequest(
      candidate: candidate,
      source: target.source,
      headers: target.headers,
      expectedBytes: target.contentLength,
    );
  }
}
