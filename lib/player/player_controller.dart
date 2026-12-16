import 'dart:async';

import 'placeholder_player_engine.dart';
import 'player_engine.dart';

class PlayerController {
  PlayerController({PlayerEngineType engineType = PlayerEngineType.media3})
    : _engineType = engineType {
    _attach(PlaceholderPlayerEngine(engineType));
  }

  final _states = StreamController<PlayerState>.broadcast();
  late PlayerEngine _engine;
  late StreamSubscription<PlayerState> _subscription;
  PlayerEngineType _engineType;
  PlayerState _state = const PlayerState.idle(engine: PlayerEngineType.media3);

  PlayerEngineType get engineType => _engineType;
  PlayerState get state => _state;
  Stream<PlayerState> get states => _states.stream;

  Future<void> selectEngine(PlayerEngineType type) async {
    if (type == _engineType) return;

    Object? firstError;
    StackTrace? firstStackTrace;
    void rememberError(Object error, StackTrace stackTrace) {
      if (firstError != null) return;
      firstError = error;
      firstStackTrace = stackTrace;
    }

    try {
      await _subscription.cancel();
    } catch (error, stackTrace) {
      rememberError(error, stackTrace);
    }
    try {
      await _engine.dispose();
    } catch (error, stackTrace) {
      rememberError(error, stackTrace);
    }
    _engineType = type;
    _state = PlayerState.idle(engine: type);
    _states.add(_state);
    _attach(PlaceholderPlayerEngine(type));
    if (firstError != null) {
      Error.throwWithStackTrace(firstError!, firstStackTrace!);
    }
  }

  Future<void> loadDemo() async {
    await _engine.load(
      PlayerSource(
        url: Uri.parse('https://example.invalid/demo.mp4'),
        title: '示例媒体',
      ),
    );
  }

  Future<void> play() => _engine.play();
  Future<void> pause() => _engine.pause();
  Future<void> seek(Duration position) => _engine.seek(position);

  Future<void> dispose() async {
    Object? firstError;
    StackTrace? firstStackTrace;
    void rememberError(Object error, StackTrace stackTrace) {
      if (firstError != null) return;
      firstError = error;
      firstStackTrace = stackTrace;
    }

    try {
      await _subscription.cancel();
    } catch (error, stackTrace) {
      rememberError(error, stackTrace);
    }
    try {
      await _engine.dispose();
    } catch (error, stackTrace) {
      rememberError(error, stackTrace);
    }
    try {
      await _states.close();
    } catch (error, stackTrace) {
      rememberError(error, stackTrace);
    }
    if (firstError != null) {
      Error.throwWithStackTrace(firstError!, firstStackTrace!);
    }
  }

  void _attach(PlayerEngine engine) {
    _engine = engine;
    _subscription = engine.states.listen((state) {
      _state = state;
      _states.add(state);
    });
  }
}
