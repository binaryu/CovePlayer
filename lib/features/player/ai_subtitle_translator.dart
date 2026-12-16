import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/domain/ai_subtitle_policy.dart';
import '../../core/domain/media_source.dart';
import '../../core/network/abortable_http_request.dart';

class AiSubtitleException implements Exception {
  const AiSubtitleException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Translates parsed text cues through a user-configured OpenAI-compatible API.
class AiSubtitleTranslator {
  AiSubtitleTranslator({http.Client? client})
    : _client = client ?? http.Client();

  static const maximumCues = 2000;
  static const _requestTimeout = Duration(seconds: 45);
  static const _maxRetries = 2;

  static bool isLocalOrLanHost(String rawHost) =>
      AiSubtitleEndpointPolicy.isLocalOrLanHost(rawHost);

  static bool isValidApiBaseUrl(Uri? uri) =>
      AiSubtitleEndpointPolicy.isValidApiBaseUrl(uri);

  static bool requiresApiKey(Uri uri) =>
      AiSubtitleEndpointPolicy.requiresApiKey(uri);

  static String stripJsonCodeFence(String raw) {
    var trimmed = raw.trim();
    if (trimmed.startsWith('```')) {
      trimmed = trimmed.replaceFirst(RegExp(r'^```[a-zA-Z0-9_-]*\s*'), '');
      if (trimmed.endsWith('```')) {
        trimmed = trimmed.substring(0, trimmed.length - 3);
      }
      trimmed = trimmed.trim();
    }
    return trimmed;
  }

  final http.Client _client;
  final Map<String, String> _translatedText = {};
  String? _configurationKey;

  void dispose() => _client.close();

  Future<List<String>> availableModels({
    required Uri apiBaseUrl,
    required String apiKey,
  }) async {
    final key = apiKey.trim();
    if (!isValidApiBaseUrl(apiBaseUrl) ||
        (requiresApiKey(apiBaseUrl) && key.isEmpty)) {
      throw const AiSubtitleException('请先配置有效的 AI 翻译服务');
    }
    final endpoint = Uri.parse(
      '${apiBaseUrl.toString().replaceFirst(RegExp(r'/$'), '')}/models',
    );
    http.Response response;
    try {
      final request = http.Request('GET', endpoint)..followRedirects = false;
      if (key.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $key';
      }
      final streamed = await _client.send(request).timeout(_requestTimeout);
      response = await http.Response.fromStream(streamed)
          .timeout(_requestTimeout);
    } on TimeoutException {
      throw const AiSubtitleException('读取模型列表超时');
    } on Object {
      throw const AiSubtitleException('无法连接 AI 翻译服务');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AiSubtitleException('读取模型列表失败：HTTP ${response.statusCode}');
    }
    try {
      final payload = jsonDecode(response.body) as Map<String, dynamic>;
      final models = payload['data'] as List<dynamic>;
      final names =
          models
              .whereType<Map<String, dynamic>>()
              .map((entry) => entry['id'])
              .whereType<String>()
              .where((id) => id.trim().isNotEmpty)
              .toSet()
              .toList()
            ..sort();
      if (names.isEmpty) throw const FormatException();
      return names;
    } on Object {
      throw const AiSubtitleException('服务未返回可选模型列表');
    }
  }

  Future<List<MediaSubtitleCue>> translate({
    required List<MediaSubtitleCue> cues,
    required Uri apiBaseUrl,
    required String apiKey,
    required String model,
    required String targetLanguage,
    required bool bilingual,
    required int batchSize,
    String? customPrompt,
    bool Function()? isCurrent,
    Future<void> Function(int tokens)? onUsage,
    void Function(int processed, int total)? onProgress,
    Future<void>? abortTrigger,
  }) async {
    if (batchSize < 1 || batchSize > 40) {
      throw const AiSubtitleException('翻译批量大小无效');
    }
    if (cues.isEmpty || cues.length > maximumCues) {
      throw const AiSubtitleException('没有可翻译的文本字幕，或字幕条数过多');
    }
    final trimmedKey = apiKey.trim();
    if (!isValidApiBaseUrl(apiBaseUrl) ||
        (requiresApiKey(apiBaseUrl) && trimmedKey.isEmpty) ||
        model.trim().isEmpty) {
      throw const AiSubtitleException('请先配置有效的 AI 翻译服务');
    }
    final normalizedBase = apiBaseUrl.toString();
    final endpoint = Uri.parse(
      '${normalizedBase.endsWith('/') ? normalizedBase : '$normalizedBase/'}chat/completions',
    );
    final configurationKey = jsonEncode([
      endpoint.toString(),
      apiKey,
      model,
      targetLanguage,
      customPrompt,
    ]);
    if (_configurationKey != configurationKey) {
      _translatedText.clear();
      _configurationKey = configurationKey;
    }
    final texts = <String>[];
    final queued = <String>{};
    final frequency = <String, int>{};
    for (final cue in cues) {
      if (!cue.isValid) continue;
      final text = cue.text.trim();
      frequency[text] = (frequency[text] ?? 0) + 1;
      if (text.isNotEmpty &&
          !_translatedText.containsKey(text) &&
          queued.add(text)) {
        texts.add(text);
      }
    }
    var processed = frequency.entries
        .where((entry) => _translatedText.containsKey(entry.key))
        .fold<int>(0, (total, entry) => total + entry.value);
    final total = frequency.values.fold<int>(0, (sum, count) => sum + count);
    onProgress?.call(processed, total);
    if (texts.isEmpty && _translatedText.isEmpty) {
      throw const AiSubtitleException('当前字幕没有可翻译的文本');
    }
    for (var start = 0; start < texts.length; start += batchSize) {
      if (isCurrent?.call() == false) {
        throw const AiSubtitleException('字幕翻译已取消');
      }
      final batch = texts.skip(start).take(batchSize).toList();
      final (translations, usedTokens) = await _translateBatch(
        endpoint: endpoint,
        apiKey: apiKey,
        model: model,
        targetLanguage: targetLanguage,
        customPrompt: customPrompt,
        texts: batch,
        abortTrigger: abortTrigger,
      );
      if (usedTokens > 0) await onUsage?.call(usedTokens);
      if (isCurrent?.call() == false) {
        throw const AiSubtitleException('字幕翻译已取消');
      }
      for (var index = 0; index < batch.length; index++) {
        _translatedText[batch[index]] = translations[index];
        processed += frequency[batch[index]] ?? 0;
      }
      onProgress?.call(processed, total);
    }
    if (isCurrent?.call() == false) {
      throw const AiSubtitleException('字幕翻译已取消');
    }
    return List.unmodifiable([
      for (final cue in cues)
        if (cue.isValid)
          MediaSubtitleCue(
            start: cue.start,
            end: cue.end,
            text: bilingual
                ? '${_translatedText[cue.text.trim()]!}\n${cue.text}'
                : _translatedText[cue.text.trim()]!,
          ),
    ]);
  }

