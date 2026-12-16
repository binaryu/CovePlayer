import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';

import '../../app/cove_cupertino_design.dart';
import '../../ui/typography.dart';
import 'media_brand_icons.dart';

class CupertinoDetailScrollController extends ScrollController {
  final identityKey = GlobalKey();

  double? _fadeStart;

  double get titleProgress {
    final start = _fadeStart;
    if (!hasClients || start == null) return 0;
    return ((offset - start) / 36).clamp(0.0, 1.0);
  }

  void measureAfterLayout(double barBottom) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!hasClients) return;
      final identity = identityKey.currentContext?.findRenderObject();
      if (identity is! RenderBox || !identity.attached || !identity.hasSize) return;
      final viewport = RenderAbstractViewport.of(identity);
      final start = viewport.getOffsetToReveal(identity, 0).offset - barBottom;
      if (_fadeStart == start) return;
      _fadeStart = start;
      notifyListeners();
    });
  }
}

class CupertinoDetailNavigation extends StatelessWidget {
  const CupertinoDetailNavigation({
    super.key,
    required this.controller,
    required this.title,
    required this.background,
    this.trailingInset = 68,
  });

  final CupertinoDetailScrollController controller;
  final String title;
  final Color background;
  final double trailingInset;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    controller.measureAfterLayout(top + 60);
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      height: top + 60,
      child: IgnorePointer(
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, child) => Opacity(
            opacity: controller.titleProgress,
            child: child,
          ),
          child: ClipRect(
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: ColoredBox(
                color: background.withValues(alpha: .86),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(68, top, trailingInset, 0),
                  child: Center(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CoveCupertinoTypography.navigationTitle(context),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CupertinoDetailTechBadge {
  const CupertinoDetailTechBadge({
    required this.label,
    this.highlighted = false,
  });

  final String label;
  final bool highlighted;
}

class CupertinoDetailRatingBadge {
  const CupertinoDetailRatingBadge({
    required this.source,
    this.value,
    this.onTap,
  });

  final CupertinoRatingSource source;
  final String? value;
  final VoidCallback? onTap;
}

enum CupertinoRatingSource {
  tmdb,
  imdb,
  rottenTomatoes,
  douban,
  tvdb,
  trakt,
  letterboxd,
}

class CupertinoDetailIdentity extends StatelessWidget {
  const CupertinoDetailIdentity({
    super.key,
    required this.title,
    this.titleWidget,
    this.rating,
    this.year,
    this.duration,
    this.officialRating,
    this.genres = const [],
    this.secondaryMetadata,
    this.techBadges = const [],
    this.ratingColor = const Color(0xFFFF6B4A),
    this.titleStyle,
    this.metadataStyle,
    this.genreStyle,
    this.titleMetadataSpacing = 16,
    this.metadataGenreSpacing = 8,
  });

  final String title;
  final Widget? titleWidget;
  final double? rating;
  final String? year;
  final String? duration;
  final String? officialRating;
  final List<String> genres;
  final List<String>? secondaryMetadata;
  final List<CupertinoDetailTechBadge> techBadges;
  final Color ratingColor;

  // Optional so the public-detail callers retain their existing presentation.
  final TextStyle? titleStyle;
  final TextStyle? metadataStyle;
  final TextStyle? genreStyle;
  final double titleMetadataSpacing;
  final double metadataGenreSpacing;

  @override
  Widget build(BuildContext context) {
    final primaryColor = CoveCupertinoColors.primaryText(context);
    final secondaryColor = CoveCupertinoColors.secondaryText(context);
    final metadata = [
      if (secondaryMetadata == null &&
          techBadges.isEmpty &&
          year?.isNotEmpty == true)
        year!,
      if (secondaryMetadata == null &&
          techBadges.isEmpty &&
          duration?.isNotEmpty == true)
        duration!,
    ];
    final effectiveMetaStyle =
        metadataStyle ??
        CoveTextStyle.footnote
            .of(context, emphasized: true)
            .copyWith(
              color: primaryColor.withValues(alpha: 0.90),
              fontFeatures: const [FontFeature.tabularFigures()],
            );
    final hasFirstRow =
        rating != null ||
        metadata.isNotEmpty ||
        officialRating?.trim().isNotEmpty == true;
    final hasSecondRow =
        techBadges.isNotEmpty || secondaryMetadata?.isNotEmpty == true;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        titleWidget ??
            Text(
              title,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style:
                  titleStyle ??
                  CoveTextStyle.pageTitle
                      .of(context, emphasized: true)
                      .copyWith(color: primaryColor),
            ),
        if (hasFirstRow || hasSecondRow || genres.isNotEmpty)
          SizedBox(height: titleMetadataSpacing),
        if (hasFirstRow)
          DefaultTextStyle(
            style: effectiveMetaStyle,
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                if (rating != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        CupertinoIcons.star_fill,
                        size: 15,
                        color: ratingColor,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        rating!.toStringAsFixed(1),
                        style: effectiveMetaStyle.copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: primaryColor,
                        ),
                      ),
                    ],
                  ),
                for (var index = 0; index < metadata.length; index++) ...[
                  if (rating != null || index > 0) const Text('·'),
                  Text(metadata[index]),
                ],
                if (officialRating?.trim().isNotEmpty == true)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: primaryColor.withValues(alpha: 0.68),
                        width: 1,
                      ),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      child: Text(
                        officialRating!.trim(),
                        style: effectiveMetaStyle.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                          height: 1.15,
                          color: primaryColor.withValues(alpha: 0.94),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (hasSecondRow) ...[
          if (hasFirstRow) const SizedBox(height: 8),
          DefaultTextStyle(
            style: effectiveMetaStyle.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: primaryColor.withValues(alpha: 0.92),
            ),
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 5,
              children: techBadges.isNotEmpty
                  ? [
                      for (final badge in techBadges)
                        badge.highlighted
                            ? DecoratedBox(
                                decoration: BoxDecoration(
                                  color: primaryColor.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(
                                    color: primaryColor.withValues(alpha: 0.28),
                                    width: 0.6,
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5.5,
                                    vertical: 1.5,
                                  ),
                                  child: Text(
                                    badge.label,
                                    style: effectiveMetaStyle.copyWith(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      height: 1.15,
                                      color: primaryColor,
                                    ),
                                  ),
                                ),
                              )
                            : Text(badge.label),
                    ]
                  : [
                      for (
                        var index = 0;
                        index < secondaryMetadata!.length;
                        index++
                      )
                        Text(secondaryMetadata![index]),
                    ],
            ),
          ),
        ],
        if (genres.isNotEmpty) ...[
          SizedBox(height: metadataGenreSpacing),
          Text(
            genres.take(4).join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style:
                genreStyle ??
                CoveTextStyle.footnote
                    .of(context, emphasized: true)
                    .copyWith(color: secondaryColor),
          ),
        ],
      ],
    );
  }
}

