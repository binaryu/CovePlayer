import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:fvp/mdk.dart' as mdk;
import 'package:path_provider/path_provider.dart';

import '../core/domain/media_source.dart';
import 'mdk_video.dart';
import 'playback_video_state.dart';
import 'player_engine.dart';
import '../core/storage/app_preferences.dart';
import '../core/network/cove_http_client.dart';
import '../features/library/local_subtitle_text_cache.dart';
import 'subtitle_playback_policy.dart';

MdkVideoController createMdkController() => _MdkController();

class _MdkController extends MdkVideoController {
  _MdkController() : super.base();

  mdk.Player? _player;
  Timer? _poll;
  int _generation = 0;
  Object? _owner;
  Future<void> _releaseFuture = Future<void>.value();
  bool _ready = false;
  bool _endReported = false;
  bool _disposed = false;
  final Map<String, PlayerSubtitle> _subtitles = {};
  final Map<String, PlayerAudioTrack> _externalAudio = {};
  final Map<String, String> _subtitleFiles = {};
  Directory? _subtitleDirectory;
  int _internalSubtitleCount = 0;
  int _internalAudioCount = 0;
  String? _selectedExternalAudio;
  String? _externalSubtitle;
  String? _pendingDefaultSubtitleId;
  int _subtitleSelectionRun = 0;
  int _audioSelectionRun = 0;
  List<MediaSubtitleCue> _activeExternalSubtitleCues = const [];
  String? _videoDecoder;
  String? _audioDecoder;
  SeekMode _seekMode = SeekMode.precise;

  @override
  PlayerCapabilities get capabilities => const PlayerCapabilities(
    supportsFrameStep: true,
    supportsExternalAudio: true,
    supportsVolume: true,
  );

  @override
  bool get usesFlutterSubtitleOverlay =>
      defaultTargetPlatform == TargetPlatform.android;

  mdk.Player get _active => _player ?? (throw StateError('MDK is not ready'));

