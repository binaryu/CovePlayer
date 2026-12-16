import '../../core/domain/media_source.dart';
import 'ai_subtitle_translator.dart';

class AiSpeechRecognizer {
  static const maximumChunkDuration = Duration(seconds: 30);

  void dispose() {}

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
  }) => Future.error(const AiSubtitleException('当前平台不支持语音识别'));
}
