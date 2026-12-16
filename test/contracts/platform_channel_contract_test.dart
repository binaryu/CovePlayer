import 'dart:io';

import 'package:cove_player/player/platform_channel_contract.dart';
import 'package:flutter_test/flutter_test.dart';

import 'player_library_source.dart';

void main() {
  final media3Video = _projectFile('lib/player/media3_video.dart');
  final playerPage = readPlayerLibrary();
  final offlineDownloads = _projectFile(
    'lib/features/player/offline_download.dart',
  );
  const native = 'android/app/src/main/kotlin/com/coveplayer/app';
  final mainActivity = _projectFile('$native/MainActivity.kt');
  final activity = [
    mainActivity,
    _projectFile('$native/Media3Playback.kt'),
    _projectFile('$native/Media3PlatformView.kt'),
    _projectFile('$native/Media3DataSources.kt'),
    _projectFile('$native/CovePlatformChannels.kt'),
  ].join('\n');
  final offlineManager = _projectFile(
    'android/app/src/main/kotlin/com/coveplayer/app/OfflineDownloadManager.kt',
  );
  final playerOrientation = _projectFile(
    'lib/features/player/player_orientation_controller.dart',
  );
  final playerDeviceStatus = _projectFile(
    'lib/features/player/player_device_status.dart',
  );
  final mediaDetail = [
    _projectFile('lib/features/library/media_detail_page.dart'),
    _projectFile('lib/features/library/media_detail_cast_actions.dart'),
    _projectFile('lib/features/library/media_detail_playback_actions.dart'),
  ].join('\n');
  final castOptions = _projectFile(
    'android/app/src/main/kotlin/com/coveplayer/app/CoveCastOptionsProvider.kt',
  );
  final manifest = _projectFile('android/app/src/main/AndroidManifest.xml');
  final appGradle = _projectFile('android/app/build.gradle.kts');

  test(
    'Media3 channels, commands, view parameters, and snapshot fields agree',
    () {
      expect(
        media3Video,
        contains('MethodChannel(CovePlatformChannels.media3Control)'),
      );
      expect(
        media3Video,
        contains('EventChannel(CovePlatformChannels.media3Events)'),
      );
      expect(
        media3Video,
        contains('viewType: CovePlatformChannels.media3ViewType'),
      );
      expect(activity, contains('"${CovePlatformChannels.media3Control}"'));
      expect(activity, contains('"${CovePlatformChannels.media3Events}"'));
      expect(activity, contains('"${CovePlatformChannels.media3ViewType}"'));

      for (final method in CovePlatformChannels.media3ControlMethods) {
        expect(
          activity,
          contains('"$method" ->'),
          reason: 'Android must handle the $method Media3 control command.',
        );
      }
      expect(playerPage, contains("'setKeepScreenOn'"));
      expect(playerPage, contains('_setKeepScreenOn(true)'));
      expect(playerPage, contains('_setKeepScreenOn(false)'));
      for (final parameter in [
        'color',
        'opacity',
        'outlineSize',
        'shadowOffset',
      ]) {
        expect(
          playerPage,
          contains("'$parameter':"),
          reason: 'Flutter must send the $parameter subtitle style value.',
        );
        expect(
          activity,
          contains('call.argument<Number>("$parameter")'),
          reason: 'Android must read the $parameter subtitle style value.',
        );
      }
      for (final parameter in CovePlatformChannels.media3ViewParameters) {
        expect(
          media3Video,
          contains("'$parameter':"),
          reason: 'Flutter must provide the $parameter AndroidView parameter.',
        );
        expect(
          activity,
          contains('parameters["$parameter"]'),
          reason: 'Android must read the $parameter AndroidView parameter.',
        );
      }
      for (final field in CovePlatformChannels.media3SnapshotFields) {
        expect(
          activity,
          contains('"$field"'),
          reason: 'Android must emit the $field playback snapshot field.',
        );
        expect(
          playerPage,
          contains("event['$field']"),
          reason:
              'Flutter must account for the $field playback snapshot field.',
        );
      }
    },
  );

  test('remote media headers stay on the primary source, not subtitles', () {
    expect(activity, contains('http?.clearAllRequestProperties()'));
    expect(activity, contains('dataSpec.uri.toString() == primaryUrl'));
    expect(activity, contains('setAllowCrossProtocolRedirects(true)'));
    expect(activity, contains('setSubtitleConfigurations('));
    expect(activity, isNot(contains('ExternalSubtitle.headers')));
    expect(
      _projectFile('lib/player/mpv_video.dart').replaceAll('\r\n', '\n'),
      contains(
        'WebPlaybackPolicy.decide(\n        source: widget.source.url,\n        headers: widget.source.requestHeaders',
      ),
    );
    expect(
      _projectFile('lib/player/mpv_video.dart'),
      contains('requestHeaders = kIsWeb'),
    );
    expect(
      _projectFile('lib/player/mpv_video.dart'),
      contains('httpHeaders: requestHeaders'),
    );
    expect(
      _projectFile('lib/player/mpv_video.dart'),
      contains('webDecision.headers'),
    );
    expect(
      _projectFile('lib/player/mpv_video.dart'),
      contains('final sourceKey = subtitle.url.toString()'),
    );
    expect(
      _projectFile('lib/player/mpv_video.dart'),
      contains("['sub-add', sourceKey, 'select', subtitle.label, 'auto']"),
    );
    expect(
      _projectFile('lib/player/media3_video.dart'),
      contains("'headers': widget.source.headers"),
    );
    expect(
      _projectFile('lib/player/media3_video.dart'),
      contains("'mediaHeaders': widget.source.requestHeaders"),
    );
  });

  test(
    'Android rotation-lock channel has matching Flutter and Kotlin handlers',
    () {
      expect(
        playerOrientation,
        contains('MethodChannel(CovePlatformChannels.deviceOrientation)'),
      );
      expect(activity, contains('"${CovePlatformChannels.deviceOrientation}"'));
      for (final method in CovePlatformChannels.deviceOrientationMethods) {
        expect(
          activity,
          contains('"$method" ->'),
          reason: 'Android must handle the $method orientation command.',
        );
      }
      expect(activity, contains('Settings.System.ACCELEROMETER_ROTATION'));
      expect(
        activity,
        contains('override fun onCreate(savedInstanceState: Bundle?)'),
      );
      expect(activity, contains('ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED'));
      expect(playerOrientation, contains("'restoreBrowseOrientation'"));
    },
  );

  test(
    'player device status channel has matching Flutter and Kotlin handlers',
    () {
      expect(
        playerDeviceStatus,
        contains('CovePlatformChannels.playerDeviceStatus'),
      );
      expect(
        activity,
        contains('"${CovePlatformChannels.playerDeviceStatus}"'),
      );
      for (final method in CovePlatformChannels.playerDeviceStatusMethods) {
        expect(activity, contains('"$method" ->'));
      }
      expect(activity, contains('BatteryManager.EXTRA_LEVEL'));
      expect(activity, contains('TrafficStats.getUidRxBytes(Process.myUid())'));
      expect(activity, contains('NetworkCapabilities.TRANSPORT_WIFI'));
      expect(activity, contains('NetworkCapabilities.TRANSPORT_CELLULAR'));
      expect(activity, contains('"networkType" to networkType'));
      expect(manifest, contains('android.permission.ACCESS_NETWORK_STATE'));
      expect(playerDeviceStatus, contains('enum PlayerNetworkType'));
      expect(playerDeviceStatus, contains("'wifi' => wifi"));
      expect(playerDeviceStatus, contains("'cellular' => cellular"));
    },
  );

  test('external player channel opens Androids video-player chooser', () {
    expect(
      mediaDetail,
      contains('MethodChannel(\n    CovePlatformChannels.externalPlayer,'),
    );
    expect(activity, contains('"${CovePlatformChannels.externalPlayer}"'));
    for (final method in CovePlatformChannels.externalPlayerMethods) {
      expect(activity, contains('"$method" ->'));
    }
    expect(activity, contains('Intent.ACTION_VIEW'));
    expect(activity, contains('setDataAndType(source, "video/*")'));
    expect(activity, contains('Intent.createChooser(playerIntent, "选择播放器")'));
  });

  test('Cast is lazy, optional, and still loads media when available', () {
    expect(
      mediaDetail,
      contains('MethodChannel(\n    CovePlatformChannels.castControl,'),
    );
    expect(
      mediaDetail,
      contains('EventChannel(\n    CovePlatformChannels.castEvents,'),
    );
    expect(activity, contains('"${CovePlatformChannels.castControl}"'));
    expect(activity, contains('"${CovePlatformChannels.castEvents}"'));
    for (final method in CovePlatformChannels.castControlMethods) {
      expect(activity, contains('"$method" ->'));
    }
    expect(activity, contains('private var castContext: CastContext? = null'));
    expect(activity, contains('private var castRouter: MediaRouter? = null'));
    expect(activity, contains('private var castUnavailable = false'));
    expect(activity, contains('private fun ensureCastInitialized(): Boolean'));
    expect(activity, contains('if (!ensureCastInitialized()) return false'));
    expect(activity, contains('castUnavailable = true'));
    expect(activity, contains('private fun releaseCastResources()'));
    final configureStart = activity.indexOf(
      'override fun configureFlutterEngine(flutterEngine: FlutterEngine)',
    );
    final lazyInitializationStart = activity.indexOf(
      'private fun ensureCastInitialized(): Boolean',
    );
    expect(configureStart, greaterThanOrEqualTo(0));
    expect(lazyInitializationStart, greaterThan(configureStart));
    expect(
      activity.substring(configureStart, lazyInitializationStart),
      isNot(contains('CastContext.getSharedInstance')),
    );
    expect(
      activity.substring(lazyInitializationStart),
      contains('CastContext.getSharedInstance(applicationContext)'),
    );
    final releaseStart = activity.indexOf('private fun releaseCastResources()');
    final chooserStart = activity.indexOf(
      'private fun showCastDeviceChooser()',
    );
    final releaseBody = activity.substring(releaseStart, chooserStart);
    expect('catch (_: Exception)'.allMatches(releaseBody).length, 2);
    final onDestroyStart = activity.indexOf('override fun onDestroy()');
    expect(onDestroyStart, greaterThan(chooserStart));
    expect(
      activity.substring(onDestroyStart),
      contains('releaseCastResources()'),
    );
    expect(activity, contains('MediaRouteChooserDialogFragment'));
    expect(activity, contains('CoveCastChooserDialogFragment'));
    expect(activity, contains('onCastChooserDismissed'));
    expect(activity, contains('MediaLoadRequestData.Builder()'));
    expect(activity, contains('client.load(loadRequest).setResultCallback'));
    for (final event in [
      'no_targets',
      'cancelled',
      'connected',
      'reconnecting',
      'disconnected',
      'resume_failed',
      'authentication_failed',
      'load_failed',
      'loaded',
    ]) {
      expect(activity, contains('"$event"'));
      expect(mediaDetail, contains("case '$event':"));
    }
    expect(activity, contains('private var activeCastPlayback'));
    expect(mediaDetail, contains('forceTranscode: forceTranscode'));
    expect(mediaDetail, contains('已发起外部播放器交接'));
    expect(castOptions, contains('DEFAULT_MEDIA_RECEIVER_APPLICATION_ID'));
    expect(
      manifest,
      contains(
        'com.google.android.gms.cast.framework.OPTIONS_PROVIDER_CLASS_NAME',
      ),
    );
    expect(
      appGradle,
      contains('com.google.android.gms:play-services-cast-framework:22.3.1'),
    );
  });

  test('offline download channels, commands, and event fields agree', () {
    expect(
      offlineDownloads,
      contains('MethodChannel(CovePlatformChannels.offlineDownloads)'),
    );
    expect(
      offlineDownloads,
      contains('CovePlatformChannels.offlineDownloadEvents'),
    );
    expect(activity, contains('"${CovePlatformChannels.offlineDownloads}"'));
    expect(
      activity,
      contains('"${CovePlatformChannels.offlineDownloadEvents}"'),
    );

    for (final method in CovePlatformChannels.offlineDownloadMethods) {
      expect(
        activity,
        contains('"$method" ->'),
        reason: 'Android must handle the $method offline download command.',
      );
    }
    for (final field in CovePlatformChannels.offlineDownloadFields) {
      expect(
        offlineDownloads,
        contains("map['$field']"),
        reason: 'Flutter must decode the $field offline download field.',
      );
      expect(
        offlineManager,
        contains('"$field"'),
        reason: 'Android must emit the $field offline download field.',
      );
    }
  });

  test(
    'offline failure reasons are sanitized and carried in failed snapshots',
    () {
      expect(offlineDownloads, contains("map['failureReason']"));
      expect(offlineManager, contains('"offline_download_failures_fallback"'));
      expect(
        offlineManager,
        contains('storeFailureReason(download.request.id, finalException)'),
      );
      expect(offlineManager, contains('clearFailureReason(id)'));
      expect(offlineManager, contains('"failureReason"'));
      expect(
        offlineManager,
        contains('OfflineDownloadFailureReason.classify(exception)'),
      );
      expect(offlineManager, isNot(contains('finalException.toString()')));
      expect(offlineManager, isNot(contains('finalException.message')));
      expect(
        offlineManager,
        isNot(contains('finalException.localizedMessage')),
      );
      expect(offlineManager, isNot(contains('exception.message')));
    },
  );

  test(
    'offline download policy and storage admission cross the channel safely',
    () {
      expect(offlineDownloads, contains("'configure'"));
      expect(offlineDownloads, contains("'networkPolicy'"));
      expect(offlineDownloads, contains("'storageReserveBytes'"));
      expect(offlineDownloads, contains("'expectedBytes'"));
      expect(activity, contains('"configure" ->'));
      expect(activity, contains('"expectedBytes"'));
      expect(activity, contains('"insufficient_space"'));
      expect(offlineManager, contains('Requirements.NETWORK_UNMETERED'));
      expect(offlineManager, contains('Requirements.NETWORK'));
      expect(offlineManager, contains('"waitingForWifi"'));
      expect(offlineManager, contains('requireStorageBudget(expectedBytes)'));
      expect(offlineManager, contains('synchronized(storageBudgetLock)'));
      expect(offlineManager, contains('pendingReservedBytes()'));
      expect(offlineManager, contains('pendingAdmissionBytes'));
      expect(offlineManager, contains('expectedBytesFor(download)'));
      expect(offlineManager, contains('download.bytesDownloaded'));
      for (final reserve in [
        '0L',
        '128L * 1024L * 1024L',
        '256L * 1024L * 1024L',
        '512L * 1024L * 1024L',
        '1024L * 1024L * 1024L',
        '2L * 1024L * 1024L * 1024L',
        '5L * 1024L * 1024L * 1024L',
      ]) {
        expect(
          offlineManager,
          contains(reserve),
          reason: 'Android must accept the configured reserve $reserve.',
        );
      }
      expect(
        offlineManager,
        contains('requestBuilder.setData(expectedBytesData(it))'),
      );
      expect(
        offlineManager,
        contains('StatFs(appContext.filesDir.absolutePath)'),
      );
    },
  );

  test(
    'offline cache fallback stays native and does not return query secrets',
    () {
      expect(
        offlineManager,
        contains('buildUpon().clearQuery().build().toString()'),
      );
      expect(mediaDetail, contains('OfflinePlaybackFallback.canUse'));
      expect(mediaDetail, contains('OfflinePlaybackFallback.engine'));
    },
  );

  test('persisted download requests clear every query parameter', () {
    expect(
      offlineManager,
      contains('val sanitizedUri = sourceUri.buildUpon().clearQuery().build()'),
    );
    expect(offlineManager, isNot(contains('queryParameterNames')));
    expect(offlineManager, isNot(contains('filterNot { it.equals("api_key"')));
  });

  test('Media3 scopes negotiated headers to the primary media URI', () {
    final sources = _projectFile('$native/Media3DataSources.kt');
    expect(activity, contains('PrimaryMediaHeadersDataSourceFactory('));
    expect(sources, contains('dataSpec.uri.toString() == primaryUrl'));
    expect(sources, contains('http?.clearAllRequestProperties()'));
    expect(
      sources,
      contains(
        'headers.forEach { (name, value) -> http.setRequestProperty(name, value) }',
      ),
    );
  });

  test('Android releases Media3 before destroying its activity', () {
    final onDestroyStart = mainActivity.indexOf('override fun onDestroy()');
    final end = mainActivity.indexOf('super.onDestroy()', onDestroyStart);
    final onDestroy = mainActivity.substring(onDestroyStart, end);

    expect(onDestroy, contains('media3Player.release()'));
    expect(activity, contains('playerView?.player = null'));
  });
}

String _projectFile(String relativePath) {
  final file = File(relativePath);
  if (!file.existsSync()) {
    throw StateError('Missing contract file: $relativePath');
  }
  return file.readAsStringSync();
}
