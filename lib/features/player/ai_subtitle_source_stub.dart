import '../../core/domain/media_source.dart';
import '../../player/player_engine.dart';
import 'ai_subtitle_translator.dart';

class AiSubtitleSource {
  void dispose() {}

  Future<List<MediaSubtitleCue>> loadCues(
    PlayerSubtitle subtitle, {
    required Map<String, String> headers,
    required Uri mediaUri,
  }) => Future.error(const AiSubtitleException('当前平台不支持 AI 字幕'));

  Future<List<MediaSubtitleCue>> loadCompleteCues(
    PlayerSubtitle subtitle, {
    required Map<String, String> headers,
    required Uri mediaUri,
    Future<void>? abortTrigger,
  }) => Future.error(const AiSubtitleException('当前平台不支持 AI 字幕'));

  Future<String> readTextDocument(
    PlayerSubtitle subtitle, {
    required Map<String, String> headers,
    required Uri mediaUri,
    Future<void>? abortTrigger,
  }) => Future.error(const AiSubtitleException('当前平台不支持字幕转换'));

  Future<PlayerSubtitle> saveConvertedSubtitle(
    String content, {
    required String codec,
    required bool simplified,
    required bool Function() isCurrent,
  }) => Future.error(const AiSubtitleException('当前平台不支持字幕转换'));

  Future<List<PlayerSubtitle>> convertedSubtitles() async => const [];

  String encodeSrt(List<MediaSubtitleCue> cues) =>
      throw const AiSubtitleException('当前平台不支持 AI 字幕');

  Future<PlayerSubtitle> saveTranslatedSubtitle(
    List<MediaSubtitleCue> cues, {
    required bool Function() isCurrent,
    Future<void>? abortTrigger,
  }) => Future.error(const AiSubtitleException('当前平台不支持 AI 字幕'));

  Future<List<PlayerSubtitle>> savedSubtitles() async => const [];

  Future<PlayerSubtitle> createSubtitle(
    List<MediaSubtitleCue> cues, {
    required String label,
  }) => Future.error(const AiSubtitleException('当前平台不支持 AI 字幕'));
}
