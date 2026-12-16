import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../core/domain/media_source.dart';
import '../../core/network/cove_http_client.dart';
import '../../core/storage/app_data_directory.dart';
import '../library/local_subtitle_text_cache.dart';
import '../library/subtitle_cue_parser.dart';
import '../../player/platform_channel_contract.dart';
import '../../player/player_engine.dart';
import '../../player/subtitle_playback_policy.dart';
import 'ai_subtitle_translator.dart';

Future<T> _waitForSubtitleTask<T>(Future<T> task, Future<void>? abortTrigger) {
  final bounded = task.timeout(
    const Duration(seconds: 30),
    onTimeout: () => throw const AiSubtitleException('读取或解析字幕超时'),
  );
  if (abortTrigger == null) return bounded;
  return Future.any<T>([
    bounded,
    abortTrigger.then<T>((_) => throw const AiSubtitleException('字幕操作已取消')),
  ]);
}

List<MediaSubtitleCue> _parseCompleteSubtitle((List<int>, String) input) {
  final (bytes, codec) = input;
  final text = LocalSubtitleTextCache().decodeText(bytes);
  final lines = text.split('\n');
  final isAss = codec == 'ass' || codec == 'ssa';
  if (isAss && RegExp(r'\{[^{}]*\\p[1-9]\d*', caseSensitive: false).hasMatch(text)) {
    throw const AiSubtitleException('字幕包含图形绘制，无法完整翻译');
  }
  var eventCount = 0;
  var inEvents = false;
  var hasFormat = false;
  for (final line in lines) {
    if (line.length > 8192) throw const AiSubtitleException('字幕单行过长，无法安全处理');
    final lower = line.trim().toLowerCase();
    if (isAss) {
      if (lower.startsWith('[') && lower.endsWith(']')) {
        inEvents = lower == '[events]';
        if (inEvents) hasFormat = false;
      } else if (inEvents && lower.startsWith('format:')) {
        final fields = lower.substring(7).split(',').map((value) => value.trim()).toList();
        if (fields.isEmpty || fields.last != 'text' ||
            fields.where((value) => value == 'text').length != 1 ||
            !fields.contains('start') || !fields.contains('end')) {
          throw const AiSubtitleException('字幕格式无法完整解析');
        }
        hasFormat = true;
      } else if (lower.startsWith('dialogue:')) {
        if (!inEvents || !hasFormat) throw const AiSubtitleException('字幕格式无法完整解析');
        eventCount++;
      }
    } else if (line.contains('-->')) {
      eventCount++;
    }
  }
  final cues = parseSubtitleCues(
    text,
    codec: codec,
    maximumCues: SubtitlePlaybackPolicy.maximumTimelineCues + 1,
  );
  if (cues.isEmpty || cues.length > SubtitlePlaybackPolicy.maximumTimelineCues ||
      eventCount != cues.length) {
    throw const AiSubtitleException('字幕无法完整解析或字幕条数过多');
  }
  return cues;
}

String _encodeSrtInBackground(List<MediaSubtitleCue> cues) {
  final source = AiSubtitleSource();
  try {
    return source.encodeSrt(cues);
  } finally {
    source.dispose();
  }
}

class AiSubtitleSource {
  AiSubtitleSource()
      : _serverClient = CoveNetworkSecurity.createClient(),
        _externalClient = CoveNetworkSecurity.createClient(allowInvalidCertificates: false);

  final http.Client _serverClient;
  final http.Client _externalClient;
  static int _contentReadSequence = 0;

  void dispose() {
    _serverClient.close();
    _externalClient.close();
  }

  Future<List<MediaSubtitleCue>> loadCues(
    PlayerSubtitle subtitle, {
    required Map<String, String> headers,
    required Uri mediaUri,
  }) async {
    if (subtitle.cues.isNotEmpty) return subtitle.cues;
    final uri = subtitle.url;
    final codec = switch (subtitle.codec?.trim().toLowerCase()) {
      'subrip' => 'srt',
      'webvtt' => 'vtt',
      final value => value,
    };
    if (!{'srt', 'vtt', 'ass', 'ssa'}.contains(codec)) {
      throw const AiSubtitleException('当前字幕不是可翻译的文本格式');
    }
    final prepared = await LocalSubtitleTextCache().prepareForTimeline(
      MediaExternalSubtitle(uri: uri, label: subtitle.label, codec: codec),
      bytesLoader: (source) => _readBytes(source, headers, mediaUri),
    );
    if (prepared.cues.isEmpty) {
      throw const AiSubtitleException('无法解析当前字幕文本');
    }
    return prepared.cues;
  }

