part of 'playback_target.dart';

class PlaybackResolver {
  const PlaybackResolver();

  PlaybackTarget fromPlaybackInfo(
    Server server,
    String itemId,
    Map<String, dynamic> json, {
    Map<String, String>? headers,
    DeviceProfileCapabilities? capabilities,
    String? mediaSourceId,
    PlaybackSourceFingerprint? mediaSourceFingerprint,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
    PlaybackVersionPreference versionPreference =
        PlaybackVersionPreference.automatic,
    bool preferRemoteDirectSource = true,
    bool preferTranscode = false,
    int? maxStreamingBitrate,
    LivePlaybackPreference livePlaybackPreference =
        LivePlaybackPreference.automatic,
  }) {
    final sources = (json['MediaSources'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList(growable: false);
    if (sources.isEmpty) {
      throw const PlaybackException('服务器没有返回可播放的媒体源');
    }
    final requestedMediaSourceId = mediaSourceId?.trim();
    final resolvedSource = _selectMediaSource(
      server,
      itemId,
      PlaybackMediaSourceSorter.sortJsonSources(
        sources,
        preference: versionPreference,
      ),
      requestedMediaSourceId == null || requestedMediaSourceId.isEmpty
          ? null
          : requestedMediaSourceId,
      mediaSourceFingerprint: mediaSourceFingerprint?.isEmpty == true
          ? null
          : mediaSourceFingerprint,
      capabilities: capabilities,
      audioStreamIndex: audioStreamIndex,
      subtitleStreamIndex: subtitleStreamIndex,
      preferRemoteDirectSource: preferRemoteDirectSource,
      preferTranscode: preferTranscode,
      maxStreamingBitrate: maxStreamingBitrate,
      livePlaybackPreference: livePlaybackPreference,
    );
    final mediaSource = resolvedSource.source;
    final resolvedMediaSourceId = mediaSource['Id'] as String? ?? '';
    final mediaDuration =
        _durationFromTicks(mediaSource['RunTimeTicks']) ??
        _durationFromTicks(json['RunTimeTicks']);
    final selection = resolvedSource.selection;
    final source = _authenticatedUrl(
      server,
      _withStreamPrefix(server, selection.url),
    );
    if (!_isHttpUrl(source)) {
      throw const PlaybackException('服务器返回了不受支持的播放地址');
    }

    final streams = mediaSource['MediaStreams'] as List<dynamic>? ?? const [];
    final videoStream = streams.whereType<Map<String, dynamic>>().firstWhere(
      (stream) => stream['Type'] == 'Video',
      orElse: () => const <String, dynamic>{},
    );
    final mediaStreams = streams
        .cast<Map<String, dynamic>>()
        .map(MediaStream.fromJson)
        .toList();
    final subtitles = streams
        .cast<Map<String, dynamic>>()
        .where(
          (stream) =>
              stream['Type'] == 'Subtitle' && stream['IsExternal'] == true,
        )
        .map(
          (stream) =>
              _externalSubtitle(server, itemId, resolvedMediaSourceId, stream),
        )
        .whereType<ExternalSubtitle>()
        .toList();
    final subtitleDeliveryUrls = <int, ExternalSubtitle>{
      for (final stream in streams.cast<Map<String, dynamic>>())
        if (stream['Type'] == 'Subtitle')
          if (_externalSubtitle(server, itemId, resolvedMediaSourceId, stream)
              case final subtitle?)
            if (subtitle.streamIndex != null) subtitle.streamIndex!: subtitle,
    };
    final sourceIsTrusted = _isTrustedServerUrl(server, source);
    final sessionHeaders = headers ?? mediaServerAuthorizationHeaders(server);
    // A trusted direct file or transcode endpoint still needs the Emby
    // session headers. Do not attach them to a remote STRM redirect: libcurl
    // may forward custom headers to the provider after the 308 response.
    final mediaHeaders = withCovePlayerUserAgent({
      if (sourceIsTrusted && !selection.isRemoteDirectSource) ...sessionHeaders,
      ..._requiredMediaHeaders(mediaSource),
    });
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'playback_target_resolved',
      fields: {
        'play_method': selection.playMethod,
        'source_kind': _diagnosticSourceKind(source),
        'remote_direct': selection.isRemoteDirectSource,
        'media_header_count': mediaHeaders.length,
        'direct_play': mediaSource['SupportsDirectPlay'],
        'direct_stream': mediaSource['SupportsDirectStream'],
        'transcoding': mediaSource['SupportsTranscoding'],
        'default_play_method': mediaSource['DefaultPlayMethod'],
        'transcoding_reasons': PlaybackDiagnostic.safeTranscodingReasons(
          _transcodingReasons(mediaSource),
        ).join(', '),
        'container': mediaSource['Container'],
        'video_codec': mediaSource['VideoCodec'],
        'audio_codec': mediaSource['AudioCodec'],
      },
    );
    final safeSubtitles = sourceIsTrusted
        ? subtitles
              .where((subtitle) => _isTrustedServerUrl(server, subtitle.url))
              .toList(growable: false)
        : subtitles;

    final displaySources = PlaybackMediaSource.fromJsonList(sources);
    return PlaybackTarget(
      itemId: itemId,
      mediaSourceId: resolvedMediaSourceId,
      playSessionId:
          json['PlaySessionId'] as String? ?? '${server.deviceId}-$itemId',
      playMethod: selection.playMethod,
      source: source,
      // Keep server session headers separate from headers required by a
      // remote media provider. The player passes mediaHeaders only to the
      // primary media data source.
      headers: sourceIsTrusted ? sessionHeaders : const {},
      mediaHeaders: mediaHeaders,
      externalSubtitles: safeSubtitles,
      subtitleDeliveryUrls: sourceIsTrusted
          ? Map.unmodifiable(
              subtitleDeliveryUrls..removeWhere(
                (_, subtitle) => !_isTrustedServerUrl(server, subtitle.url),
              ),
            )
          : subtitleDeliveryUrls,
      audioStreams: mediaStreams
          .where((stream) => stream.type == 'Audio')
          .toList(),
      subtitleStreams: mediaStreams
          .where((stream) => stream.type == 'Subtitle')
          .toList(),
      mediaSources: displaySources,
      mediaSourceCandidateIds: PlaybackMediaSourceSorter.candidateIds(
        displaySources,
        selectedId: resolvedMediaSourceId,
        preferredFingerprint: mediaSourceFingerprint,
        preference: versionPreference,
      ),
      mediaSourceFingerprint: _sourceFingerprint(mediaSource),
      sourceMimeType: _sourceMimeType(mediaSource, selection.url),
      liveStreamId:
          mediaSource['LiveStreamId'] as String? ??
          json['LiveStreamId'] as String? ??
          '',
      isLive:
          mediaSource['IsInfiniteStream'] == true ||
          (mediaSource['LiveStreamId'] as String?)?.isNotEmpty == true ||
          (json['LiveStreamId'] as String?)?.isNotEmpty == true,
      reportServerUrl: server.url,
      videoWidth:
          (mediaSource['Width'] as num?)?.toInt() ??
          (videoStream['Width'] as num?)?.toInt(),
      videoHeight:
          (mediaSource['Height'] as num?)?.toInt() ??
          (videoStream['Height'] as num?)?.toInt(),
      videoBitrate:
          _positiveInt(videoStream['BitRate']) ??
          _positiveInt(mediaSource['Bitrate']),
      videoHdrFormat: _videoHdrFormat(mediaSource, videoStream),
      transcodingReasons: List.unmodifiable(
        _transcodingReasons(mediaSource).toList()..sort(),
      ),
      trickplay: TrickplayInfo.fromJson(
        mediaSource['Trickplay'] ?? json['Trickplay'],
        mediaSourceId: resolvedMediaSourceId,
      ),
      contentLength: _contentLengthFor(mediaSource['Size']),
      mediaDuration: mediaDuration,
      isRemoteDirectSource: selection.isRemoteDirectSource,
      resumePosition: Duration(
        microseconds: (json['StartPositionTicks'] as num? ?? 0).toInt() ~/ 10,
      ),
    );
  }

  String _diagnosticSourceKind(Uri uri) {
    final path = uri.path.toLowerCase();
    if (path.contains('/original.strm')) return 'strm-redirect';
    if (path.contains('/stream')) return 'server-stream';
    if (path.contains('/transcode')) return 'server-transcode';
    if (uri.host.isEmpty) return 'local';
    return 'http';
  }

  _ResolvedMediaSource _selectMediaSource(
    Server server,
    String itemId,
    List<Map<String, dynamic>> sources,
    String? requestedMediaSourceId, {
    PlaybackSourceFingerprint? mediaSourceFingerprint,
    DeviceProfileCapabilities? capabilities,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
    required bool preferRemoteDirectSource,
    required bool preferTranscode,
    int? maxStreamingBitrate,
    required LivePlaybackPreference livePlaybackPreference,
  }) {
    if (requestedMediaSourceId != null) {
      for (final source in sources) {
        final id = source['Id'] as String? ?? '';
        if (id.toLowerCase() != requestedMediaSourceId.toLowerCase()) continue;
        final selection = _streamSelection(
          server,
          itemId,
          source,
          capabilities: capabilities,
          audioStreamIndex: audioStreamIndex,
          subtitleStreamIndex: subtitleStreamIndex,
          preferRemoteDirectSource: preferRemoteDirectSource,
          preferTranscode: preferTranscode,
          maxStreamingBitrate: maxStreamingBitrate,
          livePlaybackPreference: livePlaybackPreference,
        );
        if (selection == null) {
          _throwIfBitrateLimited(
            server,
            itemId,
            source,
            capabilities,
            audioStreamIndex,
            subtitleStreamIndex,
            preferRemoteDirectSource,
            preferTranscode,
            maxStreamingBitrate,
            livePlaybackPreference,
          );
          throw const PlaybackException('所选版本当前不可播放，请重新选择');
        }
        return _ResolvedMediaSource(source, selection);
      }
      throw const PlaybackException('服务器没有返回所选媒体版本');
    }

    if (mediaSourceFingerprint != null) {
      _ResolvedMediaSource? matched;
      var matchedScore = 0;
      for (final source in sources) {
        final candidate = _sourceFingerprint(source);
        if (candidate == null) continue;
        final score = mediaSourceFingerprint.matchScore(candidate);
        if (score <= matchedScore) continue;
        final selection = _streamSelection(
          server,
          itemId,
          source,
          capabilities: capabilities,
          audioStreamIndex: audioStreamIndex,
          subtitleStreamIndex: subtitleStreamIndex,
          preferRemoteDirectSource: preferRemoteDirectSource,
          preferTranscode: preferTranscode,
          maxStreamingBitrate: maxStreamingBitrate,
          livePlaybackPreference: livePlaybackPreference,
        );
        if (selection == null) continue;
        matched = _ResolvedMediaSource(source, selection);
        matchedScore = score;
      }
      if (matched != null) return matched;
    }

    // Preserve the server's ranking for the default while skipping a source
    // that has no endpoint compatible with this negotiated profile.
    for (final source in sources) {
      final selection = _streamSelection(
        server,
        itemId,
        source,
        capabilities: capabilities,
        audioStreamIndex: audioStreamIndex,
        subtitleStreamIndex: subtitleStreamIndex,
        preferRemoteDirectSource: preferRemoteDirectSource,
        preferTranscode: preferTranscode,
        maxStreamingBitrate: maxStreamingBitrate,
        livePlaybackPreference: livePlaybackPreference,
      );
      if (selection != null) return _ResolvedMediaSource(source, selection);
    }
    if (preferTranscode) {
      throw const PlaybackException('服务器未返回可用的转码地址');
    }
    for (final source in sources) {
      _throwIfBitrateLimited(
        server,
        itemId,
        source,
        capabilities,
        audioStreamIndex,
        subtitleStreamIndex,
        preferRemoteDirectSource,
        preferTranscode,
        maxStreamingBitrate,
        livePlaybackPreference,
      );
    }
    if (!preferRemoteDirectSource) {
      throw const PlaybackException('服务器未提供可用的备用播放地址');
    }
    throw const PlaybackException('当前媒体格式不受支持，服务器也没有提供转码流');
  }

  void _throwIfBitrateLimited(
    Server server,
    String itemId,
    Map<String, dynamic> source,
    DeviceProfileCapabilities? capabilities,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
    bool preferRemoteDirectSource,
    bool preferTranscode,
    int? maxStreamingBitrate,
    LivePlaybackPreference livePlaybackPreference,
  ) {
    final bitrate = _positiveInt(source['Bitrate']);
    if (preferTranscode ||
        maxStreamingBitrate == null ||
        bitrate == null ||
        bitrate <= maxStreamingBitrate ||
        (source['TranscodingUrl'] as String?)?.isNotEmpty == true) {
      return;
    }
    final direct = _streamSelection(
      server,
      itemId,
      source,
      capabilities: capabilities,
      audioStreamIndex: audioStreamIndex,
      subtitleStreamIndex: subtitleStreamIndex,
      preferRemoteDirectSource: preferRemoteDirectSource,
      preferTranscode: false,
      maxStreamingBitrate: null,
      livePlaybackPreference: livePlaybackPreference,
    );
    if (direct != null && direct.playMethod != 'Transcode') {
      throw PlaybackBitrateLimitException(bitrate, maxStreamingBitrate);
    }
  }

  PlaybackSourceFingerprint? _sourceFingerprint(
    Map<String, dynamic> mediaSource,
  ) {
    final streams = mediaSource['MediaStreams'] as List<dynamic>? ?? const [];
    final video = _streamOfType(streams, 'Video');
    final fingerprint = PlaybackSourceFingerprint(
      label: _firstToken([mediaSource['Name'], mediaSource['DisplayTitle']]),
      container: _container(
        mediaSource,
        mediaSource['DirectStreamUrl'] as String?,
      ),
      videoCodec: _firstToken([mediaSource['VideoCodec'], video?['Codec']]),
      width:
          (mediaSource['Width'] as num?)?.toInt() ??
          (video?['Width'] as num?)?.toInt(),
      height:
          (mediaSource['Height'] as num?)?.toInt() ??
          (video?['Height'] as num?)?.toInt(),
      bitDepth:
          (mediaSource['BitDepth'] as num?)?.toInt() ??
          (video?['BitDepth'] as num?)?.toInt(),
      videoRange: _firstToken([
        mediaSource['VideoRange'],
        video?['VideoRange'],
      ]),
    );
    return fingerprint.isEmpty ? null : fingerprint;
  }

  String? _sourceMimeType(Map<String, dynamic> mediaSource, String url) {
    final declared = <String>[
      '${mediaSource['Protocol'] ?? ''}',
      '${mediaSource['Container'] ?? ''}',
    ].map(_token).whereType<String>();
    if (declared.any(
      (value) => const {'hls', 'm3u', 'm3u8', 'mpegurl', 'applehttp'}
          .contains(value),
    )) {
      return 'application/x-mpegURL';
    }
    if (declared.any(
      (value) => const {'dash', 'mpd', 'mpeg-dash'}
          .contains(value),
    )) {
      return 'application/dash+xml';
    }
    final uri = Uri.tryParse(url);
    final path = (uri?.path ?? url).toLowerCase();
    if (path.endsWith('.m3u8') || path.endsWith('.m3u')) {
      return 'application/x-mpegURL';
    }
    if (path.endsWith('.mpd')) return 'application/dash+xml';
    return null;
  }

  _StreamSelection? _streamSelection(
    Server server,
    String itemId,
    Map<String, dynamic> mediaSource, {
    DeviceProfileCapabilities? capabilities,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
    required bool preferRemoteDirectSource,
    required bool preferTranscode,
    int? maxStreamingBitrate,
    required LivePlaybackPreference livePlaybackPreference,
  }) {
    final mediaSourceId = mediaSource['Id'] as String? ?? '';
    final directStreamUrl = mediaSource['DirectStreamUrl'] as String?;
    final transcodingUrl = mediaSource['TranscodingUrl'] as String?;
    final supportsDirectPlay = mediaSource['SupportsDirectPlay'] == true;
    final supportsDirectStream = mediaSource['SupportsDirectStream'] == true;
    final supportsTranscoding =
        mediaSource['SupportsTranscoding'] as bool? ?? false;
    final isLive =
        mediaSource['IsInfiniteStream'] == true ||
        (mediaSource['LiveStreamId'] as String?)?.isNotEmpty == true;
    final preferLiveDirect =
        isLive && livePlaybackPreference == LivePlaybackPreference.preferDirect;
    final preferLiveTranscode =
        isLive &&
        livePlaybackPreference == LivePlaybackPreference.preferTranscode;
    final hasDirectStreamUrl = directStreamUrl?.isNotEmpty == true;
    final hasTranscodingUrl = transcodingUrl?.isNotEmpty == true;
    final serverPlayMethod = _token(mediaSource['DefaultPlayMethod']);
    final transcodingReasons = _transcodingReasons(mediaSource);
    final bitrate = _positiveInt(mediaSource['Bitrate']);
    final requiresVideoTranscode =
        preferTranscode ||
        (!preferLiveDirect &&
            (transcodingReasons.any(_requiresVideoTranscode) ||
                (maxStreamingBitrate != null &&
                    bitrate != null &&
                    bitrate > maxStreamingBitrate)));
    final isRemoteDirectSource =
        _isRemoteMediaSource(mediaSource) ||
        _isEmyaRedirectSource(directStreamUrl);
    final allowDirectSource = !isRemoteDirectSource || preferRemoteDirectSource;
    final directSourceCompatible =
        capabilities == null ||
        _supportsDirectSource(
          mediaSource,
          capabilities,
          directStreamUrl: directStreamUrl,
          audioStreamIndex: audioStreamIndex,
          subtitleStreamIndex: subtitleStreamIndex,
        );
    final directSourceUsable = directSourceCompatible;
    if (preferTranscode || preferLiveTranscode) {
      if (hasTranscodingUrl) {
        return _StreamSelection(transcodingUrl!, 'Transcode');
      }
      if (preferLiveTranscode) {
        // “优先”不是强制：直播服务器没有转码地址时继续尝试直链。
      } else {
        _recordRejectedSource(
          mediaSource,
          preferTranscode: true,
          directSourceCompatible: directSourceCompatible,
          allowDirectSource: allowDirectSource,
          isRemoteDirectSource: isRemoteDirectSource,
          hasDirectStreamUrl: hasDirectStreamUrl,
          hasTranscodingUrl: hasTranscodingUrl,
          audioStreamIndex: audioStreamIndex,
          subtitleStreamIndex: subtitleStreamIndex,
        );
        return null;
      }
    }
    if (serverPlayMethod == 'transcode' && hasTranscodingUrl) {
      return _StreamSelection(transcodingUrl!, 'Transcode');
    }
    if (serverPlayMethod == 'directstream' &&
        !requiresVideoTranscode &&
        hasDirectStreamUrl &&
        allowDirectSource) {
      return _StreamSelection(
        directStreamUrl!,
        'DirectStream',
        isRemoteDirectSource: isRemoteDirectSource,
      );
    }
    if (supportsDirectPlay &&
        !requiresVideoTranscode &&
        directSourceUsable &&
        allowDirectSource) {
      // Emya's STRM source can expose both the provider URL in Path and its
      // authenticated server redirect in DirectStreamUrl. The redirect is
      // the negotiated playback endpoint: it preserves the server session,
      // Range handling and the server-side transcode fallback.
      if (directStreamUrl?.isNotEmpty == true && isRemoteDirectSource) {
        return _StreamSelection(
          directStreamUrl!,
          'DirectStream',
          isRemoteDirectSource: true,
        );
      }
      final remoteSource = preferRemoteDirectSource
          ? _remoteDirectSourceUrl(mediaSource)
          : null;
      if (remoteSource != null) {
        return _StreamSelection(
          remoteSource,
          'DirectPlay',
          isRemoteDirectSource: true,
        );
      }
      // A negotiated DirectStreamUrl is the server's explicit playback
      // endpoint. Some Emby-compatible servers expose it alongside
      // SupportsDirectPlay and do not implement the generic /Videos/{id}/stream
      // route, so preserve that endpoint before constructing a fallback URL.
      if (directStreamUrl?.isNotEmpty == true) {
        return _StreamSelection(
          directStreamUrl!,
          'DirectStream',
          isRemoteDirectSource:
              _isRemoteMediaSource(mediaSource) ||
              _isEmyaRedirectSource(directStreamUrl),
        );
      }
      return _StreamSelection(
        _fallbackStreamUrl(
          server,
          itemId,
          mediaSourceId,
          mediaSource['Container'] as String?,
          protocol: mediaSource['Protocol'],
          eTag: mediaSource['ETag'],
        ),
        'DirectPlay',
      );
    }
    if (supportsDirectStream &&
        !requiresVideoTranscode &&
        directSourceUsable &&
        allowDirectSource &&
        hasDirectStreamUrl) {
      return _StreamSelection(
        directStreamUrl!,
        'DirectStream',
        isRemoteDirectSource: isRemoteDirectSource,
      );
    }
    // A server fallback may deliberately disable the remote provider URL.
    // When the response does not expose that URL at all, retain the server's
    // canonical stream route instead of discarding an otherwise usable source.
    // If DirectStreamUrl is present, do not reconstruct it: for Emya this
    // would select the same original.strm redirect that just failed.
    if (!allowDirectSource &&
        supportsDirectPlay &&
        directStreamUrl?.isNotEmpty != true) {
      return _StreamSelection(
        _fallbackStreamUrl(
          server,
          itemId,
          mediaSourceId,
          mediaSource['Container'] as String?,
          protocol: mediaSource['Protocol'],
          eTag: mediaSource['ETag'],
        ),
        'DirectPlay',
      );
    }
    if (!requiresVideoTranscode &&
        directSourceCompatible &&
        allowDirectSource &&
        !hasDirectStreamUrl &&
        !hasTranscodingUrl) {
      // The static endpoint is an explicit terminal direct-play route for
      // servers that omit negotiated URL fields. It never represents a
      // transcode, regardless of the capability flags in the response.
      return _StreamSelection(
        _fallbackStreamUrl(
          server,
          itemId,
          mediaSourceId,
          mediaSource['Container'] as String?,
          protocol: mediaSource['Protocol'],
          eTag: mediaSource['ETag'],
        ),
        'DirectPlay',
      );
    }
    if (hasTranscodingUrl && (supportsTranscoding || requiresVideoTranscode)) {
      return _StreamSelection(transcodingUrl!, 'Transcode');
    }
    _recordRejectedSource(
      mediaSource,
      preferTranscode: false,
      directSourceCompatible: directSourceCompatible,
      allowDirectSource: allowDirectSource,
      isRemoteDirectSource: isRemoteDirectSource,
      hasDirectStreamUrl: hasDirectStreamUrl,
      hasTranscodingUrl: hasTranscodingUrl,
      audioStreamIndex: audioStreamIndex,
      subtitleStreamIndex: subtitleStreamIndex,
    );
    return null;
  }

  Set<String> _transcodingReasons(Map<String, dynamic> mediaSource) {
    final raw =
        mediaSource['TranscodingReasons'] ?? mediaSource['TranscodeReasons'];
    return raw is List
        ? raw.whereType<String>().map(_token).whereType<String>().toSet()
        : const {};
  }

  bool _requiresVideoTranscode(String reason) =>
      const {
        'videocodecnotsupported',
        'videocodecprofileunsupported',
        'videolevelnotsupported',
        'videobitdepthnotsupported',
        'videoframeratenotsupported',
        'videorangenotsupported',
        'refframesnotsupported',
        'anamorphicvideonotsupported',
        'interlacedvideonotsupported',
        'containerbitratelimitexceeded',
        'resolutionnotsupported',
        'bitratelimitexceeded',
      }.contains(
        reason.replaceAll('_', '').replaceAll('-', '').replaceAll(' ', ''),
      );

  void _recordRejectedSource(
    Map<String, dynamic> mediaSource, {
    required bool preferTranscode,
    required bool directSourceCompatible,
    required bool allowDirectSource,
    required bool isRemoteDirectSource,
    required bool hasDirectStreamUrl,
    required bool hasTranscodingUrl,
    required int? audioStreamIndex,
    required int? subtitleStreamIndex,
  }) {
    final streams = mediaSource['MediaStreams'] as List<dynamic>? ?? const [];
    final video = _streamOfType(streams, 'Video');
    final audio = _selectedStream(streams, 'Audio', audioStreamIndex);
    final subtitle = _selectedStream(streams, 'Subtitle', subtitleStreamIndex);
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'playback_source_rejected',
      fields: {
        'prefer_transcode': preferTranscode,
        'direct_compatible': directSourceCompatible,
        'allow_direct': allowDirectSource,
        'remote_direct': isRemoteDirectSource,
        'has_direct_url': hasDirectStreamUrl,
        'has_transcode_url': hasTranscodingUrl,
        'supports_direct_play': mediaSource['SupportsDirectPlay'],
        'supports_direct_stream': mediaSource['SupportsDirectStream'],
        'supports_transcoding': mediaSource['SupportsTranscoding'],
        'default_play_method': mediaSource['DefaultPlayMethod'],
        'transcoding_reasons': PlaybackDiagnostic.safeTranscodingReasons(
          _transcodingReasons(mediaSource),
        ).join(', '),
        'container': mediaSource['Container'],
        'video_codec': mediaSource['VideoCodec'],
        'audio_codec': mediaSource['AudioCodec'],
        'stream_video_codec': video?['Codec'],
        'stream_audio_codec': audio?['Codec'],
        'subtitle_codec': subtitle?['Codec'],
        'subtitle_external': subtitle?['IsExternal'],
        'subtitle_index': subtitle?['Index'],
        'subtitle_delivery': subtitle?['DeliveryUrl'] != null,
        'subtitle_delivery_format': _subtitleCodecFromDeliveryUrl(
          subtitle?['DeliveryUrl'],
        ),
      },
    );
  }

