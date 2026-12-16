import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../core/storage/app_data_directory.dart';
import '../../player/player_engine.dart';
import '../../player/subtitle_playback_policy.dart';
import 'ai_subtitle_translator.dart';
import 'subtitle_chinese_conversion.dart';

typedef _CacheKey = (String, String, String, SubtitleChineseConversion);

class _Entry {
  _Entry(this.file, this.lock, this.directory);

  final File file;
  final RandomAccessFile lock;
  final Directory directory;
  final owners = Set<Object>.identity();
}

/// Converted copies are scoped to live player owners and never replace inputs.
class AutomaticSubtitleCache {
  AutomaticSubtitleCache._();

  static final shared = AutomaticSubtitleCache._();
  static const _maximumEntries = 128;
  final _entries = <_CacheKey, _Entry>{};
  Future<void> _queue = Future<void>.value();
  bool _swept = false;
  Timer? _sweepTimer;

  Future<T> _serial<T>(Future<T> Function() operation) {
    final ready = _queue.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    final result = ready.then((_) => operation());
    _queue = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<PlayerSubtitle> acquire({
    required Object owner,
    required String sourceIdentity,
    required String original,
    required String converted,
    required String codec,
    required SubtitleChineseConversion direction,
    required String label,
    required bool Function() isCurrent,
  }) => _serial(() async {
    final extension = switch (codec.toLowerCase()) {
      'subrip' => 'srt',
      'webvtt' => 'vtt',
      final value => value,
    };
    if (!const {'srt', 'vtt', 'ass', 'ssa'}.contains(extension)) {
      throw const AiSubtitleException('当前字幕格式不支持简繁转换');
    }
    if (!isCurrent()) throw const AiSubtitleException('字幕转换已取消');
    final key = (sourceIdentity, original, extension, direction);
    final existing = _entries[key];
    if (existing != null && await existing.file.exists()) {
      if (!isCurrent()) throw const AiSubtitleException('字幕转换已取消');
      existing.owners.add(owner);
      return PlayerSubtitle(url: existing.file.uri, label: label, codec: extension);
    }
    if (existing != null) {
      _entries.remove(key);
      try { await existing.lock.unlock(); } on Object { /* 继续关闭。 */ }
      try { await existing.lock.close(); } on Object { /* 缓存可稍后清理。 */ }
      await _deleteOwnedDirectory(existing.directory);
    }
    if (_entries.length >= _maximumEntries) {
      throw const AiSubtitleException('自动字幕缓存已满，请结束当前播放后重试');
    }
    final bytes = utf8.encode(converted);
    if (bytes.isEmpty || bytes.length > SubtitlePlaybackPolicy.maximumSubtitleBytes) {
      throw const AiSubtitleException('字幕文件为空或过大');
    }
    final root = await AppDataDirectory.shared.root();
    final base = Directory('${root.cacheDirectory.path}${Platform.pathSeparator}auto_subtitles');
    await base.create(recursive: true);
    if (!_swept) {
      _swept = true;
      await _sweepOldEntries(base);
      _sweepTimer ??= Timer.periodic(const Duration(hours: 6), (_) {
        unawaited(_serial(() => _sweepOldEntries(base)));
      });
    }
    if (!isCurrent()) throw const AiSubtitleException('字幕转换已取消');
    final directory = await base.createTemp('active-');
    final lockFile = File('${directory.path}${Platform.pathSeparator}lease.lock');
    final partial = File('${directory.path}${Platform.pathSeparator}subtitle.part');
    final saved = File('${directory.path}${Platform.pathSeparator}subtitle.$extension');
    RandomAccessFile? lock;
    try {
      await lockFile.create(exclusive: true);
      lock = await lockFile.open(mode: FileMode.append);
      await lock.lock(FileLock.exclusive);
      await partial.create(exclusive: true);
      if (!isCurrent()) throw const AiSubtitleException('字幕转换已取消');
      await partial.writeAsBytes(bytes, flush: true);
      if (!isCurrent()) throw const AiSubtitleException('字幕转换已取消');
      await partial.rename(saved.path);
      if (!isCurrent()) throw const AiSubtitleException('字幕转换已取消');
      final entry = _Entry(saved, lock, directory)..owners.add(owner);
      _entries[key] = entry;
      return PlayerSubtitle(url: saved.uri, label: label, codec: extension);
    } on Object {
      if (lock != null) {
        try { await lock.unlock(); } on Object { /* 未持有锁时无需解锁。 */ }
        try { await lock.close(); } on Object { /* 不覆盖原始错误。 */ }
      }
      await _deleteOwnedDirectory(directory);
      rethrow;
    }
  });

  void release(Object owner) {
    unawaited(_serial(() async {
      for (final entry in _entries.values) {
        entry.owners.remove(owner);
      }
      Timer(const Duration(minutes: 1), () {
        unawaited(_serial(() async {
          for (final entry in _entries.entries.toList()) {
            if (entry.value.owners.isNotEmpty) continue;
            _entries.remove(entry.key);
            try { await entry.value.lock.unlock(); } on Object { /* 继续关闭。 */ }
            try { await entry.value.lock.close(); } on Object { /* 缓存可稍后清理。 */ }
            await _deleteOwnedDirectory(entry.value.directory);
          }
        }));
      });
    }));
  }

  Future<void> _sweepOldEntries(Directory base) async {
    try {
      await for (final entity in base.list(followLinks: false)) {
        if (entity is! Directory ||
            !entity.uri.pathSegments.where((part) => part.isNotEmpty).last.startsWith('active-') ||
            DateTime.now().difference((await entity.stat()).modified) < const Duration(days: 1)) {
          continue;
        }
        if (_entries.values.any((entry) => entry.directory.path == entity.path)) continue;
        final lockFile = File('${entity.path}${Platform.pathSeparator}lease.lock');
        if (await FileSystemEntity.type(lockFile.path, followLinks: false) != FileSystemEntityType.file) continue;
        RandomAccessFile? lock;
        try {
          lock = await lockFile.open(mode: FileMode.append);
          await lock.lock(FileLock.exclusive);
          await lock.unlock();
          await lock.close();
          lock = null;
          await _deleteOwnedDirectory(entity);
        } on FileSystemException {
          // 另一个播放器可能仍持有该缓存。
        } finally {
          if (lock != null) await lock.close();
        }
      }
    } on FileSystemException {
      // 清理失败不影响当前字幕的生成。
    }
  }

  Future<void> _deleteOwnedDirectory(Directory directory) async {
    try {
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! File) return;
        final name = entity.uri.pathSegments.last;
        if (name != 'lease.lock' && name != 'subtitle.part' &&
            !RegExp(r'^subtitle\.(srt|vtt|ass|ssa)$').hasMatch(name)) {
          return;
        }
      }
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is File && entity.uri.pathSegments.last != 'lease.lock') {
          await entity.delete();
        }
      }
      final lockFile = File('${directory.path}${Platform.pathSeparator}lease.lock');
      if (await lockFile.exists()) await lockFile.delete();
      await directory.delete();
    } on FileSystemException {
      // 文件仍被系统或播放器持有时保留，下次再清理。
    }
  }
}
