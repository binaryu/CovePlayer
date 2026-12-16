import '../library/media_source.dart';
import 'ai_subtitle_translator.dart';
import 'subtitle_chinese_conversion.dart';

typedef AutomaticSubtitleResult = (String, List<MediaSubtitleCue>);

Future<AutomaticSubtitleResult> convertAutomaticSubtitle({
  required String document,
  required String codec,
  required SubtitleChineseConversion direction,
  required Future<void> abortTrigger,
}) => Future.error(const AiSubtitleException('当前平台不支持字幕转换'));