  bool _supportsDirectSource(
    Map<String, dynamic> mediaSource,
    DeviceProfileCapabilities capabilities, {
    required String? directStreamUrl,
    required int? audioStreamIndex,
    required int? subtitleStreamIndex,
  }) {
    // Remote providers do not expose reliable codec metadata in the Emby
    // source object. Preserve their negotiated URL and required headers.
    if (_isRemoteMediaSource(mediaSource)) return true;
    final profiles = capabilities.directPlayProfiles
        .where((profile) => _token(profile['Type']) == 'video')
        .toList(growable: false);
    if (profiles.isEmpty) return true;

    final streams = mediaSource['MediaStreams'] as List<dynamic>? ?? const [];
    final video = _streamOfType(streams, 'Video');
    final audio = _selectedStream(streams, 'Audio', audioStreamIndex);
    final subtitle = subtitleStreamIndex == null
        ? null
        : _selectedStream(streams, 'Subtitle', subtitleStreamIndex);
    final container = mediaSource['Container'] is String
        ? _container(mediaSource, directStreamUrl)
        : video == null
        ? null
        : _container(mediaSource, directStreamUrl);
    final videoCodec = _firstToken([
      mediaSource['VideoCodec'],
      video?['Codec'],
    ]);
    final audioCodec = _firstToken([
      if (audioStreamIndex != null &&
          (audio?['Index'] as num?)?.toInt() == audioStreamIndex)
        audio?['Codec'],
      mediaSource['AudioCodec'],
      audio?['Codec'],
    ]);
    final videoMatches = profiles.any(
      (profile) =>
          _matches(profile['Container'], container) &&
          _matches(profile['VideoCodec'], videoCodec) &&
          _matches(profile['AudioCodec'], audioCodec),
    );
    if (!videoMatches) return false;

    if (subtitle == null) return true;
    final subtitleCodec = _firstToken([
      _subtitleCodecFromDeliveryUrl(subtitle['DeliveryUrl']),
      subtitle['Codec'],
    ]);
    if (subtitleCodec == null) return true;
    final hasDeliveryUrl = switch (subtitle['DeliveryUrl']) {
      final String value => value.trim().isNotEmpty,
      _ => false,
    };
    final canDeliverExternally =
        subtitle['IsExternal'] == true ||
        hasDeliveryUrl ||
        (subtitle['Index'] is num && _subtitleExtension(subtitleCodec) != null);
    if (canDeliverExternally &&
        capabilities.subtitleProfiles.any(
          (profile) =>
              _matches(profile['Format'], subtitleCodec) &&
              _subtitleMethodMatches(profile['Method'], 'external'),
        )) {
      return true;
    }
    if (subtitle['IsExternal'] == true) return false;
    return capabilities.subtitleProfiles.any(
      (profile) =>
          _matches(profile['Format'], subtitleCodec) &&
          _subtitleMethodMatches(profile['Method'], 'embed'),
    );
  }

