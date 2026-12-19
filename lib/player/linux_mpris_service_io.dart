import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';

typedef LinuxMprisCommandHandler = FutureOr<void> Function();
typedef LinuxMprisSeekHandler = FutureOr<void> Function(Duration target);

const _busName = 'org.mpris.MediaPlayer2.CovePlayer';
const _objectPath = '/org/mpris/MediaPlayer2';
const _rootInterface = 'org.mpris.MediaPlayer2';
const _playerInterface = 'org.mpris.MediaPlayer2.Player';

class LinuxMprisSnapshot {
  const LinuxMprisSnapshot({
    this.title = '',
    this.subtitle = '',
    this.artworkUrl,
    this.playing = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.canGoNext = false,
    this.canGoPrevious = false,
    this.canSeek = false,
    this.speed = 1.0,
  });

  final String title;
  final String subtitle;
  final String? artworkUrl;
  final bool playing;
  final Duration position;
  final Duration duration;
  final bool canGoNext;
  final bool canGoPrevious;
  final bool canSeek;
  final double speed;
}

/// Exposes CovePlayer on the Linux session D-Bus via MPRIS2 so desktop media
/// panels, hardware media keys, and `playerctl` can inspect and control active
/// playback. Silently no-ops when no session bus is available.
class LinuxMprisService {
  LinuxMprisService({
    this.onPlay,
    this.onPause,
    this.onPlayPause,
    this.onStop,
    this.onNext,
    this.onPrevious,
    this.onSeek,
  });

  final LinuxMprisCommandHandler? onPlay;
  final LinuxMprisCommandHandler? onPause;
  final LinuxMprisCommandHandler? onPlayPause;
  final LinuxMprisCommandHandler? onStop;
  final LinuxMprisCommandHandler? onNext;
  final LinuxMprisCommandHandler? onPrevious;
  final LinuxMprisSeekHandler? onSeek;

  DBusClient? _client;
  _CoveMprisObject? _object;
  LinuxMprisSnapshot _snapshot = const LinuxMprisSnapshot();
  bool _started = false;
  bool _disposed = false;

  Future<void> start() async {
    if (!Platform.isLinux || _started || _disposed) return;
    _started = true;
    try {
      final client = DBusClient.session();
      final object = _CoveMprisObject(this);
      await client.registerObject(object);
      await client.requestName(_busName);
      if (_disposed) {
        await client.close();
        return;
      }
      _client = client;
      _object = object;
      object.emitChanged(const [
        'Metadata',
        'PlaybackStatus',
        'CanGoNext',
        'CanGoPrevious',
        'CanSeek',
      ]);
    } on Object {
      // Headless or sandboxed Linux sessions without D-Bus simply skip MPRIS.
    }
  }

  void update(LinuxMprisSnapshot next) {
    final prev = _snapshot;
    _snapshot = next;
    final object = _object;
    if (object == null || _disposed) return;
    final changed = <String>[];
    if (prev.title != next.title ||
        prev.subtitle != next.subtitle ||
        prev.artworkUrl != next.artworkUrl ||
        prev.duration != next.duration) {
      changed.add('Metadata');
    }
    if (prev.playing != next.playing) changed.add('PlaybackStatus');
    if (prev.canGoNext != next.canGoNext) changed.add('CanGoNext');
    if (prev.canGoPrevious != next.canGoPrevious) changed.add('CanGoPrevious');
    if (prev.canSeek != next.canSeek) changed.add('CanSeek');
    if (prev.speed != next.speed) changed.add('Rate');
    if (changed.isNotEmpty) {
      unawaited(object.emitChanged(changed));
    }
    if ((next.position - prev.position).abs() > const Duration(seconds: 3)) {
      unawaited(object.emitSeeked(next.position));
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final client = _client;
    _client = null;
    _object = null;
    if (client != null) {
      try {
        await client.releaseName(_busName);
      } on Object {
        // Ignore teardown races on bus disconnect.
      }
      try {
        await client.close();
      } on Object {
        // Ignore teardown races on bus disconnect.
      }
    }
  }
}

class _CoveMprisObject extends DBusObject {
  _CoveMprisObject(this._service) : super(DBusObjectPath(_objectPath));

  final LinuxMprisService _service;

  LinuxMprisSnapshot get _s => _service._snapshot;

  DBusValue _metadata() {
    final entries = <String, DBusValue>{
      'mpris:trackid': DBusObjectPath('/com/coveplayer/app/track/current'),
      'mpris:length': DBusInt64(_s.duration.inMicroseconds),
      'xesam:title': DBusString(_s.title.isEmpty ? 'CovePlayer' : _s.title),
      if (_s.subtitle.isNotEmpty)
        'xesam:artist': DBusArray.string([_s.subtitle]),
      if (_s.artworkUrl != null && _s.artworkUrl!.isNotEmpty)
        'mpris:artUrl': DBusString(_s.artworkUrl!),
    };
    return DBusDict.stringVariant(entries);
  }

