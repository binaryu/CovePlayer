import '../../player/player_engine.dart';
import 'ai_subtitle_translator.dart';
import 'subtitle_chinese_conversion.dart';

class AutomaticSubtitleCache {
  AutomaticSubtitleCache._();
  static final shared = AutomaticSubtitleCache._();

  Future<PlayerSubtitle> acquire({
    required Object owner,
    required String sourceIdentity,
    required String original,
    required String converted,
    required String codec,
    required SubtitleChineseConversion direction,
    required String label,
    required bool Function() isCurrent,
  }) => Future.error(const AiSubtitleException('当前平台不支持字幕转换'));

  void release(Object owner) {}
}