  Future<List<MediaSubtitleCue>> loadCompleteCues(
    PlayerSubtitle subtitle, {
    required Map<String, String> headers,
    required Uri mediaUri,
    Future<void>? abortTrigger,
  }) async {
    final codec = switch (subtitle.codec?.trim().toLowerCase()) {
      'subrip' => 'srt',
      'webvtt' => 'vtt',
      final value => value,
    };
    if (!{'srt', 'vtt', 'ass', 'ssa'}.contains(codec)) {
      throw const AiSubtitleException('当前字幕不是可翻译的文本格式');
    }
    final bytes = await _readBytes(
      subtitle.url,
      headers,
      mediaUri,
      abortTrigger: abortTrigger,
    );
    return _waitForSubtitleTask(
      compute(_parseCompleteSubtitle, (bytes, codec!)),
      abortTrigger,
    );
  }

  Future<String> readTextDocument(
    PlayerSubtitle subtitle, {
    required Map<String, String> headers,
    required Uri mediaUri,
    Future<void>? abortTrigger,
  }) async {
    final codec = subtitle.codec?.trim().toLowerCase();
    if (!const {'srt', 'subrip', 'vtt', 'webvtt', 'ass', 'ssa'}.contains(codec)) {
      throw const AiSubtitleException('当前字幕格式不支持简繁转换');
    }
    final bytes = await _readBytes(subtitle.url, headers, mediaUri, abortTrigger: abortTrigger);
    if (bytes.isEmpty || bytes.length > SubtitlePlaybackPolicy.maximumSubtitleBytes) {
      throw const AiSubtitleException('字幕文件为空或过大');
    }
    try {
      return utf8.decode(bytes);
    } on FormatException {
      throw const AiSubtitleException('简繁转换仅支持 UTF-8 字幕');
    }
  }

  Future<List<int>> _readLocalSubtitle(File file, Future<void>? abortTrigger) async {
    final stat = await file.stat();
    if (stat.type != FileSystemEntityType.file || stat.size <= 0 ||
        stat.size > SubtitlePlaybackPolicy.maximumSubtitleBytes) {
      throw const AiSubtitleException('字幕文件为空或过大');
    }
    final result = Completer<List<int>>();
    final bytes = <int>[];
    late final StreamSubscription<List<int>> subscription;
    subscription = file.openRead(0, SubtitlePlaybackPolicy.maximumSubtitleBytes + 1).listen(
      (chunk) {
        bytes.addAll(chunk);
        if (bytes.length > SubtitlePlaybackPolicy.maximumSubtitleBytes && !result.isCompleted) {
          unawaited(subscription.cancel());
          result.completeError(const AiSubtitleException('字幕文件过大'));
        }
      },
      onError: (Object error, StackTrace stack) {
        if (!result.isCompleted) result.completeError(error, stack);
      },
      onDone: () {
        if (!result.isCompleted) result.complete(bytes);
      },
    );
    abortTrigger?.then<void>((_) {
      if (!result.isCompleted) {
        unawaited(subscription.cancel());
        result.completeError(const AiSubtitleException('字幕操作已取消'));
      }
    });
    final timer = Timer(const Duration(seconds: 30), () {
      if (!result.isCompleted) {
        unawaited(subscription.cancel());
        result.completeError(const AiSubtitleException('读取或解析字幕超时'));
      }
    });
    try {
      return await result.future;
    } finally {
      timer.cancel();
    }
  }

