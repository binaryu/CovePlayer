import 'package:cove_player/features/library/media_item.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('推荐媒体保留 Hero 所需的轻量元数据', () {
    final item = MediaItem.fromJson({
      'Id': 'movie-1',
      'Name': '示例电影',
      'Type': 'Movie',
      'IsFolder': false,
      'PrimaryImageAspectRatio': .66,
      'CommunityRating': 8.2,
      'CriticRating': 91,
      'OfficialRating': 'PG-13',
      'Genres': ['Drama', 'Comedy'],
    });

    expect(item.primaryImageAspectRatio, .66);
    expect(item.rating, 8.2);
    expect(item.criticRating, 91);
    expect(item.officialRating, 'PG-13');
    expect(item.genres, ['Drama', 'Comedy']);
  });

  test('Hero 元数据随首页快照往返并兼容旧快照', () {
    const item = MediaItem(
      id: 'movie-1',
      name: '示例电影',
      type: 'Movie',
      isFolder: false,
      primaryImageAspectRatio: .66,
      rating: 8.2,
      criticRating: 91,
      officialRating: 'PG-13',
      genres: ['Drama', 'Comedy'],
    );

    final restored = MediaItem.fromSnapshotJson(item.toSnapshotJson());
    expect(restored.primaryImageAspectRatio, .66);
    expect(restored.rating, 8.2);
    expect(restored.criticRating, 91);
    expect(restored.officialRating, 'PG-13');
    expect(restored.genres, ['Drama', 'Comedy']);

    final legacy = MediaItem.fromSnapshotJson({
      'id': 'legacy',
      'name': '旧条目',
      'type': 'Movie',
      'isFolder': false,
    });
    expect(legacy.genres, isEmpty);
    expect(legacy.rating, isNull);
  });
}
