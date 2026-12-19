import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart';
import 'package:flutter/services.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../core/diagnostics/crash_report.dart';
import '../core/diagnostics/runtime_diagnostic_log.dart';
import '../core/storage/app_preferences.dart';
import '../core/domain/anime4k_policy.dart';
import '../core/domain/video_audio_processing.dart';
import 'anime4k_apply_failure.dart';
import 'web_playback_policy.dart';
import 'mpv_buffer_policy.dart';
import 'linux_mpv_stability.dart';
import 'mpv_core_capabilities.dart';
import 'mpv_anime4k_assets.dart';
import 'mpv_native_options.dart';
import 'mpv_network_policy.dart';
import 'mpv_tls_relay.dart';
import 'player_engine.dart';
import 'playback_video_state.dart';
import 'native_video_controller.dart';
import 'subtitle_layout_policy.dart';
import 'subtitle_playback_policy.dart';
import 'subtitle_font_store.dart';

class MpvVideoController implements NativeVideoController {
  Player? _player;
  final Map<String, PlayerSubtitle> _deferredExternalSubtitles = {};
  final Map<String, String> _deferredSubtitleIdsByUri = {};
  final Map<String, String> _loadedExternalSubtitleIds = {};
  final Set<String> _loadingExternalSubtitleUris = {};
  final Set<String> _loadedExternalAudioUris = {};
  final Set<String> _loadingExternalAudioUris = {};
  String? _secondarySubtitleId;
  MpvCoreCapabilities _coreCapabilities = const MpvCoreCapabilities.unknown();
  Anime4kMode? _activeAnime4kMode;
  bool _dynamicCropEnabled = false;
  Timer? _dynamicCropTimer;
  String? _previousHwdecForCrop;
  String? _lastPendingCrop;
  String? _appliedVideoCrop;
  var _attachmentGeneration = 0;
  var _nextDeferredSubtitleId = 0;
  var _subtitleSelectionRevision = 0;
  var _secondarySubtitleSelectionRevision = 0;
  bool _preferredExternalSubtitlePending = false;
  bool get preferredExternalSubtitlePending => _preferredExternalSubtitlePending;
  VoidCallback? _onTracksChanged;
  VoidCallback? _onSecondarySubtitleChanged;
  Future<void> _subtitleSelectionQueue = Future<void>.value();

  Future<void> _enqueueSubtitleSelection(
    Future<void> Function() action, {
    bool Function()? isCurrent,
  }) {
    final player = _player;
    final generation = _attachmentGeneration;
    final ready = _subtitleSelectionQueue.then<void>(
      (_) {}, onError: (Object _, StackTrace _) {},
    );
    final operation = ready.then((_) async {
      if (player == null || !identical(_player, player) ||
          generation != _attachmentGeneration || isCurrent?.call() == false) {
        return;
      }
      await action();
    });
    _subtitleSelectionQueue = operation;
    return operation;
  }

  @override
  PlayerCapabilities get capabilities => MpvVideo.capabilities;

  @override
  Future<void> execute(
    PlayerCommand command, {
    Map<String, Object?> arguments = const {},
  }) {
    return switch (command) {
      PlayerCommand.setSpeed => setRate((arguments['speed'] as num).toDouble()),
      PlayerCommand.setVolume => setVolume(
        (arguments['volume'] as num).toDouble(),
      ),
      PlayerCommand.frameStep => frameStep(
        backward: arguments['backward'] == true,
      ),
      PlayerCommand.selectTrack => _selectTrack(arguments),
      PlayerCommand.addSubtitle => addSubtitle(
        arguments['subtitle'] as PlayerSubtitle,
        select: arguments['select'] == true,
      ),
      PlayerCommand.addExternalAudio => addAudioTrack(
        arguments['track'] as PlayerAudioTrack,
        select: arguments['select'] == true,
      ),
    };
  }

  Anime4kMode? get activeAnime4kMode => _activeAnime4kMode;

  void recordAnime4kPlan(Anime4kPlan plan) {
    _activeAnime4kMode =
        plan.fallbackReason == Anime4kFallbackReason.nativeApplicationFailed
        ? null
        : plan.effectiveMode;
  }

  Future<Anime4kPlan> applyAnime4kMode(Anime4kMode mode) async {
    final player = _player?.platform;
    if (player is! NativePlayer) throw StateError('MPV 播放器尚未就绪');
    final plan = Anime4kPolicy.resolve(mode);
    try {
      await player.command(const [
        'change-list',
        'glsl-shaders',
        'clr',
        '',
      ], throwOnError: true);
      if (!plan.isEnabled) {
        _activeAnime4kMode = Anime4kMode.off;
        return plan;
      }
      for (final asset in plan.shaderAssets) {
        final file = await materializeAnime4kShader(asset);
        await player.command([
          'change-list',
          'glsl-shaders',
          'append',
          file.path,
        ], throwOnError: true);
      }
      _activeAnime4kMode = plan.effectiveMode;
      return plan;
    } on Object {
      try {
        await player.command(const [
          'change-list',
          'glsl-shaders',
          'clr',
          '',
        ], throwOnError: true);
        _activeAnime4kMode = Anime4kMode.off;
        throw const Anime4kApplyFailure(cleanupSucceeded: true);
      } on Anime4kApplyFailure {
        rethrow;
      } on Object {
        _activeAnime4kMode = null;
        throw const Anime4kApplyFailure(cleanupSucceeded: false);
      }
    }
  }

  bool get dynamicBlackBarCropEnabled => _dynamicCropEnabled;

  /// Dynamically detects letterbox/pillarbox black bars via libmpv cropdetect
  /// and applies GPU-side `video-crop` while staying compatible with hwdec.
  Future<bool> setDynamicBlackBarCrop(bool enabled) async {
    final player = _player;
    final native = player?.platform;
    if (player == null || native is! NativePlayer) {
      _dynamicCropEnabled = false;
      return false;
    }
    if (enabled == _dynamicCropEnabled &&
        (!enabled || _dynamicCropTimer != null)) {
      return _dynamicCropEnabled;
    }
    if (!enabled) {
      await _teardownDynamicBlackBarCrop(player: player, native: native);
      return false;
    }

    final generation = _attachmentGeneration;
    try {
      final currentHwdec = (await native.getProperty('hwdec')).trim();
      if (!identical(_player, player) || generation != _attachmentGeneration) {
        return false;
      }
      if (currentHwdec.isNotEmpty &&
          currentHwdec != 'no' &&
          !currentHwdec.endsWith('-copy')) {
        _previousHwdecForCrop ??= currentHwdec;
        await native.setProperty('hwdec', 'auto-copy');
      }
      await native.command([
        'vf',
        'add',
        '@cove_cropdetect:lavfi=[cropdetect=limit=24:round=2:reset=0]',
      ], throwOnError: true);
    } on Object {
      await _teardownDynamicBlackBarCrop(player: player, native: native);
      return false;
    }
    if (!identical(_player, player) || generation != _attachmentGeneration) {
      return false;
    }
    _dynamicCropEnabled = true;
    _lastPendingCrop = null;
    _appliedVideoCrop = null;
    _dynamicCropTimer?.cancel();
    _dynamicCropTimer = Timer.periodic(
      const Duration(milliseconds: 800),
      (_) => unawaited(_pollDynamicCrop(player, generation)),
    );
    return true;
  }

  Future<void> _pollDynamicCrop(Player player, int generation) async {
    if (!_dynamicCropEnabled ||
        !identical(_player, player) ||
        generation != _attachmentGeneration) {
      return;
    }
    final native = player.platform;
    if (native is! NativePlayer) return;
    try {
      final values = await Future.wait([
        native.getProperty('vf-metadata/cove_cropdetect/lavfi.cropdetect.w'),
        native.getProperty('vf-metadata/cove_cropdetect/lavfi.cropdetect.h'),
        native.getProperty('vf-metadata/cove_cropdetect/lavfi.cropdetect.x'),
        native.getProperty('vf-metadata/cove_cropdetect/lavfi.cropdetect.y'),
      ]);
      if (!_dynamicCropEnabled ||
          !identical(_player, player) ||
          generation != _attachmentGeneration) {
        return;
      }
      final w = int.tryParse(values[0].trim());
      final h = int.tryParse(values[1].trim());
      final x = int.tryParse(values[2].trim());
      final y = int.tryParse(values[3].trim());
      if (w == null || h == null || x == null || y == null || w <= 0 || h <= 0) {
        return;
      }
      final sourceW =
          player.state.videoParams.dw ??
          player.state.videoParams.w ??
          int.tryParse((await native.getProperty('video-params/w')).trim());
      final sourceH =
          player.state.videoParams.dh ??
          player.state.videoParams.h ??
          int.tryParse((await native.getProperty('video-params/h')).trim());
      if (sourceW == null || sourceH == null || sourceW <= 0 || sourceH <= 0) {
        return;
      }
      final areaRatio = (w * h) / (sourceW * sourceH);
      if (areaRatio < 0.45 || areaRatio > 0.96) return;

      final cropSpec = '${w}x$h+$x+$y';
      if (_lastPendingCrop != cropSpec) {
        _lastPendingCrop = cropSpec;
        return;
      }
      if (_appliedVideoCrop == cropSpec) return;
      await native.setProperty('video-crop', cropSpec);
      if (_dynamicCropEnabled &&
          identical(_player, player) &&
          generation == _attachmentGeneration) {
        _appliedVideoCrop = cropSpec;
      }
    } on Object {
      // Transient metadata gaps before the first decoded frame are expected.
    }
  }

  Future<void> _teardownDynamicBlackBarCrop({
    Player? player,
    NativePlayer? native,
  }) async {
    _dynamicCropEnabled = false;
    _dynamicCropTimer?.cancel();
    _dynamicCropTimer = null;
    _lastPendingCrop = null;
    final previousHwdec = _previousHwdecForCrop;
    _previousHwdecForCrop = null;
    final hadAppliedCrop = _appliedVideoCrop != null;
    _appliedVideoCrop = null;
    if (player == null || native == null || !identical(_player, player)) return;
    try {
      await native.command(const ['vf', 'remove', '@cove_cropdetect']);
    } on Object {
      // Filter may already be absent.
    }
    if (hadAppliedCrop) {
      try {
        await native.setProperty('video-crop', '');
      } on Object {
        // Ignore if VO is already torn down.
      }
    }
    if (previousHwdec != null) {
      try {
        await native.setProperty('hwdec', previousHwdec);
      } on Object {
        // Ignore if player is disposing.
      }
    }
  }