  bool _subtitleMethodMatches(Object? value, String requiredMethod) {
    final method = _token(value);
    if (method == requiredMethod) return true;
    // Emby's wire value is "Embed"; some clients expose the same mode as
    // "embedded" after converting it to a UI label.
    return requiredMethod == 'embed' && method == 'embedded';
  }

  Map<String, dynamic>? _streamOfType(List<dynamic> streams, String type) =>
      _selectedStream(streams, type, null);

  Map<String, dynamic>? _selectedStream(
    List<dynamic> streams,
    String type,
    int? index,
  ) {
    final values = streams
        .whereType<Map<String, dynamic>>()
        .where((stream) => stream['Type'] == type)
        .toList(growable: false);
    if (index != null) {
      for (final stream in values) {
        if ((stream['Index'] as num?)?.toInt() == index) return stream;
      }
    }
    for (final stream in values) {
      if (stream['IsDefault'] == true) return stream;
    }
    return values.isEmpty ? null : values.first;
  }

  String? _container(Map<String, dynamic> mediaSource, String? url) {
    final sourceContainer = _firstToken([mediaSource['Container']]);
    if (sourceContainer != null) return sourceContainer;
    final path = Uri.tryParse(url ?? '')?.path ?? url ?? '';
    final dot = path.lastIndexOf('.');
    return dot < 0 ? null : _token(path.substring(dot + 1));
  }