  DBusValue _playerProperty(String name) => switch (name) {
    'PlaybackStatus' => DBusString(_s.playing ? 'Playing' : 'Paused'),
    'Rate' => DBusDouble(_s.speed),
    'MinimumRate' => const DBusDouble(0.25),
    'MaximumRate' => const DBusDouble(8.0),
    'CanGoNext' => DBusBoolean(_s.canGoNext),
    'CanGoPrevious' => DBusBoolean(_s.canGoPrevious),
    'CanPlay' => const DBusBoolean(true),
    'CanPause' => const DBusBoolean(true),
    'CanSeek' => DBusBoolean(_s.canSeek),
    'CanControl' => const DBusBoolean(true),
    'Position' => DBusInt64(_s.position.inMicroseconds),
    'Metadata' => _metadata(),
    _ => const DBusString(''),
  };

  Map<String, DBusValue> _allRootProperties() => {
    'CanQuit': const DBusBoolean(false),
    'CanRaise': const DBusBoolean(false),
    'HasTrackList': const DBusBoolean(false),
    'Identity': const DBusString('CovePlayer'),
    'DesktopEntry': const DBusString('com.coveplayer.app'),
    'SupportedUriSchemes': DBusArray.string(const [
      'file',
      'http',
      'https',
      'coveplayer',
    ]),
    'SupportedMimeTypes': DBusArray.string(const [
      'video/mp4',
      'video/x-matroska',
      'video/webm',
      'audio/mpeg',
      'audio/flac',
    ]),
  };

  Map<String, DBusValue> _allPlayerProperties() => {
    for (final name in const [
      'PlaybackStatus',
      'Rate',
      'MinimumRate',
      'MaximumRate',
      'CanGoNext',
      'CanGoPrevious',
      'CanPlay',
      'CanPause',
      'CanSeek',
      'CanControl',
      'Position',
      'Metadata',
    ])
      name: _playerProperty(name),
  };

  Future<void> emitChanged(List<String> names) async {
    final map = <String, DBusValue>{
      for (final name in names) name: _playerProperty(name),
    };
    try {
      await emitPropertiesChanged(_playerInterface, changedProperties: map);
    } on Object {
      // Ignore if session bus closed concurrently.
    }
  }

  Future<void> emitSeeked(Duration position) async {
    try {
      await emitSignal(
        _playerInterface,
        'Seeked',
        [DBusInt64(position.inMicroseconds)],
      );
    } on Object {
      // Ignore if session bus closed concurrently.
    }
  }

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    if (interface == _rootInterface) {
      final props = _allRootProperties();
      final value = props[name];
      if (value != null) return DBusGetPropertyResponse(value);
    }
    if (interface == _playerInterface) {
      final props = _allPlayerProperties();
      final value = props[name];
      if (value != null) return DBusGetPropertyResponse(value);
    }
    return DBusMethodErrorResponse.unknownProperty();
  }

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async {
    if (interface == _rootInterface) {
      return DBusGetAllPropertiesResponse(_allRootProperties());
    }
    if (interface == _playerInterface) {
      return DBusGetAllPropertiesResponse(_allPlayerProperties());
    }
    return DBusMethodErrorResponse.unknownInterface();
  }

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.interface == _rootInterface) {
      if (call.name == 'Raise' || call.name == 'Quit') {
        return DBusMethodSuccessResponse();
      }
      return DBusMethodErrorResponse.unknownMethod();
    }
    if (call.interface != _playerInterface) {
      return DBusMethodErrorResponse.unknownInterface();
    }
    switch (call.name) {
      case 'Play':
        await _service.onPlay?.call();
      case 'Pause':
        await _service.onPause?.call();
      case 'PlayPause':
        await _service.onPlayPause?.call();
      case 'Stop':
        await _service.onStop?.call();
      case 'Next':
        await _service.onNext?.call();
      case 'Previous':
        await _service.onPrevious?.call();
      case 'Seek':
        if (call.values.isNotEmpty && call.values.first is DBusInt64) {
          final deltaUs = call.values.first.asInt64();
          final target = _s.position + Duration(microseconds: deltaUs);
          await _service.onSeek?.call(
            target < Duration.zero ? Duration.zero : target,
          );
        }
      case 'SetPosition':
        if (call.values.length >= 2 && call.values[1] is DBusInt64) {
          final posUs = call.values[1].asInt64();
          await _service.onSeek?.call(
            Duration(microseconds: posUs < 0 ? 0 : posUs),
          );
        }
      default:
        return DBusMethodErrorResponse.unknownMethod();
    }
    return DBusMethodSuccessResponse();
  }
}
