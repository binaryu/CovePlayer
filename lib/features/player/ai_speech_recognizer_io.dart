import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/domain/media_source.dart';
import '../../player/mpv_network_policy.dart';
import 'ai_subtitle_translator.dart';

class AiSpeechRecognizer {
  AiSpeechRecognizer() : _client = http.Client();

  static const maximumChunkDuration = Duration(seconds: 30);
  static const maximumAudioBytes = 24 * 1024 * 1024;

  final http.Client _client;

  void dispose() => _client.close();

  Future<List<MediaSubtitleCue>> recognize({
    required Uri mediaUri,
    required Map<String, String> mediaHeaders,
    required Duration start,
    required Duration end,
    required Uri apiBaseUrl,
    required String apiKey,
    required String model,
    String? audioTrackId,
    String? language,
    bool Function()? isCurrent,
  }) async {
    if (end <= start || end - start > maximumChunkDuration) {
      throw const AiSubtitleException('语音识别片段时长无效');
    }
    if (!{'http', 'https', 'file', 'content'}.contains(mediaUri.scheme)) {
      throw const AiSubtitleException('当前音轨无法读取');
    }
    if (apiBaseUrl.scheme != 'https' ||
        apiBaseUrl.host.isEmpty ||
        apiBaseUrl.userInfo.isNotEmpty ||
        apiBaseUrl.hasQuery ||
        apiBaseUrl.hasFragment ||
        apiKey.trim().isEmpty ||
        model.trim().isEmpty) {
      throw const AiSubtitleException('请先配置有效的语音识别服务');
    }
    final directory = await getTemporaryDirectory();
    final file = File(
      '${directory.path}${Platform.pathSeparator}cove_asr_${DateTime.now().microsecondsSinceEpoch}.wav',
    );
    try {
      await _extractAudio(
        mediaUri,
        mediaHeaders: mediaHeaders,
        start: start,
        end: end,
        audioTrackId: audioTrackId,
        output: file,
        isCurrent: isCurrent,
      );
      if (isCurrent?.call() == false) {
        throw const AiSubtitleException('播放内容已更换，识别已取消');
      }
      final endpoint = Uri.parse(
        '${apiBaseUrl.toString().replaceFirst(RegExp(r'/$'), '')}/audio/transcriptions',
      );
      final request = http.MultipartRequest('POST', endpoint)
        ..followRedirects = false
        ..headers['Authorization'] = 'Bearer $apiKey'
        ..fields['model'] = model.trim();
      if (model.trim() == 'whisper-1') {
        request.fields['response_format'] = 'verbose_json';
        request.fields['timestamp_granularities[]'] = 'segment';
      }
      if (language?.trim().isNotEmpty == true) {
        request.fields['language'] = language!.trim();
      }
      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          file.path,
          filename: 'audio.wav',
        ),
      );
      if (isCurrent?.call() == false) {
        throw const AiSubtitleException('播放内容已更换，识别已取消');
      }
      http.Response response;
      try {
        final streamed = await _client
            .send(request)
            .timeout(const Duration(seconds: 60));
        response = await http.Response.fromStream(streamed)
            .timeout(const Duration(seconds: 60));
      } on TimeoutException {
        throw const AiSubtitleException('语音识别请求超时');
      } on Object {
        throw const AiSubtitleException('无法连接语音识别服务');
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AiSubtitleException('语音识别服务返回 HTTP ${response.statusCode}');
      }
      try {
        final payload = jsonDecode(response.body) as Map<String, dynamic>;
        final segments = payload['segments'];
        if (segments is List && segments.isNotEmpty) {
          final cues = <MediaSubtitleCue>[];
          for (final segment in segments) {
            if (segment is! Map<String, dynamic>) continue;
            final text = segment['text'] as String?;
            final from = segment['start'] as num?;
            final to = segment['end'] as num?;
            if (text == null ||
                text.trim().isEmpty ||
                from == null ||
                to == null) {
              continue;
            }
            final cue = MediaSubtitleCue(
              start: start + Duration(milliseconds: (from * 1000).round()),
              end: start + Duration(milliseconds: (to * 1000).round()),
              text: text.trim(),
            );
            if (cue.isValid && cue.start >= start && cue.end <= end) {
              cues.add(cue);
            }
          }
          if (cues.isNotEmpty) return List.unmodifiable(cues);
          throw const FormatException('Invalid transcription segments');
        }
        final text = payload['text'] as String?;
        if (text == null || text.trim().isEmpty) {
          throw const FormatException('Missing transcription text');
        }
        return [MediaSubtitleCue(start: start, end: end, text: text.trim())];
      } on Object {
        throw const AiSubtitleException('语音识别结果格式错误');
      }
    } finally {
      if (await file.exists()) await file.delete();
    }
  }

  Future<void> _extractAudio(
    Uri mediaUri, {
    required Map<String, String> mediaHeaders,
    required Duration start,
    required Duration end,
    required String? audioTrackId,
    required File output,
    bool Function()? isCurrent,
  }) async {
    final player = Player(
      configuration: const PlayerConfiguration(
        vo: 'null',
        osc: false,
        libass: false,
      ),
    );
    StreamSubscription<bool>? completedSubscription;
    StreamSubscription<String>? errorSubscription;
    StreamSubscription<Track>? trackSubscription;
    Timer? cancellationTimer;
    final completed = Completer<bool>();
    var selectedTrackObserved = false;
    try {
      final native = player.platform;
      if (native is! NativePlayer) {
        throw const AiSubtitleException('当前平台无法解码音轨');
      }
      await native.setProperty('ao', 'pcm');
      await native.setProperty('ao-pcm-file', output.path);
      await native.setProperty('vid', 'no');
      await native.setProperty('sid', 'no');
      await native.setProperty('audio-channels', 'mono');
      if (audioTrackId != null) {
        await native.setProperty('aid', audioTrackId);
      }
      if (!(await native.getProperty('ao')).startsWith('pcm')) {
        throw const AiSubtitleException('当前 MPV 不支持音频导出');
      }
      if (await native.getProperty('ao-pcm-file') != output.path) {
        throw const AiSubtitleException('当前 MPV 无法设置音频导出位置');
      }
      if (audioTrackId != null) {
        trackSubscription = player.stream.track.listen((track) {
          if (track.audio.id == audioTrackId) selectedTrackObserved = true;
        });
      }
      completedSubscription = player.stream.completed.listen((value) {
        if (value && !completed.isCompleted) completed.complete(true);
      });
      errorSubscription = player.stream.error.listen((_) {
        if (!completed.isCompleted) completed.complete(false);
      });
      cancellationTimer = Timer.periodic(const Duration(milliseconds: 500), (
        _,
      ) {
        if (isCurrent?.call() == false && !completed.isCompleted) {
          completed.complete(false);
        }
      });
      final headers = MpvNetworkPolicy.requestHeadersFor(mediaHeaders);
      await player.open(
        Media(
          mediaUri.toString(),
          httpHeaders: headers,
          start: start,
          end: end,
        ),
        play: true,
      );
      if (!await completed.future.timeout(const Duration(seconds: 90))) {
        throw const AiSubtitleException('音轨解码失败');
      }
      if (audioTrackId != null && !selectedTrackObserved) {
        throw const AiSubtitleException('无法读取当前选中的音轨');
      }
      if (!await output.exists() ||
          await output.length() < 44 ||
          await output.length() > maximumAudioBytes) {
        throw const AiSubtitleException('无法导出可识别的音频片段');
      }
      final signature = await output.openRead(0, 4).first;
      if (ascii.decode(signature) != 'RIFF') {
        throw const AiSubtitleException('导出的音频格式无效');
      }
    } on TimeoutException {
      throw const AiSubtitleException('音轨解码超时');
    } finally {
      cancellationTimer?.cancel();
      await completedSubscription?.cancel();
      await errorSubscription?.cancel();
      await trackSubscription?.cancel();
      await player.dispose();
    }
  }
}