  String? _firstToken(Iterable<Object?> values) {
    for (final value in values) {
      final token = _token(value);
      if (token != null) return token;
    }
    return null;
  }

  bool _matches(Object? allowed, String? value) {
    if (value == null) return true;
    final values = switch (allowed) {
      String raw => raw.split(','),
      Iterable<Object?> raw => raw.map((entry) => '$entry'),
      _ => const <String>[],
    };
    final normalized = values.map(_token).whereType<String>();
    if (normalized.isEmpty) return true;
    return normalized.contains(value);
  }

  String? _token(Object? value) {
    if (value is! String) return null;
    final normalized = value.trim().toLowerCase();
    return normalized.isEmpty ? null : normalized;
  }

  String? _subtitleCodecFromDeliveryUrl(Object? deliveryUrl) {
    if (deliveryUrl is! String) return null;
    final path = Uri.tryParse(deliveryUrl)?.path ?? deliveryUrl;
    final dot = path.lastIndexOf('.');
    return dot < 0 ? null : path.substring(dot + 1);
  }

  String? _remoteDirectSourceUrl(Map<String, dynamic> mediaSource) {
    final path = mediaSource['Path'] as String?;
    final uri = path == null ? null : Uri.tryParse(path);
    return uri != null && _isHttpUrl(uri) ? path : null;
  }