  Future<void> _selectTrack(Map<String, Object?> arguments) {
    final type = arguments['type'];
    if (type == 'audio') {
      final id = arguments['id'] as String?;
      return id == null ? Future.value() : selectAudio(id);
    }
    if (type == 'secondarySubtitle') {
      return selectSecondarySubtitle(arguments['id'] as String?);
    }
    return selectSubtitle(arguments['id'] as String?);
  }

  void _attach(
    Player player,
    List<PlayerSubtitle> externalSubtitles,
    VoidCallback onTracksChanged, {
    VoidCallback? onSecondarySubtitleChanged,
  }) {
    _attachmentGeneration += 1;
    _player = player;
    _onTracksChanged = onTracksChanged;
    _onSecondarySubtitleChanged = onSecondarySubtitleChanged;
    _deferredExternalSubtitles.clear();
    _deferredSubtitleIdsByUri.clear();
    _loadedExternalSubtitleIds.clear();
    _loadingExternalSubtitleUris.clear();
    _loadedExternalAudioUris.clear();
    _loadingExternalAudioUris.clear();
    _secondarySubtitleId = null;
    _coreCapabilities = const MpvCoreCapabilities.unknown();
    _activeAnime4kMode = null;
    _dynamicCropEnabled = false;
    _dynamicCropTimer?.cancel();
    _dynamicCropTimer = null;
    _previousHwdecForCrop = null;
    _lastPendingCrop = null;
    _appliedVideoCrop = null;
    _preferredExternalSubtitlePending =
        externalSubtitles.any((subtitle) => subtitle.selectedByDefault);
    _updateExternalSubtitles(externalSubtitles);
  }

  void _detach(Player player) {
    if (!identical(_player, player)) return;
    _attachmentGeneration += 1;
    _player = null;
    _onTracksChanged = null;
    _onSecondarySubtitleChanged = null;
    _deferredExternalSubtitles.clear();
    _deferredSubtitleIdsByUri.clear();
    _loadedExternalSubtitleIds.clear();
    _loadingExternalSubtitleUris.clear();
    _loadedExternalAudioUris.clear();
    _loadingExternalAudioUris.clear();
    _secondarySubtitleId = null;
    _coreCapabilities = const MpvCoreCapabilities.unknown();
    _dynamicCropEnabled = false;
    _dynamicCropTimer?.cancel();
    _dynamicCropTimer = null;
    _previousHwdecForCrop = null;
    _lastPendingCrop = null;
    _appliedVideoCrop = null;
    _preferredExternalSubtitlePending = false;
  }

  void _updateExternalSubtitles(List<PlayerSubtitle> subtitles) {
    final activeUris = subtitles
        .map((subtitle) => subtitle.url.toString())
        .toSet();
    _deferredExternalSubtitles.removeWhere(
      (_, subtitle) => !activeUris.contains(subtitle.url.toString()),
    );
    _deferredSubtitleIdsByUri.removeWhere(
      (uri, _) => !activeUris.contains(uri),
    );
    for (final subtitle in subtitles) {
      final uri = subtitle.url.toString();
      final id = _deferredSubtitleIdsByUri.putIfAbsent(
        uri,
        () => 'cove-external-${_nextDeferredSubtitleId++}',
      );
      _deferredExternalSubtitles[id] = subtitle;
    }
  }

  List<PlaybackVideoTrack> _deferredSubtitleTracks(
    Set<String> nativeIds,
    String selectedId,
  ) => [
    for (final entry in _deferredExternalSubtitles.entries)
      if (!nativeIds.contains(
        _loadedExternalSubtitleIds[entry.value.url.toString()],
      ))
        PlaybackVideoTrack(
          id: entry.key,
          label: entry.value.label,
          language: null,
          selected:
              _loadedExternalSubtitleIds[entry.value.url.toString()] ==
              selectedId,
        ),
  ];

  void _markExternalAudioLoaded(Player player, Uri uri) {
    if (identical(_player, player)) {
      _loadedExternalAudioUris.add(uri.toString());
    }
  }

  @override
  Future<Uint8List?> screenshot() =>
      _player?.screenshot(format: 'image/png') ?? Future.value(null);

  @override
  Future<void> play() => _player?.play() ?? Future.value();
  @override
  Future<void> pause() => _player?.pause() ?? Future.value();
  @override
  Future<void> stop() => _player?.stop() ?? Future.value();
  @override
  Future<void> seek(Duration position) =>
      _player?.seek(position) ?? Future.value();
  @override
  Future<void> setRate(double rate) => _player?.setRate(rate) ?? Future.value();
  @override
  Future<void> setVolume(double volume) =>
      _player?.setVolume(volume.clamp(0.0, 100.0).toDouble()) ?? Future.value();

  Future<void> setAudioDelay(int milliseconds) {
    final player = _player;
    if (player == null) return Future.value();
    return runMpvCommand(player, [
      'set',
      'audio-delay',
      (milliseconds / 1000).toString(),
    ]);
  }

  @override
  Future<void> frameStep({required bool backward}) {
    final player = _player;
    if (player == null) return Future.value();
    return runMpvCommand(player, [backward ? 'frame-back-step' : 'frame-step']);
  }

  @override
  Future<void> setSubtitleStyle({
    required double scale,
    bool bold = false,
    double secondaryScale = 1.0,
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
  }) {
    final player = _player;
    if (player == null) return Future.value();
    return applyMpvSubtitleStyle(
      player,
      subtitleScale: scale,
      subtitleBold: bold,
      secondarySubtitleScale: secondaryScale,
      secondarySubtitlePosition: secondaryPosition,
      primaryAssOverride: primaryAssOverride,
      secondaryAssOverride: secondaryAssOverride,
      subtitleBottomPadding: bottomPadding,
      subtitleTopPadding: topPadding,
      subtitleBackgroundColor: backgroundColor,
      subtitleBackgroundOpacity: backgroundOpacity,
      subtitleDelayMilliseconds: delayMilliseconds,
      subtitleColor: color,
      subtitleOpacity: opacity,
      subtitleOutlineSize: outlineSize,
      subtitleShadowOffset: shadowOffset,
      subtitleFontPath: fontPath,
      subtitleFontFamily: fontFamily,
      coreCapabilities: _coreCapabilities,
    );
  }

  Future<void> selectAudio(String id) async {
    final player = _player;
    if (player == null) return;
    final track = player.state.tracks.audio
        .where((track) => track.id == id)
        .firstOrNull;
    if (track != null) await player.setAudioTrack(track);
  }

  Uri? externalSubtitleUriForId(String? id) {
    if (id == null) return null;
    final deferred = _deferredExternalSubtitles[id];
    if (deferred != null) return deferred.url;
    for (final entry in _loadedExternalSubtitleIds.entries) {
      if (entry.value == id) return Uri.tryParse(entry.key);
    }
    return null;
  }

  String? _resolveSubtitleNativeId(String? id) {
    if (id == null) return null;
    final deferred = _deferredExternalSubtitles[id];
    if (deferred != null) {
      return _loadedExternalSubtitleIds[deferred.url.toString()];
    }
    return id;
  }

  Future<String?> _activePrimarySubtitleNativeId(Player player) async {
    final native = player.platform;
    var active = '';
    if (native is NativePlayer) {
      try {
        active = (await native.getProperty('sid')).trim();
      } on Object {
        active = '';
      }
    }
    if (active.isEmpty) {
      active = player.state.track.subtitle.id.trim();
    }
    if (active.isEmpty || active == 'no' || active == 'auto') {
      return null;
    }
    return active;
  }

  Future<void> selectSubtitle(String? id) {
    final revision = ++_subtitleSelectionRevision;
    return _enqueueSubtitleSelection(() => _selectSubtitleNow(id),
        isCurrent: () => revision == _subtitleSelectionRevision);
  }

  Future<void> _selectSubtitleNow(String? id) async {
    final player = _player;
    if (player == null) return;
    try {
      if (id == null) {
        await player.setSubtitleTrack(SubtitleTrack.no());
      } else {
        final deferred = _deferredExternalSubtitles[id];
        if (deferred != null) {
          await _addSubtitleNow(deferred, select: true);
        } else {
          final track = player.state.tracks.subtitle
              .where((track) => track.id == id)
              .firstOrNull;
          if (track != null) {
            await player.setSubtitleTrack(track);
          } else if (RegExp(r'^[1-9]\d*$').hasMatch(id)) {
            await player.setSubtitleTrack(SubtitleTrack(id, null, null));
          } else {
            throw StateError('MPV subtitle track is unavailable');
          }
        }
      }
      if (id != null && _secondarySubtitleId != null) {
        final activePrimary = await _activePrimarySubtitleNativeId(player);
        final secondaryNative = _resolveSubtitleNativeId(_secondarySubtitleId);
        if (_secondarySubtitleId == id ||
            (activePrimary != null && activePrimary == secondaryNative)) {
          try {
            await runMpvCommand(player, const ['set', 'secondary-sid', 'no']);
          } on Object {
            // Clearing a colliding secondary track must not fail primary selection.
          }
          _secondarySubtitleId = null;
          _onSecondarySubtitleChanged?.call();
          _onTracksChanged?.call();
        }
      }
      unawaited(_recordSubtitleState('mpv_subtitle_selected'));
    } catch (error) {
      unawaited(
        _recordSubtitleState(
          'mpv_subtitle_select_failed',
          level: RuntimeDiagnosticLevel.warning,
          error: error,
        ),
      );
      rethrow;
    }
  }

  Future<void> selectSecondarySubtitle(String? id) {
    final revision = ++_secondarySubtitleSelectionRevision;
    return _enqueueSubtitleSelection(() => _selectSecondarySubtitleNow(id),
        isCurrent: () => revision == _secondarySubtitleSelectionRevision);
  }

  Future<void> _selectSecondarySubtitleNow(String? id) async {
    final player = _player;
    if (player == null) return;
    var nativeId = id;
    if (id != null) {
      final deferred = _deferredExternalSubtitles[id];
      if (deferred != null) {
        await _addSubtitleNow(deferred, select: false);
        nativeId = _loadedExternalSubtitleIds[deferred.url.toString()];
        if (nativeId == null) return;
      }
      final activePrimary = await _activePrimarySubtitleNativeId(player);
      if (activePrimary != null && activePrimary == nativeId) {
        try {
          await runMpvCommand(player, const ['set', 'secondary-sid', 'no']);
        } on Object {
          // Ignore if already unset.
        }
        _secondarySubtitleId = null;
        _onSecondarySubtitleChanged?.call();
        _onTracksChanged?.call();
        return;
      }
    }
    await runMpvCommand(player, ['set', 'secondary-sid', nativeId ?? 'no'], throwOnError: true);
    final native = player.platform;
    if (native is! NativePlayer ||
        (await native.getProperty('secondary-sid')).trim() != (nativeId ?? 'no')) {
      throw StateError('MPV secondary subtitle selection failed');
    }
    _secondarySubtitleId = id;
    _onSecondarySubtitleChanged?.call();
    _onTracksChanged?.call();
  }