class CupertinoDetailOverview extends StatefulWidget {
  const CupertinoDetailOverview({
    super.key,
    required this.overview,
    this.contextPrefix,
    this.tagline,
  });

  final String overview;
  final String? contextPrefix;
  final String? tagline;

  @override
  State<CupertinoDetailOverview> createState() =>
      _CupertinoDetailOverviewState();
}

class _CupertinoDetailOverviewState extends State<CupertinoDetailOverview> {
  bool _expanded = false;

  @override
  void didUpdateWidget(CupertinoDetailOverview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.overview != widget.overview ||
        oldWidget.contextPrefix != widget.contextPrefix) {
      _expanded = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefix = widget.contextPrefix?.trim();
    final tagline = widget.tagline?.trim();
    final canToggle = (widget.overview.length + (prefix?.length ?? 0)) > 60 ||
        (tagline?.isNotEmpty == true && (prefix == null || prefix.isEmpty));
    final primaryColor = CoveCupertinoColors.primaryText(context);
    final bodyColor = primaryColor.withValues(alpha: 0.86);
    final baseStyle = CoveTextStyle.footnote
        .of(context)
        .copyWith(height: 1.48, color: bodyColor);

    return Semantics(
      button: canToggle,
      label: canToggle ? (_expanded ? '收起简介' : '展开简介') : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: canToggle ? () => setState(() => _expanded = !_expanded) : null,
        child: AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_expanded && tagline != null &&
                  tagline.isNotEmpty &&
                  (prefix == null || prefix.isEmpty)) ...[
                Text(
                  '“$tagline”',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: CoveTextStyle.footnote
                      .of(context, emphasized: true)
                      .copyWith(
                        fontStyle: FontStyle.italic,
                        color: primaryColor.withValues(alpha: 0.72),
                      ),
                ),
                const SizedBox(height: 6),
              ],
              Text.rich(
                TextSpan(
                  children: [
                    if (prefix != null && prefix.isNotEmpty)
                      TextSpan(
                        text: '$prefix ',
                        style: baseStyle.copyWith(
                          fontWeight: FontWeight.w600,
                          color: primaryColor.withValues(alpha: 0.96),
                        ),
                      ),
                    TextSpan(text: widget.overview, style: baseStyle),
                  ],
                ),
                maxLines: _expanded ? null : 3,
                overflow: _expanded
                    ? TextOverflow.visible
                    : TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CupertinoDetailRatingsRow extends StatelessWidget {
  const CupertinoDetailRatingsRow({super.key, required this.badges});

  final List<CupertinoDetailRatingBadge> badges;

  @override
  Widget build(BuildContext context) {
    if (badges.isEmpty) return const SizedBox.shrink();
    final primaryText = CoveCupertinoColors.primaryText(context);
    return Center(
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 14,
        runSpacing: 8,
        children: [
          for (final badge in badges)
            _RatingBadgeItem(badge: badge, textColor: primaryText),
        ],
      ),
    );
  }
}

class _RatingBadgeItem extends StatelessWidget {
  const _RatingBadgeItem({required this.badge, required this.textColor});

  final CupertinoDetailRatingBadge badge;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildMark(),
        if (badge.value?.trim().isNotEmpty == true) ...[
          const SizedBox(width: 5),
          Text(
            badge.value!.trim(),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: textColor.withValues(alpha: 0.92),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ],
    );
    if (badge.onTap == null) return content;
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
      minimumSize: Size.zero,
      onPressed: badge.onTap,
      child: content,
    );
  }

  Widget _buildMark() {
    final providerKey = switch (badge.source) {
      CupertinoRatingSource.tmdb => 'tmdb',
      CupertinoRatingSource.imdb => 'imdb',
      CupertinoRatingSource.rottenTomatoes => 'rottentomatoes',
      CupertinoRatingSource.douban => 'douban',
      CupertinoRatingSource.tvdb => 'tvdb',
      CupertinoRatingSource.trakt => 'trakt',
      CupertinoRatingSource.letterboxd => 'letterboxd',
    };
    return MediaBrandIcon(providerKey: providerKey, size: 16);
  }
}