  bool _isRemoteMediaSource(Map<String, dynamic> mediaSource) {
    if (mediaSource['IsRemote'] == true) return true;
    final path = mediaSource['Path'] as String?;
    final uri = Uri.tryParse(path ?? '');
    final value = (uri?.path ?? path ?? '').trim().toLowerCase();
    return value.endsWith('.strm');
  }

  /// Emya exposes remote STRM media through this trusted server endpoint,
  /// which then redirects the media request to its provider. Treat it as a
  /// remote direct source so a first-open failure can request a transcode.
  bool _isEmyaRedirectSource(String? value) {
    if (value == null || value.trim().isEmpty) return false;
    final segments = Uri.tryParse(value)?.pathSegments;
    return segments != null &&
        segments.length >= 3 &&
        segments[segments.length - 3].toLowerCase() == 'videos' &&
        segments.last.toLowerCase() == 'original.strm';
  }

  Map<String, String> _requiredMediaHeaders(Map<String, dynamic> source) {
    final raw = source['RequiredHttpHeaders'];
    if (raw is! Map) return const {};
    return Map.fromEntries(
      raw.entries
          .where((entry) => entry.key is String && entry.value is String)
          .map(
            (entry) => MapEntry(
              (entry.key as String).trim(),
              (entry.value as String).trim(),
            ),
          )
          .where((entry) => entry.key.isNotEmpty && entry.value.isNotEmpty)
          .where(
            (entry) =>
                entry.key.toLowerCase() != 'x-emby-token' &&
                entry.key.toLowerCase() != 'x-emby-authorization' &&
                entry.key.toLowerCase() != 'user-agent',
          ),
    );
  }

