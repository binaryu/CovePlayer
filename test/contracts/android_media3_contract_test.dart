import 'dart:io';

import 'package:cove_player/player/platform_channel_contract.dart';
import 'package:flutter_test/flutter_test.dart';

String _media3Sources() {
  const base = 'android/app/src/main/kotlin/com/coveplayer/app';
  return [
    'MainActivity.kt',
    'Media3PlatformView.kt',
    'Media3Playback.kt',
    'Media3DataSources.kt',
  ].map((name) => File('$base/$name').readAsStringSync()).join('\n');
}

void main() {
  test('Android Media3 binds every event path to the AndroidView session', () {
    final dartView = File('lib/player/media3_video.dart').readAsStringSync();
    final activity = _media3Sources();

    expect(dartView, contains("'sessionId': widget.sessionId"));
    expect(
      activity,
      contains('val sessionId = parameters["sessionId"] as? String ?: ""'),
    );
    expect(
      activity,
      contains(
        'private fun emit(player: ExoPlayer, session: PlayerSession, event: Map<String, Any?>)',
      ),
    );
    expect(activity, contains('"sessionId" to session.id'));
    expect(activity, contains('private fun startPlaybackSnapshots'));
    expect(activity, contains('private fun scheduleRetry'));
    expect(activity, contains('isCurrentSession(player, session)'));
  });

  test('Android Media3 forwards LiveStreamId into shared report payloads', () {
    final activity = _media3Sources();
    final service = File(
      'android/app/src/main/kotlin/com/coveplayer/app/PlaybackService.kt',
    ).readAsStringSync();

    expect(
      activity,
      contains('liveStreamId = it["liveStreamId"] as? String ?: ""'),
    );
    expect(activity, contains('isEmby = it["isEmby"] as? Boolean ?: false'));
    expect(service, contains('val liveStreamId: String'));
    expect(service, contains('val isEmby: Boolean'));
    expect(service, contains('put("LiveStreamId", context.liveStreamId)'));
    expect(service, contains('ROUTE_FALLBACK_CODES'));
    expect(service, contains(r'"$root/emby"'));
  });

  test('Android Media3 makes offline playback cache-only', () {
    final activity = _media3Sources();

    expect(
      activity,
      contains(
        'if (offlineOnly) OfflineCacheOnlyDataSourceFactory() else upstreamFactory',
      ),
    );
    expect(activity, contains('private class OfflineCacheOnlyDataSource'));
    expect(activity, contains('throw OfflineCacheMissException()'));
    expect(
      activity,
      contains(
        'if (offlineOnly) setFlags(CacheDataSource.FLAG_BLOCK_ON_CACHE)',
      ),
    );
  });

  test('Android Media3 isolates remote media headers from subtitles', () {
    final dartView = File('lib/player/media3_video.dart').readAsStringSync();
    final activity = _media3Sources();

    expect(dartView, contains("'headers': widget.source.headers"));
    expect(dartView, contains("'mediaHeaders': widget.source.requestHeaders"));
    expect(activity, contains('mediaHeaders: Map<String, String>'));
    expect(
      activity,
      contains('thumbnailHeaders = CoveNetworkPolicy.withUserAgent(headers)'),
    );
    expect(activity, contains('headers = mediaHeaders'));
    expect(activity, contains('private class PrimaryMediaHeadersDataSource'));
    expect(activity, contains('DefaultDataSource.Factory('));
    expect(
      activity,
      contains(
        'PrimaryMediaHeadersDataSourceFactory(\n                primaryUrl = url',
      ),
    );
    expect(activity, contains('dataSpec.uri.toString() == primaryUrl'));
    expect(activity, contains('setAllowCrossProtocolRedirects(true)'));
    expect(activity, contains('http?.clearAllRequestProperties()'));
    expect(activity, contains('setUserAgent(CoveNetworkPolicy.USER_AGENT)'));
    expect(
      activity,
      contains(
        'http.setRequestProperty("User-Agent", CoveNetworkPolicy.USER_AGENT)',
      ),
    );
    expect(
      activity,
      contains('HashMap(CoveNetworkPolicy.withUserAgent(headers))'),
    );
    final downloadManager = File(
      'android/app/src/main/kotlin/com/coveplayer/app/OfflineDownloadManager.kt',
    ).readAsStringSync();
    expect(
      downloadManager,
      contains('CoveNetworkPolicy.withUserAgent(defaultRequestProperties)'),
    );
    expect(
      downloadManager,
      contains('CoveNetworkPolicy.withUserAgent(headersFor(dataSpec.key))'),
    );
    expect(
      activity,
      contains(
        'MediaItem.SubtitleConfiguration.Builder(android.net.Uri.parse(subtitle.url))',
      ),
    );
    expect(
      activity,
      isNot(
        contains(
          'SubtitleConfiguration.Builder(android.net.Uri.parse(subtitle.url))\n                            .setHttpRequestHeaders',
        ),
      ),
    );
  });

  test(
    'Android Media3 applies detail-page track choices on first track load',
    () {
      final dartView = File('lib/player/media3_video.dart').readAsStringSync();
      final activity = _media3Sources();
      final contract = File(
        'lib/player/platform_channel_contract.dart',
      ).readAsStringSync();

      expect(
        dartView,
        contains("'initialAudioStreamIndex': widget.initialAudioStreamIndex"),
      );
      expect(
        dartView,
        contains(
          "'initialSubtitleStreamIndex': widget.initialSubtitleStreamIndex",
        ),
      );
      expect(
        dartView,
        contains("'initialSubtitleDisabled': widget.initialSubtitleDisabled"),
      );
      expect(contract, contains("'initialAudioStreamIndex'"));
      expect(contract, contains("'initialSubtitleStreamIndex'"));
      expect(contract, contains("'initialSubtitleDisabled'"));
      expect(activity, contains('applyInitialTrackSelection'));
      expect(activity, contains('.setTrackTypeDisabled(trackType, true)'));
      expect(activity, contains('requested.label?.equals(format.label'));
      expect(activity, contains('requested.language?.equals(format.language'));
      expect(activity, contains('.setTrackTypeDisabled(trackType, false)'));
      expect(
        activity,
        contains('builder.setTrackTypeDisabled(trackType, true)'),
      );
      expect(activity, contains('emitCurrentTracks()'));
    },
  );

  test(
    'Android Media3 keeps finite VOD seekable when the source omits a hint',
    () {
      final activity = _media3Sources();

      expect(
        activity,
        contains('private fun canSeek(player: ExoPlayer): Boolean'),
      );
      expect(activity, contains('!player.isCurrentMediaItemDynamic'));
      expect(activity, contains('"canSeek" to canSeek(player)'));
    },
  );

  test('Android Media3 maps bitmap subtitle codecs explicitly', () {
    final activity = _media3Sources();

    expect(activity, contains('"pgs", "sup", "pgssub", "hdmv_pgs_subtitle" -> "application/pgs"'));
    expect(activity, contains('"ass", "ssa" -> "text/x-ssa"'));
    expect(activity, contains('subtitleMimeTypeForUrl(subtitle.url)'));
  });

  test('Android Media3 bounds retries and forwards error categories', () {
    final activity = _media3Sources();

    expect(activity, contains('private const val MAX_NETWORK_RETRIES = 2'));
    expect(activity, contains('retryAttempts < MAX_NETWORK_RETRIES'));
    expect(
      RegExp(r'"category" to playbackError\.category').allMatches(activity),
      hasLength(2),
    );
    expect(
      RegExp(r'"stage" to playbackError\.stage').allMatches(activity),
      hasLength(2),
    );
    for (final category in [
      'authentication',
      'forbidden',
      'stream_expired',
      'server_busy',
      'server_unavailable',
      'network',
      'decoder',
      'unknown',
      'subtitle',
      'transcode',
    ]) {
      expect(activity, matches(RegExp('PlayerError\\(\\s*"$category"')));
    }
    expect(activity, contains('private fun hasSubtitleCause'));
    expect(activity, contains('"server-transcode"'));
    expect(
      activity,
      contains('if (!isCurrentSession(player, session) || retryTask !== this)'),
    );
  });

  test('Android Media3 waits for connectivity without unbounded loading', () {
    final activity = _media3Sources();

    expect(activity, contains('registerDefaultNetworkCallback(callback, retryHandler)'));
    expect(activity, contains('override fun onAvailable(network: Network)'));
    expect(activity, contains('!hasDefaultNetwork(context)'));
    expect(activity, contains('return manager.activeNetwork != null'));
    expect(activity, contains('NETWORK_WAIT_TIMEOUT_MS = 30_000L'));
    expect(activity, contains('cancelNetworkRetry()'));
    expect(activity, contains('MAX_NETWORK_RETRIES = 2'));
  });

  test('Android Media3 emits only declared playback inspector metrics', () {
    final activity = _media3Sources();

    expect(activity, contains('player.addAnalyticsListener'));
    expect(activity, contains('onVideoDecoderInitialized'));
    expect(activity, contains('onAudioDecoderInitialized'));
    expect(activity, contains('onDroppedVideoFrames'));
    expect(activity, contains('val videoFormat = player.videoFormat'));
    expect(activity, contains('val audioFormat = player.audioFormat'));
    expect(activity, isNot(contains('"url" to playbackError')));
    expect(activity, isNot(contains('safeUrl')));
    for (final field in [
      'videoCodec',
      'audioCodec',
      'videoWidth',
      'videoHeight',
      'videoFrameRate',
      'videoDecoder',
      'audioDecoder',
      'droppedFrames',
      'audioSampleRate',
      'audioChannels',
    ]) {
      expect(CovePlatformChannels.media3SnapshotFields, contains(field));
      expect(activity, contains('"$field"'));
    }
  });

  test(
    'PlaybackService stops only its active reporter before player release',
    () {
      final service = File(
        'android/app/src/main/kotlin/com/coveplayer/app/PlaybackService.kt',
      ).readAsStringSync();

      expect(service, contains('instance = this'));
      expect(service, contains('if (instance === this) instance = null'));
      expect(
        service,
        contains('private fun stopPlayback(expectedPlayer: Player?)'),
      );
      expect(
        service,
        contains(
          'if (expectedPlayer != null && activePlayer !== expectedPlayer) return',
        ),
      );
      expect(service, contains('reporter?.stop(reportStopped = true)'));
      expect(service, contains('service?.stopPlayback(player)'));
      expect(
        service,
        contains('if (service == null) context.stopService(intent(context))'),
      );
    },
  );

  test(
    'PiP lifecycle is reported through the existing Media3 event session',
    () {
      final activity = _media3Sources();
      expect(activity, contains('onPictureInPictureModeChanged'));
      expect(activity, contains('emitPictureInPictureState'));
      expect(activity, contains('"type" to "pip"'));
    },
  );
}
