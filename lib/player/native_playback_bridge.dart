import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'platform_channel_contract.dart';
import 'playback_video_state.dart';
import 'player_engine.dart';

class NativePlaybackBridge {
  NativePlaybackBridge({required this.onCommand, required this.onPip});

  final Future<void> Function(String, Map<String, Object?>) onCommand;
  final ValueChanged<bool> onPip;
  static const _channel = MethodChannel(CovePlatformChannels.nativePlayback);
  static NativePlaybackBridge? _owner;
  String? _sessionId;

  bool get _available =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> attach(
    String sessionId,
    PlayerSource source, {
    required bool mediaSessionEnabled,
  }) async {
    if (!_available) return;
    _owner = this;
    _sessionId = sessionId;
    _channel.setMethodCallHandler((call) async {
      if (!identical(_owner, this)) return;
      final arguments = Map<String, Object?>.from(call.arguments as Map);
      if (arguments['sessionId'] != _sessionId) return;
      if (call.method == 'pip') {
        onPip(arguments['enabled'] == true);
      } else if (call.method == 'command') {
        await onCommand(arguments['command'] as String, arguments);
      }
    });
    final focus = await _channel.invokeMethod<bool>('attach', {
      'sessionId': sessionId,
      'title': source.title,
      'subtitle': source.subtitle,
      'artworkUri': source.artworkUri?.toString(),
      'mediaSessionEnabled': mediaSessionEnabled,
    });
    if (focus != true) {
      throw PlatformException(code: 'audio_focus', message: '无法取得播放音频焦点');
    }
  }

  Future<void> update(PlaybackVideoSnapshot snapshot) async {
    if (!_available || _sessionId == null || !identical(_owner, this)) return;
    await _channel.invokeMethod<void>('snapshot', {
      'sessionId': _sessionId,
      'positionMs': snapshot.position.inMilliseconds,
      'durationMs': snapshot.duration.inMilliseconds,
      'bufferedPositionMs': snapshot.bufferedPosition.inMilliseconds,
      'playing': snapshot.playing,
      'buffering': snapshot.buffering,
    });
  }

  Future<void> requestFocus() async {
    if (!_available) return;
    final sessionId = _sessionId;
    if (sessionId == null || !identical(_owner, this)) {
      throw StateError('Native playback session is no longer active');
    }
    final granted = await _channel.invokeMethod<bool>('requestFocus', {
      'sessionId': sessionId,
    });
    if (_sessionId != sessionId || !identical(_owner, this)) {
      throw StateError('Native playback session was replaced');
    }
    if (granted != true) {
      throw PlatformException(code: 'audio_focus', message: '无法取得播放音频焦点');
    }
  }

  Future<void> pauseRequested() async {
    if (!_available || _sessionId == null || !identical(_owner, this)) return;
    await _channel.invokeMethod<void>('pauseRequested', {
      'sessionId': _sessionId,
    });
  }

  Future<void> enterPip() async {
    if (await _channel.invokeMethod<bool>('enterPip', {
          'sessionId': _sessionId,
        }) !=
        true) {
      throw PlatformException(code: 'pip', message: '系统未允许进入画中画');
    }
  }

  Future<String?> exportImage(Uint8List bytes) =>
      _channel.invokeMethod<String>('exportImage', {'bytes': bytes});

  Future<void> detach() async {
    if (!_available || _sessionId == null) return;
    final previous = _sessionId;
    await _channel.invokeMethod<void>('detach', {'sessionId': previous});
    if (_sessionId != previous) return;
    _sessionId = null;
    if (identical(_owner, this)) {
      _owner = null;
      _channel.setMethodCallHandler(null);
    }
  }
}
