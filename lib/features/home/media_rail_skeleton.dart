part of 'media_rail.dart';

class _MediaRailSkeleton extends StatelessWidget {
  const _MediaRailSkeleton({
    this.landscape = false,
    this.horizontalPadding = 20,
    this.showHeader = true,
    this.landscapeCardWidthScale = 1.55,
  });

  final bool landscape;
  final double horizontalPadding;
  final bool showHeader;
  final double landscapeCardWidthScale;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    final layout = AppDisplayLayoutScope.of(context);
    final cardWidth = landscape
        ? layout.posterWidth * landscapeCardWidthScale
        : layout.posterWidth;
    final imageHeight = landscape ? cardWidth * 9 / 16 : cardWidth * 1.5;
    final overlaysPosterMetadata =
        isWindowsDesktop &&
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.fluent &&
        !landscape;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showHeader)
          Padding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              isWindowsDesktop ? 12 : 22,
              horizontalPadding,
              isWindowsDesktop ? 6 : 10,
            ),
            child: Container(width: 96, height: 22, color: color),
          ),
        SizedBox(
          height:
              imageHeight +
              (overlaysPosterMetadata ? 0 : mediaPosterCardTextHeight(context)),
          child: ListView.separated(
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            scrollDirection: Axis.horizontal,
            itemCount: 3,
            separatorBuilder: (_, _) => SizedBox(width: layout.railSpacing),
            itemBuilder: (_, _) => overlaysPosterMetadata
                ? Container(width: cardWidth, height: imageHeight, color: color)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: cardWidth,
                        height: imageHeight,
                        color: color,
                      ),
                      const SizedBox(height: 8),
                      Container(width: 96, height: 14, color: color),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}