  @override
  Future<void> open(
    PlayerSource source,
    Duration position,
    double speed,
    PlaybackPreferences preferences, {
    required double subtitleScale,
    required bool subtitleBold,
    required double subtitleBottomPadding,
    required Object owner,
    required bool ignoreInvalidCertificates,
    required Future<void> Function() beforePlay,
  }) async {
    if (_disposed) throw StateError('MDK controller is disposed');
    final generation = ++_generation;
    _owner = owner;
    await _releasePlayer();
    if (_disposed || generation != _generation) return;
    mdk.setGlobalOption(
      'subtitle.fonts.file',
      preferences.subtitleFontPath ??
          (defaultTargetPlatform == TargetPlatform.android
              ? 'assets://flutter_assets/${SubtitlePlaybackPolicy.fallbackFontAsset}'
              : File(Platform.resolvedExecutable).parent.uri
                    .resolve(
                      'data/flutter_assets/${SubtitlePlaybackPolicy.fallbackFontAsset}',
                    )
                    .toFilePath()),
    );
    final player = mdk.Player();
    try {
      _player = player;
      _ready = false;
      _endReported = false;
      _videoDecoder = null;
      _audioDecoder = null;
      _externalSubtitle = null;
      _subtitleSelectionRun++;
      _activeExternalSubtitleCues = const [];
      subtitleText.value = '';
      _pendingDefaultSubtitleId = null;
      _subtitles.clear();
      _externalAudio.clear();
      _subtitleFiles.clear();
      _selectedExternalAudio = null;
      for (var index = 0; index < source.externalSubtitles.length; index++) {
        if (defaultTargetPlatform == TargetPlatform.android &&
            source.externalSubtitles[index].isVobSubSidecar) {
          continue;
        }
        _subtitles['external-$index'] = source.externalSubtitles[index];
      }
      for (var index = 0; index < source.externalAudioTracks.length; index++) {
        _externalAudio['external-audio-$index'] =
            source.externalAudioTracks[index];
      }
      _pendingDefaultSubtitleId = _subtitles.entries
          .where((entry) => entry.value.selectedByDefault)
          .map((entry) => entry.key)
          .firstOrNull;
      assert(() {
        debugPrint(
          'MDK subtitle source: count=${_subtitles.length} '
          'default=${_pendingDefaultSubtitleId != null}',
        );
        return true;
      }());
      firstFrame.value = false;
      snapshot.value = null;
      tracks.value = null;
      player.loop = 0;
      player.videoDecoders = switch (defaultTargetPlatform) {
        TargetPlatform.android
            when Abi.current() == Abi.androidX64 ||
                Abi.current() == Abi.androidIA32 =>
          ['FFmpeg'],
        TargetPlatform.android => ['AMediaCodec', 'FFmpeg'],
        TargetPlatform.windows => ['MFT:d3d=11', 'D3D11', 'DXVA', 'FFmpeg'],
        TargetPlatform.linux => ['VAAPI', 'VDPAU', 'CUDA', 'FFmpeg'],
        _ => throw UnsupportedError('MDK is unavailable on this platform'),
      };
      _seekMode = preferences.seekMode;
      player.playbackRate = speed;
      player.setProperty('avformat.strict', 'experimental');
      player.setProperty('avformat.safe', '0');
      player.setProperty('avio.reconnect', '1');
      player.setProperty('avio.reconnect_delay_max', '7');
      if (ignoreInvalidCertificates) player.setProperty('avio.tls_verify', '0');
      final userAgent = source.requestHeaders.entries
          .where((entry) => entry.key.toLowerCase() == 'user-agent')
          .map((entry) => entry.value)
          .firstOrNull;
      if (userAgent != null) {
        player.setProperty('avformat.user_agent', userAgent);
        player.setProperty('avio.user_agent', userAgent);
      }
      final headers = source.requestHeaders.entries
          .map((entry) => '${entry.key}: ${entry.value}')
          .join('\r\n');
      if (headers.isNotEmpty) {
        player.setProperty('avio.headers', '$headers\r\n');
      }
      player.onEvent((event) {
        if (!_owns(player, generation)) return;
        if (event.error == 0 &&
            event.detail != 'open' &&
            event.detail != 'size') {
          if (event.category == 'decoder.video') _videoDecoder = event.detail;
          if (event.category == 'decoder.audio') _audioDecoder = event.detail;
        }
        if (event.category == 'render.video' && event.detail == '1st_frame') {
          firstFrame.value = true;
          _tryStartPreferredExternalSubtitle(player, generation);
        }
        if (_isFatalMdkEvent(event)) {
          errors.add(
            'MDK: ${event.category}: ${event.detail} (${event.error})',
          );
        }
      });
      player.onMediaStatus((previous, current) {
        if (!_owns(player, generation)) return true;
        if (current.test(mdk.MediaStatus.invalid)) {
          errors.add('MDK could not load the media');
        }
        return true;
      });
      player.onStateChanged((previous, current) {
        if (!_owns(player, generation) ||
            !_ready ||
            _endReported ||
            current != mdk.PlaybackState.stopped) {
          return;
        }
        _endReported = true;
        _publish(player);
        final value = snapshot.value!;
        ended.add(
          value.duration - value.position > const Duration(seconds: 2)
              ? PlaybackUnexpectedEnd(
                  position: value.position,
                  duration: value.duration,
                )
              : null,
        );
      });
      player.media = source.url.toString();
      final preparation =
          (defaultTargetPlatform == TargetPlatform.windows ||
              defaultTargetPlatform == TargetPlatform.linux)
          ? player.prepare(
              position: position.inMilliseconds,
              flags: mdk.SeekFlag(
                mdk.SeekFlag.fromStart |
                    (_seekMode == SeekMode.fast ? mdk.SeekFlag.keyFrame : 0),
              ),
            )
          : player.prepare();
      final prepared = await preparation.timeout(const Duration(seconds: 45));
      if (!_owns(player, generation)) return;
      final info = player.mediaInfo;
      final frameRate = info.video?.firstOrNull?.codec.frameRate ?? 0;
      final lastFrameMilliseconds = frameRate > 0 && frameRate.isFinite
          ? (1000 / frameRate).ceil()
          : 0;
      final reachedLastFrame =
          (defaultTargetPlatform == TargetPlatform.windows ||
              defaultTargetPlatform == TargetPlatform.linux) &&
          position > Duration.zero &&
          info.duration > 0 &&
          position.inMilliseconds >= info.duration - lastFrameMilliseconds &&
          player.mediaStatus.test(mdk.MediaStatus.prepared) &&
          player.mediaStatus.test(mdk.MediaStatus.end) &&
          !player.mediaStatus.test(mdk.MediaStatus.invalid) &&
          (prepared >= 0 || prepared == -1);
      if (reachedLastFrame) {
        final resetPosition = await player.seek(
          position: 0,
          flags: const mdk.SeekFlag(mdk.SeekFlag.fromStart),
        );
        if (!_owns(player, generation)) return;
        if (resetPosition < 0) {
          throw StateError('MDK seek to beginning failed ($resetPosition)');
        }
      } else if (prepared < 0) {
        throw StateError('MDK prepare failed ($prepared)');
      }
      _ready = true;
      _internalSubtitleCount = player.mediaInfo.subtitle?.length ?? 0;
      _internalAudioCount = player.mediaInfo.audio?.length ?? 0;
      player.activeSubtitleTracks = [];
      await setSubtitleStyle(
        scale: subtitleScale,
        bottomPadding: subtitleBottomPadding,
        topPadding: preferences.subtitleTopPadding,
        backgroundColor: preferences.subtitleBackgroundColor,
        backgroundOpacity: preferences.subtitleBackgroundOpacity,
        delayMilliseconds: 0,
        color: preferences.subtitleColor,
        opacity: preferences.subtitleOpacity,
        outlineSize: preferences.subtitleOutlineSize,
        shadowOffset: preferences.subtitleShadowOffset,
        fontPath: preferences.subtitleFontPath,
        fontFamily: preferences.subtitleFontFamily,
      );
      if (!_owns(player, generation)) return;
      final defaultAudio = _externalAudio.entries
          .where((entry) => entry.value.selectedByDefault)
          .firstOrNull;
      if (defaultAudio != null) {
        await _selectExternalAudio(
          defaultAudio.key,
          selection: ++_audioSelectionRun,
        );
      }
      if (!_owns(player, generation)) return;
      final texture = await player.updateTexture().timeout(
        const Duration(seconds: 15),
      );
      if (!_owns(player, generation)) return;
      if (texture < 0) throw StateError('MDK could not create a video texture');
      renderSize.value = await player.textureSize;
      if (!_owns(player, generation)) return;
      textureId.value = texture;
      if (defaultTargetPlatform == TargetPlatform.android &&
          position > Duration.zero) {
        await seek(position);
        if (!_owns(player, generation)) return;
      }
      _publish(player);
      await beforePlay();
      if (!_owns(player, generation)) return;
      player.state = mdk.PlaybackState.playing;
      _poll = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (_owns(player, generation)) {
          _publish(player);
        }
      });
      _tryStartPreferredExternalSubtitle(player, generation);
    } on Object {
      if (_owns(player, generation)) await release();
      rethrow;
    }
  }

  bool _owns(mdk.Player player, int generation) =>
      !_disposed && _generation == generation && identical(_player, player);

  bool _isFatalMdkEvent(mdk.MediaEvent event) {
    if (event.error >= 0 || !_ready) return false;
    final category = event.category;
    if (category == 'decoder' ||
        category.startsWith('decoder.') ||
        category == 'reader.buffering' ||
        category.startsWith('subtitle')) {
      return false;
    }
    return true;
  }

  void _tryStartPreferredExternalSubtitle(mdk.Player player, int generation) {
    if (!_owns(player, generation) ||
        !_ready ||
        !firstFrame.value ||
        player.state != mdk.PlaybackState.playing) {
      return;
    }
    final id = _pendingDefaultSubtitleId;
    if (id == null) return;
    _pendingDefaultSubtitleId = null;
    assert(() {
      debugPrint('MDK subtitle: loading default after first frame');
      return true;
    }());
    unawaited(_loadPreferredExternalSubtitle(player, generation, id));
  }

  Future<void> _loadPreferredExternalSubtitle(
    mdk.Player player,
    int generation,
    String id,
  ) async {
    final selection = ++_subtitleSelectionRun;
    try {
      await _selectExternalSubtitle(id, selection: selection);
      if (!_owns(player, generation) || selection != _subtitleSelectionRun) {
        return;
      }
      assert(() {
        debugPrint(
          'MDK subtitle: selected=${player.activeSubtitleTracks} '
          'tracks=${player.mediaInfo.subtitle?.length ?? 0}',
        );
        return true;
      }());
      _publish(player);
    } on Object catch (error) {
      assert(() {
        debugPrint('MDK subtitle: load failed: $error');
        return true;
      }());
      if (_owns(player, generation) && selection == _subtitleSelectionRun) {
        errors.add('MDK subtitle track load failed: $error');
      }
    }
  }

  void _publish(mdk.Player player) {
    final info = player.mediaInfo;
    final video = info.video?.firstOrNull?.codec;
    final audioIndex = player.activeAudioTracks.firstOrNull ?? 0;
    final audio = audioIndex >= 0 && audioIndex < (info.audio?.length ?? 0)
        ? info.audio![audioIndex].codec
        : null;
    final position = Duration(
      milliseconds: player.position.clamp(0, 0x7fffffff),
    );
    snapshot.value = PlaybackVideoSnapshot(
      position: position,
      duration: Duration(milliseconds: info.duration.clamp(0, 0x7fffffff)),
      bufferedPosition:
          position +
          Duration(milliseconds: player.buffered().clamp(0, 0x7fffffff)),
      playing: !_endReported && player.state == mdk.PlaybackState.playing,
      buffering: !_ready || player.mediaStatus.test(mdk.MediaStatus.buffering),
      volume: player.volume * 100,
      mediaReady: _ready,
      videoCodec: video?.codec,
      audioCodec: audio?.codec,
      videoWidth: video?.width,
      videoHeight: video?.height,
      videoFrameRate: video?.frameRate,
      videoDecoder: _videoDecoder,
      audioDecoder: _audioDecoder,
      audioSampleRate: audio?.sampleRate,
      audioChannels: audio?.channels,
    );
    if (usesFlutterSubtitleOverlay) {
      final text = _subtitleTextAt(position);
      if (subtitleText.value != text) subtitleText.value = text;
    }
    final audioTracks = info.audio ?? <mdk.AudioStreamInfo>[];
    final subtitleTracks = info.subtitle ?? <mdk.SubtitleStreamInfo>[];
    tracks.value = PlaybackVideoTracks(
      audio: [
        for (
          var index = 0;
          index < _internalAudioCount && index < audioTracks.length;
          index++
        )
          PlaybackVideoTrack(
            id: index.toString(),
            streamIndex: audioTracks[index].index,
            label:
                audioTracks[index].metadata['title'] ??
                audioTracks[index].metadata['language'] ??
                '音轨 ${index + 1}',
            language: audioTracks[index].metadata['language'],
            selected:
                _selectedExternalAudio == null &&
                (player.activeAudioTracks.contains(index) ||
                    player.activeAudioTracks.isEmpty && index == 0),
          ),
        for (final entry in _externalAudio.entries)
          PlaybackVideoTrack(
            id: entry.key,
            label: entry.value.label,
            language: entry.value.language,
            selected: entry.key == _selectedExternalAudio,
          ),
      ],
      subtitles: [
        for (
          var index = 0;
          index < _internalSubtitleCount && index < subtitleTracks.length;
          index++
        )
          PlaybackVideoTrack(
            id: index.toString(),
            streamIndex: subtitleTracks[index].index,
            label:
                subtitleTracks[index].metadata['title'] ??
                subtitleTracks[index].metadata['language'] ??
                '字幕 ${index + 1}',
            language: subtitleTracks[index].metadata['language'],
            selected:
                _externalSubtitle == index.toString() ||
                (_externalSubtitle == null &&
                    player.activeSubtitleTracks.contains(index)),
          ),
        for (final entry in _subtitles.entries)
          PlaybackVideoTrack(
            id: entry.key,
            label: entry.value.label,
            language: null,
            selected: entry.key == _externalSubtitle,
          ),
      ],
    );
  }

  @override
  Future<void> execute(
    PlayerCommand command, {
    Map<String, Object?> arguments = const {},
  }) async {
    switch (command) {
      case PlayerCommand.setSpeed:
        await setRate((arguments['speed'] as num).toDouble());
      case PlayerCommand.setVolume:
        await setVolume((arguments['volume'] as num).toDouble());
      case PlayerCommand.frameStep:
        await frameStep(backward: arguments['backward'] == true);
      case PlayerCommand.selectTrack:
        final type = arguments['type'];
        final id = arguments['id'] as String?;
        final player = _active;
        final generation = _generation;
        if (type == 'subtitle') {
          _pendingDefaultSubtitleId = null;
          _subtitleSelectionRun++;
        }
        if (type == 'audio') {
          final selection = ++_audioSelectionRun;
          if (_externalAudio.containsKey(id)) {
            await _selectExternalAudio(id!, selection: selection);
          } else {
            player.activeAudioTracks = id == null ? [] : [int.parse(id)];
            _selectedExternalAudio = null;
          }
        } else if (type == 'secondarySubtitle') {
          throw UnsupportedError('MDK secondary subtitles are not available');
        } else if (id == null) {
          player.activeSubtitleTracks = [];
          player.setProperty('subtitle', '0');
          _externalSubtitle = null;
          _activeExternalSubtitleCues = const [];
          subtitleText.value = '';
        } else if (_subtitles.containsKey(id)) {
          await _selectExternalSubtitle(id, selection: _subtitleSelectionRun);
        } else if (arguments['subtitle'] case final PlayerSubtitle subtitle) {
          await _selectExternalSubtitle(
            id,
            selection: _subtitleSelectionRun,
            subtitle: subtitle,
          );
        } else {
          player.setMedia('', mdk.MediaType.subtitle);
          _externalSubtitle = null;
          _activeExternalSubtitleCues = const [];
          subtitleText.value = '';
          player.activeSubtitleTracks = [int.parse(id)];
          player.setProperty('subtitle', '1');
        }
        if (_owns(player, generation)) _publish(player);
      case PlayerCommand.addSubtitle:
        final subtitle = arguments['subtitle'] as PlayerSubtitle;
        final requestedId = arguments['id'] as String?;
        var index = _subtitles.length;
        while (_subtitles.containsKey('external-$index')) {
          index++;
        }
        final id = requestedId ?? 'external-$index';
        if (_subtitles.containsKey(id)) {
          throw StateError('MDK subtitle track ID is already in use');
        }
        _subtitles[id] = subtitle;
        try {
          if (arguments['select'] == true) {
            _pendingDefaultSubtitleId = null;
            await _selectExternalSubtitle(
              id,
              selection: ++_subtitleSelectionRun,
            );
          }
        } on Object {
          _subtitles.remove(id);
          rethrow;
        }
        _publish(_active);
      case PlayerCommand.addExternalAudio:
        final track = arguments['track'] as PlayerAudioTrack;
        final id = 'external-audio-${_externalAudio.length}';
        _externalAudio[id] = track;
        try {
          if (arguments['select'] == true) {
            await _selectExternalAudio(id, selection: ++_audioSelectionRun);
          }
        } on Object {
          _externalAudio.remove(id);
          rethrow;
        }
        _publish(_active);
    }
  }

  Future<void> _selectExternalSubtitle(
    String id, {
    required int selection,
    PlayerSubtitle? subtitle,
  }) async {
    final player = _active;
    final generation = _generation;
    subtitle ??= _subtitles[id]!;
    assert(() {
      debugPrint(
        'MDK subtitle: selecting external track '
        'playing=${player.state == mdk.PlaybackState.playing}',
      );
      return true;
    }());
    final path = await _subtitlePath(subtitle);
    if (!_owns(player, generation) || selection != _subtitleSelectionRun) {
      return;
    }
    final timelineCodec = _timelineSubtitleCodec(subtitle.codec);
    final cues = usesFlutterSubtitleOverlay && timelineCodec != null
        ? await _externalSubtitleCues(subtitle, path, timelineCodec)
        : const <MediaSubtitleCue>[];
    if (!_owns(player, generation) || selection != _subtitleSelectionRun) {
      return;
    }
    if (usesFlutterSubtitleOverlay && timelineCodec != null) {
      if ((player.mediaInfo.subtitle?.length ?? 0) > _internalSubtitleCount) {
        await _clearExternalMedia(
          player,
          mdk.MediaType.subtitle,
          _internalSubtitleCount,
        );
      }
      if (!_owns(player, generation) || selection != _subtitleSelectionRun) {
        return;
      }
      player.activeSubtitleTracks = [];
      player.setProperty('subtitle', '0');
      _activeExternalSubtitleCues = cues;
      _externalSubtitle = id;
      _publish(player);
      return;
    }
    await _clearExternalMedia(
      player,
      mdk.MediaType.subtitle,
      _internalSubtitleCount,
    );
    if (!_owns(player, generation) || selection != _subtitleSelectionRun) {
      return;
    }
    player.setMedia(path, mdk.MediaType.subtitle);
    final index = await _waitForExternalTrack(
      player,
      mdk.MediaType.subtitle,
      _internalSubtitleCount,
    );
    if (!_owns(player, generation) || selection != _subtitleSelectionRun) {
      return;
    }
    player.activeSubtitleTracks = [index];
    player.setProperty('subtitle', '1');
    _externalSubtitle = id;
    _activeExternalSubtitleCues = const [];
    subtitleText.value = '';
  }

  Future<List<MediaSubtitleCue>> _externalSubtitleCues(
    PlayerSubtitle subtitle,
    String path,
    String codec,
  ) async {
    if (subtitle.cues.isNotEmpty) return subtitle.cues;
    final file = File(path);
    final length = await file.length();
    if (length <= 0 || length > SubtitlePlaybackPolicy.maximumSubtitleBytes) {
      throw const FormatException('MDK text subtitle size is invalid');
    }
    final prepared = await LocalSubtitleTextCache().prepareForTimeline(
      MediaExternalSubtitle(uri: file.uri, label: subtitle.label, codec: codec),
      bytesLoader: (_) => file.readAsBytes(),
    );
    if (prepared.cues.isEmpty) {
      throw const FormatException(
        'MDK text subtitle contains no readable cues',
      );
    }
    return prepared.cues;
  }

  String? _timelineSubtitleCodec(String? codec) =>
      switch (codec?.trim().toLowerCase()) {
        'srt' || 'subrip' => 'srt',
        'vtt' || 'webvtt' => 'vtt',
        'ass' => 'ass',
        'ssa' => 'ssa',
        _ => null,
      };

  String _subtitleTextAt(Duration position) {
    final cues = _activeExternalSubtitleCues;
    var low = 0;
    var high = cues.length;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (cues[middle].start <= position) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    final candidate = low - 1;
    if (candidate < 0 || cues[candidate].end <= position) return '';
    return cues[candidate].text;
  }

  Future<void> _selectExternalAudio(String id, {required int selection}) async {
    final player = _active;
    final generation = _generation;
    await _clearExternalMedia(player, mdk.MediaType.audio, _internalAudioCount);
    if (!_owns(player, generation) || selection != _audioSelectionRun) return;
    player.setMedia(_externalAudio[id]!.url.toString(), mdk.MediaType.audio);
    final index = await _waitForExternalTrack(
      player,
      mdk.MediaType.audio,
      _internalAudioCount,
    );
    if (!_owns(player, generation) || selection != _audioSelectionRun) return;
    player.activeAudioTracks = [index];
    _selectedExternalAudio = id;
  }

  Future<String> _subtitlePath(PlayerSubtitle subtitle) async {
    final generation = _generation;
    final uri = subtitle.url;
    if (uri.scheme == 'file') return File.fromUri(uri).path;
    if (uri.scheme != 'http' && uri.scheme != 'https') return uri.toString();
    final cached = _subtitleFiles[uri.toString()];
    if (cached != null) return cached;

    final client = CoveNetworkSecurity.createClient();
    try {
      final response = await client
          .get(uri)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw StateError(
          'MDK subtitle download failed (HTTP ${response.statusCode})',
        );
      }
      if (generation != _generation) throw StateError('Playback was replaced');
      final bytes = response.bodyBytes;
      if (bytes.isEmpty ||
          bytes.length > SubtitlePlaybackPolicy.maximumSubtitleBytes) {
        throw const FormatException('MDK subtitle size is invalid');
      }
      var directory = _subtitleDirectory;
      if (directory == null) {
        directory = await (await getTemporaryDirectory()).createTemp(
          'cove_mdk_subtitles_',
        );
        if (generation != _generation) {
          await directory.delete(recursive: true);
          throw StateError('Playback was replaced');
        }
        _subtitleDirectory = directory;
      }
      final codec = subtitle.codec?.toLowerCase();
      final extension = switch (codec) {
        'subrip' => 'srt',
        'webvtt' => 'vtt',
        'ssa' => 'ass',
        'srt' || 'vtt' || 'ass' || 'sup' => codec!,
        _ => 'subtitle',
      };
      final file = File(
        '${directory.path}${Platform.pathSeparator}'
        'external-${_subtitleFiles.length}.$extension',
      );
      await file.writeAsBytes(bytes, flush: true);
      if (generation != _generation) throw StateError('Playback was replaced');
      _subtitleFiles[uri.toString()] = file.path;
      return file.path;
    } finally {
      client.close();
    }
  }

  Future<void> _clearExternalMedia(
    mdk.Player player,
    mdk.MediaType type,
    int internalCount,
  ) async {
    final generation = _generation;
    player.setMedia('', type);
    for (var attempt = 0; attempt < 50; attempt++) {
      if (!_owns(player, generation)) throw StateError('Playback was replaced');
      final count = type == mdk.MediaType.audio
          ? player.mediaInfo.audio?.length ?? 0
          : player.mediaInfo.subtitle?.length ?? 0;
      if (count <= internalCount) return;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    throw StateError('MDK could not release the previous external track');
  }

  Future<int> _waitForExternalTrack(
    mdk.Player player,
    mdk.MediaType type,
    int oldCount,
  ) async {
    final generation = _generation;
    for (var attempt = 0; attempt < 50; attempt++) {
      if (!_owns(player, generation)) throw StateError('Playback was replaced');
      final count = type == mdk.MediaType.audio
          ? player.mediaInfo.audio?.length ?? 0
          : player.mediaInfo.subtitle?.length ?? 0;
      if (count > oldCount) return count - 1;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final trackType = type == mdk.MediaType.subtitle ? 'subtitle' : 'audio';
    throw StateError('MDK could not load the external $trackType track');
  }

  @override
  Future<void> play() async => _active.state = mdk.PlaybackState.playing;
  @override
  Future<void> pause() async => _active.state = mdk.PlaybackState.paused;
  @override
  Future<void> stop() async {
    _ready = false;
    _player?.state = mdk.PlaybackState.stopped;
  }

  @override
  Future<void> setRate(double rate) async => _active.playbackRate = rate;
  @override
  Future<void> setVolume(double volume) async =>
      _active.volume = volume.clamp(0, 100) / 100;
  @override
  Future<void> seek(Duration position) async {
    final player = _active;
    final generation = _generation;
    final result = await player.seek(
      position: position.inMilliseconds,
      flags: mdk.SeekFlag(
        mdk.SeekFlag.fromStart |
            (_seekMode == SeekMode.fast ? mdk.SeekFlag.keyFrame : 0),
      ),
    );
    if (!_owns(player, generation)) return;
    if (result < 0) throw StateError('MDK seek failed ($result)');
    if (_endReported) {
      _endReported = false;
      player.state = mdk.PlaybackState.playing;
    }
    _publish(player);
  }

  @override
  void setSeekMode(SeekMode mode) => _seekMode = mode;

  @override
  Future<void> frameStep({required bool backward}) async {
    final player = _active;
    if ((player.mediaInfo.video?.firstOrNull?.codec.frameRate ?? 0) <= 0) {
      throw UnsupportedError('Frame rate is unavailable');
    }
    player.state = mdk.PlaybackState.paused;
    final result = await player.seek(
      position: backward ? -1 : 1,
      flags: const mdk.SeekFlag(mdk.SeekFlag.fromNow | mdk.SeekFlag.frame),
    );
    if (result < 0) throw StateError('MDK frame step failed ($result)');
  }

  @override
  Future<Uint8List?> screenshot() async {
    final player = _active;
    final codec = player.mediaInfo.video?.firstOrNull?.codec;
    if (codec == null || codec.width <= 0 || codec.height <= 0) return null;
    final bytes = await player
        .snapshot(width: codec.width, height: codec.height)
        .timeout(const Duration(seconds: 5), onTimeout: () => null);
    if (bytes == null || bytes.length != codec.width * codec.height * 4) {
      return null;
    }
    final image = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      bytes,
      codec.width,
      codec.height,
      ui.PixelFormat.bgra8888,
      image.complete,
    );
    final value = await image.future;
    try {
      final png = await value.toByteData(format: ui.ImageByteFormat.png);
      return png?.buffer.asUint8List();
    } finally {
      value.dispose();
    }
  }

  @override
  Future<void> setSubtitleStyle({
    required double scale,
    bool bold = false,
    double secondaryScale = 1,
    int secondaryPosition = 0,
    SubtitleAssOverride primaryAssOverride = SubtitleAssOverride.no,
    SubtitleAssOverride secondaryAssOverride = SubtitleAssOverride.strip,
    required double bottomPadding,
    double topPadding = .05,
    int backgroundColor = 0xFF000000,
    double backgroundOpacity = 0,
    required int delayMilliseconds,
    required int color,
    required double opacity,
    required double outlineSize,
    required double shadowOffset,
    String? fontPath,
    String? fontFamily,
  }) async {
    final player = _active;
    player.setProperty('subtitle.scale', scale.toString());
    final videoHeight = player.mediaInfo.video?.firstOrNull?.codec.height ?? 0;
    player.setProperty(
      'subtitle.margin.y',
      (bottomPadding * videoHeight).round().toString(),
    );
    final rgba =
        ((color & 0xffffff) << 8) | (opacity * 255).round().clamp(0, 255);
    player.setProperty('subtitle.color', rgba.toString());
    player.setProperty('subtitle.border', outlineSize.toString());
    player.setProperty('subtitle.shadow', shadowOffset.toString());
    if (fontFamily != null) player.setProperty('subtitle.font', fontFamily);
    if (fontPath != null) player.setProperty('subtitle.fonts.file', fontPath);
  }

  @override
  Future<void> release({Object? owner}) async {
    if (owner != null && !identical(_owner, owner)) return;
    _owner = null;
    _generation++;
    _subtitleSelectionRun++;
    _activeExternalSubtitleCues = const [];
    subtitleText.value = '';
    await _releasePlayer();
  }

  Future<void> _releasePlayer() async {
    _poll?.cancel();
    _poll = null;
    final player = _player;
    _player = null;
    _pendingDefaultSubtitleId = null;
    final subtitleDirectory = _subtitleDirectory;
    _subtitleDirectory = null;
    _subtitleFiles.clear();
    textureId.value = null;
    if (player == null) {
      await _releaseFuture;
      if (subtitleDirectory != null) {
        await subtitleDirectory.delete(recursive: true);
      }
      return;
    }
    player.onEvent(null);
    player.onMediaStatus(null);
    player.onStateChanged(null);
    _ready = false;
    player.state = mdk.PlaybackState.stopped;
    _releaseFuture = Future.wait<void>([_releaseFuture, player.disposeAsync()])
        .then((_) {});
    await _releaseFuture;
    if (subtitleDirectory != null) {
      await subtitleDirectory.delete(recursive: true);
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await release();
    textureId.dispose();
    renderSize.dispose();
    snapshot.dispose();
    tracks.dispose();
    firstFrame.dispose();
    subtitleText.dispose();
    await errors.close();
    await ended.close();
  }
}
