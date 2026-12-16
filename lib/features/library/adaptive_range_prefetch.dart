import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

typedef AdaptiveRangeOpenRead =
    Future<Stream<List<int>>> Function(int start, int endExclusive);

abstract interface class RangeReadMetadata {
  int? get resourceLength;
  Future<void> cancelRead();
}

/// 为高延迟远程来源保留小型、连续且有界的内存前读窗口。
class AdaptiveRangePrefetch {
  static const _initialWindow = 512 * 1024;
  static const _maximumWindow = 4 * 1024 * 1024;
  static const _maximumPrefetchedRequest = 8 * 1024 * 1024;
  static const _highLatency = Duration(milliseconds: 300);
  static const _lowLatency = Duration(milliseconds: 120);

  final Map<String, _RangePrefetchState> _states = {};
  var _disposed = false;

  Future<Stream<List<int>>> openRead({
    required String resourceToken,
    required int start,
    required int endExclusive,
    required int resourceLength,
    required AdaptiveRangeOpenRead openRead,
  }) async {
    if (_disposed) {
      throw StateError('The adaptive range prefetcher has been disposed.');
    }
    final state = _states.putIfAbsent(resourceToken, _RangePrefetchState.new);
    final session = state.begin(start, endExclusive, resourceLength);
    return _read(
      state: state,
      session: session,
      start: start,
      endExclusive: endExclusive,
      resourceLength: resourceLength,
      openRead: openRead,
    );
  }

  Stream<List<int>> _read({
    required _RangePrefetchState state,
    required _RangePrefetchSession session,
    required int start,
    required int endExclusive,
    required int resourceLength,
    required AdaptiveRangeOpenRead openRead,
  }) async* {
    final requestedLength = endExclusive - start;
    var delivered = 0;
    final prefetched = BytesBuilder(copy: false)..add(session.cachedTail);
    var completedRequest = false;
    StreamIterator<List<int>>? iterator;

    try {
      final cached = session.cachedRequest;
      final prefetchWindow = requestedLength <= _maximumPrefetchedRequest
          ? session.prefetchWindow
          : 0;
      final targetEnd = min(resourceLength, endExclusive + prefetchWindow);
      final remoteStart = start + cached.length + session.cachedTail.length;

      // 已完整缓存的请求不依赖额外前读；部分缓存则先确认上游可读。
      if (cached.length == requestedLength && cached.isNotEmpty) {
        delivered = cached.length;
        completedRequest = true;
        yield cached;
        return;
      }

      if (remoteStart < targetEnd) {
        final firstByteTimer = Stopwatch()..start();
        final stream = await openRead(remoteStart, targetEnd);
        if (stream is RangeReadMetadata) {
          final metadata = stream as RangeReadMetadata;
          if (metadata.resourceLength != resourceLength) {
            await metadata.cancelRead();
            throw StateError(
              'The remote resource length changed or is unknown.',
            );
          }
        }
        final remote = StreamIterator<List<int>>(stream);
        iterator = remote;
        var hasChunk = false;
        while (await remote.moveNext()) {
          if (remote.current.isNotEmpty) {
            hasChunk = true;
            break;
          }
        }
        if (!hasChunk) {
          throw StateError('The remote range ended before its first byte.');
        }
        firstByteTimer.stop();
        state.recordFirstByte(session, firstByteTimer.elapsed);

        if (delivered == 0 && cached.isNotEmpty) {
          delivered = cached.length;
          yield cached;
        }

        var consumed = 0;
        final maximumRemoteBytes = targetEnd - remoteStart;
        do {
          final chunk = remote.current;
          if (chunk.isEmpty) continue;
          final available = min(chunk.length, maximumRemoteBytes - consumed);
          final bytes = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
          final requestRemaining = requestedLength - delivered;
          final count = min(max(0, requestRemaining), available);
          if (count > 0) {
            delivered += count;
            yield Uint8List.sublistView(bytes, 0, count);
          }
          if (count < available &&
              session.isCurrent &&
              prefetched.length < _maximumWindow) {
            final extra = min(
              _maximumWindow - prefetched.length,
              available - count,
            );
            prefetched.add(Uint8List.sublistView(bytes, count, count + extra));
          }
          consumed += available;
          if (consumed >= maximumRemoteBytes ||
              (delivered == requestedLength && !session.isCurrent)) {
            break;
          }
        } while (await remote.moveNext());
        if (consumed < maximumRemoteBytes) {
          throw StateError(
            'The remote range ended before its declared length.',
          );
        }
      }
      if (delivered != requestedLength) {
        throw StateError('The requested range was not fully read.');
      }
      completedRequest = true;
    } on Object {
      if (session.isCurrent) state.invalidate();
      completedRequest = delivered == requestedLength;
      if (!completedRequest) rethrow;
      // 请求范围已经完整交付时，额外前读失败不得覆盖主播放结果。
    } finally {
      try {
        await iterator?.cancel();
      } finally {
        state.finish(
          session,
          requestEnd: endExclusive,
          completedRequest: completedRequest,
          prefetched: prefetched.takeBytes(),
        );
      }
    }
  }