  Future<List<int>> _readBytes(
    Uri source,
    Map<String, String> headers,
    Uri mediaUri, {
    Future<void>? abortTrigger,
  }) async {
    if (source.scheme == 'file') {
      return _waitForSubtitleTask(_readLocalSubtitle(File.fromUri(source), abortTrigger), abortTrigger);
    }
    if (source.scheme == 'content') {
      const channel = MethodChannel(CovePlatformChannels.secondarySubtitleData);
      final requestId = 'ai-${DateTime.now().microsecondsSinceEpoch}-${++_contentReadSequence}';
      var completed = false;
      try {
        final bytes = await _waitForSubtitleTask(
          channel.invokeMethod<Uint8List>('readContent', {
            'requestId': requestId,
            'uri': source.toString(),
            'maximumBytes': SubtitlePlaybackPolicy.maximumSubtitleBytes,
          }),
          abortTrigger,
        );
        completed = true;
        if (bytes == null) throw const AiSubtitleException('无法读取当前字幕来源');
        return bytes;
      } finally {
        if (!completed) {
          unawaited(channel.invokeMethod<bool>('cancelContentRead', {
            'requestId': requestId,
          }).then<void>((_) {}, onError: (Object _) {}));
        }
      }
    }
    if (source.scheme != 'https' && source.scheme != 'http') {
      throw const AiSubtitleException('无法读取当前字幕来源');
    }
    var current = source;
    for (var redirect = 0; redirect < 3; redirect++) {
      final request = http.AbortableRequest('GET', current, abortTrigger: abortTrigger)
        ..followRedirects = false;
      final sameOrigin = current.scheme == mediaUri.scheme &&
          current.host == mediaUri.host && current.port == mediaUri.port;
      if (sameOrigin) request.headers.addAll(headers);
      final response = await (sameOrigin ? _serverClient : _externalClient)
          .send(request).timeout(const Duration(seconds: 20));
      if (response.isRedirect && response.headers['location'] != null) {
        final next = current.resolve(response.headers['location']!);
        await response.stream.listen((_) {}).cancel();
        if (!{'http', 'https'}.contains(next.scheme) ||
            (current.scheme == 'https' && next.scheme != 'https')) {
          break;
        }
        current = next;
        continue;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.stream.listen((_) {}).cancel();
        throw AiSubtitleException('字幕下载失败：HTTP ${response.statusCode}');
      }
      final bytes = <int>[];
      await for (final chunk in response.stream.timeout(const Duration(seconds: 20))) {
        bytes.addAll(chunk);
        if (bytes.length > SubtitlePlaybackPolicy.maximumSubtitleBytes) {
          throw const AiSubtitleException('字幕文件过大');
        }
      }
      return bytes;
    }
    throw const AiSubtitleException('字幕地址重定向次数过多');
  }

  String encodeSrt(List<MediaSubtitleCue> cues) {
    final buffer = StringBuffer();
    final expectedTexts = <String>[];
    for (var index = 0; index < cues.length; index++) {
      final cue = cues[index];
      final text = cue.text.replaceAll('\r', '').trim().split('\n')
          .map((line) => line.trimRight()).join('\n').trim();
      expectedTexts.add(text);
      final escaped = text
          .replaceAll('&', '&amp;')
          .replaceAll('<', '&lt;')
          .replaceAll('>', '&gt;')
          .replaceAllMapped(RegExp(r'\n(?=[ \t]*\n)'), (_) => '\n\u200b');
      buffer
        ..writeln(index + 1)
        ..writeln('${_timestamp(cue.start)} --> ${_timestamp(cue.end)}')
        ..writeln(escaped)
        ..writeln();
    }
    final output = buffer.toString();
    if (utf8.encode(output).length > SubtitlePlaybackPolicy.maximumSubtitleBytes) {
      throw const AiSubtitleException('翻译后的字幕文件过大');
    }
    final parsed = parseSubtitleCues(
      output,
      codec: 'srt',
      maximumCues: cues.length + 1,
    );
    if (parsed.length != cues.length ||
        List.generate(cues.length, (index) => index).any(
          (index) => parsed[index].start != cues[index].start ||
              parsed[index].end != cues[index].end ||
              parsed[index].text.replaceAll('\u200b', '') != expectedTexts[index],
        )) {
      throw const AiSubtitleException('翻译结果无法完整保存为字幕');
    }
    return output;
  }

