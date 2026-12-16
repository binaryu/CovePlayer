import '../../player/player_engine.dart';
import 'secondary_subtitle_content.dart';

Future<List<SecondaryVobSubTrack>> listSecondaryVobSubTracks(
  PlayerSubtitle subtitle,
  Map<String, String> headers, {
  required Uri mediaUri,
}) => throw UnsupportedError('VobSub subtitles require a supported player');

Future<SecondarySubtitleContent> loadSecondarySubtitleContent(
  PlayerSubtitle subtitle,
  Map<String, String> headers, {
  required Uri mediaUri,
  double? videoFrameRate,
  int? vobSubTrackIndex,
}) => throw UnsupportedError('Secondary subtitles require a supported player');
