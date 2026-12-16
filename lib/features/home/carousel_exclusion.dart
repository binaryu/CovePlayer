import '../library/media_item.dart';

List<MediaItem> filterCarouselItems(List<MediaItem> items, String rules) {
  final excluded = rules
      .split(RegExp(r'[,，\r\n]'))
      .map((rule) => rule.trim().toLowerCase())
      .where((rule) => rule.isNotEmpty)
      .toSet();
  if (excluded.isEmpty) return items;
  return items
      .where(
        (item) =>
            !item.genres.any(
              (genre) => excluded.contains(genre.trim().toLowerCase()),
            ) &&
            !excluded.contains(item.officialRating?.trim().toLowerCase()),
      )
      .toList(growable: false);
}