  Future<PlayerSubtitle> saveTranslatedSubtitle(
    List<MediaSubtitleCue> cues, {
    required bool Function() isCurrent,
    Future<void>? abortTrigger,
  }) async {
    final content = await _waitForSubtitleTask(
      compute(_encodeSrtInBackground, cues),
      abortTrigger,
    );
    if (!isCurrent()) throw const AiSubtitleException('字幕翻译已取消');
    final support = await AppDataDirectory.shared.applicationSupportDirectory();
    final directory = Directory('${support.path}${Platform.pathSeparator}translated_subtitles');
    await directory.create(recursive: true);
    final destination = await directory.createTemp('cove-ai-');
    final partial = File('${destination.path}${Platform.pathSeparator}subtitle.part');
    final saved = File('${destination.path}${Platform.pathSeparator}subtitle.srt');
    try {
      await partial.create(exclusive: true);
      if (!isCurrent()) throw const AiSubtitleException('字幕翻译已取消');
      await partial.writeAsString(content, encoding: utf8, flush: true);
      if (!isCurrent()) throw const AiSubtitleException('字幕翻译已取消');
      await partial.rename(saved.path);
      if (!isCurrent()) throw const AiSubtitleException('字幕翻译已取消');
      return PlayerSubtitle(
        url: saved.uri,
        label: 'AI 翻译 · ${DateTime.now().toLocal().toString().substring(0, 16)}',
        codec: 'srt',
        selectedByDefault: true,
        cues: cues,
      );
    } on Object {
      for (final file in [partial, saved]) {
        try {
          if (await file.exists()) await file.delete();
        } on FileSystemException {
          // 只清理当前任务创建的文件。
        }
      }
      try {
        await destination.delete();
      } on FileSystemException {
        // 不递归删除目录中其他文件。
      }
      rethrow;
    }
  }

  Future<PlayerSubtitle> saveConvertedSubtitle(
    String content, {
    required String codec,
    required bool simplified,
    required bool Function() isCurrent,
  }) async {
    final extension = switch (codec.trim().toLowerCase()) {
      'subrip' => 'srt',
      'webvtt' => 'vtt',
      final value => value,
    };
    if (!const {'srt', 'vtt', 'ass', 'ssa'}.contains(extension)) {
      throw const AiSubtitleException('当前字幕格式不支持简繁转换');
    }
    final bytes = utf8.encode(content);
    if (bytes.isEmpty || bytes.length > SubtitlePlaybackPolicy.maximumSubtitleBytes) {
      throw const AiSubtitleException('字幕文件为空或过大');
    }
    if (!isCurrent()) throw const AiSubtitleException('字幕转换已取消');
    final support = await AppDataDirectory.shared.applicationSupportDirectory();
    final directory = Directory('${support.path}${Platform.pathSeparator}converted_subtitles');
    await directory.create(recursive: true);
    final destination = await directory.createTemp('cove-chinese-');
    final base = simplified ? 'simplified' : 'traditional';
    final partial = File('${destination.path}${Platform.pathSeparator}$base.part');
    final saved = File('${destination.path}${Platform.pathSeparator}$base.$extension');
    try {
      await partial.create(exclusive: true);
      if (!isCurrent()) throw const AiSubtitleException('字幕转换已取消');
      await partial.writeAsBytes(bytes, flush: true);
      if (!isCurrent()) throw const AiSubtitleException('字幕转换已取消');
      await partial.rename(saved.path);
      if (!isCurrent()) throw const AiSubtitleException('字幕转换已取消');
      return PlayerSubtitle(
        url: saved.uri,
        label: '${simplified ? '简体转换' : '繁体转换'} · ${DateTime.now().toLocal().toString().substring(0, 19)}',
        codec: extension,
      );
    } on Object {
      for (final file in [partial, saved]) {
        try {
          if (await file.exists()) await file.delete();
        } on FileSystemException {
          // 只清理当前任务创建的文件。
        }
      }
      try {
        await destination.delete();
      } on FileSystemException {
        // 不递归删除目录中其他文件。
      }
      rethrow;
    }
  }