  Future<void> addSubtitle(
    PlayerSubtitle subtitle, {
    required bool select,
    int? expectedRevision,
  }) {
    final revision = expectedRevision ??
        (select ? ++_subtitleSelectionRevision : _subtitleSelectionRevision);
    return _enqueueSubtitleSelection(() => _addSubtitleNow(subtitle, select: select),
        isCurrent: () => revision == _subtitleSelectionRevision);
  }

  Future<void> applyAutomaticSubtitle(
    PlayerSubtitle subtitle, {
    required bool secondary,
    required bool Function() isCurrent,
  }) {
    final revision = secondary
        ? ++_secondarySubtitleSelectionRevision : ++_subtitleSelectionRevision;
    bool valid() => isCurrent() && (secondary
        ? revision == _secondarySubtitleSelectionRevision
        : revision == _subtitleSelectionRevision);
    return _enqueueSubtitleSelection(() async {
      if (!secondary) {
        await _addSubtitleNow(subtitle, select: true);
        return;
      }
      await _addSubtitleNow(subtitle, select: false);
      if (!valid()) return;
      final id = _loadedExternalSubtitleIds[subtitle.url.toString()];
      if (id == null) throw StateError('MPV subtitle was not loaded');
      await _selectSecondarySubtitleNow(id);
    }, isCurrent: valid);
  }

  Future<void> _addSubtitleNow(
    PlayerSubtitle subtitle, {
    required bool select,
  }) async {
    final player = _player;
    if (player == null) return;
    final attachmentGeneration = _attachmentGeneration;
    final sourceKey = subtitle.url.toString();
    final loadedId = _loadedExternalSubtitleIds[sourceKey];
    if (loadedId != null) {
      if (select) await _selectSubtitleNow(loadedId);
      return;
    }
    if (!_loadingExternalSubtitleUris.add(sourceKey)) return;
    final native = player.platform;
    if (native is! NativePlayer) {
      _loadingExternalSubtitleUris.remove(sourceKey);
      throw UnsupportedError('MPV subtitle properties are unavailable');
    }
    try {
      final previousId = (await native.getProperty('sid')).trim();
      await runMpvCommand(
        player,
        ['sub-add', sourceKey, 'select', subtitle.label, 'auto'],
        throwOnError: true,
      );
      if (!identical(_player, player) ||
          attachmentGeneration != _attachmentGeneration) {
        return;
      }
      final currentId = (await native.getProperty('sid')).trim();
      if (!RegExp(r'^[1-9]\d*$').hasMatch(currentId)) {
        throw StateError('MPV did not expose the loaded subtitle track');
      }
      _loadedExternalSubtitleIds[sourceKey] = currentId;
      unawaited(_recordSubtitleState('mpv_subtitle_external_loaded'));
      if (select) {
        _onTracksChanged?.call();
        return;
      }
      if (previousId == 'no') {
        await player.setSubtitleTrack(SubtitleTrack.no());
      } else if (previousId == 'auto') {
        await player.setSubtitleTrack(SubtitleTrack.auto());
      } else if (RegExp(r'^[1-9]\d*$').hasMatch(previousId)) {
        await player.setSubtitleTrack(SubtitleTrack(previousId, null, null));
      } else {
        throw StateError('MPV original subtitle track is unavailable');
      }
      _onTracksChanged?.call();
    } finally {
      if (attachmentGeneration == _attachmentGeneration) {
        _loadingExternalSubtitleUris.remove(sourceKey);
      }
    }
  }

  Future<void> _recordSubtitleState(
    String event, {
    RuntimeDiagnosticLevel level = RuntimeDiagnosticLevel.info,
    Object? error,
  }) async {
    final player = _player;
    if (player == null) return;
    final nativePlayer = player.platform;
    if (nativePlayer is! NativePlayer) return;

    Future<String?> property(String name) async {
      try {
        final value = await nativePlayer.getProperty(name);
        return value.trim().isEmpty ? null : value.trim();
      } catch (_) {
        return null;
      }
    }

    final values = await Future.wait([
      property('sid'),
      property('sub-visibility'),
      property('secondary-sid'),
      property('track-list/count'),
    ]);
    RuntimeDiagnosticLog.instance.record(
      level: level,
      category: RuntimeDiagnosticCategory.playback,
      event: event,
      fields: {
        'sid': values[0],
        'sub_visibility': values[1],
        'secondary_sid': values[2],
        'track_count': values[3],
        'state_subtitle_id': player.state.track.subtitle.id,
        'native_subtitle_count': player.state.tracks.subtitle.length,
        'native_subtitle_ids': player.state.tracks.subtitle
            .map((track) => track.id)
            .join(','),
        'external_loaded_count': _loadedExternalSubtitleIds.length,
        'external_pending_count': _deferredExternalSubtitles.length,
        'error': error,
      },
    );
  }

  Future<void> addAudioTrack(
    PlayerAudioTrack track, {
    required bool select,
  }) async {
    final player = _player;
    if (player == null) return;
    final attachmentGeneration = _attachmentGeneration;
    final sourceKey = track.url.toString();
    if (_loadedExternalAudioUris.contains(sourceKey) ||
        !_loadingExternalAudioUris.add(sourceKey)) {
      return;
    }
    final previous = player.state.track.audio;
    try {
      await player.setAudioTrack(
        AudioTrack.uri(sourceKey, title: track.label, language: track.language),
      );
      if (!identical(_player, player) ||
          attachmentGeneration != _attachmentGeneration) {
        return;
      }
      _loadedExternalAudioUris.add(sourceKey);
      if (!select) {
        try {
          await player.setAudioTrack(previous);
        } catch (_) {
          // The optional sidecar remains loaded even if the previous track
          // cannot be restored by the native backend.
        }
      }
    } finally {
      if (attachmentGeneration == _attachmentGeneration) {
        _loadingExternalAudioUris.remove(sourceKey);
      }
    }
  }

  @override
  Future<void> dispose() {
    _attachmentGeneration += 1;
    _player = null;
    _onTracksChanged = null;
    _onSecondarySubtitleChanged = null;
    _deferredExternalSubtitles.clear();
    _deferredSubtitleIdsByUri.clear();
    _loadedExternalSubtitleIds.clear();
    _loadingExternalSubtitleUris.clear();
    _loadedExternalAudioUris.clear();
    _loadingExternalAudioUris.clear();
    _secondarySubtitleId = null;
    _coreCapabilities = const MpvCoreCapabilities.unknown();
    _dynamicCropEnabled = false;
    _dynamicCropTimer?.cancel();
    _dynamicCropTimer = null;
    _previousHwdecForCrop = null;
    _lastPendingCrop = null;
    _appliedVideoCrop = null;
    return Future.value();
  }
}

class MpvVideo extends StatefulWidget {
  const MpvVideo({
    super.key,
    this.useTlsRelay = false,
    required this.source,
    required this.startPosition,
    required this.speed,
    required this.anime4kMode,
    required this.customConfiguration,
    required this.gpuNextEnabled,
    required this.hdrSubtitleBrightnessEnabled,
    required this.hdrSubtitlePeakNits,
    required this.hdrToneMapping,
    required this.hdrTargetPeakNits,
    required this.fastDecodeEnabled,
    required this.dolbyVisionFixEnabled,
    required this.stretchImageSubtitlesEnabled,
    required this.bufferPreset,
    required this.decoderPreference,
    required this.bufferTimeLimit,
    required this.bufferByteLimit,
    required this.audioOutputMode,
    required this.musicReplayGainMode,
    required this.musicSoundPreferences,
    required this.isMusic,
    required this.videoAudioMode,
    required this.onVideoAudioModeUnavailable,
    required this.subtitleScale,
    required this.subtitleBold,
    required this.resizeMode,
    required this.secondarySubtitleScale,
    required this.secondarySubtitlePosition,
    required this.primaryAssOverride,
    required this.secondaryAssOverride,
    required this.subtitleBottomPadding,
    required this.subtitleTopPadding,
    required this.subtitleBackgroundColor,
    required this.subtitleBackgroundOpacity,
    required this.audioDelayMilliseconds,
    required this.subtitleDelayMilliseconds,
    required this.subtitleColor,
    required this.subtitleOpacity,
    required this.subtitleOutlineSize,
    required this.subtitleShadowOffset,
    this.subtitleFontPath,
    this.subtitleFontFamily,
    required this.ignoreInvalidCertificates,
    required this.controller,
    required this.onSnapshot,
    required this.onTracks,
    required this.onCoreCapabilities,
    required this.onAnime4kPlan,
    required this.onCustomConfigurationRejected,
    this.onNativeOptionsWarning,
    required this.onFirstFrame,
    this.onExternalAudioFailure,
    required this.onMusicSoundUnavailable,
    required this.onCompleted,
    required this.onUnexpectedEnd,
    required this.onError,
  });

  final PlayerSource source;
  final bool useTlsRelay;
  static const capabilities = PlayerCapabilities.mpv();
  final Duration startPosition;
  final double speed;
  final Anime4kMode anime4kMode;
  final String customConfiguration;
  final bool gpuNextEnabled;
  final bool hdrSubtitleBrightnessEnabled;
  final int hdrSubtitlePeakNits;
  final MpvHdrToneMapping hdrToneMapping;
  final int hdrTargetPeakNits;
  final bool fastDecodeEnabled;
  final bool dolbyVisionFixEnabled;
  final bool stretchImageSubtitlesEnabled;
  final BufferPreset bufferPreset;
  final DecoderPreference decoderPreference;
  final BufferTimeLimit bufferTimeLimit;
  final BufferByteLimit bufferByteLimit;
  final AudioOutputMode audioOutputMode;
  final MusicReplayGainMode musicReplayGainMode;
  final MusicSoundPreferences musicSoundPreferences;
  final bool isMusic;
  final VideoAudioMode videoAudioMode;
  final VoidCallback onVideoAudioModeUnavailable;
  final double subtitleScale;
  final bool subtitleBold;
  final String resizeMode;
  final double secondarySubtitleScale;
  final int secondarySubtitlePosition;
  final SubtitleAssOverride primaryAssOverride;
  final SubtitleAssOverride secondaryAssOverride;
  final double subtitleBottomPadding;
  final double subtitleTopPadding;
  final int subtitleBackgroundColor;
  final double subtitleBackgroundOpacity;
  final int audioDelayMilliseconds;
  final int subtitleDelayMilliseconds;
  final int subtitleColor;
  final double subtitleOpacity;
  final double subtitleOutlineSize;
  final double subtitleShadowOffset;
  final String? subtitleFontPath;
  final String? subtitleFontFamily;
  final bool ignoreInvalidCertificates;
  final MpvVideoController controller;
  final ValueChanged<PlaybackVideoSnapshot> onSnapshot;
  final ValueChanged<PlaybackVideoTracks> onTracks;
  final ValueChanged<MpvCoreCapabilities> onCoreCapabilities;
  final ValueChanged<Anime4kPlan> onAnime4kPlan;
  final ValueChanged<String> onCustomConfigurationRejected;
  final ValueChanged<MpvNativeOptionsResult>? onNativeOptionsWarning;
  final VoidCallback onFirstFrame;
  final ValueChanged<PlayerAudioTrackFailure>? onExternalAudioFailure;
  final VoidCallback onMusicSoundUnavailable;
  final VoidCallback onCompleted;
  final ValueChanged<PlaybackUnexpectedEnd> onUnexpectedEnd;
  final ValueChanged<String> onError;

