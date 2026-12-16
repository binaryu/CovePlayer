import '../../player/subtitle_playback_policy.dart';
import '../../player/player_engine.dart';
import 'danmaku/danmaku_models.dart';
import 'playback_target.dart';

const defaultTimelineEntryLimit = SubtitlePlaybackPolicy.maximumTimelineCues;
const defaultTimelineSearchLimit = 200;

/// Caches the derived timeline for one playback source and preference state.
///
/// The page owns the source and preference objects; this class only owns the
/// invalidation rule and therefore cannot accidentally retain a stale timeline
/// after a media or danmaku track changes.
class PlayerTimelineCache {
  List<PlayerTimelineEntry>? _entries;
  Object? _sourceIdentity;
  Object? _tracksIdentity;
  Duration? _duration;
  int? _preferencesSignature;

  List<PlayerTimelineEntry> resolve({
    required Object sourceIdentity,
    required Object tracksIdentity,
    required Duration? duration,
    required int preferencesSignature,
    required List<PlayerTimelineEntry> Function() build,
  }) {
    final cached = _entries;
    if (cached != null &&
        identical(_sourceIdentity, sourceIdentity) &&
        identical(_tracksIdentity, tracksIdentity) &&
        _duration == duration &&
        _preferencesSignature == preferencesSignature) {
      return cached;
    }
    final entries = build();
    _sourceIdentity = sourceIdentity;
    _tracksIdentity = tracksIdentity;
    _duration = duration;
    _preferencesSignature = preferencesSignature;
    return _entries = entries;
  }

  void clear() {
    _entries = null;
    _sourceIdentity = null;
    _tracksIdentity = null;
    _duration = null;
    _preferencesSignature = null;
  }
}

class PlayerTimelineChapter {
  const PlayerTimelineChapter({
    required this.name,
    required this.start,
    required this.end,
  });

  final String name;
  final Duration start;
  final Duration? end;

  bool contains(Duration position) {
    final rangeEnd = end;
    return rangeEnd != null && position >= start && position < rangeEnd;
  }
}

enum PlayerTimelineEntryKind { subtitle, danmaku }

class PlayerTimelineEntry {
  const PlayerTimelineEntry({
    required this.kind,
    required this.label,
    required this.text,
    required this.start,
    required this.end,
  });

  final PlayerTimelineEntryKind kind;
  final String label;
  final String text;
  final Duration start;
  final Duration end;

  bool contains(Duration position) => position >= start && position < end;
}

List<PlayerTimelineChapter> normalizePlayerChapters(
  Iterable<MediaChapter> chapters, {
  required Duration duration,
}) {
  final hasReliableDuration = duration > Duration.zero;
  final indexed = <({int index, String name, Duration start})>[];
  var index = 0;
  for (final chapter in chapters) {
    final start = chapter.position < Duration.zero
        ? Duration.zero
        : chapter.position;
    if (hasReliableDuration && start >= duration) {
      index++;
      continue;
    }
    indexed.add((
      index: index,
      name: chapter.name.trim().isEmpty ? '章节' : chapter.name.trim(),
      start: start,
    ));
    index++;
  }
  indexed.sort((left, right) {
    final start = left.start.compareTo(right.start);
    return start == 0 ? left.index.compareTo(right.index) : start;
  });
  final unique = <({int index, String name, Duration start})>[];
  for (final chapter in indexed) {
    if (unique.isNotEmpty && unique.last.start == chapter.start) continue;
    unique.add(chapter);
  }
  if (!hasReliableDuration) {
    return List.unmodifiable(
      unique.map(
        (chapter) => PlayerTimelineChapter(
          name: chapter.name,
          start: chapter.start,
          end: null,
        ),
      ),
    );
  }
  final result = <PlayerTimelineChapter>[];
  for (var position = 0; position < unique.length; position++) {
    final current = unique[position];
    final nextStart = position + 1 < unique.length
        ? unique[position + 1].start
        : duration;
    if (nextStart <= current.start) continue;
    result.add(
      PlayerTimelineChapter(
        name: current.name,
        start: current.start,
        end: nextStart > duration ? duration : nextStart,
      ),
    );
  }
  return List.unmodifiable(result);
}

List<PlayerTimelineEntry> buildPlayerTimelineEntries({
  required Iterable<PlayerSubtitle> subtitles,
  required Iterable<DanmakuComment> danmaku,
  Duration? duration,
  int maximumEntries = defaultTimelineEntryLimit,
}) {
  if (maximumEntries <= 0) return const [];
  final entries = <({int index, PlayerTimelineEntry entry})>[];
  var index = 0;
  for (final subtitle in subtitles) {
    for (final cue in subtitle.cues) {
      final interval = _boundedTimelineInterval(
        cue.start,
        cue.end,
        duration: duration,
      );
      if (!cue.isValid || interval == null) continue;
      entries.add((
        index: index++,
        entry: PlayerTimelineEntry(
          kind: PlayerTimelineEntryKind.subtitle,
          label: subtitle.label,
          text: cue.text,
          start: interval.$1,
          end: interval.$2,
        ),
      ));
      if (entries.length >= maximumEntries) break;
    }
    if (entries.length >= maximumEntries) break;
  }
  if (entries.length < maximumEntries) {
    for (final comment in danmaku) {
      final interval = _boundedTimelineInterval(
        comment.start,
        comment.end,
        duration: duration,
      );
      if (interval == null || comment.text.trim().isEmpty) continue;
      entries.add((
        index: index++,
        entry: PlayerTimelineEntry(
          kind: PlayerTimelineEntryKind.danmaku,
          label: '弹幕',
          text: comment.text,
          start: interval.$1,
          end: interval.$2,
        ),
      ));
      if (entries.length >= maximumEntries) break;
    }
  }
  entries.sort((left, right) {
    final start = left.entry.start.compareTo(right.entry.start);
    return start == 0 ? left.index.compareTo(right.index) : start;
  });
  return List.unmodifiable(entries.map((entry) => entry.entry));
}

(Duration, Duration)? _boundedTimelineInterval(
  Duration start,
  Duration end, {
  required Duration? duration,
}) {
  if (start.isNegative || end <= start) return null;
  if (duration == null || duration <= Duration.zero) return (start, end);
  if (start >= duration) return null;
  final boundedEnd = end > duration ? duration : end;
  return boundedEnd > start ? (start, boundedEnd) : null;
}

List<PlayerTimelineEntry> searchPlayerTimeline(
  Iterable<PlayerTimelineEntry> entries, {
  String query = '',
  int limit = defaultTimelineSearchLimit,
}) {
  if (limit <= 0) return const [];
  final normalized = query.trim().toLowerCase();
  final result = <PlayerTimelineEntry>[];
  for (final entry in entries) {
    if (normalized.isNotEmpty &&
        !entry.text.toLowerCase().contains(normalized) &&
        !entry.label.toLowerCase().contains(normalized)) {
      continue;
    }
    result.add(entry);
    if (result.length >= limit) break;
  }
  return List.unmodifiable(result);
}

PlayerTimelineEntry? activePlayerTimelineEntry(
  Iterable<PlayerTimelineEntry> entries,
  Duration position,
) {
  for (final entry in entries) {
    if (entry.contains(position)) return entry;
  }
  return null;
}

PlayerTimelineChapter? activePlayerTimelineChapter(
  Iterable<PlayerTimelineChapter> chapters,
  Duration position,
) {
  for (final chapter in chapters) {
    if (chapter.contains(position)) return chapter;
  }
  return null;
}
