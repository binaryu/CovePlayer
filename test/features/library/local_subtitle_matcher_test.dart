import 'package:cove_player/features/library/local_subtitle_matcher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'matches bounded sibling subtitle and audio names deterministically',
    () {
      final subtitleUri = Uri.parse('file:///Movie.zh.srt');
      final audioUri = Uri.parse('file:///Movie.en.mka');
      final subtitles = matchLocalExternalSubtitles(
        mediaName: 'Movie.mp4',
        candidates: [
          LocalSubtitleCandidate(uri: subtitleUri, name: 'Movie.zh.srt'),
          LocalSubtitleCandidate(uri: subtitleUri, name: 'Movie.zh.srt'),
          LocalSubtitleCandidate(
            uri: Uri.parse('file:///Movie 2.srt'),
            name: 'Movie 2.srt',
          ),
          LocalSubtitleCandidate(
            uri: Uri.parse('file:///Other.srt'),
            name: 'Other.srt',
          ),
        ],
      );
      final audio = matchLocalExternalAudio(
        mediaName: 'Movie.mp4',
        candidates: [
          LocalAudioCandidate(uri: audioUri, name: 'Movie.en.mka'),
          LocalAudioCandidate(uri: audioUri, name: 'Movie.en.mka'),
          LocalAudioCandidate(
            uri: Uri.parse('file:///Movie 2.mka'),
            name: 'Movie 2.mka',
          ),
          LocalAudioCandidate(
            uri: Uri.parse('file:///Movie.note.txt'),
            name: 'Movie.note.txt',
          ),
        ],
      );

      expect(subtitles, hasLength(1));
      expect(subtitles.single.label, 'zh');
      expect(audio, hasLength(1));
      expect(audio.single.label, 'en');
      expect(audio.single.codec, 'mka');
    },
  );
}