  @override
  State<MpvVideo> createState() => _MpvVideoState();
}

String _externalAudioFailureMessage(Object _) => '外挂音轨无法打开';

PlayerAudioTrack? playerAudioTrackForMpvError(
  Iterable<PlayerAudioTrack> tracks,
  String error,
) {
  final normalized = error.toLowerCase();
  if (normalized.isEmpty) return null;
  for (final track in tracks) {
    final uri = track.url.toString().toLowerCase();
    final path = track.url.path.toLowerCase();
    final windowsPath = path.replaceAll('/', '\\');
    final filename = track.url.pathSegments.isEmpty
        ? ''
        : track.url.pathSegments.last.toLowerCase();
    if ((uri.isNotEmpty && normalized.contains(uri)) ||
        (path.isNotEmpty && normalized.contains(path)) ||
        (windowsPath.isNotEmpty && normalized.contains(windowsPath)) ||
        (filename.isNotEmpty && normalized.contains(filename))) {
      return track;
    }
  }
  return null;
}

class _MpvVideoState extends State<MpvVideo> {
  static const _maximumPendingOpenErrors = 6;
  static const _firstFrameTimeout = Duration(seconds: 30);

  bool get _useNativeLibass => !kIsWeb;

  late final Player _player;
  late final VideoController _videoController;
  late final int _initialSubtitleSelectionRevision;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  final Completer<void> _primaryMediaReady = Completer<void>();
  final List<String> _pendingPrimaryMediaErrors = [];
  late final List<PlayerAudioTrack> _externalAudioTracks;
  final Set<String> _reportedExternalAudioFailureKeys = {};
  List<PlaybackVideoTrack> _lastAudioTracks = const [];
  List<PlaybackVideoTrack> _lastSubtitleTracks = const [];
  List<String> _subtitle = const ['', ''];
  var _reportedEnd = false;
  var _reportedOpenFailure = false;
  MpvTlsRelay? _tlsRelay;
  LinuxHwdecFallbackWatchdog? _linuxHwdecWatchdog;
  var _reportedFirstFrame = false;
  var _reportedSubtitleCue = false;
  var _trackEmissionGeneration = 0;
  var _disposed = false;
  var _customSubtitleFontLoaded = false;
  var _musicSoundFilterApplied = false;
  var _videoAudioFilterApplied = false;
  Future<void> _musicSoundUpdate = Future.value();
  Future<void> _videoAudioUpdate = Future.value();
  Future<void> _nativeOptionsUpdate = Future.value();
  Future<void>? _openingMedia;
  var _nativeOptionsGeneration = 0;
  var _tlsVerificationApplied = false;
  MpvCoreCapabilities _coreCapabilities = const MpvCoreCapabilities.unknown();
  bool? _lastNativeSecondaryVisible;

  Future<MpvNativeOptionsResult> _queueNativeOptions(
    Future<MpvNativeOptionsResult> Function() apply,
  ) {
    final next = _nativeOptionsUpdate.then((_) async {
      final opening = _openingMedia;
      if (opening != null) {
        try {
          await opening;
        } on Object {
          // Opening failures are reported by the playback path.
        }
      }
      if (_disposed) throw StateError('MPV player has been disposed');
      final verificationRequested = !widget.ignoreInvalidCertificates;
      final result = await apply();
      if (!_disposed) {
        _tlsVerificationApplied =
            verificationRequested &&
            !result.optionIssues.contains(MpvNativeOptionIssue.tlsVerification);
      }
      return result;
    });
    _nativeOptionsUpdate = next.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return next;
  }

  bool _tlsVerificationRejected(MpvNativeOptionsResult result) =>
      !kIsWeb &&
      !widget.ignoreInvalidCertificates &&
      result.optionIssues.contains(MpvNativeOptionIssue.tlsVerification);

  Future<void> _applyMusicSound() async {
    if (_disposed) return;
    if (_musicSoundFilterApplied) {
      try {
        await runMpvCommand(_player, const [
          'af',
          'remove',
          '@cove_music_sound',
        ], throwOnError: true);
        _musicSoundFilterApplied = false;
      } on Object catch (error) {
        _reportMusicSoundUnavailable(error);
        return;
      }
    }
    try {
      _musicSoundFilterApplied = await applyMpvMusicSound(
        _player,
        widget.musicSoundPreferences,
        removeExisting: false,
      );
    } on Object catch (error) {
      _reportMusicSoundUnavailable(error);
    }
  }

