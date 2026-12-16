import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_motion.dart';
import '../../app/router.dart';
import '../../core/storage/app_preferences.dart';
import '../player/player_page.dart';
import 'android_local_playback_source.dart';
import 'local_media_player_page.dart';
import 'media_source.dart';

class AndroidMediaOpenCoordinator extends NavigatorObserver {
  AndroidMediaOpenCoordinator(this.preferences);

  static const _channel = androidMediaChannel;

  final AppPreferences preferences;
  final _playerRoutes = <PageRoute<void>>[];
  var _initialized = false;
  var _disposed = false;
  var _draining = false;
  var _pendingChanged = false;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute<void> && route.settings.name == AppRoutes.player) {
      _playerRoutes.add(route);
    }
    if (previousRoute == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _initialize());
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _playerRoutes.remove(route);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _playerRoutes.remove(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _playerRoutes.remove(oldRoute);
    if (newRoute != null) didPush(newRoute, null);
  }

  void _initialize() {
    if (_initialized || _disposed || navigator == null) return;
    _initialized = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'pendingChanged') unawaited(_drain());
    });
    unawaited(_drain());
  }

  void dispose() {
    _disposed = true;
    if (!_initialized) return;
    _initialized = false;
    _channel.setMethodCallHandler(null);
  }

  Future<void> _drain() async {
    _pendingChanged = true;
    if (_draining) return;
    _draining = true;
    try {
      while (_initialized && _pendingChanged) {
        _pendingChanged = false;
        try {
          final request = await _channel.invokeMapMethod<String, Object?>(
            'takePendingVideo',
          );
          if (request == null || _pendingChanged || !_initialized) continue;
          await _open(request);
        } on PlatformException catch (error) {
          if (!_initialized || _pendingChanged) continue;
          if (error.details case final int token) {
            await _channel.invokeMethod<void>('finishVideo', {
              'token': token,
              'status': 'failed',
            });
            continue;
          }
          final context = navigator?.context;
          if (context == null || !context.mounted) continue;
          showCoveFeedback(
            context,
            context.l10n.text('无法读取文件管理器打开的视频'),
            severity: CoveFeedbackSeverity.error,
          );
        }
      }
    } finally {
      _draining = false;
    }
  }

  Future<void> _open(Map<String, Object?> request) async {
    final navigator = this.navigator;
    if (navigator == null) return;
    final items = (request['items'] as List).whereType<Map>().toList();
    final start = request['start'] as int;
    final position = request['position'] as int?;
    final token = request['token'] as int?;
    final source = AndroidLocalPlaybackSource(
      items,
      startIndex: start,
      startPosition: position == null ? null : Duration(milliseconds: position),
      headers: Map<String, String>.from(request['headers'] as Map? ?? {}),
      subtitles: [
        for (final subtitle in (request['subtitles'] as List).whereType<Map>())
          _apiSubtitle(subtitle),
      ],
    );

    final previousPlayers = _playerRoutes.toList(growable: false);
    for (final route in previousPlayers.reversed) {
      navigator.removeRoute(route);
    }
    if (previousPlayers.isNotEmpty) {
      await Future.wait(previousPlayers.map((route) => route.completed));
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!_initialized || !navigator.mounted || _pendingChanged) return;
    unawaited(
      navigator.push(
        CovePlayerRoute<void>(
          settings: const RouteSettings(name: AppRoutes.player),
          preference: preferences.motionPreference,
          builder: (_) => LocalMediaPlayerPage(
            source: source,
            resource: source.initial,
            preferences: preferences,
            engine: preferences.playerEngine == PlayerEnginePreference.mdk
                ? PlayerEnginePreference.exoPlayer
                : null,
            explicitQueue: request['explicit'] == true,
            onResult: token == null
                ? null
                : (result) => _finish(token, source, result),
          ),
        ),
      ),
    );
  }

  MediaExternalSubtitle _apiSubtitle(Map subtitle) {
    final uri = Uri.parse(subtitle['uri'] as String);
    final filename =
        (subtitle['filename'] as String?) ?? uri.pathSegments.lastOrNull ?? '';
    final extension = filename.split('.').last.toLowerCase();
    return MediaExternalSubtitle(
      uri: uri,
      label:
          (subtitle['label'] as String?) ??
          (filename.isEmpty ? '外挂字幕' : filename),
      codec: switch (extension) {
        'ass' || 'ssa' => extension,
        'vtt' => 'webvtt',
        'ttml' || 'xml' || 'dfxp' => 'ttml',
        _ => 'srt',
      },
      selectedByDefault: subtitle['selected'] == true,
    );
  }

  void _finish(
    int token,
    AndroidLocalPlaybackSource source,
    LocalPlaybackResult result,
  ) {
    unawaited(
      _channel.invokeMethod<void>('finishVideo', {
        'token': token,
        'uri': source.uriFor(result.resource ?? source.initial.ref).toString(),
        'status': result.status,
        'completed': result.completed,
        'position': ?result.position?.inMilliseconds,
        'duration': ?result.duration?.inMilliseconds,
      }),
    );
  }
}
