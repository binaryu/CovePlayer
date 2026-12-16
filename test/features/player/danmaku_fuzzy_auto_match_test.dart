import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/player/danmaku/danmu_api.dart';
import 'package:cove_player/features/player/danmaku_episode_matcher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const matcher = DanmakuEpisodeMatcher();

  group('DanmuApiRequest clean title synthesis', () {
    test('falls back to clean series title + SxxExx for dirty strm/episode paths', () {
      final strm = DanmuApiRequest.fromMediaItem(
        const MediaItem(
          id: 'ep-3',
          name: '第 3 集',
          type: 'Episode',
          isFolder: false,
          seriesName: '绝对权力',
          parentIndexNumber: 1,
          indexNumber: 3,
          path: 'https://emby.example/Media/03.strm',
        ),
      );
      expect(strm.fileName, '绝对权力 S01E03');

      final genericMkv = DanmuApiRequest.fromMediaItem(
        const MediaItem(
          id: 'ep-4',
          name: '第 4 集',
          type: 'Episode',
          isFolder: false,
          seriesName: '示例动画',
          parentIndexNumber: 2,
          indexNumber: 4,
          path: '/vol1/series/S02E04.mkv',
        ),
      );
      expect(genericMkv.fileName, '示例动画 S02E04');

      final movieWithYear = DanmuApiRequest.fromMediaItem(
        const MediaItem(
          id: 'mv-1',
          name: '沙丘',
          type: 'Movie',
          isFolder: false,
          year: 2021,
          path: '/movies/1080p.strm',
        ),
      );
      expect(movieWithYear.fileName, '沙丘 2021');
    });

    test('preserves informative file name hints when matching title', () {
      final req = DanmuApiRequest.fromMediaItem(
        const MediaItem(
          id: 'ep-1',
          name: 'Episode 1',
          type: 'Episode',
          isFolder: false,
          seriesName: 'Demo',
          parentIndexNumber: 1,
          indexNumber: 1,
          path: r'D:\Media\Demo.S01E01.mkv',
        ),
      );
      expect(req.fileName, 'Demo.S01E01.mkv');
    });
  });

  group('DanmakuEpisodeMatcher fuzzy auto selection', () {
    test('normalizes Roman numerals, tags, and declared aliases', () {
      expect(matcher.normalizeTitle('【动画】斗罗大陆Ⅱ：绝世唐门 (2023) from tencent'),
          matcher.normalizeTitle('斗罗大陆2：绝世唐门'));
      expect(
        matcher.titleSimilarity('剑来', '剑来（别名：Sword of Coming）【2D动漫】'),
        1.0,
      );
    });

    test('auto-selects best candidate across isMatched=false, search results, and multi-platform candidates', () {
      const request = DanmuApiRequest(
        title: '斗罗大陆2 绝世唐门',
        season: 1,
        episode: 5,
      );

      final picked = matcher.selectBestAutomaticCandidate(
        request: request,
        candidates: const [
          DanmuApiMatchCandidate(
            episodeId: 1001,
            label: '第 5 集 预告片',
            animeTitle: '斗罗大陆Ⅱ 绝世唐门',
            episodeTitle: '精彩免费试看',
            automaticMatch: false,
          ),
          DanmuApiMatchCandidate(
            episodeId: 1002,
            label: '第 6 集',
            animeTitle: '斗罗大陆Ⅱ 绝世唐门',
            episodeTitle: '第 6 集',
            automaticMatch: true,
          ),
          DanmuApiMatchCandidate(
            episodeId: 1003,
            label: '[qq] 斗罗大陆Ⅱ 绝世唐门 - 第5集',
            animeTitle: '[qq] 斗罗大陆Ⅱ 绝世唐门',
            episodeTitle: '第5集',
            automaticMatch: false,
          ),
          DanmuApiMatchCandidate(
            episodeId: 1004,
            label: '[iqiyi] 斗罗大陆2 绝世唐门 - 第5集',
            animeTitle: '[iqiyi] 斗罗大陆2 绝世唐门',
            episodeTitle: '第5集',
            automaticMatch: false,
          ),
        ],
      );

      expect(picked?.episodeId, 1003);
    });

    test('rejects wrong episode numbers and unrelated titles', () {
      const request = DanmuApiRequest(
        title: '凡人修仙传',
        season: 1,
        episode: 10,
      );

      final picked = matcher.selectBestAutomaticCandidate(
        request: request,
        candidates: const [
          DanmuApiMatchCandidate(
            episodeId: 2001,
            label: '第 9 集',
            animeTitle: '凡人修仙传',
            episodeTitle: '第 9 集',
            automaticMatch: true,
          ),
          DanmuApiMatchCandidate(
            episodeId: 2002,
            label: '第 10 集',
            animeTitle: '完全无关的另一部剧',
            episodeTitle: '第 10 集',
            automaticMatch: false,
          ),
        ],
      );

      expect(picked, isNull);
    });
  });
}