  void _reportMusicSoundUnavailable(Object error) {
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_music_sound_unavailable',
      fields: {
        'filter_may_remain': _musicSoundFilterApplied,
        'error_type': error.runtimeType.toString(),
      },
    );
    if (mounted) widget.onMusicSoundUnavailable();
  }

  Future<void> _applyVideoAudioMode() async {
    if (_disposed) return;
    final mode = widget.isMusic
        ? VideoAudioMode.original
        : widget.videoAudioMode;
    final removeExisting = _videoAudioFilterApplied;
    if (removeExisting) {
      try {
        await runMpvCommand(_player, const [
          'af',
          'remove',
          '@cove_video_audio',
        ], throwOnError: true);
        _videoAudioFilterApplied = false;
      } on Object catch (error) {
        _reportVideoAudioModeUnavailable(mode, error);
        return;
      }
    }
    if (mode == VideoAudioMode.original) return;
    try {
      _videoAudioFilterApplied = await applyMpvVideoAudioMode(
        _player,
        mode,
        removeExisting: false,
      );
    } on Object catch (error) {
      _videoAudioFilterApplied = false;
      _reportVideoAudioModeUnavailable(mode, error);
    }
  }

  void _reportVideoAudioModeUnavailable(VideoAudioMode mode, Object error) {
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_video_audio_mode_unavailable',
      fields: {
        'mode': mode.name,
        'filter_may_remain': _videoAudioFilterApplied,
        'error_type': error.runtimeType.toString(),
      },
    );
    if (mounted) widget.onVideoAudioModeUnavailable();
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadCustomSubtitleFont());
    _externalAudioTracks = deduplicatePlayerAudioTracks(
      widget.source.externalAudioTracks,
    );
    MediaKit.ensureInitialized();
    _player = Player(
      configuration: PlayerConfiguration(
        logLevel:
            !kIsWeb &&
                (defaultTargetPlatform == TargetPlatform.windows ||
                    defaultTargetPlatform == TargetPlatform.linux)
            ? MPVLogLevel.info
            : MPVLogLevel.error,
        libass: _useNativeLibass,
        libassAndroidFont: _useNativeLibass
            ? SubtitlePlaybackPolicy.fallbackFontAsset
            : null,
        libassAndroidFontName: _useNativeLibass
            ? SubtitlePlaybackPolicy.fallbackFontFamily
            : null,
        bufferSize: MpvBufferPolicy.resolve(
          widget.bufferPreset,
          timeLimit: widget.bufferTimeLimit,
          byteLimit: widget.bufferByteLimit,
        ).maxBytes,
      ),
    );
    widget.controller._attach(
      _player,
      widget.source.externalSubtitles,
      _emitTracks,
      onSecondarySubtitleChanged: () =>
          unawaited(_syncSecondarySubtitleVisibility()),
    );
    _initialSubtitleSelectionRevision = widget.controller._subtitleSelectionRevision;
    unawaited(widget.controller.setAudioDelay(widget.audioDelayMilliseconds));
    _videoController = VideoController(
      _player,
      configuration: const VideoControllerConfiguration(
        enableHardwareAcceleration: true,
      ),
    );
    if (!kIsWeb) {
      _subscriptions.add(_player.stream.log.listen(_handleMpvLog));
      unawaited(_observeFirstFrame());
    }
    _subscriptions.add(
      _player.stream.position.listen((position) {
        if (position > Duration.zero) _markPrimaryMediaReady();
        _emitSnapshot();
      }),
    );
    _subscriptions.add(
      _player.stream.duration.listen((duration) {
        if (duration > Duration.zero) _markPrimaryMediaReady();
        _emitSnapshot();
      }),
    );
    _subscriptions.add(_player.stream.playing.listen((_) => _emitSnapshot()));
    _subscriptions.add(_player.stream.buffering.listen((_) => _emitSnapshot()));
    _subscriptions.add(_player.stream.buffer.listen((_) => _emitSnapshot()));
    _subscriptions.add(_player.stream.volume.listen((_) => _emitSnapshot()));
    _subscriptions.add(_player.stream.subtitle.listen(_handleSubtitleCue));
    _subscriptions.add(
      _player.stream.audioParams.listen((_) => _emitSnapshot()),
    );
    _subscriptions.add(
      _player.stream.videoParams.listen((_) {
        _markPrimaryMediaReadyIfAvailable();
        _emitSnapshot();
      }),
    );
    _subscriptions.add(
      _player.stream.tracks.listen((_) {
        _markPrimaryMediaReadyIfAvailable();
        _emitTracks();
        _emitSnapshot();
      }),
    );
    _subscriptions.add(
      _player.stream.track.listen((_) {
        _emitTracks();
        _emitSnapshot();
      }),
    );
    _subscriptions.add(
      _player.stream.completed.where((completed) => completed).listen((_) {
        if (_reportedEnd) return;
        final state = _player.state;
        final duration = state.duration;
        final remaining = duration - state.position;
        if (duration <= Duration.zero) {
          if (!_primaryMediaReady.isCompleted) {
            _reportPrimaryMediaOpenFailure(
              _pendingOpenFailureMessage(
                'MPV primary media ended before it became ready',
              ),
            );
          }
          return;
        }
        _reportedEnd = true;
        if (remaining <= const Duration(seconds: 5)) {
          widget.onCompleted();
        } else {
          widget.onUnexpectedEnd(
            PlaybackUnexpectedEnd(position: state.position, duration: duration),
          );
        }
      }),
    );
    _linuxHwdecWatchdog = LinuxHwdecFallbackWatchdog(
      enabled: !kIsWeb && defaultTargetPlatform == TargetPlatform.linux,
      decoderPreference: widget.decoderPreference,
      onFallback: (reason) =>
          applyLinuxSoftwareDecodeFallback(_player, reason: reason),
    );
    _subscriptions.add(_player.stream.error.listen(_handlePlayerError));
    _open();
  }

  Future<void> _open() async {
    try {
      try {
        final optionsGeneration = ++_nativeOptionsGeneration;
        final anime4kPlan = await _queueNativeOptions(
          () => applyMpvNativeOptions(
            _player,
            anime4kMode: widget.anime4kMode,
            customConfiguration: widget.customConfiguration,
            gpuNextEnabled: widget.gpuNextEnabled,
            hdrSubtitleBrightnessEnabled: widget.hdrSubtitleBrightnessEnabled,
            hdrSubtitlePeakNits: widget.hdrSubtitlePeakNits,
            hdrToneMapping: widget.hdrToneMapping,
            hdrTargetPeakNits: widget.hdrTargetPeakNits,
            fastDecodeEnabled: widget.fastDecodeEnabled,
            dolbyVisionFixEnabled: widget.dolbyVisionFixEnabled,
            stretchImageSubtitlesEnabled: widget.stretchImageSubtitlesEnabled,
            bufferPreset: widget.bufferPreset,
            decoderPreference: widget.decoderPreference,
            bufferTimeLimit: widget.bufferTimeLimit,
            bufferByteLimit: widget.bufferByteLimit,
            audioOutputMode: widget.audioOutputMode,
            musicReplayGainMode: widget.musicReplayGainMode,
            subtitleScale: widget.subtitleScale,
            subtitleBold: widget.subtitleBold,
            secondarySubtitleScale: widget.secondarySubtitleScale,
            secondarySubtitlePosition: widget.secondarySubtitlePosition,
            primaryAssOverride: widget.primaryAssOverride,
            secondaryAssOverride: widget.secondaryAssOverride,
            subtitleBottomPadding: widget.subtitleBottomPadding,
            subtitleTopPadding: widget.subtitleTopPadding,
            subtitleBackgroundColor: widget.subtitleBackgroundColor,
            subtitleBackgroundOpacity: widget.subtitleBackgroundOpacity,
            subtitleDelayMilliseconds: widget.subtitleDelayMilliseconds,
            subtitleColor: widget.subtitleColor,
            subtitleOpacity: widget.subtitleOpacity,
            subtitleOutlineSize: widget.subtitleOutlineSize,
            subtitleShadowOffset: widget.subtitleShadowOffset,
            subtitleFontPath: widget.subtitleFontPath,
            subtitleFontFamily: widget.subtitleFontFamily,
            ignoreInvalidCertificates: widget.ignoreInvalidCertificates,
          ),
        );
        if (!_disposed &&
            mounted &&
            optionsGeneration == _nativeOptionsGeneration) {
          widget.controller.recordAnime4kPlan(anime4kPlan.anime4kPlan);
          widget.onAnime4kPlan(anime4kPlan.anime4kPlan);
          if (anime4kPlan.hasRejectedConfiguration) {
            _recordRejectedMpvConfiguration(
              anime4kPlan.rejectedConfigurationLines.length,
            );
            if (anime4kPlan.optionIssues.isEmpty ||
                widget.onNativeOptionsWarning == null) {
              widget.onCustomConfigurationRejected(
                anime4kPlan.rejectedConfigurationLines.join('\n'),
              );
            }
          }
          if (anime4kPlan.optionIssues.isNotEmpty) {
            widget.onNativeOptionsWarning?.call(anime4kPlan);
          }
        }
      } on Object catch (error) {
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.warning,
          category: RuntimeDiagnosticCategory.playback,
          event: 'mpv_native_options_failed',
          fields: {'error_type': error.runtimeType.toString()},
        );
        if (!_disposed && mounted) {
          widget.onAnime4kPlan(
            Anime4kPolicy.resolve(
              widget.anime4kMode,
              runtimeIssue: Anime4kRuntimeIssue.nativeApplicationFailed,
            ),
          );
        }
      }
      await _nativeOptionsUpdate;
      if (_disposed) return;
      if (!kIsWeb &&
          !widget.ignoreInvalidCertificates &&
          !_tlsVerificationApplied) {
        _reportPrimaryMediaOpenFailure(MpvNetworkPolicy.tlsVerificationFailure);
        return;
      }
      final proxyUri = widget.useTlsRelay
          ? null
          : MpvNetworkPolicy.proxyFor(widget.source.url);
      if (proxyUri != null) {
        try {
          await runMpvCommand(_player, [
            'set',
            'http-proxy',
            proxyUri.toString(),
          ], throwOnError: true);
        } on Object {
          widget.onError(MpvNetworkPolicy.proxyConfigurationFailure);
          return;
        }
      }
      _musicSoundUpdate = _musicSoundUpdate.then((_) => _applyMusicSound());
      await _musicSoundUpdate;
      await _applyVideoAudioMode();
      final webDecision = WebPlaybackPolicy.decide(
        source: widget.source.url,
        headers: widget.source.requestHeaders,
        web: kIsWeb,
      );
      if (!webDecision.isAllowed) {
        widget.onError(webDecision.message!);
        return;
      }
      var requestHeaders = kIsWeb
          ? webDecision.headers
          : MpvNetworkPolicy.requestHeadersFor(webDecision.headers);
      var mediaUrl = widget.source.url;
      if (widget.useTlsRelay) {
        final relay = MpvTlsRelay(mediaUrl, requestHeaders);
        _tlsRelay = relay;
        mediaUrl = await relay.open();
        if (_disposed) return;
        requestHeaders = MpvNetworkPolicy.requestHeadersFor(const {});
      }
      final openStopwatch = Stopwatch()..start();
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.info,
        category: RuntimeDiagnosticCategory.playback,
        event: 'mpv_open_started',
        fields: {
          'header_count': requestHeaders.length,
          'tls_relay': widget.useTlsRelay,
          'source_kind': _diagnosticSourceKind(widget.source.url),
        },
      );
      await applyMpvNetworkRequestOptions(_player, headers: requestHeaders);
      await _nativeOptionsUpdate;
      if (_disposed) return;
      if (!kIsWeb &&
          !widget.ignoreInvalidCertificates &&
          !_tlsVerificationApplied) {
        _reportPrimaryMediaOpenFailure(MpvNetworkPolicy.tlsVerificationFailure);
        return;
      }
      final opening = _player.open(
        Media(
          mediaUrl.toString(),
          httpHeaders: requestHeaders,
          start: widget.startPosition,
        ),
        play: true,
      );
      _openingMedia = opening;
      try {
        await opening;
      } finally {
        if (identical(_openingMedia, opening)) _openingMedia = null;
      }
      await _nativeOptionsUpdate;
      if (_disposed) return;
      if (!kIsWeb &&
          !widget.ignoreInvalidCertificates &&
          !_tlsVerificationApplied) {
        return;
      }
      openStopwatch.stop();
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.info,
        category: RuntimeDiagnosticCategory.playback,
        event: 'mpv_open_returned',
        fields: {'elapsed_ms': openStopwatch.elapsedMilliseconds},
      );
      if (_disposed) return;
      final coreCapabilities = await MpvCoreCapabilities.probe(_player);
      if (_disposed) return;
      _coreCapabilities = coreCapabilities;
      widget.controller._coreCapabilities = coreCapabilities;
      widget.onCoreCapabilities(coreCapabilities);
      unawaited(_syncSecondarySubtitleVisibility());
      try {
        await _player.setRate(widget.speed);
      } catch (_) {
        // Playback must not depend on an optional rate command.
      }
      _emitTracks();
      unawaited(_loadExternalAudioTracksAfterReady());
      unawaited(_loadPreferredExternalSubtitleAfterReady());
    } catch (error) {
      _reportPrimaryMediaOpenFailure(_pendingOpenFailureMessage('$error'));
    }
  }

  String _diagnosticSourceKind(Uri uri) {
    final path = uri.path.toLowerCase();
    if (path.contains('/original.strm')) return 'strm-redirect';
    if (path.contains('/stream')) return 'server-stream';
    if (path.contains('/transcode')) return 'server-transcode';
    return uri.host.isEmpty ? 'local' : 'http';
  }

  void _recordRejectedMpvConfiguration(int count) {
    if (count <= 0) return;
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_custom_configuration_partial',
      fields: {'rejected_line_count': count},
    );
  }

  void _handleMpvLog(PlayerLog log) {
    if (_disposed) return;
    final level = log.level.trim().toLowerCase();
    final isError = level == 'error' || level == 'fatal';
    final isWarning = level == 'warn' || level == 'warning';
    if (isError || isWarning) {
      debugPrint(
        '[CoveMpv] level=$level prefix=${CrashSanitizer.redact(log.prefix)} '
        'message=${CrashSanitizer.redact(log.text)}',
      );
    }
    RuntimeDiagnosticLog.instance.record(
      level: isError
          ? RuntimeDiagnosticLevel.error
          : isWarning
          ? RuntimeDiagnosticLevel.warning
          : RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_native_log',
      verbose: !isError && !isWarning,
      fields: {'prefix': log.prefix, 'mpv_level': level, 'message': log.text},
    );
    _recordMpvTransportIssue(log.text);
    _linuxHwdecWatchdog?.onNativeLog(log.text);
    if (isError && !_primaryMediaReady.isCompleted && !_reportedOpenFailure) {
      final prefix = log.prefix.trim().toLowerCase();
      final text = log.text.trim();
      if (MpvNetworkPolicy.isTlsHandshakeError(text)) {
        _handlePlayerError(text);
      } else if (prefix == 'stream' &&
          text.toLowerCase().startsWith('failed to open') &&
          !MpvNetworkPolicy.isSubtitleError(text) &&
          playerAudioTrackForMpvError(_externalAudioTracks, text) == null) {
        _reportPrimaryMediaOpenFailure(_pendingOpenFailureMessage(text));
      }
    }
  }

  void _handleSubtitleCue(List<String> subtitles) {
    if (_disposed) return;
    final primary = subtitles.isNotEmpty ? subtitles[0].trim() : '';
    final secondary = widget.controller._secondarySubtitleId == null
        ? ''
        : (subtitles.length > 1 ? subtitles[1].trim() : '');
    final nextSubtitle = [primary, secondary];
    if (!listEquals(_subtitle, nextSubtitle)) {
      _subtitle = nextSubtitle;
      if (mounted) setState(() {});
    }
    if (primary.isEmpty && secondary.isEmpty) return;
    if (_reportedSubtitleCue) return;
    _reportedSubtitleCue = true;
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_subtitle_cue_observed',
      fields: {
        'primary_length': primary.length,
        'secondary_length': secondary.length,
        'render_path': _useNativeLibass ? 'native_libass' : 'flutter_overlay',
      },
    );
  }

  void _recordMpvTransportIssue(String message) {
    final normalized = message.toLowerCase();
    final issue = switch (true) {
      _ when normalized.contains('server ignored range request') => (
        'mpv_range_rejected',
        '服务器未遵守 MPV 的 Range 起始偏移请求',
      ),
      _ when normalized.contains('read interrupted') => (
        'mpv_read_interrupted',
        'MPV 网络读取被中断',
      ),
      _
          when normalized.contains('content-encoding') &&
              (normalized.contains('compress') ||
                  normalized.contains('gzip')) =>
        ('mpv_compressed_response', '媒体响应使用了不适合字节定位的压缩编码'),
      _ => null,
    };
    if (issue == null) return;
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.network,
      event: issue.$1,
      fields: {'detail': issue.$2},
    );
  }

  Future<void> _observeFirstFrame() async {
    try {
      await _videoController.waitUntilFirstFrameRendered.timeout(
        _firstFrameTimeout,
      );
      if (_disposed) return;
      if (!_reportedFirstFrame) {
        _reportedFirstFrame = true;
        _linuxHwdecWatchdog?.onFirstFrame();
        widget.onFirstFrame();
      }
      if (defaultTargetPlatform != TargetPlatform.windows &&
          defaultTargetPlatform != TargetPlatform.linux) {
        return;
      }
      await _recordWindowsRenderState(
        event: 'mpv_first_frame_rendered',
        level: RuntimeDiagnosticLevel.info,
      );
    } on TimeoutException {
      if (_disposed) return;
      await _recordWindowsRenderState(
        event: 'mpv_first_frame_timeout',
        level: RuntimeDiagnosticLevel.warning,
      );
    } catch (error) {
      if (_disposed) return;
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.error,
        category: RuntimeDiagnosticCategory.playback,
        event: 'mpv_video_output_failed',
        fields: {'error': error},
      );
    }
  }

  Future<void> _recordWindowsRenderState({
    required String event,
    required RuntimeDiagnosticLevel level,
  }) async {
    final nativePlayer = _player.platform;
    if (nativePlayer is! NativePlayer) return;
    Future<String?> property(String name) async {
      try {
        final value = await nativePlayer.getProperty(name);
        return value.trim().isEmpty ? null : value;
      } catch (_) {
        return null;
      }
    }

    final values = await Future.wait([
      property('current-vo'),
      property('hwdec-current'),
      property('video-format'),
    ]);
    if (_disposed) return;
    RuntimeDiagnosticLog.instance.record(
      level: level,
      category: RuntimeDiagnosticCategory.playback,
      event: event,
      fields: {
        'current_vo': values[0],
        'hwdec': values[1],
        'video_format': values[2],
        'has_video_track': _player.state.track.video.id != 'no',
      },
    );
  }

  Future<void> _loadPreferredExternalSubtitleAfterReady() async {
    final subtitles = widget.source.externalSubtitles;
    final selectedSubtitle = subtitles
        .where((subtitle) => subtitle.selectedByDefault)
        .firstOrNull;
    if (selectedSubtitle == null) return;
    final selectionRevision = _initialSubtitleSelectionRevision;
    try {
      await _primaryMediaReady.future.timeout(const Duration(seconds: 15));
      if (_disposed) return;
      await widget.controller.addSubtitle(
        selectedSubtitle, select: true, expectedRevision: selectionRevision,
      );
    } on TimeoutException {
      return;
    } catch (error) {
      // A broken preferred subtitle must not stop the primary media.
      await widget.controller._recordSubtitleState(
        'mpv_subtitle_load_failed',
        level: RuntimeDiagnosticLevel.warning,
        error: error,
      );
    } finally {
      if (!_disposed) {
        widget.controller._preferredExternalSubtitlePending = false;
        _emitTracks();
      }
    }
  }

  Future<void> _loadExternalAudioTracksAfterReady() async {
    final tracks = _externalAudioTracks;
    if (tracks.isEmpty) return;
    try {
      await _primaryMediaReady.future.timeout(const Duration(seconds: 15));
    } on TimeoutException {
      return;
    }
    if (_disposed) return;

    final selectedTrack = tracks
        .where((track) => track.selectedByDefault)
        .firstOrNull;
    final orderedTracks = <PlayerAudioTrack>[
      for (final track in tracks)
        if (!identical(track, selectedTrack)) track,
      ?selectedTrack,
    ];
    final previous = _player.state.track.audio;
    var loadedCount = 0;
    for (final track in orderedTracks) {
      if (_disposed) return;
      try {
        await _player.setAudioTrack(
          AudioTrack.uri(
            track.url.toString(),
            title: track.label,
            language: track.language,
          ),
        );
        widget.controller._markExternalAudioLoaded(_player, track.url);
        loadedCount++;
        if (!identical(track, selectedTrack)) {
          try {
            await _player.setAudioTrack(previous);
          } catch (_) {
            // Keep the sidecar loaded when the original track cannot be
            // restored; this does not change primary media availability.
          }
        }
      } catch (error) {
        if (!_reportedExternalAudioFailureKeys.add(track.url.toString())) {
          continue;
        }
        widget.onExternalAudioFailure?.call(
          PlayerAudioTrackFailure(
            label: track.label,
            codec: track.codec,
            language: track.language,
            message: _externalAudioFailureMessage(error),
            sourceKey: track.url.toString(),
          ),
        );
      }
    }
    if (_disposed || loadedCount == 0) return;
    if (selectedTrack == null) {
      try {
        await _player.setAudioTrack(previous);
      } catch (_) {
        // Keep the successfully opened media playable.
      }
    }
    _emitTracks();
  }

  void _markPrimaryMediaReady() {
    if (_primaryMediaReady.isCompleted) return;
    _pendingPrimaryMediaErrors.clear();
    _primaryMediaReady.complete();
    _linuxHwdecWatchdog?.onMediaReady();
  }

  void _markPrimaryMediaReadyIfAvailable() {
    final state = _player.state;
    final video = state.track.video;
    final audio = state.track.audio;
    final videoParams = state.videoParams;
    final hasVideoDimensions =
        (videoParams.w ?? video.w ?? 0) > 0 &&
        (videoParams.h ?? video.h ?? 0) > 0;
    final hasPlayableTrack =
        state.tracks.video.any(
          (track) => track.id != 'auto' && track.id != 'no',
        ) ||
        state.tracks.audio.any(
          (track) => track.id != 'auto' && track.id != 'no',
        );
    final hasDecoder =
        video.codec?.isNotEmpty == true || audio.codec?.isNotEmpty == true;
    if (state.duration > Duration.zero ||
        hasVideoDimensions ||
        hasPlayableTrack ||
        hasDecoder) {
      _markPrimaryMediaReady();
    }
  }

  void _handlePlayerError(Object error) {
    if (_disposed || _reportedOpenFailure) return;
    final message = WebPlaybackPolicy.errorMessage(error, web: kIsWeb).trim();
    if (_primaryMediaReady.isCompleted) {
      // media_kit 1.1.x forwards every error-level vd/ad/cplayer/stream log to
      // this stream. Once the primary media is usable, those messages are not
      // terminal; completion/early-EOF events own playback failure instead.
      final externalAudio = playerAudioTrackForMpvError(
        _externalAudioTracks,
        message,
      );
      if (externalAudio != null &&
          _reportedExternalAudioFailureKeys.add(externalAudio.url.toString())) {
        widget.onExternalAudioFailure?.call(
          PlayerAudioTrackFailure(
            label: externalAudio.label,
            codec: externalAudio.codec,
            language: externalAudio.language,
            message: _externalAudioFailureMessage(error),
            sourceKey: externalAudio.url.toString(),
          ),
        );
      } else if (MpvNetworkPolicy.isSubtitleError(message)) {
        widget.onError(message);
      }
      return;
    }
    if (message.isEmpty ||
        (_pendingPrimaryMediaErrors.isNotEmpty &&
            _pendingPrimaryMediaErrors.last == message)) {
      return;
    }
    if (_pendingPrimaryMediaErrors.length >= _maximumPendingOpenErrors) {
      _pendingPrimaryMediaErrors.removeAt(0);
    }
    _pendingPrimaryMediaErrors.add(message);
  }

  String _pendingOpenFailureMessage(String fallback) =>
      _pendingPrimaryMediaErrors.isEmpty
      ? fallback
      : '${_pendingPrimaryMediaErrors.join('\n')}\n$fallback';

  void _reportPrimaryMediaOpenFailure(Object error) {
    if (_disposed || _reportedOpenFailure || _primaryMediaReady.isCompleted) {
      return;
    }
    _reportedOpenFailure = true;
    widget.onError(WebPlaybackPolicy.errorMessage(error, web: kIsWeb));
  }

  @override
  void didUpdateWidget(covariant MpvVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.musicSoundPreferences != widget.musicSoundPreferences) {
      _musicSoundUpdate = _musicSoundUpdate.then((_) => _applyMusicSound());
    }
    if (oldWidget.videoAudioMode != widget.videoAudioMode ||
        oldWidget.isMusic != widget.isMusic) {
      _videoAudioUpdate = _videoAudioUpdate.then((_) => _applyVideoAudioMode());
    }
    if (!listEquals(
      oldWidget.source.externalSubtitles,
      widget.source.externalSubtitles,
    )) {
      widget.controller._updateExternalSubtitles(
        widget.source.externalSubtitles,
      );
      _emitTracks();
    }
    final subtitleStyleChanged =
        oldWidget.subtitleScale != widget.subtitleScale ||
        oldWidget.subtitleBold != widget.subtitleBold ||
        oldWidget.secondarySubtitleScale != widget.secondarySubtitleScale ||
        oldWidget.secondarySubtitlePosition !=
            widget.secondarySubtitlePosition ||
        oldWidget.primaryAssOverride != widget.primaryAssOverride ||
        oldWidget.secondaryAssOverride != widget.secondaryAssOverride ||
        oldWidget.subtitleBottomPadding != widget.subtitleBottomPadding ||
        oldWidget.subtitleTopPadding != widget.subtitleTopPadding ||
        oldWidget.subtitleBackgroundColor != widget.subtitleBackgroundColor ||
        oldWidget.subtitleBackgroundOpacity !=
            widget.subtitleBackgroundOpacity ||
        oldWidget.subtitleColor != widget.subtitleColor ||
        oldWidget.subtitleOpacity != widget.subtitleOpacity ||
        oldWidget.subtitleOutlineSize != widget.subtitleOutlineSize ||
        oldWidget.subtitleShadowOffset != widget.subtitleShadowOffset;
    final subtitleDelayChanged =
        oldWidget.subtitleDelayMilliseconds != widget.subtitleDelayMilliseconds;
    if (oldWidget.audioDelayMilliseconds != widget.audioDelayMilliseconds) {
      unawaited(widget.controller.setAudioDelay(widget.audioDelayMilliseconds));
    }
    final nativeOptionsChanged =
        oldWidget.anime4kMode != widget.anime4kMode ||
        oldWidget.customConfiguration != widget.customConfiguration ||
        oldWidget.gpuNextEnabled != widget.gpuNextEnabled ||
        oldWidget.hdrSubtitleBrightnessEnabled !=
            widget.hdrSubtitleBrightnessEnabled ||
        oldWidget.hdrSubtitlePeakNits != widget.hdrSubtitlePeakNits ||
        oldWidget.hdrToneMapping != widget.hdrToneMapping ||
        oldWidget.hdrTargetPeakNits != widget.hdrTargetPeakNits ||
        oldWidget.fastDecodeEnabled != widget.fastDecodeEnabled ||
        oldWidget.dolbyVisionFixEnabled != widget.dolbyVisionFixEnabled ||
        oldWidget.stretchImageSubtitlesEnabled !=
            widget.stretchImageSubtitlesEnabled ||
        oldWidget.bufferPreset != widget.bufferPreset ||
        oldWidget.decoderPreference != widget.decoderPreference ||
        oldWidget.bufferTimeLimit != widget.bufferTimeLimit ||
        oldWidget.bufferByteLimit != widget.bufferByteLimit ||
        oldWidget.audioOutputMode != widget.audioOutputMode ||
        oldWidget.musicReplayGainMode != widget.musicReplayGainMode ||
        oldWidget.subtitleFontPath != widget.subtitleFontPath ||
        oldWidget.subtitleFontFamily != widget.subtitleFontFamily ||
        oldWidget.ignoreInvalidCertificates != widget.ignoreInvalidCertificates;
    if (nativeOptionsChanged) {
      final optionsGeneration = ++_nativeOptionsGeneration;
      unawaited(
        _queueNativeOptions(
              () => applyMpvNativeOptions(
                _player,
                anime4kMode: oldWidget.anime4kMode != widget.anime4kMode
                    ? widget.anime4kMode
                    : widget.controller.activeAnime4kMode ?? widget.anime4kMode,
                customConfiguration: widget.customConfiguration,
                gpuNextEnabled: widget.gpuNextEnabled,
                hdrSubtitleBrightnessEnabled:
                    widget.hdrSubtitleBrightnessEnabled,
                hdrSubtitlePeakNits: widget.hdrSubtitlePeakNits,
                hdrToneMapping: widget.hdrToneMapping,
                hdrTargetPeakNits: widget.hdrTargetPeakNits,
                fastDecodeEnabled: widget.fastDecodeEnabled,
                dolbyVisionFixEnabled: widget.dolbyVisionFixEnabled,
                stretchImageSubtitlesEnabled:
                    widget.stretchImageSubtitlesEnabled,
                bufferPreset: widget.bufferPreset,
                decoderPreference: widget.decoderPreference,
                bufferTimeLimit: widget.bufferTimeLimit,
                bufferByteLimit: widget.bufferByteLimit,
                audioOutputMode: widget.audioOutputMode,
                musicReplayGainMode: widget.musicReplayGainMode,
                subtitleScale: widget.subtitleScale,
                subtitleBold: widget.subtitleBold,
                secondarySubtitleScale: widget.secondarySubtitleScale,
                secondarySubtitlePosition: widget.secondarySubtitlePosition,
                primaryAssOverride: widget.primaryAssOverride,
                secondaryAssOverride: widget.secondaryAssOverride,
                subtitleBottomPadding: widget.subtitleBottomPadding,
                subtitleTopPadding: widget.subtitleTopPadding,
                subtitleBackgroundColor: widget.subtitleBackgroundColor,
                subtitleBackgroundOpacity: widget.subtitleBackgroundOpacity,
                subtitleDelayMilliseconds: widget.subtitleDelayMilliseconds,
                subtitleColor: widget.subtitleColor,
                subtitleOpacity: widget.subtitleOpacity,
                subtitleOutlineSize: widget.subtitleOutlineSize,
                subtitleShadowOffset: widget.subtitleShadowOffset,
                subtitleFontPath: widget.subtitleFontPath,
                subtitleFontFamily: widget.subtitleFontFamily,
                ignoreInvalidCertificates: widget.ignoreInvalidCertificates,
                applyCustomConfiguration: false,
                reportReplayGainOffFailure:
                    oldWidget.musicReplayGainMode != widget.musicReplayGainMode,
                coreCapabilities: _coreCapabilities,
              ),
            )
            .then((result) async {
              if (!_disposed &&
                  mounted &&
                  optionsGeneration == _nativeOptionsGeneration) {
                if (_tlsVerificationRejected(result)) {
                  var stopped = true;
                  try {
                    await runMpvCommand(_player, const [
                      'stop',
                    ], throwOnError: true);
                  } on Object {
                    stopped = false;
                  }
                  if (!_disposed &&
                      mounted &&
                      optionsGeneration == _nativeOptionsGeneration) {
                    widget.onError(
                      stopped
                          ? MpvNetworkPolicy.tlsStopRequested
                          : MpvNetworkPolicy.tlsStopFailure,
                    );
                  }
                  return;
                }
                widget.controller.recordAnime4kPlan(result.anime4kPlan);
                widget.onAnime4kPlan(result.anime4kPlan);
                if (result.hasRejectedConfiguration) {
                  _recordRejectedMpvConfiguration(
                    result.rejectedConfigurationLines.length,
                  );
                  if (result.optionIssues.isEmpty ||
                      widget.onNativeOptionsWarning == null) {
                    widget.onCustomConfigurationRejected(
                      result.rejectedConfigurationLines.join('\n'),
                    );
                  }
                }
                if (result.optionIssues.isNotEmpty) {
                  widget.onNativeOptionsWarning?.call(result);
                }
              }
            })
            .catchError((Object error) {
              RuntimeDiagnosticLog.instance.record(
                level: RuntimeDiagnosticLevel.warning,
                category: RuntimeDiagnosticCategory.playback,
                event: 'mpv_native_options_failed',
                fields: {'error_type': error.runtimeType.toString()},
              );
              if (!_disposed &&
                  mounted &&
                  optionsGeneration == _nativeOptionsGeneration) {
                widget.onAnime4kPlan(
                  Anime4kPolicy.resolve(
                    widget.anime4kMode,
                    runtimeIssue: Anime4kRuntimeIssue.nativeApplicationFailed,
                  ),
                );
                widget.onError('MPV 画质设置失败，已尝试恢复播放默认值');
              }
            }),
      );
      return;
    }
    if (subtitleStyleChanged || subtitleDelayChanged) {
      unawaited(
        applyMpvSubtitleStyle(
          _player,
          subtitleScale: widget.subtitleScale,
          subtitleBold: widget.subtitleBold,
          secondarySubtitleScale: widget.secondarySubtitleScale,
          secondarySubtitlePosition: widget.secondarySubtitlePosition,
          primaryAssOverride: widget.primaryAssOverride,
          secondaryAssOverride: widget.secondaryAssOverride,
          subtitleBottomPadding: widget.subtitleBottomPadding,
          subtitleTopPadding: widget.subtitleTopPadding,
          subtitleBackgroundColor: widget.subtitleBackgroundColor,
          subtitleBackgroundOpacity: widget.subtitleBackgroundOpacity,
          subtitleDelayMilliseconds: widget.subtitleDelayMilliseconds,
          subtitleColor: widget.subtitleColor,
          subtitleOpacity: widget.subtitleOpacity,
          subtitleOutlineSize: widget.subtitleOutlineSize,
          subtitleShadowOffset: widget.subtitleShadowOffset,
          subtitleFontPath: widget.subtitleFontPath,
          subtitleFontFamily: widget.subtitleFontFamily,
          coreCapabilities: _coreCapabilities,
        ),
      );
    }
    if (oldWidget.subtitleFontPath != widget.subtitleFontPath) {
      unawaited(_loadCustomSubtitleFont());
    }
  }

  Future<void> _loadCustomSubtitleFont() async {
    final path = widget.subtitleFontPath;
    final loaded = await SubtitleFontRuntime.load(path);
    if (!mounted || widget.subtitleFontPath != path) return;
    setState(() => _customSubtitleFontLoaded = loaded);
  }

  void _emitSnapshot() {
    _markPrimaryMediaReadyIfAvailable();
    final state = _player.state;
    final video = state.track.video;
    final audio = state.track.audio;
    final videoParams = state.videoParams;
    final audioParams = state.audioParams;
    widget.onSnapshot(
      PlaybackVideoSnapshot(
        position: state.position,
        duration: state.duration,
        bufferedPosition: state.buffer,
        playing: state.playing,
        buffering: state.buffering,
        volume: state.volume,
        mediaReady: _primaryMediaReady.isCompleted,
        videoCodec: video.codec,
        audioCodec: audio.codec,
        videoWidth: videoParams.w ?? video.w,
        videoHeight: videoParams.h ?? video.h,
        videoFrameRate: video.fps,
        videoDecoder: video.decoder,
        audioDecoder: audio.decoder,
        audioSampleRate: audioParams.sampleRate ?? audio.samplerate,
        audioChannels: audioParams.channelCount ?? audio.channelscount,
      ),
    );
  }

  void _emitTracks() {
    final generation = ++_trackEmissionGeneration;
    unawaited(_emitTracksWithNativeSelection(generation));
  }

  Future<void> _emitTracksWithNativeSelection(int generation) async {
    final native = _player.platform;
    String? subtitleId;
    if (native is NativePlayer) {
      try {
        subtitleId = (await native.getProperty('sid')).trim();
      } on Object {
        subtitleId = null;
      }
    }
    if (_disposed || generation != _trackEmissionGeneration) return;
    final state = _player.state;
    final selectedSubtitleId = subtitleId?.isNotEmpty == true
        ? subtitleId! : state.track.subtitle.id;
    final audioTracks = state.tracks.audio
        .where((track) => track.id != 'auto' && track.id != 'no')
        .map(
          (track) => PlaybackVideoTrack(
            id: track.id,
            label: _trackLabel(track.title, track.language, track.id),
            language: track.language,
            selected: state.track.audio.id == track.id,
          ),
        )
        .toList();
    final subtitleTracks = state.tracks.subtitle
        .where((track) => track.id != 'auto' && track.id != 'no')
        .map(
          (track) => PlaybackVideoTrack(
            id: track.id,
            label: _trackLabel(track.title, track.language, track.id),
            language: track.language,
            selected: selectedSubtitleId == track.id,
          ),
        )
        .toList();
    final deferredSubtitleTracks = widget.controller._deferredSubtitleTracks(
      subtitleTracks.map((track) => track.id).toSet(),
      selectedSubtitleId,
    );
    final visibleAudioTracks = audioTracks.isEmpty
        ? _restoreCachedSelection(_lastAudioTracks, state.track.audio.id)
        : audioTracks;
    final visibleSubtitleTracks = [
      ...(subtitleTracks.isEmpty
          ? _restoreCachedSelection(
              _lastSubtitleTracks,
              selectedSubtitleId,
            )
          : subtitleTracks),
      ...deferredSubtitleTracks,
    ];
    if (audioTracks.isNotEmpty) _lastAudioTracks = audioTracks;
    if (subtitleTracks.isNotEmpty) _lastSubtitleTracks = subtitleTracks;
    widget.onTracks(
      PlaybackVideoTracks(
        audio: visibleAudioTracks,
        subtitles: visibleSubtitleTracks,
        secondarySubtitleId: widget.controller._secondarySubtitleId,
      ),
    );
    unawaited(_syncSecondarySubtitleVisibility());
    unawaited(widget.controller._recordSubtitleState('mpv_subtitle_tracks'));
  }

  List<PlaybackVideoTrack> _restoreCachedSelection(
    List<PlaybackVideoTrack> tracks,
    String selectedId,
  ) {
    if (tracks.isEmpty || selectedId == 'auto') return tracks;
    return tracks
        .map(
          (track) => track.copyWith(
            selected: selectedId != 'no' && track.id == selectedId,
          ),
        )
        .toList(growable: false);
  }

  String _trackLabel(String? title, String? language, String id) {
    if (title != null && title.isNotEmpty) return title;
    if (language != null && language.isNotEmpty) return language;
    return '轨道 $id';
  }

  @override
  void dispose() {
    _disposed = true;
    _linuxHwdecWatchdog?.dispose();
    unawaited(_tlsRelay?.dispose());
    if (!_primaryMediaReady.isCompleted) _primaryMediaReady.complete();
    final subscriptions = List<StreamSubscription<dynamic>>.of(_subscriptions);
    _subscriptions.clear();
    widget.controller._detach(_player);
    unawaited(_disposePlayer(subscriptions));
    super.dispose();
  }

  Future<void> _disposePlayer(
    List<StreamSubscription<dynamic>> subscriptions,
  ) async {
    await _cancelSubscriptions(subscriptions);
    await _player.dispose();
  }

  Future<void> _cancelSubscriptions(
    List<StreamSubscription<dynamic>> subscriptions,
  ) async {
    Object? firstError;
    StackTrace? firstStackTrace;
    await Future.wait(
      subscriptions.map((subscription) async {
        try {
          await subscription.cancel();
        } catch (error, stackTrace) {
          firstError ??= error;
          firstStackTrace ??= stackTrace;
        }
      }),
    );
    if (firstError == null) return;
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: firstError!,
        stack: firstStackTrace!,
        library: 'cove_player',
        context: ErrorDescription('cancelling MPV stream subscriptions'),
      ),
    );
  }

  Color _subtitleColor() {
    final source = Color(widget.subtitleColor);
    final opacity = widget.subtitleOpacity.clamp(0.0, 1.0).toDouble();
    return Color.fromARGB(
      (source.a * 255 * opacity).round().clamp(0, 255).toInt(),
      (source.r * 255).round().clamp(0, 255).toInt(),
      (source.g * 255).round().clamp(0, 255).toInt(),
      (source.b * 255).round().clamp(0, 255).toInt(),
    );
  }

  List<Shadow> _subtitleShadows() {
    final opacity = widget.subtitleOpacity.clamp(0.0, 1.0).toDouble();
    final black = Color.fromARGB((255 * opacity).round(), 0, 0, 0);
    final outline = widget.subtitleOutlineSize.clamp(0.0, 8.0).toDouble();
    final shadow = widget.subtitleShadowOffset.clamp(0.0, 8.0).toDouble();
    return [
      if (outline > 0 || shadow > 0)
        Shadow(
          color: black,
          offset: Offset(0, shadow),
          blurRadius: outline / 2,
        ),
    ];
  }

  Widget _buildSubtitleLine(String text, double scale, double textScaleFactor) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color(widget.subtitleBackgroundColor)
            .withValues(alpha: widget.subtitleBackgroundOpacity),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Text(
          text,
          textAlign: TextAlign.center,
          textScaler: TextScaler.linear(textScaleFactor),
          style: TextStyle(
            color: _subtitleColor(),
            fontFamily: _customSubtitleFontLoaded
                ? SubtitleFontRuntime.family
                : SubtitlePlaybackPolicy.fallbackFontFamily,
            fontSize: 55 * scale,
            height: 1.25,
            shadows: _subtitleShadows(),
          ),
        ),
      ),
    );
  }

  Widget _buildAndroidSubtitleOverlay(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.android || _useNativeLibass) {
      return const SizedBox.shrink();
    }
    final size = MediaQuery.sizeOf(context);
    final area = size.width * size.height;
    const referenceArea = 1920.0 * 1080.0;
    final textScaleFactor = math.sqrt(
      (area / referenceArea).clamp(0.0, 1.0).toDouble(),
    );
    final primary = _subtitle[0];
    final secondary = _subtitle[1];
    if (primary.isEmpty && secondary.isEmpty) return const SizedBox.shrink();
    return Positioned.fill(
      top: size.height * widget.subtitleTopPadding,
      child: IgnorePointer(
        child: Align(
          alignment: Alignment(0, 1 - 2 * widget.subtitleBottomPadding),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (primary.isNotEmpty)
                  _buildSubtitleLine(
                    primary,
                    widget.subtitleScale,
                    textScaleFactor,
                  ),
                if (secondary.isNotEmpty)
                  _buildSubtitleLine(
                    secondary,
                    widget.secondarySubtitleScale,
                    textScaleFactor,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _isSecondarySubtitleBitmapTrack() {
    final secondaryNativeId = widget.controller._resolveSubtitleNativeId(
      widget.controller._secondarySubtitleId,
    );
    if (secondaryNativeId == null) return false;
    final track = _player.state.tracks.subtitle
        .where((entry) => entry.id == secondaryNativeId)
        .firstOrNull;
    return SubtitleLayoutPolicy.isBitmapSubtitleCodec(track?.codec);
  }

  bool get _useFlutterSecondarySubtitleOverlay {
    if (!_useNativeLibass) return false;
    if (widget.controller._secondarySubtitleId == null) return false;
    if (_isSecondarySubtitleBitmapTrack()) return false;
    if (!_coreCapabilities.probed) {
      return defaultTargetPlatform == TargetPlatform.android;
    }
    return !_coreCapabilities.supportsNativeSecondaryLayout;
  }

  Future<void> _syncSecondarySubtitleVisibility() async {
    if (_disposed || !_useNativeLibass) return;
    if (widget.controller._secondarySubtitleId == null &&
        _subtitle[1].isNotEmpty) {
      _subtitle = [_subtitle[0], ''];
    }
    final nativeVisible = !_useFlutterSecondarySubtitleOverlay;
    if (_lastNativeSecondaryVisible != nativeVisible) {
      _lastNativeSecondaryVisible = nativeVisible;
      try {
        await runMpvCommand(_player, [
          'set',
          'secondary-sub-visibility',
          nativeVisible ? 'yes' : 'no',
        ]);
      } on Object {
        // Older libmpv builds may reject secondary-sub-visibility changes.
      }
    }
    if (mounted) setState(() {});
  }

  Widget _buildMpvSecondarySubtitleOverlay(BuildContext context) {
    if (!_useFlutterSecondarySubtitleOverlay) {
      return const SizedBox.shrink();
    }
    final cleanedText = SubtitleLayoutPolicy.normalizeOverlaySubtitleText(
      _subtitle[1],
    );
    if (cleanedText.isEmpty) {
      return const SizedBox.shrink();
    }
    final size = MediaQuery.sizeOf(context);
    final area = size.width * size.height;
    const referenceArea = 1920.0 * 1080.0;
    final textScaleFactor = math.sqrt(
      (area / referenceArea).clamp(0.0, 1.0).toDouble(),
    );
    final resolvedPos = SubtitleLayoutPolicy.resolveSecondaryPosition(
      requestedSecondaryPos: widget.secondarySubtitlePosition,
      primaryBottomPadding: widget.subtitleBottomPadding,
      primaryScale: widget.subtitleScale,
      secondaryScale: widget.secondarySubtitleScale,
    );
    final alignY = (resolvedPos / 50.0 - 1.0).clamp(-1.0, 1.0);
    return Positioned.fill(
      top: size.height * widget.subtitleTopPadding,
      child: IgnorePointer(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: Align(
            alignment: Alignment(0, alignY),
            child: _buildSubtitleLine(
              cleanedText,
              SubtitleLayoutPolicy.clampScale(widget.secondarySubtitleScale),
              textScaleFactor,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Video(
        controller: _videoController,
        fit: switch (widget.resizeMode) {
          'fill' => BoxFit.cover,
          'original' => BoxFit.fitWidth,
          'stretch' => BoxFit.fill,
          _ => BoxFit.contain,
        },
        controls: NoVideoControls,
        subtitleViewConfiguration: const SubtitleViewConfiguration(
          visible: false,
        ),
      ),
      _buildAndroidSubtitleOverlay(context),
      _buildMpvSecondarySubtitleOverlay(context),
    ],
  );
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
