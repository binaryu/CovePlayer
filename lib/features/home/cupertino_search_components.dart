import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' as material;
import 'package:flutter/services.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_motion.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../../ui/apple_material.dart';
import '../../ui/apple_segmented_control.dart';
import '../../ui/shape.dart';
import '../../ui/typography.dart';
import '../library/media_item.dart';
import '../servers/server.dart';
import '../servers/server_icon_cache.dart';
import 'cupertino_home_components.dart';

class CoveCupertinoSearchFrame extends StatelessWidget {
  const CoveCupertinoSearchFrame({
    super.key,
    required this.title,
    required this.controller,
    required this.placeholder,
    required this.child,
    this.backgroundColor,
    this.leading,
    this.topActions = const [],
    this.controls,
    this.searchBarAtTop = false,
    this.searching = false,
    this.beforeSearchBar,
    this.autofocus = true,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
  });

  final String title;
  final TextEditingController controller;
  final String placeholder;
  final Widget child;
  final Color? backgroundColor;
  final Widget? leading;
  final List<Widget> topActions;
  final Widget? controls;
  final bool searchBarAtTop;
  final bool searching;
  final Widget? beforeSearchBar;
  final bool autofocus;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final background =
        backgroundColor ?? CoveCupertinoColors.background(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value:
          (background.computeLuminance() > .35
                  ? SystemUiOverlayStyle.dark
                  : SystemUiOverlayStyle.light)
              .copyWith(statusBarColor: const Color(0x00000000)),
      child: CupertinoPageScaffold(
        backgroundColor: background,
        // A parent scaffold may already have consumed the keyboard inset.
        resizeToAvoidBottomInset: true,
        child: _buildFrame(context, MediaQuery.viewInsetsOf(context).bottom > 0),
      ),
    );
  }

  Widget _buildFrame(BuildContext context, bool keyboardVisible) => material.Material(
    color: backgroundColor ?? CoveCupertinoColors.background(context),
    child: DefaultTextStyle(
      style: material.Theme.of(context).textTheme.bodyMedium!
          .copyWith(decoration: TextDecoration.none),
      child: Stack(
        fit: StackFit.expand,
        children: [
          CoveCupertinoBackdrop(color: backgroundColor),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxHeight < 320;
                final veryCompact = constraints.maxHeight < 150;
                Widget toolbar() => Padding(
                  padding: const EdgeInsets.fromLTRB(
                    CoveCupertinoTokens.compactPageInset,
                    CoveCupertinoTokens.pageTopInset,
                    CoveCupertinoTokens.compactPageInset,
                    0,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: CoveCupertinoTokens.controlSize,
                    ),
                    child: Row(
                      children: [
                        ?leading,
                        const Spacer(),
                        if (controls != null) ...[
                          Flexible(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 150),
                              child: controls!,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        for (var index = 0; index < topActions.length; index++) ...[
                          if (index > 0) const SizedBox(width: 6),
                          topActions[index],
                        ],
                      ],
                    ),
                  ),
                );
                Widget searchBar() => Padding(
                  padding: const EdgeInsets.fromLTRB(
                    CoveCupertinoTokens.compactPageInset,
                    8,
                    CoveCupertinoTokens.compactPageInset,
                    10,
                  ),
                  child: CoveCupertinoSearchBar(
                    searching: searching,
                    controller: controller,
                    placeholder: placeholder,
                    autofocus: autofocus,
                    focusNode: focusNode,
                    onChanged: onChanged,
                    onSubmitted: onSubmitted,
                  ),
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!veryCompact) toolbar(),
                    if (!compact)
                      AnimatedSize(
                        duration: CoveMotion.duration(
                          context,
                          standard: const Duration(milliseconds: 180),
                          reduced: Duration.zero,
                        ),
                        alignment: Alignment.bottomLeft,
                        curve: Curves.easeOutCubic,
                        child: searchBarAtTop &&
                                (keyboardVisible || controller.text.trim().isNotEmpty)
                            ? const SizedBox.shrink()
                            : Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  CoveCupertinoTokens.compactPageInset,
                                  14,
                                  CoveCupertinoTokens.compactPageInset,
                                  4,
                                ),
                                child: Text(
                                  context.l10n.text(title),
                                  style: CoveCupertinoTypography.rootTitle(context),
                                ),
                              ),
                      ),
                    if (searchBarAtTop) ...[
                      searchBar(),
                      if (!compact) ?beforeSearchBar,
                    ],
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, bodyConstraints) {
                          final scaledText = MediaQuery.textScalerOf(context)
                              .scale(14);
                          final minimumBodyHeight =
                              300.0 + (scaledText - 14).clamp(0.0, 100.0) * 5;
                          if (bodyConstraints.maxHeight >= minimumBodyHeight) {
                            return child;
                          }
                          // Keep filters and status/retry actions reachable in
                          // short landscape and large-text keyboard layouts.
                          return SingleChildScrollView(
                            primary: false,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (veryCompact) toolbar(),
                                if (searchBarAtTop && compact)
                                  ?beforeSearchBar,
                                SizedBox(
                                  height: minimumBodyHeight,
                                  child: child,
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    if (!searchBarAtTop) searchBar(),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class CoveCupertinoSearchBar extends StatelessWidget {
  const CoveCupertinoSearchBar({
    super.key,
    this.searching = false,
    required this.controller,
    required this.placeholder,
    this.autofocus = true,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
  });

  final bool searching;
  final TextEditingController controller;
  final String placeholder;
  final bool autofocus;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final androidStyle = CoveCupertinoLayout.usesAndroidStyle(context);
    final dark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final fillColor = dark
        ? const Color(0x2E767680)
        : const Color(0x8FFFFFFF);
    final borderColor = dark
        ? const Color(0x26FFFFFF)
        : const Color(0x99FFFFFF);
    return AppleMaterialSurface(
      role: 'search-bar',
      borderRadius: BorderRadius.circular(21),
      fillColor: fillColor,
      borderColor: borderColor,
      blur: 18,
      elevated: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: 44,
        ),
        child: ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) => CupertinoTextField(
            controller: controller,
            focusNode: focusNode,
            autofocus: autofocus,
            textInputAction: TextInputAction.search,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            placeholder: context.l10n.text(placeholder),
            placeholderStyle: CoveTextStyle.callout.of(context).copyWith(
              color: CupertinoColors.placeholderText.resolveFrom(context),
            ),
            style: CoveTextStyle.callout.of(context).copyWith(
              color: CoveCupertinoColors.primaryText(context),
            ),
            decoration: null,
            padding: const EdgeInsets.symmetric(vertical: 10),
            prefix: SizedBox(
              width: androidStyle ? 41 : 48,
              child: Row(
                mainAxisAlignment: androidStyle
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.center,
                children: [
                  if (androidStyle) const SizedBox(width: 12),
                  if (searching)
                    const CupertinoActivityIndicator()
                  else
                    Icon(
                      CupertinoIcons.search,
                      size: 20,
                      color: CupertinoColors.secondaryLabel.resolveFrom(context),
                    ),
                ],
              ),
            ),
            suffix: value.text.isEmpty
                ? null
                : material.Tooltip(
                    message: context.l10n.text('清除'),
                    child: CupertinoButton(
                      minimumSize: Size(
                        androidStyle ? 49 : 48,
                        androidStyle ? 44 : 48,
                      ),
                      padding: EdgeInsets.zero,
                      onPressed: () {
                        controller.clear();
                        onChanged?.call('');
                      },
                      child: Icon(
                        CupertinoIcons.xmark_circle_fill,
                        size: 18,
                        color: CupertinoColors.secondaryLabel.resolveFrom(context),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class CoveCupertinoSearchEmptyState extends StatelessWidget {
  const CoveCupertinoSearchEmptyState({
    super.key,
    required this.message,
    this.icon = CupertinoIcons.search,
  });

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 48,
            color: CupertinoColors.tertiaryLabel.resolveFrom(context),
          ),
          const SizedBox(height: 16),
          Text(
            context.l10n.text(message),
            textAlign: TextAlign.center,
            style: CoveCupertinoTypography.status(context),
          ),
        ],
      ),
    ),
  );
}

class CoveCupertinoSearchHistoryList extends StatelessWidget {
  const CoveCupertinoSearchHistoryList({
    super.key,
    required this.history,
    required this.onSelected,
    required this.onClear,
  });

  final List<String> history;
  final ValueChanged<String> onSelected;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    if (history.isEmpty) return const SizedBox.shrink();
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        CoveCupertinoTokens.compactPageInset,
        4,
        CoveCupertinoTokens.compactPageInset,
        16,
      ),
      physics: const BouncingScrollPhysics(),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                context.l10n.text('最近搜索'),
                style: CoveCupertinoTypography.sectionTitle(context),
              ),
            ),
            Semantics(
              button: true,
              label: context.l10n.text('清除搜索历史'),
              child: CupertinoButton(
                minimumSize: const Size.square(34),
                padding: EdgeInsets.zero,
                onPressed: onClear,
                child: Icon(
                  CupertinoIcons.delete,
                  size: 17,
                  color: CupertinoColors.secondaryLabel.resolveFrom(context),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final term in history)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: CupertinoButton(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
                  borderRadius: BorderRadius.circular(18),
                  onPressed: () => onSelected(term),
                  child: Text(
                    term,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CoveTextStyle.footnote.of(context).copyWith(
                      color: CoveCupertinoColors.primaryText(context),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Matching history remains available while a query is being edited.
class CoveCupertinoSearchSuggestions extends StatelessWidget {
  const CoveCupertinoSearchSuggestions({
    super.key,
    required this.suggestions,
    required this.onSelected,
  });

  final List<String> suggestions;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    if (suggestions.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: (MediaQuery.textScalerOf(context).scale(13) * 1.3 + 20)
          .clamp(42.0, double.infinity)
          .toDouble(),
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(
          horizontal: CoveCupertinoTokens.compactPageInset,
        ),
        scrollDirection: Axis.horizontal,
        itemCount: suggestions.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) => CupertinoButton(
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          onPressed: () => onSelected(suggestions[index]),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                CupertinoIcons.clock,
                size: 15,
                color: CupertinoColors.secondaryLabel.resolveFrom(context),
              ),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: Text(
                  suggestions[index],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CoveCupertinoTypography.metadata(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CoveCupertinoSearchStatusCard extends StatelessWidget {
  const CoveCupertinoSearchStatusCard({
    super.key,
    required this.title,
    required this.subtitle,
    this.icon = CupertinoIcons.search,
    this.loading = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool loading;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 12, 0, 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (loading)
          const CupertinoActivityIndicator(radius: 8)
        else
          Icon(
            icon,
            size: 17,
            color: CupertinoColors.secondaryLabel.resolveFrom(context),
          ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.l10n.text(title),
                style: CoveCupertinoTypography.body(context),
              ),
              if (!loading && subtitle.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  context.l10n.text(subtitle),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: CoveCupertinoTypography.metadata(context),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

class CoveCupertinoSearchSectionHeader extends StatelessWidget {
  const CoveCupertinoSearchSectionHeader({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.count,
    this.onViewAll,
    this.actionLabel = '查看全部',
    this.actionSemanticLabel,
  });

  final Widget? leading;
  final String title;
  final String? subtitle;
  final int? count;
  final VoidCallback? onViewAll;
  final String actionLabel;
  final String? actionSemanticLabel;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (leading != null) ...[leading!, const SizedBox(width: 8)],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                count == null ? title : '$title · $count',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveTextStyle.subheadline.of(context, emphasized: true)
                    .copyWith(color: CoveCupertinoColors.primaryText(context)),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CoveCupertinoTypography.metadata(context),
                ),
              ],
            ],
          ),
        ),
        if (onViewAll != null)
          CupertinoButton(
            minimumSize: const Size(0, 32),
            padding: const EdgeInsets.only(left: 8),
            onPressed: onViewAll,
            child: Semantics(
              label: actionSemanticLabel == null
                  ? null
                  : context.l10n.text(actionSemanticLabel!),
              child: ExcludeSemantics(
                excluding: actionSemanticLabel != null,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      context.l10n.text(actionLabel),
                      style: CoveTextStyle.caption1.of(context, emphasized: true)
                          .copyWith(
                            color: CoveCupertinoColors.secondaryText(context),
                          ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      CupertinoIcons.chevron_forward,
                      size: 12,
                      color: CupertinoColors.secondaryLabel.resolveFrom(context),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class CoveCupertinoServerIcon extends StatelessWidget {
  const CoveCupertinoServerIcon({
    super.key,
    required this.server,
    this.size = 32,
  });

  final Server server;
  final double size;

  @override
  Widget build(BuildContext context) {
    final icon = server.icon?.trim() ?? '';
    final fallback = _fallback();
    final content = icon.isEmpty
        ? fallback
        : icon.startsWith('asset:')
        ? Image.asset(
            icon.substring('asset:'.length),
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback,
          )
        : CachedNetworkImage(
            imageUrl: icon,
            httpHeaders: ServerIconCache.headersFor(server, icon),
            cacheKey: ServerIconCache.keyFor(icon),
            cacheManager: CoveImageCacheManager.instance,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorWidget: (_, _, _) => fallback,
          );
    return ClipOval(
      child: ColoredBox(
        color: CupertinoColors.tertiarySystemGroupedBackground.resolveFrom(
          context,
        ),
        child: SizedBox.square(dimension: size, child: content),
      ),
    );
  }

  Widget _fallback() => Image.asset(
    server.kind == ServerKind.emby
        ? 'assets/images/servers/emby.png'
        : 'assets/images/servers/jellyfin.png',
    width: size,
    height: size,
    fit: BoxFit.cover,
  );
}

class CoveCupertinoSearchMediaCard extends StatelessWidget {
  const CoveCupertinoSearchMediaCard({
    super.key,
    required this.server,
    required this.item,
    required this.onTap,
    this.width,
    this.maxTitleLines = 2,
    this.showTechnicalTags = false,
  });

  final Server server;
  final MediaItem item;
  final VoidCallback onTap;
  final double? width;
  final int maxTitleLines;
  final bool showTechnicalTags;

  @override
  Widget build(BuildContext context) {
    final cardWidth = width ?? CoveCupertinoTokens.posterCardWidth;
    final progress = progressOf(item) ?? 0;
    final metadata = _metadata(item);
    return SizedBox(
      width: cardWidth,
      child: CupertinoButton(
        minimumSize: Size.zero,
        padding: EdgeInsets.zero,
        alignment: Alignment.topLeft,
        pressedOpacity: .72,
        onPressed: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: CoveCupertinoTokens.posterAspectRatio,
              child: ClipRSuperellipse(
                borderRadius: BorderRadius.circular(
                  CoveCupertinoTokens.posterRadius,
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CoveCupertinoMediaImage(server: server, item: item),
                    if (item.hasResume && progress > 0)
                      Align(
                        alignment: Alignment.bottomLeft,
                        child: FractionallySizedBox(
                          widthFactor: progress,
                          alignment: Alignment.centerLeft,
                          child: ColoredBox(
                            color: CoveCupertinoColors.selectionAccent(context),
                            child: const SizedBox(height: 3),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 7),
            Text(
              item.title,
              maxLines: maxTitleLines,
              overflow: TextOverflow.ellipsis,
              style: CoveTextStyle.subheadline.of(context, emphasized: true)
                  .copyWith(color: CoveCupertinoColors.primaryText(context)),
            ),
            if (metadata.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                metadata,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveTextStyle.caption1.of(context).copyWith(
                  color: CoveCupertinoColors.secondaryText(context),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _metadata(MediaItem item) =>
      metadataOf(item, showTechnicalTags: showTechnicalTags);

  static double? progressOf(MediaItem item) {
    final duration = item.runtimeTicks ?? 0;
    if (!item.hasResume || duration <= 0) return null;
    return ((item.resumeTicks ?? 0) / duration).clamp(0, 1).toDouble();
  }

  /// 行卡与海报卡共用的元数据行:集数优先,其次年份·类型(+可选技术标签)。
  static String metadataOf(MediaItem item, {bool showTechnicalTags = false}) {
    final hasEpisodeNumbers =
        item.parentIndexNumber != null && item.indexNumber != null;
    final values = <String>[
      if (hasEpisodeNumbers)
        'S${item.parentIndexNumber} · E${item.indexNumber}'
      else ...[
        if (item.year != null) '${item.year}',
        switch (item.type) {
          'Movie' => '电影',
          'Series' => '剧集',
          'Episode' => '单集',
          'Audio' => '音频',
          'Video' || 'MusicVideo' => '视频',
          'BoxSet' => '合集',
          'Playlist' => '播放列表',
          'MusicAlbum' => '专辑',
          _ => '',
        },
      ],
      if (showTechnicalTags) ...item.technicalTags,
    ];
    return values.where((value) => value.isNotEmpty).join(' · ');
  }
}

/// Capy 式搜索结果行卡:左侧 16:9 横图,右侧标题、年份·类型与评分徽章
/// (规格见 PC4)。横图由调用方构造并自带超椭圆裁剪,行内只负责版式与点击。
class CoveCupertinoSearchMediaRow extends StatelessWidget {
  const CoveCupertinoSearchMediaRow({
    super.key,
    required this.image,
    required this.title,
    required this.metadata,
    this.rating,
    this.progress,
    required this.onTap,
  });

  /// 行内横图宽度;行间分隔线的缩进要与它对齐,故公开为常量。
  static const thumbnailWidth = 132.0;

  /// 横图与信息列的间距。
  static const contentGap = 12.0;

  final Widget image;
  final String title;
  final String metadata;
  final double? rating;
  final double? progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final imageWidth = (constraints.maxWidth * .36)
          .clamp(72.0, thumbnailWidth)
          .toDouble();
      return CupertinoButton(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(vertical: 9),
        pressedOpacity: .72,
        onPressed: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: imageWidth,
              child: AspectRatio(
                aspectRatio: CoveCupertinoTokens.landscapeAspectRatio,
                child: ClipRSuperellipse(
                  borderRadius: BorderRadius.circular(
                    CoveCupertinoTokens.thumbnailRadius,
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      image,
                      if (progress != null && progress! > 0)
                        Align(
                          alignment: Alignment.bottomLeft,
                          child: FractionallySizedBox(
                            widthFactor: progress!.clamp(0.0, 1.0).toDouble(),
                            child: ColoredBox(
                              color: CoveCupertinoColors.selectionAccent(context),
                              child: const SizedBox(height: 3),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: contentGap),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: CoveTextStyle.subheadline
                        .of(context, emphasized: true)
                        .copyWith(
                          color: CoveCupertinoColors.primaryText(context),
                        ),
                  ),
                  if (metadata.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      metadata,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: CoveTextStyle.caption1.of(context).copyWith(
                        color: CoveCupertinoColors.secondaryText(context),
                      ),
                    ),
                  ],
                  if (rating != null) ...[
                    const SizedBox(height: 6),
                    CoveCupertinoSearchRatingBadge(rating: rating!),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// 评分徽章:胶囊形黑底白字,沿用首页海报角标的样式语义(半透明黑 + 白字
/// + 表格数字)。超椭圆全半径即胶囊,与来源徽章同一画法。
class CoveCupertinoSearchRatingBadge extends StatelessWidget {
  const CoveCupertinoSearchRatingBadge({super.key, required this.rating});

  final double rating;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.l10n.text('评分 ${rating.toStringAsFixed(1)}'),
    child: ExcludeSemantics(
      child: ClipRSuperellipse(
        borderRadius: CoveRadius.full,
        child: ColoredBox(
          color: const Color(0xB8000000),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            child: Text(
              rating.toStringAsFixed(1),
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(
                color: CupertinoColors.white,
                fontSize: 11,
                height: 1,
                fontWeight: FontWeight.w700,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class CoveCupertinoSearchMediaGrid extends StatelessWidget {
  const CoveCupertinoSearchMediaGrid({
    super.key,
    required this.server,
    required this.items,
    required this.onOpen,
    this.scrollable = true,
    this.padding = const EdgeInsets.fromLTRB(0, 0, 0, 84),
  });

  final Server server;
  final List<MediaItem> items;
  final ValueChanged<MediaItem> onOpen;
  final bool scrollable;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const spacing = CoveCupertinoTokens.posterCardSpacing;
      final textScaler = MediaQuery.textScalerOf(context);
      final scale = textScaler.scale(14) / 14;
      final minColumns = scale > 1 ? 2 : 3;
      final minimumWidth = CoveCupertinoTokens.posterCardWidth * scale;
      final columns = ((constraints.maxWidth + spacing) / minimumWidth)
          .floor()
          .clamp(minColumns, 7)
          .toInt();
      final width = (constraints.maxWidth - (columns - 1) * spacing) / columns;
      final captionHeight =
          7 +
          textScaler.scale(14) * 1.2 * 2 +
          3 +
          textScaler.scale(12) * 1.2 +
          12;
      final height = width * 1.5 + captionHeight;
      return GridView.builder(
        shrinkWrap: !scrollable,
        physics: scrollable
            ? const BouncingScrollPhysics()
            : const NeverScrollableScrollPhysics(),
        padding: padding,
        itemCount: items.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: spacing,
          mainAxisSpacing: 16,
          childAspectRatio: width / height,
        ),
        itemBuilder: (context, index) {
          final item = items[index];
          return CoveCupertinoSearchMediaCard(
            server: server,
            item: item,
            width: width,
            onTap: () => onOpen(item),
          );
        },
      );
    },
  );
}

enum CoveCupertinoSearchScope { myMedia, publicContent }

class CoveCupertinoSearchScopeSelector extends StatelessWidget {
  const CoveCupertinoSearchScopeSelector({
    super.key,
    required this.hasMyMedia,
    required this.hasPublicContent,
    required this.selected,
    required this.onChanged,
    this.segmented = false,
  });

  final bool hasMyMedia;
  final bool hasPublicContent;
  final CoveCupertinoSearchScope selected;
  final ValueChanged<CoveCupertinoSearchScope> onChanged;
  final bool segmented;

  @override
  Widget build(BuildContext context) {
    final scopes = <CoveCupertinoSearchScope, String>{
      if (hasMyMedia)
        CoveCupertinoSearchScope.myMedia: context.l10n.text('我的媒体'),
      if (hasPublicContent)
        CoveCupertinoSearchScope.publicContent: context.l10n.text('公开内容'),
    };
    if (scopes.isEmpty) return const SizedBox.shrink();
    if (scopes.length == 1) {
      final scope = scopes.keys.single;
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          CoveCupertinoTokens.pageHorizontalInset,
          8,
          CoveCupertinoTokens.pageHorizontalInset,
          8,
        ),
        child: Row(
          children: [
            Icon(
              scope == CoveCupertinoSearchScope.myMedia
                  ? CupertinoIcons.cloud
                  : CupertinoIcons.globe,
              size: 16,
              color: CupertinoColors.secondaryLabel.resolveFrom(context),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                context.l10n.format('搜索范围：{scope}', {
                  'scope': _scopeLabel(context, scope),
                }),
                style: CoveCupertinoTypography.metadata(context),
              ),
            ),
          ],
        ),
      );
    }
    if (segmented) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: CoveCupertinoTokens.pageHorizontalInset,
          vertical: 4,
        ),
        child: CoveCupertinoFloatingSurface(
          borderRadius: BorderRadius.circular(22),
          child: AppleSegmentedControl<CoveCupertinoSearchScope>(
            value: selected,
            options: scopes,
            expanded: true,
            onChanged: onChanged,
          ),
        ),
      );
    }
    return SizedBox(
      height: (MediaQuery.textScalerOf(context).scale(13) * 1.3 + 20)
          .clamp(48.0, double.infinity)
          .toDouble(),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: CoveCupertinoTokens.pageHorizontalInset,
        ),
        children: [
          Center(
            child: Text(
              context.l10n.text('搜索范围'),
              style: CoveCupertinoTypography.metadata(context),
            ),
          ),
          const SizedBox(width: 8),
          for (final scope in scopes.entries) ...[
            Semantics(
              button: true,
              selected: scope.key == selected,
              child: CupertinoButton(
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                color: scope.key == selected
                    ? CupertinoColors.tertiarySystemFill.resolveFrom(context)
                    : const Color(0x00000000),
                borderRadius: BorderRadius.circular(16),
                onPressed: () => onChanged(scope.key),
                child: Text(
                  scope.value,
                  style: CoveTextStyle.footnote.of(context).copyWith(
                    color: scope.key == selected
                        ? CoveCupertinoColors.primaryText(context)
                        : CoveCupertinoColors.secondaryText(context),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
        ],
      ),
    );
  }

  String _scopeLabel(BuildContext context, CoveCupertinoSearchScope scope) =>
      context.l10n.text(switch (scope) {
        CoveCupertinoSearchScope.myMedia => '我的媒体',
        CoveCupertinoSearchScope.publicContent => '公开内容',
      });
}

enum CoveCupertinoSearchMediaType {
  all,
  movies,
  series,
  episodes,
  videoAudio,
  collections,
}

/// The common choices stay visible; additional real server types live in the
/// adjacent picker rather than pretending to be the selected "all" segment.
class CoveCupertinoSearchTypeSelector<T extends Object> extends StatelessWidget {
  const CoveCupertinoSearchTypeSelector({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.moreLabel,
    this.onMore,
  });

  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;
  final String? moreLabel;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final accent = CoveCupertinoColors.selectionAccent(context);
    final surface = CupertinoColors.tertiarySystemFill.resolveFrom(context);
    final secondary = CoveCupertinoColors.secondaryText(context);
    Widget chip({
      required String label,
      required bool selected,
      required VoidCallback onTap,
      IconData? trailingIcon,
    }) => CupertinoButton(
      minimumSize: Size.zero,
      padding: EdgeInsets.zero,
      onPressed: onTap,
      child: AnimatedContainer(
        duration: CoveCupertinoTokens.immediateDuration,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: .14) : surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: CoveTextStyle.footnote
                  .of(context, emphasized: selected)
                  .copyWith(color: selected ? accent : secondary),
            ),
            if (trailingIcon != null) ...[
              const SizedBox(width: 4),
              Icon(
                trailingIcon,
                size: 12,
                color: selected ? accent : secondary,
              ),
            ],
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        CoveCupertinoTokens.pageHorizontalInset,
        2,
        CoveCupertinoTokens.pageHorizontalInset,
        10,
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final entry in options.entries) ...[
              chip(
                label: entry.value,
                selected: value == entry.key,
                onTap: () => onChanged(entry.key),
              ),
              const SizedBox(width: 8),
            ],
            if (onMore != null)
              Semantics(
                button: true,
                selected: moreLabel != null,
                label: context.l10n.text(moreLabel ?? '更多类型'),
                child: ExcludeSemantics(
                  child: chip(
                    label: context.l10n.text(moreLabel ?? '更多'),
                    selected: moreLabel != null,
                    trailingIcon: CupertinoIcons.chevron_down,
                    onTap: onMore!,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class CoveCupertinoSearchFilters extends StatelessWidget {
  const CoveCupertinoSearchFilters({
    super.key,
    required this.hasMyMedia,
    required this.hasPublicContent,
    required this.selectedScope,
    required this.onScopeChanged,
    required this.mediaType,
    required this.onMediaTypeChanged,
    required this.showMediaType,
    this.showScope = true,
    this.onMoreMediaTypes,
  });

  final bool hasMyMedia;
  final bool hasPublicContent;
  final CoveCupertinoSearchScope selectedScope;
  final ValueChanged<CoveCupertinoSearchScope> onScopeChanged;
  final CoveCupertinoSearchMediaType mediaType;
  final ValueChanged<CoveCupertinoSearchMediaType> onMediaTypeChanged;
  final bool showMediaType;
  final bool showScope;
  final VoidCallback? onMoreMediaTypes;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (showScope)
        CoveCupertinoSearchScopeSelector(
          hasMyMedia: hasMyMedia,
          hasPublicContent: hasPublicContent,
          selected: selectedScope,
          onChanged: onScopeChanged,
        ),
      if (showMediaType)
        CoveCupertinoSearchTypeSelector<CoveCupertinoSearchMediaType>(
          value: mediaType,
          options: {
            CoveCupertinoSearchMediaType.all: context.l10n.text('全部'),
            CoveCupertinoSearchMediaType.movies: context.l10n.text('电影'),
            CoveCupertinoSearchMediaType.series: context.l10n.text('剧集'),
          },
          moreLabel: switch (mediaType) {
            CoveCupertinoSearchMediaType.episodes => '单集',
            CoveCupertinoSearchMediaType.videoAudio => '视频与音频',
            CoveCupertinoSearchMediaType.collections => '合集与音乐',
            _ => null,
          },
          onMore: onMoreMediaTypes,
          onChanged: onMediaTypeChanged,
        ),
    ],
  );
}