  ExternalSubtitle? _externalSubtitle(
    Server server,
    String itemId,
    String mediaSourceId,
    Map<String, dynamic> stream,
  ) {
    final deliveryUrl = stream['DeliveryUrl'] as String?;
    final codec = _subtitleCodec(deliveryUrl) ?? stream['Codec'] as String?;
    final path = deliveryUrl?.isNotEmpty == true
        ? deliveryUrl!
        : _fallbackSubtitleUrl(itemId, mediaSourceId, stream['Index'], codec);
    if (path == null) return null;
    final url = _authenticatedUrl(server, _withStreamPrefix(server, path));
    if (!_isHttpUrl(url)) return null;
    return ExternalSubtitle(
      url: url,
      label:
          stream['DisplayTitle'] as String? ??
          stream['Language'] as String? ??
          '外挂字幕',
      codec: codec,
      streamIndex: (stream['Index'] as num?)?.toInt(),
    );
  }

  String? _fallbackSubtitleUrl(
    String itemId,
    String mediaSourceId,
    Object? index,
    String? codec,
  ) {
    final extension = _subtitleExtension(codec);
    if (index is! num || extension == null) return null;
    return '/Videos/$itemId/$mediaSourceId/Subtitles/${index.toInt()}/0/Stream.$extension';
  }