  Future<List<PlayerSubtitle>> convertedSubtitles() async {
    final support = await AppDataDirectory.shared.applicationSupportDirectory();
    final directory = Directory('${support.path}${Platform.pathSeparator}converted_subtitles');
    if (!await directory.exists()) return const [];
    final files = <({File file, DateTime modified, String codec, bool simplified})>[];
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! Directory ||
          !entity.uri.pathSegments.where((segment) => segment.isNotEmpty).last.startsWith('cove-chinese-')) {
        continue;
      }
      await for (final candidate in entity.list(followLinks: false)) {
        if (candidate is! File) continue;
        final name = candidate.uri.pathSegments.last;
        final match = RegExp(r'^(simplified|traditional)\.(srt|vtt|ass|ssa)$').firstMatch(name);
        if (match == null) continue;
        final stat = await candidate.stat();
        if (stat.size <= 0 || stat.size > SubtitlePlaybackPolicy.maximumSubtitleBytes) continue;
        files.add((file: candidate, modified: stat.modified, codec: match.group(2)!,
          simplified: match.group(1) == 'simplified'));
      }
    }
    files.sort((a, b) => b.modified.compareTo(a.modified));
    return List.unmodifiable([
      for (final entry in files.take(100))
        PlayerSubtitle(
          url: entry.file.uri,
          label: '${entry.simplified ? '简体转换' : '繁体转换'} · ${entry.modified.toLocal().toString().substring(0, 19)}',
          codec: entry.codec,
        ),
    ]);
  }

  Future<List<PlayerSubtitle>> savedSubtitles() async {
    final support = await AppDataDirectory.shared.applicationSupportDirectory();
    final directory = Directory('${support.path}${Platform.pathSeparator}translated_subtitles');
    if (!await directory.exists()) return const [];
    final files = <({File file, DateTime modified})>[];
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! Directory ||
          !entity.uri.pathSegments.where((segment) => segment.isNotEmpty).last.startsWith('cove-ai-')) {
        continue;
      }
      final file = File('${entity.path}${Platform.pathSeparator}subtitle.srt');
      if (await FileSystemEntity.type(file.path, followLinks: false) !=
          FileSystemEntityType.file) {
        continue;
      }
      final stat = await file.stat();
      if (stat.size <= 0 || stat.size > SubtitlePlaybackPolicy.maximumSubtitleBytes) continue;
      files.add((file: file, modified: stat.modified));
    }
    files.sort((a, b) => b.modified.compareTo(a.modified));
    return List.unmodifiable([
      for (final entry in files.take(100))
        PlayerSubtitle(
          url: entry.file.uri,
          label: 'AI 翻译 · ${entry.modified.toLocal().toString().substring(0, 16)}',
          codec: 'srt',
        ),
    ]);
  }

  Future<PlayerSubtitle> createSubtitle(
    List<MediaSubtitleCue> cues, {
    required String label,
  }) async {
    final bytes = utf8.encode(encodeSrt(cues));
    final normalized = await LocalSubtitleTextCache().normalize([
      MediaExternalSubtitle(
        uri: Uri(scheme: 'cove-ai', path: '/translated.srt'),
        label: label,
        codec: 'srt',
        cues: cues,
      ),
    ], bytesLoader: (_) async => bytes);
    final subtitle = normalized.single;
    if (subtitle.uri.scheme != 'file' || subtitle.cues.isEmpty) {
      throw const AiSubtitleException('无法生成翻译后的字幕');
    }
    return PlayerSubtitle(
      url: subtitle.uri,
      label: label,
      codec: 'srt',
      selectedByDefault: true,
      cues: subtitle.cues,
    );
  }

  String _timestamp(Duration duration) {
    final total = duration.inMilliseconds;
    final hours = (total ~/ 3600000).toString().padLeft(2, '0');
    final minutes = ((total ~/ 60000) % 60).toString().padLeft(2, '0');
    final seconds = ((total ~/ 1000) % 60).toString().padLeft(2, '0');
    final millis = (total % 1000).toString().padLeft(3, '0');
    return '$hours:$minutes:$seconds,$millis';
  }
}
