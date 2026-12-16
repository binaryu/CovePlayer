part of 'media_server_repository.dart';

const _playbackRangeProbeTimeout = Duration(seconds: 2);
const _jellyfinPlaybackProbeTimeout = Duration(seconds: 90);

extension MediaServerRepositoryPlayback on MediaServerRepository {
  List<String> playbackRouteUrls(Server server) => _requestRouteUrls(server);

  Future<PlaybackTarget> playbackTarget(
    Server server,
    String itemId, {
    PlaybackPreferences? preferences,
    required PlaybackRuntime runtime,
    String? routeUrl,
    String? mediaSourceId,
    PlaybackSourceFingerprint? mediaSourceFingerprint,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
    Duration? startPosition,
    int? maxStreamingBitrateMbps,
    PlaybackSubtitleMode subtitleMode = PlaybackSubtitleMode.automatic,
    bool enableDirectPlay = true,
    bool forceTranscode = false,
    bool preloadOnly = false,
    Future<void>? abortTrigger,
    Set<String> excludedVideoCodecs = const {},
    Set<String> excludedAudioCodecs = const {},
  }) async {
    final sessionServer = server;
    String? explicitBase;
    if (routeUrl != null) {
      if (server.kind != ServerKind.emby ||
          !playbackRouteUrls(server).contains(routeUrl)) {
        throw const MediaServerException('所选播放线路已不可用');
      }
      server = server.copyWith(
        url: routeUrl,
        streamUrlPrefix: routeUrl == _normalizedRouteUrl(server.url)
            ? server.streamUrlPrefix
            : '',
      );
    }
    final isWifi = await _isWifi();
    final configuredMaxBitrateMbps = isWifi
        ? preferences?.wifiMaxBitrateMbps ?? 120
        : preferences?.mobileMaxBitrateMbps ?? 120;
    final maxBitrateMbps = maxStreamingBitrateMbps ?? configuredMaxBitrateMbps;
    if (maxBitrateMbps <= 0) {
      throw ArgumentError.value(
        maxStreamingBitrateMbps,
        'maxStreamingBitrateMbps',
        'must be greater than zero',
      );
    }
    final maxBitrate = maxBitrateMbps * 1000000;
    final DeviceProfileCapabilities? capabilities =
        runtime == PlaybackRuntime.androidCast ||
            runtime == PlaybackRuntime.androidMedia3 ||
            runtime == PlaybackRuntime.androidMpv ||
            runtime == PlaybackRuntime.androidMdk ||
            runtime == PlaybackRuntime.windowsMdk
        ? interoperabilityFloorFor(
            runtime,
            deviceVideoCodecs: DeviceCapabilities.videoCodecs,
            deviceAudioCodecs: DeviceCapabilities.audioCodecs,
            excludedVideoCodecs: excludedVideoCodecs,
            excludedAudioCodecs: excludedAudioCodecs,
            burnSubtitles: subtitleMode == PlaybackSubtitleMode.burn,
          )
        : null;
    final playbackHeaders = _headers(server, runtime: runtime);
    final transcodeRequested =
        forceTranscode || subtitleMode == PlaybackSubtitleMode.burn;
    final selectedMediaSourceId = mediaSourceId?.trim();
    final requestedMediaSourceId =
        selectedMediaSourceId == null || selectedMediaSourceId.isEmpty
        ? null
        : selectedMediaSourceId;
    Map<String, dynamic> playbackPayloadFor(
      DeviceProfileCapabilities? profileCapabilities,
    ) {
      final deviceProfile = PlaybackDeviceProfile.forRuntime(
        runtime: runtime,
        maxStreamingBitrate: maxBitrate,
        verifiedCapabilities:
            profileCapabilities ?? DeviceProfileCapabilities.none,
      );
      return {
        'UserId': server.userId,
        'AutoOpenLiveStream': !preloadOnly,
        'MaxStreamingBitrate': maxBitrate,
        'DeviceProfile': deviceProfile.toJson(),
        'MediaSourceId': ?requestedMediaSourceId,
        'AudioStreamIndex': ?audioStreamIndex,
        'SubtitleStreamIndex': ?subtitleStreamIndex,
        'SubtitleMethod': ?subtitleMode.wireValue,
        'EnableDirectPlay': enableDirectPlay && !transcodeRequested,
        'EnableDirectStream': !transcodeRequested && !preloadOnly,
        'EnableTranscoding': !preloadOnly,
        if (transcodeRequested) 'AllowVideoStreamCopy': false,
        if (transcodeRequested) 'AllowAudioStreamCopy': false,
        if (startPosition != null)
          'StartTimeTicks': startPosition.inMicroseconds * 10,
      };
    }

    final playbackPayload = playbackPayloadFor(capabilities);
    final playbackQuery = <String, String>{
      'MaxStreamingBitrate': '$maxBitrate',
      'MediaSourceId': ?requestedMediaSourceId,
      if (audioStreamIndex != null) 'AudioStreamIndex': '$audioStreamIndex',
      if (subtitleStreamIndex != null)
        'SubtitleStreamIndex': '$subtitleStreamIndex',
      if (startPosition != null)
        'StartTimeTicks': '${startPosition.inMicroseconds * 10}',
    };
    final playbackTimeout = server.kind == ServerKind.jellyfin
        ? _jellyfinPlaybackProbeTimeout
        : null;
    Future<http.Response> requestPlaybackInfo(Map<String, dynamic> payload) =>
        _playbackInfoRequest(
          server,
          itemId,
          headers: playbackHeaders,
          body: jsonEncode(payload),
          query: playbackQuery,
          timeout: playbackTimeout,
          abortTrigger: abortTrigger,
          sessionServer: sessionServer,
          onResolvedBase: routeUrl == null ? null : (base) => explicitBase = base,
        );

    Future<http.Response> requestWithCompatibilityFallback() async {
      var candidate = await requestPlaybackInfo(playbackPayload);
      if (!_isPlaybackBodyRejection(candidate.statusCode)) return candidate;

      final withoutProfile = Map<String, dynamic>.from(playbackPayload)
        ..remove('DeviceProfile');
      candidate = await requestPlaybackInfo(withoutProfile);
      if (!_isPlaybackBodyRejection(candidate.statusCode)) {
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.warning,
          category: RuntimeDiagnosticCategory.playback,
          event: 'playback_info_without_profile_succeeded',
        );
        return candidate;
      }

      candidate = await requestPlaybackInfo({
        'UserId': server.userId,
        'AutoOpenLiveStream': !preloadOnly,
        if (preloadOnly) 'EnableDirectStream': false,
        if (preloadOnly) 'EnableTranscoding': false,
        'MediaSourceId': ?requestedMediaSourceId,
      });
      if (candidate.statusCode >= 200 && candidate.statusCode < 300) {
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.warning,
          category: RuntimeDiagnosticCategory.playback,
          event: 'playback_info_minimal_body_succeeded',
        );
      }
      return candidate;
    }

    late http.Response response;
    try {
      response = await requestWithCompatibilityFallback();
    } on Object catch (error) {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.error,
        category: RuntimeDiagnosticCategory.playback,
        event: 'playback_info_failed',
        fields: {'error_type': error.runtimeType},
      );
      rethrow;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (routeUrl == null &&
          server.kind == ServerKind.emby && !_usesEmbyBasePath(server)) {
        final embyBaseResponse = await _postWithEmbyBase(
          _withEmbyBasePath(server),
          '/Items/$itemId/PlaybackInfo',
          query: {'UserId': server.userId},
          body: jsonEncode(playbackPayload),
          requestHeaders: {
            ...playbackHeaders,
            'Content-Type': 'application/json',
          },
          abortTrigger: abortTrigger,
        );
        if (embyBaseResponse.statusCode >= 200 &&
            embyBaseResponse.statusCode < 300) {
          response = embyBaseResponse;
          RuntimeDiagnosticLog.instance.record(
            level: RuntimeDiagnosticLevel.warning,
            category: RuntimeDiagnosticCategory.playback,
            event: 'playback_info_emby_base_retry_succeeded',
          );
        }
      }
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.error,
        category: RuntimeDiagnosticCategory.playback,
        event: 'playback_info_rejected',
        fields: {'status': response.statusCode},
      );
      throw MediaServerException(
        '播放信息请求失败：${serverHttpErrorMessage(response.statusCode)}',
        statusCode: response.statusCode,
      );
    }
    final resolvedBase = routeUrl == null
        ? _sessionCache.apiBaseFor(server)
        : explicitBase;
    var playbackServer = resolvedBase == null || resolvedBase == server.url
        ? server
        : server.copyWith(url: resolvedBase);
    late PlaybackTarget target;
    var playbackJson = _decode(response);
    PlaybackTarget resolveTarget(
      Server serverForResolution,
      Map<String, dynamic> json,
      DeviceProfileCapabilities? profileCapabilities,
    ) => const PlaybackResolver().fromPlaybackInfo(
      serverForResolution,
      itemId,
      json,
      headers: playbackHeaders,
      capabilities: profileCapabilities,
      mediaSourceId: requestedMediaSourceId,
      mediaSourceFingerprint: mediaSourceFingerprint,
      audioStreamIndex: audioStreamIndex,
      subtitleStreamIndex: subtitleStreamIndex,
      versionPreference:
          preferences?.playbackVersionPreference ??
          PlaybackVersionPreference.automatic,
      preferRemoteDirectSource: enableDirectPlay,
      preferTranscode: transcodeRequested,
      maxStreamingBitrate: maxBitrate,
      livePlaybackPreference:
          preferences?.livePlaybackPreference ??
          LivePlaybackPreference.automatic,
    );
    try {
      target = resolveTarget(playbackServer, playbackJson, capabilities);
    } on Object catch (error) {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.error,
        category: RuntimeDiagnosticCategory.playback,
        event: 'playback_info_unusable',
        fields: {
          'error_type': error.runtimeType,
          if (error is PlaybackException) 'error_message': error.message,
        },
      );
      rethrow;
    }
    final rangePrefix = await _probePlaybackRangePrefix(
      playbackServer,
      target,
      abortTrigger: abortTrigger,
    );
    if (rangePrefix != null && rangePrefix.isNotEmpty) {
      playbackServer = playbackServer.copyWith(streamUrlPrefix: rangePrefix);
      target = resolveTarget(playbackServer, playbackJson, capabilities);
    }
    // Chapters and media segments are optional UI enhancements. They load
    // after the player starts so an unavailable optional endpoint cannot delay
    // the first frame.
    return target.copyWith(
      // Jellyfin/Emby do not consistently echo StartTimeTicks as
      // StartPositionTicks in PlaybackInfo. The requested start position is
      // therefore the authoritative value for this playback session.
      resumePosition: startPosition ?? target.resumePosition,
    );
  }

  bool _isPlaybackBodyRejection(int statusCode) =>
      statusCode == 400 || statusCode == 422 || statusCode == 500;

  Future<void> stopActiveEncoding(
    Server server,
    String playSessionId, {
    bool pinToServerUrl = false,
  }) async {
    final response = await _postWithEmbyBase(
      server,
      '/Videos/ActiveEncodings',
      remove: true,
      pinToServerUrl: pinToServerUrl,
      query: {
        'DeviceId': server.deviceId,
        if (playSessionId.trim().isNotEmpty)
          'PlaySessionId': playSessionId.trim(),
      },
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw MediaServerException(
        '停止旧转码任务失败：${serverHttpErrorMessage(response.statusCode)}',
        statusCode: response.statusCode,
      );
    }
  }

  void prefetchChapters(Server server, String itemId) {
    final key = (server.id, server.userId, itemId);
    if (_nextChapters.containsKey(key)) return;
    _nextChapters.clear();
    final request = _chaptersAndTrickplay(server, itemId,
        includeTrickplay: server.kind == ServerKind.jellyfin);
    _nextChapters[key] = request;
    request.then((data) {
      if (data.chapters.isEmpty && data.trickplayJson == null &&
          identical(_nextChapters[key], request)) {
        _nextChapters.remove(key);
      }
    });
  }

  Future<PlaybackOptionalMetadata> playbackMetadata(
    Server server,
    String itemId, {
    String? mediaSourceId,
    Duration duration = Duration.zero,
  }) async {
    final segmentsFuture = mediaSegments(server, itemId);
    final itemFuture = _nextChapters.remove((server.id, server.userId, itemId)) ?? _chaptersAndTrickplay(
      server,
      itemId,
      includeTrickplay: server.kind == ServerKind.jellyfin,
    );
    final segments = await segmentsFuture;
    final itemData = await itemFuture;
    MediaSegment? detailIntro;
    if (server.kind == ServerKind.emby &&
        !mergeMediaSegmentsWithChapterFallback(
          segments,
          itemData.chapters,
          duration: duration,
        ).any((segment) => segment.type == 'Intro')) {
      detailIntro = await _embyDetailIntro(
        server,
        itemId,
        mediaSourceId,
        duration,
      );
    }
    return PlaybackOptionalMetadata(
      mediaSegments: detailIntro == null ? segments : [...segments, detailIntro],
      chapters: itemData.chapters,
      trickplayJson: itemData.trickplayJson,
    );
  }

  Future<MediaSegment?> _embyDetailIntro(
    Server server,
    String itemId,
    String? mediaSourceId,
    Duration duration,
  ) async {
    try {
      final detail = _decode(
        await _getUserItems(server, {
          'Fields': 'Chapters',
          if (mediaSourceId != null && mediaSourceId.isNotEmpty)
            'MediaSourceId': mediaSourceId,
        }, suffix: '/$itemId'),
      );
      final chapters = detail['Chapters'];
      if (detail['Id']?.toString() != itemId || chapters is! List) return null;
      final ticks = detail['RunTimeTicks'];
      return inferMediaSegmentsFromChapters(
        chapters.whereType<Map<String, dynamic>>().map(MediaChapter.fromJson),
        duration: duration > Duration.zero || ticks is! num
            ? duration
            : Duration(microseconds: ticks.toInt() ~/ 10),
      ).where((segment) => segment.type == 'Intro').firstOrNull;
    } on Object catch (error) {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'emby_intro_detail_failed',
        fields: {'errorType': error.runtimeType.toString()},
        verbose: true,
      );
      return null;
    }
  }

  Future<bool> _isWifi() async {
    try {
      return await _isWifiConnection();
    } on Object {
      return false;
    }
  }

  Future<String?> _probePlaybackRangePrefix(
    Server server,
    PlaybackTarget target, {
    Future<void>? abortTrigger,
  }) async {
    if (server.kind != ServerKind.emby ||
        server.streamUrlPrefix.trim().isNotEmpty) {
      return null;
    }
    final source = target.source;
    if (!_isTrustedPlaybackUrl(server, source)) return null;
    final base = Uri.tryParse(server.url);
    if (base == null) return null;
    final cacheKey = [
      server.id,
      server.url,
      base.path,
      source.scheme,
      source.host,
      source.port,
    ].join('|');
    if (_streamRangePrefixes.containsKey(cacheKey)) {
      return _streamRangePrefixes[cacheKey];
    }
    final relativePath = _relativePlaybackPath(base, source);
    if (relativePath == null || relativePath.isEmpty) {
      _streamRangePrefixes[cacheKey] = null;
      return null;
    }
    final serverPath = base.path.toLowerCase();
    final alternate =
        serverPath.endsWith('/emby') ||
            relativePath.toLowerCase().startsWith('/emby/')
        ? null
        : base.replace(
            path:
                '${base.path.replaceFirst(RegExp(r'/+$'), '')}/emby$relativePath',
            query: source.query,
          );
    var canceled = false;
    abortTrigger?.then<void>((_) => canceled = true);
    final rangeResults = await Future.wait([
      _supportsPlaybackRange(server, source, abortTrigger: abortTrigger),
      if (alternate != null)
        _supportsPlaybackRange(server, alternate, abortTrigger: abortTrigger),
    ]);
    if (canceled) throw http.RequestAbortedException(source);
    if (rangeResults.first) {
      _streamRangePrefixes[cacheKey] = null;
      return null;
    }
    if (rangeResults.length > 1 && rangeResults[1]) {
      _streamRangePrefixes[cacheKey] = '/emby';
      return '/emby';
    }
    _streamRangePrefixes[cacheKey] = null;
    return null;
  }

  String? _relativePlaybackPath(Uri base, Uri source) {
    final basePath = base.path.replaceFirst(RegExp(r'/+$'), '');
    if (basePath.isNotEmpty &&
        source.path.toLowerCase().startsWith('${basePath.toLowerCase()}/')) {
      return source.path.substring(basePath.length);
    }
    if (basePath.isEmpty && source.path.startsWith('/')) return source.path;
    return null;
  }

  bool _isTrustedPlaybackUrl(Server server, Uri source) {
    final base = Uri.tryParse(server.url);
    if (base == null) return false;
    return source.scheme.toLowerCase() == base.scheme.toLowerCase() &&
        source.host.toLowerCase() == base.host.toLowerCase() &&
        source.port == base.port;
  }

  Future<bool> _supportsPlaybackRange(
    Server server,
    Uri uri, {
    Future<void>? abortTrigger,
  }) async {
    final requestAbort = Future.any<void>([
      _disposeAbort.future,
      _sessionAbortFor(server),
      ?abortTrigger,
      Future<void>.delayed(_playbackRangeProbeTimeout),
    ]);
    try {
      final request = http.AbortableRequest(
        'GET',
        uri,
        abortTrigger: requestAbort,
      )
        ..followRedirects = false
        ..headers.addAll({..._headers(server), 'Range': 'bytes=0-0'});
      final response = await _client.send(request);
      final supportsRange =
          response.statusCode == 206 ||
          (response.statusCode >= 300 && response.statusCode < 400);
      await response.stream.listen((_) {}).cancel();
      return supportsRange;
    } on Object {
      return false;
    }
  }

  Future<List<MediaChapter>> chapters(Server server, String itemId) async =>
      (await _chaptersAndTrickplay(server, itemId)).chapters;

  Future<({List<MediaChapter> chapters, Object? trickplayJson})>
  _chaptersAndTrickplay(
    Server server,
    String itemId, {
    bool includeTrickplay = false,
  }) async {
    try {
      List<dynamic> values = const [];
      Object? trickplayJson;
      try {
        final item = _singleItem(
          _decode(
            await _getWithEmbyBase(server, '/Items', {
              'UserId': server.userId,
              'Ids': itemId,
              'Fields': includeTrickplay ? 'Chapters,Trickplay' : 'Chapters',
              'Limit': '1',
            }),
          ),
        );
        final chapters = item['Chapters'];
        if (chapters is List<dynamic>) {
          values = chapters;
        }
        if (includeTrickplay) {
          trickplayJson = item['Trickplay'];
        }
      } on Object {
        if (server.kind == ServerKind.jellyfin) rethrow;
      }
      if (values.isEmpty && server.kind != ServerKind.jellyfin) {
        values =
            jsonDecode(
                  (await _getWithEmbyBase(
                    server,
                    '/Items/$itemId/Chapters',
                    null,
                  )).body,
                )
                as List<dynamic>;
      }
      return (
        chapters: values
            .cast<Map<String, dynamic>>()
            .map(MediaChapter.fromJson)
            .toList(),
        trickplayJson: trickplayJson,
      );
    } on Object {
      return (chapters: const <MediaChapter>[], trickplayJson: null);
    }
  }

  Future<List<MediaSegment>> mediaSegments(Server server, String itemId) async {
    try {
      final path = server.kind == ServerKind.jellyfin
          ? '/MediaSegments/$itemId'
          : '/Items/$itemId/MediaSegments';
      final response = await _getWithEmbyBase(server, path, null);
      final json = jsonDecode(response.body);
      final values = json is List<dynamic>
          ? json
          : (json as Map<String, dynamic>)['Items'] as List<dynamic>? ??
                const [];
      return values
          .cast<Map<String, dynamic>>()
          .map(MediaSegment.fromJson)
          .where((segment) => segment.end > segment.start)
          .toList();
    } on Object {
      return const [];
    }
  }

  Future<void> reportStart(
    Server server,
    PlaybackTarget target,
    Duration position, {
    int? audioStreamIndex,
    int? subtitleStreamIndex,
    bool pinToServerUrl = false,
  }) {
    return _report(
      server,
      '',
      target,
      position,
      isPaused: false,
      audioStreamIndex: audioStreamIndex,
      subtitleStreamIndex: subtitleStreamIndex,
      pinToServerUrl: pinToServerUrl,
    );
  }

  Future<void> reportProgress(
    Server server,
    PlaybackTarget target,
    Duration position, {
    required bool isPaused,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
    bool pinToServerUrl = false,
  }) {
    return _report(
      server,
      '/Progress',
      target,
      position,
      isPaused: isPaused,
      audioStreamIndex: audioStreamIndex,
      subtitleStreamIndex: subtitleStreamIndex,
      pinToServerUrl: pinToServerUrl,
    );
  }

  Future<void> reportStopped(
    Server server,
    PlaybackTarget target,
    Duration position, {
    bool pinToServerUrl = false,
  }) {
    return _report(
      server,
      '/Stopped',
      target,
      position,
      pinToServerUrl: pinToServerUrl,
    );
  }

  Future<({MediaItem item, String? remoteServerId})> offlineProgressState(
    Server server,
    String itemId,
  ) async {
    final detail = await _detailJson(server, itemId);
    var remoteServerId = detail.json['ServerId'] as String?;
    if (server.kind == ServerKind.emby &&
        (remoteServerId == null || remoteServerId.isEmpty)) {
      final info = await _getWithEmbyBase(
        detail.server,
        '/System/Info/Public',
        null,
      );
      remoteServerId = _decode(info)['Id'] as String?;
    }
    return (
      item: MediaItem.fromJson(detail.json, imageBaseUrl: detail.server.url),
      remoteServerId: remoteServerId,
    );
  }

  Future<void> reportOfflineProgress(
    Server server,
    String itemId,
    Duration position, {
    required DateTime playedAt,
    required bool completed,
    required String? remoteServerId,
  }) async {
    final date = playedAt.toUtc().toIso8601String();
    final ticks = position.inMicroseconds * 10;
    late final http.Response response;
    if (server.kind == ServerKind.emby) {
      if (remoteServerId == null || remoteServerId.isEmpty) {
        throw const MediaServerException('服务器未返回离线进度同步所需的标识');
      }
      response = await _postWithEmbyBase(
        server,
        '/Sync/OfflineActions',
        contentType: true,
        body: jsonEncode([
          {
            'Id': '${server.deviceId}-$itemId-${playedAt.microsecondsSinceEpoch}',
            'ServerId': remoteServerId,
            'UserId': server.userId,
            'ItemId': itemId,
            'Type': 'PlayedItem',
            'Date': date,
            if (!completed) 'PositionTicks': ticks,
          },
        ]),
      );
    } else {
      response = await _postWithEmbyBase(
        server,
        '/UserItems/${Uri.encodeComponent(itemId)}/UserData',
        query: {'userId': server.userId},
        contentType: true,
        body: jsonEncode({
          'PlaybackPositionTicks': completed ? 0 : ticks,
          'LastPlayedDate': date,
          if (completed) 'Played': true,
        }),
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _responseException(response);
    }
  }

  Future<void> _report(
    Server server,
    String endpoint,
    PlaybackTarget target,
    Duration position, {
    bool? isPaused,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
    bool pinToServerUrl = false,
  }) async {
    final body = <String, Object>{
      'ItemId': target.itemId,
      if (target.mediaSourceId.isNotEmpty)
        'MediaSourceId': target.mediaSourceId,
      if (target.playSessionId.isNotEmpty)
        'PlaySessionId': target.playSessionId,
      if (target.liveStreamId.isNotEmpty) 'LiveStreamId': target.liveStreamId,
      'PositionTicks': position.inMicroseconds * 10,
      if (endpoint != '/Stopped') 'PlayMethod': target.playMethod,
      if (endpoint.isEmpty) 'CanSeek': true,
      if (endpoint == '/Progress') 'EventName': 'timeupdate',
      'AudioStreamIndex': ?audioStreamIndex,
      'SubtitleStreamIndex': ?subtitleStreamIndex,
      'IsPaused': ?isPaused,
    };
    final reportServer = target.reportServerUrl.trim().isEmpty
        ? server
        : server.copyWith(url: target.reportServerUrl);
    http.Response? response;
    Object? lastError;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        response = await _postWithEmbyBase(
          reportServer,
          '/Sessions/Playing$endpoint',
          contentType: true,
          pinToServerUrl: pinToServerUrl,
          body: jsonEncode(body),
        );
        if (response.statusCode >= 200 && response.statusCode < 300) return;
        lastError = null;
      } on Object catch (error) {
        lastError = error;
      }
      final statusCode = response?.statusCode;
      final retryable =
          lastError != null || statusCode == 429 || (statusCode ?? 0) >= 500;
      if (!retryable || attempt == 2) break;
      await Future<void>.delayed(Duration(milliseconds: 500 * (attempt + 1)));
    }
    if (lastError case final error?) throw error;
    throw MediaServerException(
      '播放进度上报失败：${serverHttpErrorMessage(response!.statusCode)}',
      statusCode: response.statusCode,
    );
  }
}