  String? _subtitleExtension(String? codec) => switch (codec?.toLowerCase()) {
    'srt' || 'subrip' => 'srt',
    'vtt' || 'webvtt' => 'vtt',
    'ass' || 'ssa' => 'ass',
    'smi' || 'sami' => 'smi',
    'sub' || 'microdvd' => 'sub',
    'pgs' || 'sup' || 'pgssub' || 'hdmv_pgs_subtitle' => 'sup',
    _ => null,
  };

  String? _subtitleCodec(String? path) {
    final extension = Uri.tryParse(path ?? '')?.path
        .split('.')
        .last
        .toLowerCase();
    return switch (extension) {
      'srt' || 'subrip' => 'srt',
      'vtt' || 'webvtt' => 'vtt',
      'ass' || 'ssa' => 'ass',
      'smi' || 'sami' => 'smi',
      'sub' => 'sub',
      'pgs' || 'sup' => 'sup',
      _ => null,
    };
  }

  Uri _authenticatedUrl(Server server, String path) {
    final uri = Uri.parse(path.trim());
    final serverUri = Uri.parse(server.url.trim());
    final absolute = uri.hasScheme
        ? (_isTrustedServerUrl(server, uri)
              ? _withServerBasePath(serverUri, uri)
              : uri)
        : _joinServerPath(serverUri, uri);
    if (!_isTrustedServerUrl(server, absolute)) {
      return absolute;
    }
    if (server.kind == ServerKind.jellyfin &&
        absolute.queryParameters.containsKey('api_key') &&
        !absolute.queryParameters.containsKey('ApiKey')) {
      final query = Map<String, String>.from(absolute.queryParameters)
        ..remove('api_key')
        ..['ApiKey'] = server.token;
      return absolute.replace(queryParameters: query);
    }
    if (absolute.queryParameters.containsKey('ApiKey') ||
        absolute.queryParameters.containsKey('api_key')) {
      return absolute;
    }
    final tokenParameter = server.kind == ServerKind.jellyfin
        ? 'ApiKey'
        : 'api_key';
    return absolute.replace(
      queryParameters: {
        ...absolute.queryParameters,
        tokenParameter: server.token,
      },
    );
  }

  Uri _joinServerPath(Uri serverUri, Uri relative) => serverUri.replace(
    path: _joinUrlPath(serverUri.path, relative.path),
    query: relative.hasQuery ? relative.query : null,
    fragment: relative.hasFragment ? relative.fragment : null,
  );

  Uri _withServerBasePath(Uri serverUri, Uri candidate) {
    final path = _joinUrlPath(serverUri.path, candidate.path);
    return path == candidate.path ? candidate : candidate.replace(path: path);
  }

