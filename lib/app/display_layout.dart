import 'package:flutter/material.dart';

import '../core/storage/app_preferences.dart';

double fontScaleFactor(AppFontScale value) => switch (value) {
  AppFontScale.small => .9,
  AppFontScale.standard => 1,
  AppFontScale.large => 1.15,
  AppFontScale.extraLarge => 1.3,
};

double railTextHeightFor(AppFontScale value) => switch (value) {
  AppFontScale.small || AppFontScale.standard => 50,
  AppFontScale.large => 58,
  AppFontScale.extraLarge => 66,
};

class MediaBrowseLayout {
  const MediaBrowseLayout({
    required this.posterWidth,
    required this.railHeight,
    required this.railSpacing,
    required this.gridMainAxisSpacing,
    required this.gridCrossAxisSpacing,
    required this.posterSize,
  });

  final double posterWidth;
  final double railHeight;
  final double railSpacing;
  final double gridMainAxisSpacing;
  final double gridCrossAxisSpacing;
  final PosterSize posterSize;

  double get posterHeight => posterWidth * 1.5;

  /// Preference-derived metadata allowance retained with the layout snapshot.
  /// Rendered poster grids use the live text scaler for their final extent.
  double get posterTextHeight => railHeight - posterHeight;

  int gridColumnsFor(double width) {
    final standardColumns = width >= 900
        ? 6
        : width >= 600
        ? 4
        : 3;
    final offset = switch (posterSize) {
      PosterSize.small => 1,
      PosterSize.standard => 0,
      PosterSize.large => -1,
    };
    return (standardColumns + offset).clamp(2, 7);
  }

  factory MediaBrowseLayout.fromPreferences(AppPreferences preferences) {
    final posterScale = switch (preferences.posterSize) {
      PosterSize.small => .86,
      PosterSize.standard => 1.0,
      PosterSize.large => 1.16,
    };
    final spacingScale = switch (preferences.listDensity) {
      ListDensity.compact => .75,
      ListDensity.standard => 1.0,
      ListDensity.comfortable => 1.25,
    };
    final posterWidth = 120 * posterScale;
    return MediaBrowseLayout(
      posterWidth: posterWidth,
      railHeight: posterWidth * 1.5 + railTextHeightFor(preferences.fontScale),
      railSpacing: 12 * spacingScale,
      gridMainAxisSpacing: 18 * spacingScale,
      gridCrossAxisSpacing: 12 * spacingScale,
      posterSize: preferences.posterSize,
    );
  }
}

class AppDisplayLayoutScope extends InheritedWidget {
  const AppDisplayLayoutScope({
    super.key,
    required this.media,
    required this.imageQuality,
    this.showPosterRatings = true,
    this.showSeriesEpisodeCounts = true,
    this.searchHistoryEnabled = true,
    this.aggregateMaxRows = 0,
    this.showSearchTechnicalTags = false,
    required super.child,
  });

  final MediaBrowseLayout media;
  final ImageQuality imageQuality;
  final bool showPosterRatings;
  final bool showSeriesEpisodeCounts;
  final bool searchHistoryEnabled;
  final int aggregateMaxRows;
  final bool showSearchTechnicalTags;

  static MediaBrowseLayout of(BuildContext context) => _scope(context).media;

  static ImageQuality imageQualityOf(BuildContext context) =>
      _scope(context).imageQuality;

  static bool showPosterRatingsOf(BuildContext context) =>
      _scope(context).showPosterRatings;

  static bool showSeriesEpisodeCountsOf(BuildContext context) =>
      _scope(context).showSeriesEpisodeCounts;

  static bool searchHistoryEnabledOf(BuildContext context) =>
      _scope(context).searchHistoryEnabled;

  static int aggregateMaxRowsOf(BuildContext context) =>
      _scope(context).aggregateMaxRows;

  static bool showSearchTechnicalTagsOf(BuildContext context) =>
      _scope(context).showSearchTechnicalTags;

  static AppDisplayLayoutScope _scope(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<AppDisplayLayoutScope>();
    assert(scope != null, 'AppDisplayLayoutScope is required.');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppDisplayLayoutScope oldWidget) =>
      imageQuality != oldWidget.imageQuality ||
      showPosterRatings != oldWidget.showPosterRatings ||
      showSeriesEpisodeCounts != oldWidget.showSeriesEpisodeCounts ||
      searchHistoryEnabled != oldWidget.searchHistoryEnabled ||
      aggregateMaxRows != oldWidget.aggregateMaxRows ||
      showSearchTechnicalTags != oldWidget.showSearchTechnicalTags ||
      media.posterWidth != oldWidget.media.posterWidth ||
      media.railHeight != oldWidget.media.railHeight ||
      media.railSpacing != oldWidget.media.railSpacing ||
      media.gridMainAxisSpacing != oldWidget.media.gridMainAxisSpacing ||
      media.gridCrossAxisSpacing != oldWidget.media.gridCrossAxisSpacing;
}
