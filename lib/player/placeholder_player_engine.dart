import 'dart:async';

import 'player_engine.dart';

class PlaceholderPlayerEngine implements PlayerEngine {
  PlaceholderPlayerEngine(this.type);

  @override
  final PlayerEngineType type;

  @override
  PlayerCapabilities get capabilities => PlayerCapabilities.forEngine(type);

  @override
  PlayerCommandExecutor get commands => _commands;

  late final PlayerCommandExecutor _commands = _PlaceholderCommandExecutor(
    capabilities,
  );

  final _states = StreamController<PlayerState>.broadcast();
  late PlayerState _state = PlayerState.idle(engine: type);

  @override
  Stream<PlayerState> get states => _states.stream;

  void _emit(PlayerState state) {
    _state = state;
    _states.add(state);
  }

  @override
  Future<void> load(PlayerSource source) async {
    _emit(_state.copyWith(playbackState: PlayerPlaybackState.ready));
  }

  @override
  Future<void> play() async {
    _emit(_state.copyWith(playbackState: PlayerPlaybackState.playing));
  }

  @override
  Future<void> pause() async {
    _emit(_state.copyWith(playbackState: PlayerPlaybackState.paused));
  }

  @override
  Future<void> seek(Duration position) async {
    _emit(_state.copyWith(position: position));
  }

  @override
  Future<void> dispose() => _states.close();
}

class _PlaceholderCommandExecutor implements PlayerCommandExecutor {
  const _PlaceholderCommandExecutor(this.capabilities);

  @override
  final PlayerCapabilities capabilities;

  @override
  Future<void> execute(
    PlayerCommand command, {
    Map<String, Object?> arguments = const {},
  }) async {
    if (command == PlayerCommand.frameStep && !capabilities.supportsFrameStep) {
      throw UnsupportedError('Frame stepping is unavailable.');
    }
    if (command == PlayerCommand.addExternalAudio &&
        !capabilities.supportsExternalAudio) {
      throw UnsupportedError('External audio is unavailable.');
    }
    if (command == PlayerCommand.setVolume && !capabilities.supportsVolume) {
      throw UnsupportedError('Player volume is unavailable.');
    }
  }
}