  String _joinUrlPath(String basePath, String candidatePath) {
    final base = _normalizedUrlPath(basePath, trimTrailing: true);
    final candidate = _normalizedUrlPath(candidatePath);
    if (base.isEmpty) return candidate.isEmpty ? '/' : candidate;
    if (candidate.isEmpty ||
        candidate == base ||
        candidate.startsWith('$base/')) {
      return candidate.isEmpty ? base : candidate;
    }
    return '$base/${candidate.substring(1)}';
  }

  String _normalizedUrlPath(String path, {bool trimTrailing = false}) {
    var normalized = path.trim();
    if (normalized.isEmpty || normalized == '/') return '';
    normalized = '/${normalized.replaceFirst(RegExp(r'^/+'), '')}';
    if (trimTrailing) normalized = normalized.replaceFirst(RegExp(r'/+$'), '');
    return normalized == '/' ? '' : normalized;
  }

  bool _isTrustedServerUrl(Server server, Uri url) {
    final serverUrl = Uri.tryParse(server.url);
    return serverUrl != null &&
        _isHttpUrl(serverUrl) &&
        _isHttpUrl(url) &&
        url.scheme.toLowerCase() == serverUrl.scheme.toLowerCase() &&
        url.host.toLowerCase() == serverUrl.host.toLowerCase() &&
        url.port == serverUrl.port;
  }

  bool _isHttpUrl(Uri url) {
    final scheme = url.scheme.toLowerCase();
    return scheme == 'http' || scheme == 'https';
  }

  String _withStreamPrefix(Server server, String path) {
    final prefix = server.streamUrlPrefix;
    final uri = Uri.tryParse(path);
    if (prefix.isEmpty || uri == null) return path;
    final normalizedPrefix = '/${prefix.replaceAll(RegExp(r'^/+|/+$'), '')}';
    if (!uri.hasScheme) {
      return path.startsWith(normalizedPrefix)
          ? path
          : '$normalizedPrefix/${path.replaceFirst(RegExp(r'^/+'), '')}';
    }
    if (!_isTrustedServerUrl(server, uri)) return path;
    final serverUri = Uri.tryParse(server.url);
    if (serverUri == null) return path;
    final serverPath = _normalizedUrlPath(serverUri.path, trimTrailing: true);
    final relativePath = serverPath.isEmpty
        ? uri.path
        : uri.path.toLowerCase().startsWith('${serverPath.toLowerCase()}/')
        ? uri.path.substring(serverPath.length)
        : null;
    if (relativePath == null || relativePath.isEmpty) return path;
    if (relativePath.toLowerCase().startsWith(
      '${normalizedPrefix.toLowerCase()}/',
    )) {
      return path;
    }
    return uri
        .replace(
          path: _joinUrlPath(serverUri.path, '$normalizedPrefix$relativePath'),
        )
        .toString();
  }

  String _fallbackStreamUrl(
    Server server,
    String itemId,
    String mediaSourceId,
    String? container, {
    Object? protocol,
    Object? eTag,
  }) {
    final isFnos = _token(protocol) == 'fnos';
    final normalizedContainer = container?.trim() ?? '';
    final extension = normalizedContainer.isEmpty
        ? ''
        : '.${isFnos ? normalizedContainer.toUpperCase() : normalizedContainer}';
    final queryParameters = <String, String>{
      isFnos ? 'Static' : 'static': 'true',
      if (mediaSourceId.trim().isNotEmpty)
        (isFnos ? 'MediaSourceId' : 'mediaSourceId'): mediaSourceId.trim(),
      if (server.deviceId.trim().isNotEmpty)
        (isFnos ? 'DeviceId' : 'deviceId'): server.deviceId.trim(),
      if (eTag is String && eTag.trim().isNotEmpty) 'Tag': eTag.trim(),
    };
    final path =
        '${isFnos ? '/emby/videos' : '/Videos'}/$itemId/stream$extension';
    return Uri(path: path, queryParameters: queryParameters).toString();
  }

  int? _contentLengthFor(Object? value) {
    final bytes = (value as num?)?.toInt();
    return bytes != null && bytes > 0 ? bytes : null;
  }

  int? _positiveInt(Object? value) {
    final number = (value as num?)?.toInt();
    return number != null && number > 0 ? number : null;
  }

  String? _videoHdrFormat(
    Map<String, dynamic> mediaSource,
    Map<String, dynamic> videoStream,
  ) {
    final values = <Object?>[
      mediaSource['VideoRange'],
      videoStream['VideoRange'],
      mediaSource['ColorTransfer'],
      videoStream['ColorTransfer'],
    ].whereType<String>().map((value) => value.trim().toLowerCase());
    for (final value in values) {
      if (value.contains('dolby')) return 'Dolby Vision';
      if (value.contains('hlg') || value.contains('b67')) return 'HLG';
      if (value.contains('hdr10+') || value.contains('hdr10plus')) {
        return 'HDR10+';
      }
      if (value.contains('hdr') ||
          value.contains('pq') ||
          value.contains('2084')) {
        return 'HDR10';
      }
      if (value == 'sdr') return 'SDR';
    }
    return null;
  }
}

class _StreamSelection {
  const _StreamSelection(
    this.url,
    this.playMethod, {
    this.isRemoteDirectSource = false,
  });

  final String url;
  final String playMethod;
  final bool isRemoteDirectSource;
}

class _ResolvedMediaSource {
  const _ResolvedMediaSource(this.source, this.selection);

  final Map<String, dynamic> source;
  final _StreamSelection selection;
}
