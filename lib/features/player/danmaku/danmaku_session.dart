import 'danmaku_models.dart';

/// Monotonic playback cursor for feeding comments into a renderer.
class DanmakuSession {
  DanmakuSession(Iterable<DanmakuComment> comments)
    : comments = List.unmodifiable(
        comments.where((comment) => comment.text.trim().isNotEmpty).toList()
          ..sort((a, b) => a.start.compareTo(b.start)),
      );

  final List<DanmakuComment> comments;
  int _cursor = 0;

  int get cursor => _cursor;

  void reset(Duration position) {
    _cursor = _lowerBound(position);
  }

  List<DanmakuComment> takeUntil(Duration position) {
    final result = <DanmakuComment>[];
    consumeUntil(position, result.add);
    return result;
  }

  void consumeUntil(
    Duration position,
    void Function(DanmakuComment comment) consume,
  ) {
    while (_cursor < comments.length && comments[_cursor].start <= position) {
      consume(comments[_cursor++]);
    }
  }

  DanmakuComment? next() =>
      _cursor < comments.length ? comments[_cursor] : null;

  int _lowerBound(Duration position) {
    var low = 0;
    var high = comments.length;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (comments[middle].start < position) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low;
  }
}
