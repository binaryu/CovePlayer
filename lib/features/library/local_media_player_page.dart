import 'package:flutter/material.dart';

import 'dart:async';

import '../../app/cove_localizations.dart';
import '../../core/storage/app_preferences.dart';
import '../player/player_page.dart';
import 'media_source.dart';

class LocalMediaPlayerPage extends StatefulWidget {
  const LocalMediaPlayerPage({
    super.key,
    required this.source,
    required this.resource,
    required this.preferences,
    this.failureMessage = '无法播放本地媒体',
    this.explicitQueue = false,
    this.onResult,
    this.engine,
  });

  final MediaSource source;
  final MediaResource resource;
  final AppPreferences preferences;
  final String failureMessage;
  final bool explicitQueue;
  final ValueChanged<LocalPlaybackResult>? onResult;
  final PlayerEnginePreference? engine;

  @override
  State<LocalMediaPlayerPage> createState() => _LocalMediaPlayerPageState();
}

class _LocalMediaPlayerPageState extends State<LocalMediaPlayerPage> {
  late final Future<LocalPlaybackSession> _session;
  MediaPlayback? _resolvedPlayback;
  var _disposed = false;
  var _sessionHandedOff = false;
  var _resolutionFailed = false;

  @override
  void initState() {
    super.initState();
    _session = _resolveSession();
  }

  Future<LocalPlaybackSession> _resolveSession() async {
    final playback = await widget.source
        .resolvePlayback(widget.resource.ref)
        .catchError((Object error) {
          _resolutionFailed = true;
          throw error;
        });
    _resolvedPlayback = playback;
    try {
      if (_disposed) {
        throw StateError('The local media page was disposed.');
      }
      final queue = await widget.source.queueFor(widget.resource.ref);
      if (_disposed) {
        throw StateError('The local media page was disposed.');
      }
      return LocalPlaybackSession(
        source: widget.source,
        resource: widget.resource,
        playback: playback,
        queue: queue,
      );
    } catch (_) {
      _resolutionFailed = !_disposed;
      _resolvedPlayback = null;
      await playback.release();
      rethrow;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    final playback = _resolvedPlayback;
    if (!_sessionHandedOff) {
      widget.onResult?.call((
        resource: widget.resource.ref,
        position: null,
        duration: null,
        completed: false,
        status: _resolutionFailed ? 'failed' : 'cancelled',
      ));
    }
    if (!_sessionHandedOff && playback != null) {
      unawaited(playback.release());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<LocalPlaybackSession>(
    future: _session,
    builder: (context, snapshot) {
      final session = snapshot.data;
      if (session != null) {
        _sessionHandedOff = true;
        return PlayerPage.local(
          session: session,
          preferences: widget.preferences,
          engine: widget.engine,
          explicitQueue: widget.explicitQueue,
          onResult: widget.onResult,
        );
      }
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: snapshot.hasError
              ? Text(
                  snapshot.error is MediaSourceException
                      ? (snapshot.error as MediaSourceException).message
                      : context.l10n.text(widget.failureMessage),
                  style: const TextStyle(color: Colors.white),
                )
              : const CircularProgressIndicator(),
        ),
      );
    },
  );
}
