part of 'player_page.dart';

extension _PlayerPageDanmakuActions on _PlayerPageState {
  bool get _hasEnabledDanmakuApiEndpoint =>
      widget.danmuApiEndpoints.any((endpoint) => endpoint.enabled);

  bool get _canLoadEmbyDanmaku =>
      _isServerPlayback &&
      _activeServer.kind == ServerKind.emby &&
      _target.itemId.trim().isNotEmpty;

  void _cancelEmbyDanmakuLoad() {
    _embyDanmakuLoadGeneration++;
    final abort = _embyDanmakuAbort;
    _embyDanmakuAbort = null;
    if (abort != null && !abort.isCompleted) abort.complete();
    _loadingEmbyDanmaku = false;
  }

  void _showDanmakuFeedback(
    String message, {
    CoveFeedbackSeverity severity = CoveFeedbackSeverity.info,
  }) {
    if (!mounted || _isLeaving) return;
    if (_isWindows) {
      _showWindowsPlayerOsd(message, severity: severity);
      return;
    }
    showCoveFeedback(context, message, severity: severity);
  }

  Future<void> _loadEmbyDanmaku({bool silent = false}) async {
    if (!mounted || _isLeaving || !_canLoadEmbyDanmaku || _loadingEmbyDanmaku) {
      return;
    }
    final server = _activeServer;
    final itemId = _target.itemId;
    final playbackRun = _playbackRuns.run;
    final generation = ++_embyDanmakuLoadGeneration;
    final abort = Completer<void>();
    _embyDanmakuAbort = abort;
    bool isCurrent() =>
        mounted &&
        !_isLeaving &&
        generation == _embyDanmakuLoadGeneration &&
        playbackRun == _playbackRuns.run &&
        server.id == _activeServer.id &&
        itemId == _target.itemId;

    if (!silent) {
      _updatePlayerState(() => _loadingEmbyDanmaku = true);
    } else {
      _loadingEmbyDanmaku = true;
    }
    try {
      final response = await _repository.embyDanmaku(
        server,
        itemId,
        abortTrigger: abort.future,
      );
      if (!mounted || !isCurrent()) return;
      if (!response.containsKey('data') && response['hasNext'] is! bool) {
        throw const FormatException();
      }
      final data = response['data'];
      if (data != null && data is! List) throw const FormatException();
      final previous = {
        for (final track in _danmakuTracks)
          if (track.id.startsWith(_embyDanmakuTrackPrefix)) track.id: track,
      };
      final tracks = <DanmakuTrack>[];
      final occurrences = <String, int>{};
      var eventCount = 0;
      const parser = DanmakuXmlParser();
      for (final source in (data as List? ?? const [])) {
        if (source is! Map) throw const FormatException();
        final rawEvents = source['danmuEvents'];
        if (rawEvents == null) continue;
        if (rawEvents is! List) throw const FormatException();
        final sourceKey = (source['source'] is String
                ? source['source'] as String
                : '')
            .trim();
        final key = sourceKey.isEmpty ? '其他' : sourceKey;
        final number = (occurrences[key] ?? 0) + 1;
        occurrences[key] = number;
        final id =
            '$_embyDanmakuTrackPrefix${Uri.encodeComponent(key)}:$number';
        final sourceName = (source['sourceName'] is String
                ? source['sourceName'] as String
                : '')
            .trim();
        final comments = <DanmakuComment>[];
        for (final event in rawEvents) {
          eventCount++;
          if (event is! Map || event['p'] is! String || event['m'] is! String) {
            continue;
          }
          final comment = parser.parseComment(
            event['p'] as String,
            event['m'] as String,
          );
          if (comment != null) comments.add(comment);
        }
        if (comments.isEmpty) continue;
        comments.sort((a, b) => a.start.compareTo(b.start));
        final oldTrack = previous[id];
        tracks.add(
          DanmakuTrack(
            id: id,
            label: 'Emby · ${sourceName.isEmpty ? key : sourceName}',
            source: DanmakuSource.provider,
            comments: List.unmodifiable(comments),
            enabled:
                oldTrack?.enabled ??
                !_rememberedDisabledDanmakuTracks.contains(id),
            timeOffsetMilliseconds:
                oldTrack?.timeOffsetMilliseconds ??
                _savedDanmakuTrackOffset(id),
          ),
        );
      }
      if (tracks.isEmpty) {
        if (eventCount > 0) throw const FormatException();
        if (!silent) {
          _showDanmakuFeedback(
            context.l10n.text('服务器没有返回当前媒体的弹幕'),
            severity: CoveFeedbackSeverity.warning,
          );
        }
        return;
      }
      final count = tracks.fold<int>(
        0,
        (sum, track) => sum + track.commentCount,
      );
      _updatePlayerState(() {
        _danmakuTracks = List.unmodifiable([
          ..._danmakuTracks.where(
            (track) => !track.id.startsWith(_embyDanmakuTrackPrefix),
          ),
          ...tracks,
        ]);
        _sessionDanmakuEnabled = true;
        _danmakuLoadState = _DanmakuLoadState.loaded;
        _danmakuLoadError = null;
      });
      if (!silent) {
        _showDanmakuFeedback(
          context.l10n.format('已从 Emby 载入 {count} 条弹幕', {'count': count}),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on http.RequestAbortedException {
      // 播放对象切换或离开时主动取消请求。
    } on MediaServerException catch (error) {
      if (!mounted || !isCurrent() || silent) return;
      final message = switch (error.statusCode) {
        401 || 403 => '无权访问服务器弹幕，请检查账号权限',
        404 => '未找到 Emby 弹幕插件接口，请检查服务器插件',
        _ => error.message,
      };
      _showDanmakuFeedback(
        context.l10n.text(message),
        severity: CoveFeedbackSeverity.error,
      );
    } on FormatException {
      if (!mounted || !isCurrent() || silent) return;
      _showDanmakuFeedback(
        context.l10n.text('服务器弹幕返回的数据格式无效'),
        severity: CoveFeedbackSeverity.error,
      );
    } on Object {
      if (!mounted || !isCurrent() || silent) return;
      _showDanmakuFeedback(
        context.l10n.text('无法载入服务器弹幕'),
        severity: CoveFeedbackSeverity.error,
      );
    } finally {
      if (mounted && !_isLeaving && generation == _embyDanmakuLoadGeneration) {
        _embyDanmakuAbort = null;
        if (!silent) {
          _updatePlayerState(() => _loadingEmbyDanmaku = false);
        } else {
          _loadingEmbyDanmaku = false;
        }
      }
    }
  }

  Future<void> _loadDanmakuForCurrentItem() async {
    await _loadDanmaku();
    if (!mounted || !_sessionDanmakuEnabled) return;
    if (_canLoadEmbyDanmaku &&
        !_danmakuTracks.any(
          (track) => track.id.startsWith(_embyDanmakuTrackPrefix),
        )) {
      unawaited(_loadEmbyDanmaku(silent: true));
    }
    if (!_hasEnabledDanmakuApiEndpoint) {
      return;
    }
    switch (widget.preferences.danmakuMatchPolicy) {
      case DanmakuMatchPolicy.automatic:
        return _loadDanmakuFromApi(interactive: false);
      case DanmakuMatchPolicy.ask:
        return _loadDanmakuFromApi(interactive: true, forceRematch: true);
      case DanmakuMatchPolicy.manualOnly:
        return;
    }
  }

  Future<void> _loadDanmaku() async {
    final provider = _source.danmakuProvider;
    if (provider == null) return;
    final generation = ++_danmakuLoadGeneration;
    if (mounted) {
      _updatePlayerState(() {
        _danmakuLoadState = _DanmakuLoadState.loading;
        _danmakuLoadError = null;
      });
    }
    try {
      final comments = await provider.load();
      if (!mounted ||
          generation != _danmakuLoadGeneration ||
          !identical(provider, _source.danmakuProvider)) {
        return;
      }
      final previous = _danmakuTracks
          .where((track) => track.id == _sourceDanmakuTrackId)
          .firstOrNull;
      _updatePlayerState(() {
        _danmakuTracks = _replaceDanmakuTrack(
          DanmakuTrack(
            id: _sourceDanmakuTrackId,
            label: '弹幕来源',
            source: DanmakuSource.provider,
            comments: comments,
            enabled:
                previous?.enabled ??
                !_rememberedDisabledDanmakuTracks.contains(
                  _sourceDanmakuTrackId,
                ),
            removable: previous?.removable ?? false,
            timeOffsetMilliseconds:
                previous?.timeOffsetMilliseconds ??
                _savedDanmakuTrackOffset(_sourceDanmakuTrackId),
          ),
        );
        _danmakuLoadState = _danmakuCommentCount == 0
            ? _DanmakuLoadState.empty
            : _DanmakuLoadState.loaded;
      });
    } on Object {
      if (mounted &&
          generation == _danmakuLoadGeneration &&
          identical(provider, _source.danmakuProvider)) {
        final previous = _danmakuTracks
            .where((track) => track.id == _sourceDanmakuTrackId)
            .firstOrNull;
        _updatePlayerState(() {
          _danmakuTracks = _replaceDanmakuTrack(
            DanmakuTrack(
              id: _sourceDanmakuTrackId,
              label: '弹幕来源',
              source: DanmakuSource.provider,
              comments: previous?.comments ?? const [],
              enabled:
                  previous?.enabled ??
                  !_rememberedDisabledDanmakuTracks.contains(
                    _sourceDanmakuTrackId,
                  ),
              removable: previous?.removable ?? false,
              timeOffsetMilliseconds:
                  previous?.timeOffsetMilliseconds ??
                  _savedDanmakuTrackOffset(_sourceDanmakuTrackId),
              error: '无法载入当前媒体的弹幕',
            ),
          );
          _danmakuLoadState = _DanmakuLoadState.failed;
          _danmakuLoadError = context.l10n.text('无法载入当前媒体的弹幕');
        });
        _showDanmakuFeedback(
          context.l10n.text('无法载入当前媒体的弹幕'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _importDanmaku() async {
    final generation = ++_danmakuLoadGeneration;
    try {
      final imported = await const DanmakuFileImporter().pick();
      if (!mounted ||
          generation != _danmakuLoadGeneration ||
          imported == null) {
        return;
      }
      final trackId = _uniqueDanmakuTrackId(
        'local:${imported.name.trim().isEmpty ? 'danmaku' : imported.name}',
      );
      _updatePlayerState(() {
        _danmakuTracks = [
          ..._danmakuTracks,
          DanmakuTrack(
            id: trackId,
            label: imported.name,
            source: DanmakuSource.localFile,
            comments: imported.comments,
            timeOffsetMilliseconds: _savedDanmakuTrackOffset(trackId),
          ),
        ];
        _sessionDanmakuEnabled = true;
        _danmakuLoadState = _DanmakuLoadState.loaded;
        _danmakuLoadError = null;
      });
      _showDanmakuFeedback(
        context.l10n.format('已载入 {count} 条弹幕', {
          'count': imported.comments.length,
        }),
        severity: CoveFeedbackSeverity.success,
      );
    } on DanmakuImportException {
      if (!mounted) return;
      _showDanmakuFeedback(
        context.l10n.text('未找到可用的 XML 弹幕'),
        severity: CoveFeedbackSeverity.warning,
      );
    } on Object {
      if (!mounted) return;
      _showDanmakuFeedback(
        context.l10n.text('无法载入弹幕文件'),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  String? _danmakuSeasonVersionTag(MediaItem item) {
    if (!_isServerPlayback || item.type != 'Episode' ||
        item.isMissing || item.isVirtual ||
        (item.indexNumber ?? 0) <= 0 || (item.parentIndexNumber ?? 0) <= 0 ||
        const DanmakuEpisodeMatcher().isComplexMediaEpisode(item) ||
        _target.mediaSourceId.trim().isEmpty ||
        (_target.mediaSources.isNotEmpty &&
            !_target.mediaSources.any((s) => s.id == _target.mediaSourceId))) {
      return null;
    }
    final source = _target.mediaSourceFingerprint;
    if (source == null || source.label?.trim().isNotEmpty != true ||
        source.videoCodec?.trim().isNotEmpty != true ||
        source.width == null || source.height == null) {
      return null;
    }
    var label = source.label!;
    final episodeMarker = RegExp(r'\bs(\d{1,3})e\d{1,4}\b', caseSensitive: false);
    final matches = episodeMarker.allMatches(label).toList();
    if (matches.length > 1 ||
        (matches.length == 1 && int.tryParse(matches.single.group(1)!) != item.parentIndexNumber)) {
      return null;
    }
    label = label.replaceAll(episodeMarker, 'season-${item.parentIndexNumber}-episode');
    return jsonEncode({
      'label': label,
      'container': source.container,
      'videoCodec': source.videoCodec,
      'width': source.width,
      'height': source.height,
      'bitDepth': source.bitDepth,
      'videoRange': source.videoRange,
    });
  }

  Future<void> _clearCurrentDanmakuSeasonOffset() async {
    final item = _currentItem;
    final seriesId = item?.seriesId?.trim() ?? '';
    final seasonId = item?.seasonId?.trim() ?? '';
    final serverId = _activeServer.id;
    final userId = _activeServer.userId;
    if (!_isServerPlayback || seriesId.isEmpty || seasonId.isEmpty || userId.isEmpty) {
      _showDanmakuFeedback(context.l10n.text('当前媒体缺少可管理的季信息'));
      return;
    }
    _danmakuLoadGeneration++;
    if (_loadingDanmakuFromApi || _danmakuLoadState == _DanmakuLoadState.loading) {
      _updatePlayerState(() {
        _loadingDanmakuFromApi = false;
        _danmakuLoadState = _danmakuCommentCount == 0
            ? _DanmakuLoadState.idle : _DanmakuLoadState.loaded;
      });
    }
    final rules = widget.preferences.danmakuSeasonOffsets(
      serverId: serverId, userId: userId, seriesId: seriesId, seasonId: seasonId,
    );
    if (rules.isEmpty) {
      _showDanmakuFeedback(context.l10n.text('本季没有已保存的弹幕偏移'));
      return;
    }
    final playback = _playbackRuns.snapshot();
    final confirmed = await showCoveDialog<bool>(
      context,
      interfaceStyle: _playerModalStyle(context),
      builder: (dialogContext) => CoveDialog(
        title: Text(dialogContext.l10n.text('清除本季弹幕偏移？')),
        content: Text(dialogContext.l10n.text('仅清除本季所有来源的偏移规则，不删除已确认的单集选择或弹幕文件。')),
        actions: [
          CoveDialogAction(label: dialogContext.l10n.text('取消'),
              onPressed: () => Navigator.pop(dialogContext, false)),
          CoveDialogAction(label: dialogContext.l10n.text('清除'),
              tone: CoveButtonTone.destructive,
              onPressed: () => Navigator.pop(dialogContext, true)),
        ],
      ),
    );
    if (confirmed != true || !mounted || _isLeaving ||
        !_playbackRuns.isCurrent(playback) || _activeServer.id != serverId ||
        _activeServer.userId != userId || _currentItem?.id != item?.id) {
      return;
    }
    try {
      final removed = await widget.preferences.clearDanmakuSeasonOffsets(
        serverId: serverId, userId: userId, seriesId: seriesId, seasonId: seasonId,
      );
      if (mounted && !_isLeaving && _playbackRuns.isCurrent(playback)) {
        _showDanmakuFeedback(context.l10n.text(removed > 0
            ? '本季弹幕偏移已清除' : '本季没有已保存的弹幕偏移'));
      }
    } on Object {
      if (mounted && !_isLeaving) {
        _showDanmakuFeedback(context.l10n.text('无法保存弹幕季级规则'),
            severity: CoveFeedbackSeverity.error);
      }
    }
  }

  Future<void> _loadDanmakuFromApi({
    bool interactive = true,
    bool forceRematch = false,
  }) async {
    final endpoints = widget.danmuApiEndpoints
        .where(
          (endpoint) =>
              endpoint.enabled &&
              (!forceRematch || endpoint.protocol != DanmuApiProtocol.fongmi),
        )
        .toList(growable: false);
    if (endpoints.isEmpty) {
      if (interactive) {
        _showDanmakuFeedback(
          context.l10n.text(
            forceRematch ? '当前启用的弹幕端点不支持重新匹配' : '请先在设置中添加并启用弹幕 API URL',
          ),
          severity: CoveFeedbackSeverity.warning,
        );
      }
      return;
    }
    final item = _currentItem;
    if (item == null) {
      if (interactive) {
        _showDanmakuFeedback(
          context.l10n.text('当前媒体缺少弹幕匹配信息'),
          severity: CoveFeedbackSeverity.warning,
        );
      }
      return;
    }
    if (!mounted) return;
    final generation = ++_danmakuLoadGeneration;
    final playback = _playbackRuns.snapshot();
    final serverId = _activeServer.id;
    final userId = _activeServer.userId;
    final sourceId = _target.mediaSourceId;
    final versionTag = _danmakuSeasonVersionTag(item);
    final seriesId = item.seriesId?.trim() ?? '';
    final seasonId = item.seasonId?.trim() ?? '';
    var seasonRevision = widget.preferences.danmakuSeasonCacheRevision;
    bool ownsLoad() => mounted && !_isLeaving &&
        generation == _danmakuLoadGeneration &&
        _playbackRuns.isCurrent(playback) &&
        widget.preferences.danmakuSeasonCacheRevision == seasonRevision &&
        _activeServer.id == serverId && _activeServer.userId == userId &&
        _target.mediaSourceId == sourceId && _currentItem?.id == item.id;
    _updatePlayerState(() {
      _loadingDanmakuFromApi = interactive;
      _danmakuLoadState = _DanmakuLoadState.loading;
      _danmakuLoadError = null;
    });
    final client = DanmuApiClient();
    try {
      if (forceRematch) {
        late final int revision;
        try {
          revision = await widget.preferences.invalidateDanmakuMatchCache();
        } on Object {
          throw const DanmuApiException('无法更新弹幕缓存状态，请重试');
        }
        seasonRevision = revision;
        if (!mounted || !ownsLoad()) throw const _DanmakuSelectionCanceled();
      }
      final rememberSources =
          widget.preferences.playerUiPreferences.rememberDanmakuSources;
      final memory = rememberSources
          ? widget.preferences.danmakuMatchMemory(serverId, item.id)
          : null;
      final rules = rememberSources && seriesId.isNotEmpty && seasonId.isNotEmpty && userId.isNotEmpty
          ? widget.preferences.danmakuSeasonOffsets(
              serverId: serverId, userId: userId, seriesId: seriesId, seasonId: seasonId)
          : const <DanmakuSeasonOffset>[];
      final request = DanmuApiRequest.fromMediaItem(item);
      DanmuApiEndpoint? loadedEndpoint;
      List<DanmakuComment>? comments;
      DanmuApiException? lastError;
      if (forceRematch && interactive && endpoints.length > 1) {
        final fetched = await Future.wait([
          for (final endpoint in endpoints)
            _fetchEndpointCandidatesForPicker(
              client: client,
              endpoint: endpoint,
              request: request,
            ),
        ]);
        if (!ownsLoad()) throw const _DanmakuSelectionCanceled();
        final combined = [
          for (final entry in fetched)
            for (final candidate in entry.candidates)
              (endpoint: entry.endpoint, candidate: candidate),
        ];
        if (combined.isEmpty) {
          final firstErr = fetched
              .map((entry) => entry.error)
              .whereType<DanmuApiException>()
              .firstOrNull;
          throw firstErr ?? const DanmuApiException('未匹配到对应弹幕');
        }
        final chosen = await _chooseMergedDanmakuCandidate(combined);
        if (chosen == null || !ownsLoad()) {
          throw const _DanmakuSelectionCanceled();
        }
        final resolved = await _loadAndPersistMatchedCandidate(
          client: client,
          endpoint: chosen.endpoint,
          selected: chosen.candidate,
          source: DanmakuMatchSource.userConfirmed,
          item: item,
          serverId: serverId,
          userId: userId,
          versionTag: versionTag,
          onSeasonRevisionChanged: (revision) => seasonRevision = revision,
          ownsLoad: ownsLoad,
        );
        if (!ownsLoad()) throw const _DanmakuSelectionCanceled();
        if (resolved.isEmpty) {
          throw const DanmuApiException('未找到可用的弹幕');
        }
        loadedEndpoint = chosen.endpoint;
        comments = resolved;
      } else {
        var activeEndpoints = endpoints;
        var resolvedMemory = memory;
        var resolvedRules = rules;
        if (!forceRematch &&
            resolvedMemory?.source == DanmakuMatchSource.userConfirmed) {
          final matched = endpoints
              .where((endpoint) => endpoint.baseUrl == resolvedMemory!.endpointUrl)
              .toList();
          if (matched.length == 1) {
            activeEndpoints = matched;
          } else {
            // Fall back to configured enabled endpoints when a remembered endpoint
            // was disabled or removed instead of locking playback out of danmaku.
            resolvedMemory = null;
          }
        } else if (!forceRematch && resolvedRules.isNotEmpty) {
          final sources = resolvedRules.map((rule) => rule.endpointUrl).toSet();
          final matched = sources.length == 1
              ? endpoints
                    .where((endpoint) => endpoint.baseUrl == sources.single)
                    .toList()
              : const <DanmuApiEndpoint>[];
          if (matched.length == 1) {
            activeEndpoints = matched;
          } else {
            resolvedRules = const <DanmakuSeasonOffset>[];
          }
        }
        for (final endpoint in activeEndpoints) {
        final endpointRules = resolvedRules
            .where((rule) => rule.endpointUrl == endpoint.baseUrl)
            .toList();
        final scopeToken = jsonEncode([userId, sourceId, versionTag, seasonRevision, rememberSources]);
        final cached = forceRematch ||
                resolvedMemory?.source == DanmakuMatchSource.userConfirmed ||
                endpointRules.isNotEmpty
            ? null
            : await DanmakuCacheStore.shared.read(
                serverId: serverId,
                mediaId: item.id,
                endpointUrl: endpoint.baseUrl,
                scopeToken: scopeToken,
              );
        if (!ownsLoad()) throw const _DanmakuSelectionCanceled();
        if (cached != null) {
          loadedEndpoint = endpoint;
          comments = cached.comments;
          break;
        }
        try {
          if (endpoint.protocol == DanmuApiProtocol.fongmi &&
              const DanmakuEpisodeMatcher().isComplexMediaEpisode(item)) {
            throw const DanmuApiException('特别篇或合并集不能自动匹配该弹幕来源');
          }
          final loaded = endpoint.protocol == DanmuApiProtocol.fongmi
              ? await client.loadComments(endpoint: endpoint, request: request)
              : await _loadMatchedDanmaku(
                  client: client,
                  endpoint: endpoint,
                  request: request,
                  memory: resolvedMemory,
                  item: item,
                  forceSelection: forceRematch,
                  allowInteractiveSelection: interactive,
                  serverId: serverId,
                  userId: userId,
                  versionTag: versionTag,
                  seasonRules: endpointRules,
                  onSeasonRevisionChanged: (revision) => seasonRevision = revision,
                  ownsLoad: ownsLoad,
                );
          if (!ownsLoad()) throw const _DanmakuSelectionCanceled();
          if (loaded.isEmpty) {
            lastError = const DanmuApiException('未找到可用的弹幕');
            continue;
          }
          loadedEndpoint = endpoint;
          comments = loaded;
          break;
        } on _DanmakuSelectionCanceled {
          rethrow;
        } on DanmuApiException catch (error) {
          lastError = error;
        } on Object {
          // A third-party endpoint can return an unexpected payload or fail
          // before the protocol adapter creates a user-facing exception.
          // Keep that failure local so later configured endpoints still run.
          lastError = const DanmuApiException('服务没有返回有效的弹幕响应');
        }
      }
      }
      if (comments == null || loadedEndpoint == null) {
        throw lastError ?? const DanmuApiException('未匹配到对应弹幕');
      }
      final loadedComments = comments;
      final sourceEndpoint = loadedEndpoint;
      if (!ownsLoad()) throw const _DanmakuSelectionCanceled();
      await _applyApiDanmakuComments(
        comments: loadedComments,
        endpoint: sourceEndpoint,
        item: item,
        serverId: serverId,
        userId: userId,
        sourceId: sourceId,
        versionTag: versionTag,
        seasonRevision: seasonRevision,
        rememberSources: rememberSources,
        overwriteCache: forceRematch,
        interactive: interactive,
        ownsLoad: ownsLoad,
      );
    } on _DanmakuSelectionCanceled {
      if (!mounted || generation != _danmakuLoadGeneration) return;
      _updatePlayerState(() {
        _danmakuLoadState = _danmakuCommentCount == 0
            ? _DanmakuLoadState.idle
            : _DanmakuLoadState.loaded;
        _danmakuLoadError = null;
      });
    } on DanmuApiException catch (error) {
      if (!mounted || generation != _danmakuLoadGeneration) return;
      _updatePlayerState(() {
        _danmakuLoadState = _DanmakuLoadState.failed;
        _danmakuLoadError = context.l10n.text(error.message);
      });
      if (interactive) {
        _showDanmakuFeedback(
          context.l10n.text(error.message),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } on Object {
      if (!mounted || generation != _danmakuLoadGeneration) return;
      _updatePlayerState(() {
        _danmakuLoadState = _DanmakuLoadState.failed;
        _danmakuLoadError = context.l10n.text('无法从弹幕 API 载入弹幕');
      });
      if (interactive) {
        _showDanmakuFeedback(
          context.l10n.text('无法从弹幕 API 载入弹幕'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      client.close();
      if (mounted && generation == _danmakuLoadGeneration) {
        _updatePlayerState(() => _loadingDanmakuFromApi = false);
      }
    }
  }

  Future<
    ({
      DanmuApiEndpoint endpoint,
      List<DanmuApiMatchCandidate> candidates,
      DanmuApiException? error,
    })
  >
  _fetchEndpointCandidatesForPicker({
    required DanmuApiClient client,
    required DanmuApiEndpoint endpoint,
    required DanmuApiRequest request,
  }) async {
    try {
      final candidates = await client.matchCandidates(
        endpoint: endpoint,
        request: request,
      );
      return (endpoint: endpoint, candidates: candidates, error: null);
    } on DanmuApiException catch (error) {
      return (
        endpoint: endpoint,
        candidates: const <DanmuApiMatchCandidate>[],
        error: error,
      );
    } on Object {
      return (
        endpoint: endpoint,
        candidates: const <DanmuApiMatchCandidate>[],
        error: const DanmuApiException('服务没有返回有效的弹幕响应'),
      );
    }
  }

  Future<List<DanmakuComment>> _loadMatchedDanmaku({
    required DanmuApiClient client,
    required DanmuApiEndpoint endpoint,
    required DanmuApiRequest request,
    required DanmakuMatchMemory? memory,
    required MediaItem item,
    required bool forceSelection,
    required bool allowInteractiveSelection,
    required String serverId,
    required String userId,
    required String? versionTag,
    required List<DanmakuSeasonOffset> seasonRules,
    required void Function(int) onSeasonRevisionChanged,
    required bool Function() ownsLoad,
  }) async {
    final remembered = memory;
    var requireSelection = forceSelection;
    if (!requireSelection && remembered != null &&
        remembered.endpointUrl == endpoint.baseUrl &&
        remembered.source == DanmakuMatchSource.userConfirmed) {
      final stable = remembered.workEpisode;
      if (remembered.mediaSourceId == null || remembered.userId != userId ||
          remembered.mediaSourceId != _target.mediaSourceId ||
          remembered.seasonVersionTag != versionTag || stable == null) {
        requireSelection = remembered.source == DanmakuMatchSource.userConfirmed;
      } else {
        try {
          return await client.loadCommentsForCandidate(
            endpoint: endpoint,
            candidate: DanmuApiMatchCandidate(
              episodeId: remembered.episodeId,
              label: 'remembered',
              workEpisode: stable,
              shift: Duration(milliseconds: remembered.shiftMilliseconds),
            ),
            requireStableUrl: true,
          );
        } on DanmuApiException {
          if (remembered.source == DanmakuMatchSource.userConfirmed) {
            requireSelection = true;
          }
        }
      }
    }
    if (!ownsLoad()) throw const _DanmakuSelectionCanceled();
    final matcher = const DanmakuEpisodeMatcher();
    requireSelection = requireSelection || matcher.isComplexMediaEpisode(item);
    if (!requireSelection && seasonRules.isNotEmpty) {
      final offsets = seasonRules.map((rule) => rule.episodeOffset).toSet();
      final desired = offsets.length == 1 && item.indexNumber != null
          ? item.indexNumber! + offsets.single : 0;
      final candidates = desired > 0 && desired <= 9999
          ? await client.searchEpisodeCandidates(endpoint: endpoint, request: request, episode: desired)
          : const <DanmuApiMatchCandidate>[];
      if (!ownsLoad()) throw const _DanmakuSelectionCanceled();
      final result = matcher.inferSeason(
        item: item, versionTag: versionTag, rules: seasonRules, candidates: candidates,
      );
      if (result.candidate != null && !result.requiresManual) {
        return client.loadCommentsForCandidate(
          endpoint: endpoint, candidate: result.candidate!, requireStableUrl: true,
        );
      }
      requireSelection = true;
    }
    if (requireSelection && !allowInteractiveSelection) {
      throw const DanmuApiException('弹幕匹配存在冲突或版本不明，请手动确认');
    }
    final candidates = await client.matchCandidates(endpoint: endpoint, request: request);
    if (!ownsLoad()) throw const _DanmakuSelectionCanceled();
    final inferred = requireSelection
        ? (candidate: null, ambiguous: false)
        : matcher.inferAdjacentResult(
            item: item,
            endpointUrl: endpoint.baseUrl,
            memories: widget.preferences.playerUiPreferences.rememberDanmakuSources
                ? widget.preferences.danmakuMatchMemoriesForServer(serverId)
                : const [],
            candidates: candidates,
            userId: userId,
            versionTag: versionTag,
          );
    late final DanmuApiMatchCandidate? selected;
    late final DanmakuMatchSource source;
    if (requireSelection || inferred.ambiguous) {
      if (!allowInteractiveSelection) {
        throw const DanmuApiException('弹幕匹配存在冲突，请手动确认');
      }
      selected = await _chooseDanmakuCandidate(candidates, explicitConfirmation: true);
      source = DanmakuMatchSource.userConfirmed;
    } else if (inferred.candidate != null) {
      selected = inferred.candidate;
      source = DanmakuMatchSource.adjacentInference;
    } else {
      final best = matcher.selectBestAutomaticCandidate(
        request: request,
        candidates: candidates,
      );
      if (best != null) {
        selected = best;
        source = DanmakuMatchSource.automatic;
      } else if (allowInteractiveSelection) {
        selected = await _chooseDanmakuCandidate(candidates);
        source = DanmakuMatchSource.userConfirmed;
      } else {
        throw const DanmuApiException('未找到可靠的自动弹幕匹配');
      }
    }
    if (selected == null || !ownsLoad()) throw const _DanmakuSelectionCanceled();
    return _loadAndPersistMatchedCandidate(
      client: client,
      endpoint: endpoint,
      selected: selected,
      source: source,
      item: item,
      serverId: serverId,
      userId: userId,
      versionTag: versionTag,
      onSeasonRevisionChanged: onSeasonRevisionChanged,
      ownsLoad: ownsLoad,
    );
  }

  Future<List<DanmakuComment>> _loadAndPersistMatchedCandidate({
    required DanmuApiClient client,
    required DanmuApiEndpoint endpoint,
    required DanmuApiMatchCandidate selected,
    required DanmakuMatchSource source,
    required MediaItem item,
    required String serverId,
    required String userId,
    required String? versionTag,
    required void Function(int) onSeasonRevisionChanged,
    required bool Function() ownsLoad,
  }) async {
    const matcher = DanmakuEpisodeMatcher();
    final work = selected.workEpisode;
    final candidateEpisode = matcher.candidateEpisodeNumber(selected);
    final seriesId = item.seriesId?.trim() ?? '';
    final seasonId = item.seasonId?.trim() ?? '';
    final endpointSupportsStableUrls =
        endpoint.protocol == DanmuApiProtocol.logVarV2;
    final canRememberSeason =
        source == DanmakuMatchSource.userConfirmed &&
        !matcher.isComplexMediaEpisode(item) &&
        widget.preferences.playerUiPreferences.rememberDanmakuSources &&
        endpointSupportsStableUrls &&
        work != null &&
        versionTag != null &&
        serverId.trim().isNotEmpty &&
        userId.trim().isNotEmpty &&
        seriesId.isNotEmpty &&
        seasonId.isNotEmpty &&
        (item.parentIndexNumber ?? 0) > 0 &&
        (item.indexNumber ?? 0) > 0 &&
        matcher.candidateSeasonNumber(selected) == item.parentIndexNumber &&
        candidateEpisode != null;
    final useStableUrl =
        endpointSupportsStableUrls &&
        work != null &&
        (source == DanmakuMatchSource.userConfirmed ||
            source == DanmakuMatchSource.adjacentInference);
    final comments = await client.loadCommentsForCandidate(
      endpoint: endpoint,
      candidate: selected,
      requireStableUrl: useStableUrl,
    );
    if (!ownsLoad()) throw const _DanmakuSelectionCanceled();
    if (canRememberSeason) {
      final revision = await widget.preferences.setDanmakuSeasonOffset(
        DanmakuSeasonOffset(
          serverId: serverId,
          userId: userId,
          seriesId: seriesId,
          seasonId: seasonId,
          seasonNumber: item.parentIndexNumber!,
          endpointUrl: endpoint.baseUrl,
          anchorEpisodeUrl: work.episodeUrl.toString(),
          versionTag: versionTag,
          mediaEpisode: item.indexNumber!,
          providerEpisode: candidateEpisode,
        ),
      );
      onSeasonRevisionChanged(revision);
      if (!ownsLoad()) throw const _DanmakuSelectionCanceled();
    }
    if (widget.preferences.playerUiPreferences.rememberDanmakuSources) {
      await widget.preferences.setDanmakuMatchMemory(
        serverId,
        item.id,
        DanmakuMatchMemory(
          endpointUrl: endpoint.baseUrl,
          episodeId: selected.episodeId,
          seriesId: item.seriesId?.trim(),
          seasonNumber: item.parentIndexNumber,
          episodeNumber: item.indexNumber,
          candidateLabel: selected.label,
          candidateDescription: selected.description,
          candidateAnimeTitle: selected.animeTitle,
          candidateEpisodeNumber: candidateEpisode,
          candidateEpisodeUrl:
              useStableUrl ? work.episodeUrl.toString() : null,
          mediaSourceId:
              _target.mediaSourceId.trim().isEmpty ? null : _target.mediaSourceId,
          userId: userId.trim().isEmpty ? null : userId,
          seasonId: seasonId.isEmpty ? null : seasonId,
          seasonVersionTag: versionTag,
          shiftMilliseconds: selected.shift.inMilliseconds,
          source: source,
        ),
      );
    }
    return comments;
  }

  Future<({DanmuApiEndpoint endpoint, DanmuApiMatchCandidate candidate})?>
  _chooseMergedDanmakuCandidate(
    List<({DanmuApiEndpoint endpoint, DanmuApiMatchCandidate candidate})>
    entries,
  ) => showCoveAdaptiveSheet<
    ({DanmuApiEndpoint endpoint, DanmuApiMatchCandidate candidate})
  >(
    context,
    interfaceStyle: _playerModalStyle(context),
    builder: (sheetContext) => _PlayerOverlayPanel(
      title: context.l10n.text('选择弹幕'),
      subtitle: context.l10n.format('找到 {count} 个匹配结果', {
        'count': entries.length,
      }),
      children: [
        for (final entry in entries)
          _PlayerOverlayPanelAction(
            icon: Icons.subtitles_outlined,
            label: entry.candidate.label,
            detail: [
              entry.endpoint.displayName,
              if (entry.candidate.description != null)
                entry.candidate.description!,
            ].join(' · '),
            onTap: () => Navigator.of(sheetContext).pop(entry),
          ),
      ],
    ),
  );

  Future<DanmuApiMatchCandidate?> _chooseDanmakuCandidate(
    List<DanmuApiMatchCandidate> candidates, {
    bool explicitConfirmation = false,
  }) => showCoveAdaptiveSheet<DanmuApiMatchCandidate>(
    context,
    interfaceStyle: _playerModalStyle(context),
    builder: (sheetContext) => _PlayerOverlayPanel(
      title: context.l10n.text('选择弹幕'),
      subtitle: explicitConfirmation
          ? context.l10n.text('请选择并确认当前剧集')
          : context.l10n.format('找到 {count} 个匹配结果', {
              'count': candidates.length,
            }),
      children: [
        for (final candidate in candidates)
          _PlayerOverlayPanelAction(
            icon: Icons.subtitles_outlined,
            label: candidate.label,
            detail: candidate.description,
            onTap: () => Navigator.of(sheetContext).pop(candidate),
          ),
      ],
    ),
  );

  void _toggleSessionDanmaku() {
    _updatePlayerState(() => _sessionDanmakuEnabled = !_sessionDanmakuEnabled);
    if (_sessionDanmakuEnabled && !_hasDanmaku) {
      unawaited(_loadDanmakuForCurrentItem());
    }
  }

  Future<void> _toggleDanmakuTrack(String id) async {
    final index = _danmakuTracks.indexWhere((track) => track.id == id);
    if (index < 0 || _danmakuTracks[index].commentCount == 0) return;
    final tracks = [..._danmakuTracks];
    final track = tracks[index];
    tracks[index] = track.copyWith(enabled: !track.enabled);
    _updatePlayerState(
      () => _danmakuTracks = List<DanmakuTrack>.unmodifiable(tracks),
    );
    if (!widget.preferences.playerUiPreferences.rememberDanmakuSources) return;
    final current = _mediaDisplayPreference;
    final disabled = Set<String>.of(current.disabledDanmakuTrackIds);
    if (tracks[index].enabled) {
      disabled.remove(id);
    } else {
      disabled.add(id);
    }
    final playbackRun = _playbackRuns.run;
    final serverId = _activeServer.id;
    final mediaId = _target.itemId;
    try {
      await widget.preferences.setMediaDisplayPreference(
        serverId,
        mediaId,
        current.copyWith(disabledDanmakuTrackIds: Set.unmodifiable(disabled)),
      );
    } on Object {
      if (!mounted ||
          _isLeaving ||
          playbackRun != _playbackRuns.run ||
          serverId != _activeServer.id ||
          mediaId != _target.itemId) {
        return;
      }
      final currentIndex = _danmakuTracks.indexWhere((entry) => entry.id == id);
      if (currentIndex >= 0 &&
          _danmakuTracks[currentIndex].enabled == tracks[index].enabled) {
        final restored = [..._danmakuTracks];
        restored[currentIndex] = restored[currentIndex].copyWith(
          enabled: track.enabled,
        );
        _updatePlayerState(() => _danmakuTracks = List.unmodifiable(restored));
      }
      _showDanmakuFeedback(
        context.l10n.text('弹幕来源设置保存失败'),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  Future<void> _applyApiDanmakuComments({
    required List<DanmakuComment> comments,
    required DanmuApiEndpoint endpoint,
    required MediaItem item,
    required String serverId,
    required String userId,
    required String sourceId,
    required String? versionTag,
    required int seasonRevision,
    required bool rememberSources,
    required bool overwriteCache,
    required bool interactive,
    required bool Function() ownsLoad,
  }) async {
    final scopeToken = jsonEncode([
      userId,
      sourceId,
      versionTag,
      seasonRevision,
      rememberSources,
    ]);
    if (overwriteCache) {
      try {
        await DanmakuCacheStore.shared.remove(
          serverId: serverId,
          mediaId: item.id,
          endpointUrl: endpoint.baseUrl,
        );
        if (!ownsLoad()) throw const _DanmakuSelectionCanceled();
        await DanmakuCacheStore.shared.write(
          serverId: serverId,
          mediaId: item.id,
          endpointUrl: endpoint.baseUrl,
          comments: comments,
          scopeToken: scopeToken,
        );
      } on Object {
        // Keep freshly loaded comments even if cache write fails.
      }
    } else {
      unawaited(
        DanmakuCacheStore.shared
            .write(
              serverId: serverId,
              mediaId: item.id,
              endpointUrl: endpoint.baseUrl,
              comments: comments,
              scopeToken: scopeToken,
            )
            .catchError((Object _) {}),
      );
    }
    if (!ownsLoad()) throw const _DanmakuSelectionCanceled();
    final previous = _danmakuTracks
        .where((track) => track.id == _apiDanmakuTrackId)
        .firstOrNull;
    _updatePlayerState(() {
      _danmakuTracks = _replaceDanmakuTrack(
        DanmakuTrack(
          id: _apiDanmakuTrackId,
          label: endpoint.displayName,
          source: DanmakuSource.provider,
          comments: comments,
          enabled:
              previous?.enabled ??
              !_rememberedDisabledDanmakuTracks.contains(_apiDanmakuTrackId),
          removable: true,
          timeOffsetMilliseconds:
              previous?.timeOffsetMilliseconds ??
              _savedDanmakuTrackOffset(_apiDanmakuTrackId),
        ),
      );
      if (interactive) _sessionDanmakuEnabled = true;
      _danmakuLoadState = _DanmakuLoadState.loaded;
      _danmakuLoadError = null;
    });
    if (interactive && mounted) {
      _showDanmakuFeedback(
        context.l10n.format('已从 {name} 载入 {count} 条弹幕', {
          'name': endpoint.displayName,
          'count': comments.length,
        }),
        severity: CoveFeedbackSeverity.success,
      );
    }
  }

  Future<void> _showManualDanmakuSearch() async {
    final endpoints = widget.danmuApiEndpoints
        .where(
          (endpoint) =>
              endpoint.enabled && endpoint.protocol != DanmuApiProtocol.fongmi,
        )
        .toList(growable: false);
    if (endpoints.isEmpty) {
      _showDanmakuFeedback(
        context.l10n.text('请先在设置中添加并启用支持关键词搜索的弹幕 API'),
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    final item = _currentItem;
    if (item == null || !mounted) return;
    final initialKeyword = (item.seriesName?.trim().isNotEmpty == true
            ? item.seriesName!
            : item.name)
        .trim();
    final chosen = await showCoveAdaptiveSheet<
      ({DanmuApiEndpoint endpoint, DanmuApiMatchCandidate candidate})
    >(
      context,
      interfaceStyle: _playerModalStyle(context),
      builder: (sheetContext) => _ManualDanmakuSearchSheet(
        endpoints: endpoints,
        initialKeyword: initialKeyword.isNotEmpty ? initialKeyword : _source.title,
        episodeHint: item.indexNumber,
      ),
    );
    if (chosen == null || !mounted || _isLeaving) return;
    final generation = ++_danmakuLoadGeneration;
    final playback = _playbackRuns.snapshot();
    final serverId = _activeServer.id;
    final userId = _activeServer.userId;
    final sourceId = _target.mediaSourceId;
    final versionTag = _danmakuSeasonVersionTag(item);
    var seasonRevision = widget.preferences.danmakuSeasonCacheRevision;
    final rememberSources =
        widget.preferences.playerUiPreferences.rememberDanmakuSources;
    bool ownsLoad() =>
        mounted &&
        !_isLeaving &&
        generation == _danmakuLoadGeneration &&
        _playbackRuns.isCurrent(playback) &&
        widget.preferences.danmakuSeasonCacheRevision == seasonRevision &&
        _activeServer.id == serverId &&
        _activeServer.userId == userId &&
        _target.mediaSourceId == sourceId &&
        _currentItem?.id == item.id;
    _updatePlayerState(() {
      _loadingDanmakuFromApi = true;
      _danmakuLoadState = _DanmakuLoadState.loading;
      _danmakuLoadError = null;
    });
    final client = DanmuApiClient();
    try {
      final comments = await _loadAndPersistMatchedCandidate(
        client: client,
        endpoint: chosen.endpoint,
        selected: chosen.candidate,
        source: DanmakuMatchSource.userConfirmed,
        item: item,
        serverId: serverId,
        userId: userId,
        versionTag: versionTag,
        onSeasonRevisionChanged: (revision) => seasonRevision = revision,
        ownsLoad: ownsLoad,
      );
      if (!ownsLoad()) return;
      if (comments.isEmpty) {
        throw const DanmuApiException('未找到可用的弹幕');
      }
      await _applyApiDanmakuComments(
        comments: comments,
        endpoint: chosen.endpoint,
        item: item,
        serverId: serverId,
        userId: userId,
        sourceId: sourceId,
        versionTag: versionTag,
        seasonRevision: seasonRevision,
        rememberSources: rememberSources,
        overwriteCache: true,
        interactive: true,
        ownsLoad: ownsLoad,
      );
    } on _DanmakuSelectionCanceled {
      if (!mounted || generation != _danmakuLoadGeneration) return;
      _updatePlayerState(() {
        _danmakuLoadState = _danmakuCommentCount == 0
            ? _DanmakuLoadState.idle
            : _DanmakuLoadState.loaded;
      });
    } on DanmuApiException catch (error) {
      if (!mounted || generation != _danmakuLoadGeneration) return;
      _updatePlayerState(() {
        _danmakuLoadState = _DanmakuLoadState.failed;
        _danmakuLoadError = context.l10n.text(error.message);
      });
      _showDanmakuFeedback(
        context.l10n.text(error.message),
        severity: CoveFeedbackSeverity.error,
      );
    } on Object {
      if (!mounted || generation != _danmakuLoadGeneration) return;
      _updatePlayerState(() {
        _danmakuLoadState = _DanmakuLoadState.failed;
        _danmakuLoadError = context.l10n.text('无法从弹幕 API 载入弹幕');
      });
      _showDanmakuFeedback(
        context.l10n.text('无法从弹幕 API 载入弹幕'),
        severity: CoveFeedbackSeverity.error,
      );
    } finally {
      client.close();
      if (mounted && generation == _danmakuLoadGeneration) {
        _updatePlayerState(() => _loadingDanmakuFromApi = false);
      }
    }
  }

  Future<void> _openDanmakuApiSettings() async {
    if (!mounted || _isLeaving) return;
    await Navigator.of(context).push(
      CoveRoute<void>(
        preference: widget.preferences.motionPreference,
        pageTransition: widget.preferences.pageTransition,
        builder: (_) => DanmuApiEndpointsPage(preferences: widget.preferences),
      ),
    );
  }

  Future<void> _setDanmakuTrackOffset(DanmakuTrack track) async {
    await showDanmakuTimeOffsetEditor(
      context,
      widget.preferences,
      initialValue: track.timeOffsetMilliseconds,
      title: '校准“${track.label}”',
      onSaved: (value) async {
        final index = _danmakuTracks.indexWhere(
          (candidate) => candidate.id == track.id,
        );
        if (index < 0) return;
        final tracks = [..._danmakuTracks];
        tracks[index] = tracks[index].copyWith(timeOffsetMilliseconds: value);
        _updatePlayerState(() => _danmakuTracks = List.unmodifiable(tracks));
        final current = widget.preferences.mediaDisplayPreference(
          _activeServer.id,
          _target.itemId,
        );
        final offsets = Map<String, int>.of(current.danmakuTrackOffsets);
        if (value == 0) {
          offsets.remove(track.id);
        } else {
          offsets[track.id] = value;
        }
        final playbackRun = _playbackRuns.run;
        final serverId = _activeServer.id;
        final mediaId = _target.itemId;
        try {
          await widget.preferences.setMediaDisplayPreference(
            serverId,
            mediaId,
            current.copyWith(danmakuTrackOffsets: Map.unmodifiable(offsets)),
          );
        } on Object {
          if (!mounted ||
              _isLeaving ||
              playbackRun != _playbackRuns.run ||
              serverId != _activeServer.id ||
              mediaId != _target.itemId) {
            return;
          }
          final saved = widget.preferences.mediaDisplayPreference(
            serverId,
            mediaId,
          );
          final currentIndex = _danmakuTracks.indexWhere(
            (entry) => entry.id == track.id,
          );
          if (currentIndex >= 0 &&
              _danmakuTracks[currentIndex].timeOffsetMilliseconds == value) {
            final restored = [..._danmakuTracks];
            restored[currentIndex] = restored[currentIndex].copyWith(
              timeOffsetMilliseconds: saved.danmakuTrackOffsets[track.id] ?? 0,
            );
            _updatePlayerState(
              () => _danmakuTracks = List.unmodifiable(restored),
            );
          }
          _showDanmakuFeedback(
            context.l10n.text('弹幕时间偏移保存失败'),
            severity: CoveFeedbackSeverity.error,
          );
        }
      },
    );
  }

  Future<void> _removeDanmakuTrack(String id) async {
    final track = _danmakuTracks
        .where((candidate) => candidate.id == id)
        .firstOrNull;
    if (track == null || !track.removable) return;
    _updatePlayerState(() {
      _danmakuTracks = List<DanmakuTrack>.unmodifiable(
        _danmakuTracks.where((candidate) => candidate.id != id),
      );
      if (id == _apiDanmakuTrackId) {
        _danmakuLoadError = null;
        _danmakuLoadState = _danmakuCommentCount == 0
            ? _DanmakuLoadState.idle
            : _DanmakuLoadState.loaded;
      } else if (_danmakuTracks.isEmpty) {
        _danmakuLoadState = _DanmakuLoadState.idle;
        _danmakuLoadError = null;
      }
    });
    _showDanmakuFeedback(
      context.l10n.format('已移除弹幕轨道：{name}', {'name': track.label}),
    );
  }
}

class _ManualDanmakuSearchSheet extends StatefulWidget {
  const _ManualDanmakuSearchSheet({
    required this.endpoints,
    required this.initialKeyword,
    this.episodeHint,
  });

  final List<DanmuApiEndpoint> endpoints;
  final String initialKeyword;
  final int? episodeHint;

  @override
  State<_ManualDanmakuSearchSheet> createState() =>
      _ManualDanmakuSearchSheetState();
}

class _ManualDanmakuSearchSheetState extends State<_ManualDanmakuSearchSheet> {
  late final TextEditingController _keywordController;
  final DanmuApiClient _client = DanmuApiClient();
  bool _searching = false;
  bool _loadingEpisodes = false;
  String? _error;
  List<({DanmuApiEndpoint endpoint, DanmuApiAnimeResult anime})> _animeResults =
      const [];
  ({DanmuApiEndpoint endpoint, DanmuApiAnimeResult anime})? _selectedAnime;
  List<({DanmuApiEndpoint endpoint, DanmuApiMatchCandidate candidate})>
  _episodeResults = const [];

  @override
  void initState() {
    super.initState();
    _keywordController = TextEditingController(text: widget.initialKeyword);
    if (widget.initialKeyword.trim().isNotEmpty) {
      unawaited(_search());
    }
  }

  @override
  void dispose() {
    _keywordController.dispose();
    _client.close();
    super.dispose();
  }

  Future<void> _search() async {
    final keyword = _keywordController.text.trim();
    if (keyword.isEmpty || _searching) return;
    setState(() {
      _searching = true;
      _error = null;
      _selectedAnime = null;
      _animeResults = const [];
      _episodeResults = const [];
    });
    try {
      final fetched = await Future.wait([
        for (final endpoint in widget.endpoints)
          _searchEndpoint(endpoint, keyword),
      ]);
      if (!mounted) return;
      final animes = <({DanmuApiEndpoint endpoint, DanmuApiAnimeResult anime})>[
        for (final entry in fetched)
          for (final anime in entry.animes)
            (endpoint: entry.endpoint, anime: anime),
      ];
      final directEpisodes =
          <({DanmuApiEndpoint endpoint, DanmuApiMatchCandidate candidate})>[
            for (final entry in fetched)
              for (final candidate in entry.fallbackEpisodes)
                (endpoint: entry.endpoint, candidate: candidate),
          ];
      final firstError = fetched
          .map((entry) => entry.error)
          .whereType<DanmuApiException>()
          .firstOrNull;
      setState(() {
        _animeResults = animes;
        if (animes.isEmpty) {
          _episodeResults = directEpisodes;
          if (directEpisodes.isEmpty) {
            _error = firstError?.message ?? '未找到匹配的番剧或剧集';
          }
        }
      });
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<
    ({
      DanmuApiEndpoint endpoint,
      List<DanmuApiAnimeResult> animes,
      List<DanmuApiMatchCandidate> fallbackEpisodes,
      DanmuApiException? error,
    })
  >
  _searchEndpoint(DanmuApiEndpoint endpoint, String keyword) async {
    try {
      final animes = await _client.searchAnimes(
        endpoint: endpoint,
        keyword: keyword,
      );
      if (animes.isNotEmpty) {
        return (
          endpoint: endpoint,
          animes: animes,
          fallbackEpisodes: const <DanmuApiMatchCandidate>[],
          error: null,
        );
      }
      final fallback = await _client.searchByKeyword(
        endpoint: endpoint,
        keyword: keyword,
        episode: widget.episodeHint,
      );
      return (
        endpoint: endpoint,
        animes: const <DanmuApiAnimeResult>[],
        fallbackEpisodes: fallback,
        error: null,
      );
    } on DanmuApiException catch (error) {
      return (
        endpoint: endpoint,
        animes: const <DanmuApiAnimeResult>[],
        fallbackEpisodes: const <DanmuApiMatchCandidate>[],
        error: error,
      );
    } on Object {
      return (
        endpoint: endpoint,
        animes: const <DanmuApiAnimeResult>[],
        fallbackEpisodes: const <DanmuApiMatchCandidate>[],
        error: const DanmuApiException('服务没有返回有效的搜索结果'),
      );
    }
  }

  Future<void> _openAnime(
    ({DanmuApiEndpoint endpoint, DanmuApiAnimeResult anime}) selection,
  ) async {
    setState(() {
      _selectedAnime = selection;
      _loadingEpisodes = true;
      _error = null;
      _episodeResults = const [];
    });
    try {
      final episodes = await _client.bangumiEpisodes(
        endpoint: selection.endpoint,
        animeId: selection.anime.animeId,
        animeTitle: selection.anime.animeTitle,
      );
      if (!mounted) return;
      setState(() {
        _episodeResults = [
          for (final episode in episodes)
            (endpoint: selection.endpoint, candidate: episode),
        ];
        if (episodes.isEmpty) {
          _error = '该番剧暂无可用剧集弹幕';
        }
      });
    } on DanmuApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object {
      if (mounted) setState(() => _error = '无法获取剧集列表');
    } finally {
      if (mounted) setState(() => _loadingEpisodes = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final selected = _selectedAnime;
    return _PlayerOverlayPanel(
      title: selected == null ? text.text('搜索弹幕') : selected.anime.animeTitle,
      subtitle: selected == null
          ? text.text('输入番剧或影片关键词选择对应集数')
          : selected.endpoint.displayName,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Row(
            children: [
              if (selected != null)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: IconButton(
                    tooltip: text.text('返回搜索结果'),
                    onPressed: () => setState(() {
                      _selectedAnime = null;
                      _episodeResults = const [];
                      _error = null;
                    }),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                ),
              Expanded(
                child: CoveTextField(
                  controller: _keywordController,
                  label: text.text('关键词'),
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => unawaited(_search()),
                ),
              ),
              const SizedBox(width: 8),
              CoveButton(
                onPressed: _searching ? null : () => unawaited(_search()),
                child: Text(text.text('搜索')),
              ),
            ],
          ),
        ),
        if (_searching || _loadingEpisodes)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else if (_error != null &&
            _animeResults.isEmpty &&
            _episodeResults.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
            child: Text(
              text.text(_error!),
              style: const TextStyle(color: Colors.white70),
            ),
          )
        else if (selected == null && _animeResults.isNotEmpty)
          for (final entry in _animeResults)
            _PlayerOverlayPanelAction(
              icon: Icons.movie_filter_outlined,
              label: entry.anime.animeTitle,
              detail: [
                entry.endpoint.displayName,
                if (entry.anime.typeDescription != null)
                  entry.anime.typeDescription!,
                if (entry.anime.episodeCount != null)
                  '${entry.anime.episodeCount} 集',
              ].join(' · '),
              onTap: () => unawaited(_openAnime(entry)),
            )
        else
          for (final entry in _episodeResults)
            _PlayerOverlayPanelAction(
              icon: Icons.subtitles_outlined,
              label: entry.candidate.label,
              detail: [
                entry.endpoint.displayName,
                if (entry.candidate.description != null)
                  entry.candidate.description!,
              ].join(' · '),
              onTap: () => Navigator.of(context).pop(entry),
            ),
      ],
    );
  }
}