  Future<(List<String>, int)> _translateBatch({
    required Uri endpoint,
    required String apiKey,
    required String model,
    required String targetLanguage,
    required String? customPrompt,
    required List<String> texts,
    Future<void>? abortTrigger,
  }) async {
    final trimmedKey = apiKey.trim();
    const backoffDelays = [
      Duration(milliseconds: 500),
      Duration(milliseconds: 1500),
    ];

    for (var attempt = 0; attempt <= _maxRetries; attempt++) {
      final canRetry = attempt < _maxRetries;
      http.Response? response;
      AiSubtitleException? terminalError;
      var retryableFailure = false;
      AiSubtitleException? retryError;

      try {
        response = await sendAbortableHttpRequest(
          client: _client,
          method: 'POST',
          uri: endpoint,
          timeout: _requestTimeout,
          followRedirects: false,
          abortTrigger: abortTrigger,
          headers: {
            if (trimmedKey.isNotEmpty) 'Authorization': 'Bearer $trimmedKey',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'model': model,
            'response_format': {'type': 'json_object'},
            'messages': [
              {
                'role': 'system',
                'content':
                    'Translate each subtitle into $targetLanguage. '
                    'Return a JSON object with a translations array of strings '
                    'in the same order and length as the input. Preserve names '
                    'and meaning; never add commentary. '
                    '${customPrompt ?? ''}',
              },
              {
                'role': 'user',
                'content': jsonEncode({'lines': texts}),
              },
            ],
          }),
        );
      } on AbortableHttpTimeoutException {
        retryableFailure = true;
        retryError = const AiSubtitleException('AI 翻译请求超时');
      } on http.RequestAbortedException {
        throw const AiSubtitleException('字幕翻译已取消');
      } on Object {
        retryableFailure = true;
        retryError = const AiSubtitleException('无法连接 AI 翻译服务');
      }

      if (response != null) {
        if (response.statusCode >= 200 && response.statusCode < 300) {
          try {
            final envelope = jsonDecode(response.body) as Map<String, dynamic>;
            final choices = envelope['choices'] as List<dynamic>;
            final message = choices.first as Map<String, dynamic>;
            final content =
                (message['message'] as Map<String, dynamic>)['content']
                    as String;
            final result =
                jsonDecode(stripJsonCodeFence(content)) as Map<String, dynamic>;
            final translations = result['translations'] as List<dynamic>;
            if (translations.length != texts.length ||
                translations.any(
                  (text) => text is! String || text.trim().isEmpty,
                )) {
              throw const FormatException();
            }
            final usage = envelope['usage'];
            final usedTokens =
                usage is Map<String, dynamic> &&
                    usage['total_tokens'] is int &&
                    (usage['total_tokens'] as int) > 0
                ? usage['total_tokens'] as int
                : 0;
            return (
              translations.cast<String>().map((text) => text.trim()).toList(),
              usedTokens,
            );
          } on Object {
            retryableFailure = true;
            retryError = const AiSubtitleException('AI 翻译结果格式错误，未应用字幕');
          }
        } else if (response.statusCode == 429 || response.statusCode >= 500) {
          retryableFailure = true;
          retryError = AiSubtitleException('AI 翻译服务返回 HTTP ${response.statusCode}');
        } else {
          terminalError = AiSubtitleException(
            'AI 翻译服务返回 HTTP ${response.statusCode}',
          );
        }
      }

      if (terminalError != null) throw terminalError;
      if (!retryableFailure || !canRetry) {
        throw retryError ?? const AiSubtitleException('AI 翻译失败');
      }
      await _waitRetryDelay(backoffDelays[attempt], abortTrigger);
    }
    throw const AiSubtitleException('AI 翻译失败');
  }

  Future<void> _waitRetryDelay(Duration delay, Future<void>? abortTrigger) async {
    if (abortTrigger == null) {
      await Future<void>.delayed(delay);
      return;
    }
    var aborted = false;
    await Future.any<void>([
      Future<void>.delayed(delay),
      abortTrigger.then<void>((_) => aborted = true),
    ]);
    if (aborted) throw const AiSubtitleException('字幕翻译已取消');
  }
}
