import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/player/danmaku/danmu_api.dart';
import 'package:cove_player/features/player/danmaku_episode_matcher.dart';
import 'package:cove_player/features/player/player_setting_models.dart';
import 'package:flutter_test/flutter_test.dart';

const _endpoint = 'https://danmu.example';
const _anchor = DanmakuMatchMemory(
  endpointUrl: _endpoint,
  episodeId: 1002,
  seriesId: 'series-a',
  seasonNumber: 1,
  episodeNumber: 2,
  candidateLabel: '第 2 集',
  candidateAnimeTitle: 'Demo Series',
  candidateEpisodeNumber: 2,
  source: DanmakuMatchSource.userConfirmed,
);
const _item = MediaItem(
  id: 'episode-3',
  name: '第 3 集',
  type: 'Episode',
  isFolder: false,
  seriesId: 'series-a',
  seasonId: 'season-1',
  parentIndexNumber: 1,
  indexNumber: 3,
);

void main() {
  const matcher = DanmakuEpisodeMatcher();

  test('infers one adjacent candidate from an explicit same-series anchor', () {
    const expected = DanmuApiMatchCandidate(
      episodeId: 1003,
      label: '第 3 集',
      animeTitle: 'Demo Series',
      episodeTitle: '第 3 集',
    );

    final selected = matcher.inferAdjacent(
      item: _item,
      endpointUrl: _endpoint,
      memories: const [_anchor],
      candidates: const [
        DanmuApiMatchCandidate(
          episodeId: 9003,
          label: '第 3 集',
          animeTitle: 'Other Series',
          episodeTitle: '第 3 集',
        ),
        expected,
      ],
    );

    expect(selected?.episodeId, expected.episodeId);
  });

  test(
    'refuses ambiguous, chained, cross-season, and non-adjacent inference',
    () {
      final ambiguous = matcher.inferAdjacent(
        item: _item,
        endpointUrl: _endpoint,
        memories: const [_anchor],
        candidates: const [
          DanmuApiMatchCandidate(
            episodeId: 1003,
            label: 'EP03',
            animeTitle: 'Demo Series',
            episodeTitle: 'EP03',
          ),
          DanmuApiMatchCandidate(
            episodeId: 2003,
            label: '第 3 集',
            animeTitle: 'Demo Series',
            episodeTitle: '第 3 集',
          ),
        ],
      );
      expect(ambiguous, isNull);

      for (final memory in const [
        DanmakuMatchMemory(
          endpointUrl: _endpoint,
          episodeId: 1002,
          seriesId: 'series-a',
          seasonNumber: 1,
          episodeNumber: 2,
          candidateAnimeTitle: 'Demo Series',
          candidateEpisodeNumber: 2,
          source: DanmakuMatchSource.automatic,
        ),
        DanmakuMatchMemory(
          endpointUrl: _endpoint,
          episodeId: 1002,
          seriesId: 'series-a',
          seasonNumber: 1,
          episodeNumber: 2,
          candidateAnimeTitle: 'Demo Series',
          candidateEpisodeNumber: 2,
          source: DanmakuMatchSource.adjacentInference,
        ),
        DanmakuMatchMemory(
          endpointUrl: _endpoint,
          episodeId: 1002,
          seriesId: 'series-a',
          seasonNumber: 2,
          episodeNumber: 2,
          candidateAnimeTitle: 'Demo Series',
          candidateEpisodeNumber: 2,
          source: DanmakuMatchSource.userConfirmed,
        ),
        DanmakuMatchMemory(
          endpointUrl: _endpoint,
          episodeId: 1001,
          seriesId: 'series-a',
          seasonNumber: 1,
          episodeNumber: 1,
          candidateAnimeTitle: 'Demo Series',
          candidateEpisodeNumber: 1,
          source: DanmakuMatchSource.userConfirmed,
        ),
      ]) {
        expect(
          matcher.inferAdjacent(
            item: _item,
            endpointUrl: _endpoint,
            memories: [memory],
            candidates: const [
              DanmuApiMatchCandidate(
                episodeId: 1003,
                label: '第 3 集',
                animeTitle: 'Demo Series',
                episodeTitle: '第 3 集',
              ),
            ],
          ),
          isNull,
        );
      }
    },
  );

  test('parses only explicit episode-number title forms', () {
    for (final entry in const {
      'S01E03': 3,
      'Episode 03': 3,
      'EP03': 3,
      '第 3 集': 3,
      '004': 4,
    }.entries) {
      expect(
        matcher.candidateEpisodeNumber(
          DanmuApiMatchCandidate(episodeId: 1, label: entry.key),
        ),
        entry.value,
      );
    }
    expect(
      matcher.candidateEpisodeNumber(
        const DanmuApiMatchCandidate(episodeId: 1, label: 'Special 2026'),
      ),
      isNull,
    );
  });
}