  void release(String resourceToken) {
    _states.remove(resourceToken)?.invalidate();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final state in _states.values) {
      state.invalidate();
    }
    _states.clear();
  }
}

class _RangePrefetchState {
  var _generation = 0;
  var _activeRequests = 0;
  int? _lastRequestEnd;
  int? _resourceLength;
  var _window = AdaptiveRangePrefetch._initialWindow;
  double? _firstByteLatencyMicros;
  int? _cacheStart;
  Uint8List _cache = Uint8List(0);

  _RangePrefetchSession begin(int start, int endExclusive, int resourceLength) {
    final concurrent = _activeRequests > 0;
    final discontinuous = _lastRequestEnd != null && _lastRequestEnd != start;
    if (concurrent ||
        discontinuous ||
        (_resourceLength != null && _resourceLength != resourceLength)) {
      _resetLearning();
    }
    _resourceLength = resourceLength;

    final generation = _generation;
    final canReuse = !concurrent && _lastRequestEnd == start;
    var cachedRequest = Uint8List(0);
    var cachedTail = Uint8List(0);
    if (canReuse && _cacheStart == start && _cache.isNotEmpty) {
      final requestedLength = endExclusive - start;
      final requestCount = min(requestedLength, _cache.length);
      cachedRequest = Uint8List.sublistView(_cache, 0, requestCount);
      if (requestCount == requestedLength && requestCount < _cache.length) {
        cachedTail = Uint8List.sublistView(_cache, requestCount);
      }
    }
    _activeRequests++;
    return _RangePrefetchSession(
      state: this,
      generation: generation,
      canLearn: !concurrent,
      prefetchWindow: _window,
      cachedRequest: cachedRequest,
      cachedTail: cachedTail,
    );
  }

  void recordFirstByte(_RangePrefetchSession session, Duration latency) {
    if (!session.isCurrent || !session.canLearn) return;
    final sample = latency.inMicroseconds.toDouble();
    _firstByteLatencyMicros = _firstByteLatencyMicros == null
        ? sample
        : (_firstByteLatencyMicros! * 0.7) + (sample * 0.3);
    final average = Duration(microseconds: _firstByteLatencyMicros!.round());
    if (average >= AdaptiveRangePrefetch._highLatency) {
      _window = min(AdaptiveRangePrefetch._maximumWindow, _window * 2);
    } else if (average <= AdaptiveRangePrefetch._lowLatency) {
      _window = max(AdaptiveRangePrefetch._initialWindow, _window ~/ 2);
    }
  }

  void finish(
    _RangePrefetchSession session, {
    required int requestEnd,
    required bool completedRequest,
    required Uint8List prefetched,
  }) {
    _activeRequests = max(0, _activeRequests - 1);
    if (!session.isCurrent || !session.canLearn || !completedRequest) return;
    _lastRequestEnd = requestEnd;
    _cacheStart = requestEnd;
    _cache = prefetched;
  }

  void invalidate() {
    _resetLearning();
  }

  void _resetLearning() {
    _generation++;
    _lastRequestEnd = null;
    _window = AdaptiveRangePrefetch._initialWindow;
    _firstByteLatencyMicros = null;
    _cacheStart = null;
    _cache = Uint8List(0);
  }
}

class _RangePrefetchSession {
  const _RangePrefetchSession({
    required this.state,
    required this.generation,
    required this.canLearn,
    required this.prefetchWindow,
    required this.cachedRequest,
    required this.cachedTail,
  });

  final _RangePrefetchState state;
  final int generation;
  final bool canLearn;
  final int prefetchWindow;
  final Uint8List cachedRequest;
  final Uint8List cachedTail;

  bool get isCurrent => state._generation == generation;
}
