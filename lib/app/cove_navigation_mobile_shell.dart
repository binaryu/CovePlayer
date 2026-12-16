part of 'cove_navigation.dart';

class CoveNavigationRail extends StatelessWidget {
  const CoveNavigationRail({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.destinations,
    this.leading,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<CoveNavigationDestination> destinations;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => NavigationRail(
    selectedIndex: selectedIndex,
    onDestinationSelected: onSelected,
    labelType: NavigationRailLabelType.all,
    minWidth: 104,
    minExtendedWidth: 220,
    leading: leading,
    destinations: [
      for (final destination in destinations)
        NavigationRailDestination(
          icon: Icon(destination.icon),
          selectedIcon: Icon(destination.selectedIcon),
          label: Text(destination.label),
        ),
    ],
  );
}

class CoveNavigationBar extends StatelessWidget {
  const CoveNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.style,
    this.destinations,
    this.surfaceColor,
    this.visible = true,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final AppBottomNavigationStyle style;
  final List<CoveNavigationDestination>? destinations;
  final Color? surfaceColor;
  final bool visible;

  List<CoveNavigationDestination> _resolveDestinations(BuildContext context) =>
      destinations ??
      [
        CoveNavigationDestination(
          icon: Icons.video_library_outlined,
          selectedIcon: Icons.video_library,
          label: context.l10n.text('媒体库'),
        ),
        CoveNavigationDestination(
          icon: Icons.travel_explore_outlined,
          selectedIcon: Icons.travel_explore,
          label: context.l10n.text('聚合视界'),
        ),
        CoveNavigationDestination(
          icon: Icons.settings_outlined,
          selectedIcon: Icons.settings,
          label: context.l10n.text('设置'),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final resolvedDestinations = _resolveDestinations(context);
    final interfaceStyle = CoveDesignSystemScope.of(context);
    final child = interfaceStyle == CoveInterfaceStyle.cupertino
        ? CupertinoTabBar(
            currentIndex: selectedIndex,
            onTap: onSelected,
            backgroundColor: surfaceColor,
            items: [
              for (final destination in resolvedDestinations)
                BottomNavigationBarItem(
                  icon: Icon(destination.icon),
                  activeIcon: Icon(destination.selectedIcon),
                  label: destination.label,
                ),
            ],
          )
        : style == AppBottomNavigationStyle.floating
        ? CoveFloatingNavigationBar(
            selectedIndex: selectedIndex,
            onSelected: onSelected,
            destinations: resolvedDestinations,
            surfaceColor: surfaceColor,
          )
        : NavigationBar(
            selectedIndex: selectedIndex,
            onDestinationSelected: onSelected,
            backgroundColor: surfaceColor,
            destinations: [
              for (final destination in resolvedDestinations)
                NavigationDestination(
                  icon: Icon(destination.icon),
                  selectedIcon: Icon(destination.selectedIcon),
                  label: destination.label,
                ),
            ],
          );
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    return ExcludeSemantics(
      excluding: !visible,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedSlide(
          offset: visible ? Offset.zero : const Offset(0, 1.25),
          duration: duration,
          curve: Curves.easeOutCubic,
          child: child,
        ),
      ),
    );
  }
}

class CoveFloatingNavigationHost extends StatelessWidget {
  const CoveFloatingNavigationHost({
    super.key,
    required this.child,
    required this.selectedIndex,
    required this.onSelected,
    required this.destinations,
  }) : assert(destinations.length > 1);

  final Widget child;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<CoveNavigationDestination> destinations;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (MediaQuery.viewInsetsOf(context).bottom > 0) {
        return SizedBox.expand(child: child);
      }
      final mediaPadding = MediaQuery.paddingOf(context);
      final availableWidth = constraints.hasBoundedWidth
          ? constraints.maxWidth
          : MediaQuery.sizeOf(context).width;
      final safeAvailableWidth = math.max(
        0.0,
        availableWidth - mediaPadding.left - mediaPadding.right,
      );
      final metrics = _CoveFloatingNavigationMetrics.resolve(
        context,
        destinations,
        safeAvailableWidth,
      );
      final contentBottom = constraints.hasBoundedHeight
          ? math.min(metrics.outerExtent, constraints.maxHeight)
          : metrics.outerExtent;
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            bottom: contentBottom,
            child: CoveFloatingNavigationInsets(
              bottom: contentBottom,
              child: child,
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: CoveFloatingNavigationBar._resolved(
              selectedIndex: selectedIndex,
              onSelected: onSelected,
              surfaceColor: null,
              destinations: destinations,
              metrics: metrics,
            ),
          ),
        ],
      );
    },
  );
}

class CoveFloatingNavigationInsets extends InheritedWidget {
  const CoveFloatingNavigationInsets({
    super.key,
    required this.bottom,
    required super.child,
  });

  final double bottom;

  static double bottomPaddingFor(
    BuildContext context, {
    required AppBottomNavigationStyle style,
    required List<CoveNavigationDestination> destinations,
    double gap = 20,
  }) {
    if (style != AppBottomNavigationStyle.floating) return 0;
    final mediaPadding = MediaQuery.paddingOf(context);
    final width = MediaQuery.sizeOf(context).width;
    final safeWidth = math.max(
      0.0,
      width - mediaPadding.left - mediaPadding.right,
    );
    return _CoveFloatingNavigationMetrics.resolve(
          context,
          destinations,
          safeWidth,
        ).outerExtent +
        gap;
  }

  static double bottomOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<CoveFloatingNavigationInsets>()
          ?.bottom ??
      0;

  @override
  bool updateShouldNotify(CoveFloatingNavigationInsets oldWidget) =>
      bottom != oldWidget.bottom;
}

class CoveFloatingNavigationBar extends StatelessWidget {
  const CoveFloatingNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.destinations,
    this.surfaceColor,
  }) : _metrics = null,
       assert(destinations.length > 1);

  const CoveFloatingNavigationBar._resolved({
    required this.selectedIndex,
    required this.onSelected,
    required this.destinations,
    this.surfaceColor,
    required this._metrics,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<CoveNavigationDestination> destinations;
  final Color? surfaceColor;
  final _CoveFloatingNavigationMetrics? _metrics;

  @override
  Widget build(BuildContext context) {
    final metrics = _metrics;
    if (metrics != null) return _buildResolved(context, metrics);
    return LayoutBuilder(
      builder: (context, constraints) => _buildResolved(
        context,
        _CoveFloatingNavigationMetrics.resolve(
          context,
          destinations,
          constraints.hasBoundedWidth
              ? constraints.maxWidth
              : MediaQuery.sizeOf(context).width,
        ),
      ),
    );
  }

  Widget _buildResolved(
    BuildContext context,
    _CoveFloatingNavigationMetrics metrics,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final layout = metrics.layout;
    final navigationHeight = metrics.navigationHeight;
    final indicatorWidth = math.min(
      _floatingNavigationMaximumIndicatorWidth,
      math.max(
        _floatingNavigationMinimumIndicatorWidth,
        layout.itemWidth - _floatingNavigationIndicatorHorizontalInset * 2,
      ),
    );
    final indicatorHeight = math.min(
      _floatingNavigationIndicatorHeight,
      navigationHeight - _floatingNavigationSurfaceInset * 2,
    );
    final content = Semantics(
      container: true,
      explicitChildNodes: true,
      label: context.l10n.text('主导航'),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: _floatingNavigationSurfaceInset,
        ),
        child: Row(
          children: [
            for (var index = 0; index < destinations.length; index++)
              SizedBox(
                width: layout.itemWidth,
                child: _CoveFloatingNavigationItem(
                  destination: destinations[index],
                  selected: index == selectedIndex,
                  onTap: () => onSelected(index),
                  labelVisibility: layout.labelVisibility,
                  labelLineCount: layout.labelLineCount,
                  indicatorWidth: indicatorWidth,
                  indicatorHeight: indicatorHeight,
                ),
              ),
          ],
        ),
      ),
    );
    final androidMaterial =
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.material3 &&
        !DeviceLayout.isTv(context);
    final surface = Material(
      color: surfaceColor ?? scheme.surfaceContainer,
      elevation: androidMaterial ? 5 : 8,
      shadowColor: Colors.black.withValues(alpha: androidMaterial ? .16 : .20),
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(navigationHeight / 2),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: .36)),
      ),
      clipBehavior: Clip.antiAlias,
      child: content,
    );
    return SafeArea(
      top: false,
      minimum: EdgeInsets.fromLTRB(
        layout.horizontalInset,
        8,
        layout.horizontalInset,
        14,
      ),
      child: SizedBox(
        height: navigationHeight,
        child: Center(
          child: SizedBox(width: layout.surfaceWidth, child: surface),
        ),
      ),
    );
  }
}

class _CoveFloatingNavigationItem extends StatelessWidget {
  const _CoveFloatingNavigationItem({
    required this.destination,
    required this.selected,
    required this.onTap,
    required this.labelVisibility,
    required this.labelLineCount,
    required this.indicatorWidth,
    required this.indicatorHeight,
  });

  final CoveNavigationDestination destination;
  final bool selected;
  final VoidCallback onTap;
  final _CoveFloatingLabelVisibility labelVisibility;
  final int labelLineCount;
  final double indicatorWidth;
  final double indicatorHeight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final duration = CoveMotion.duration(
      context,
      standard: const Duration(milliseconds: 420),
      reduced: const Duration(milliseconds: 150),
    );
    final foreground = selected
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;
    final showLabel =
        labelVisibility == _CoveFloatingLabelVisibility.all || selected;
    final shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(indicatorHeight / 2),
    );
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: destination.label,
      child: InkResponse(
        onTap: onTap,
        containedInkWell: true,
        customBorder: shape,
        splashFactory: NoSplash.splashFactory,
        child: SizedBox.expand(
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedContainer(
                duration: duration,
                curve: Curves.easeInOutCubicEmphasized,
                width: selected
                    ? indicatorWidth
                    : _floatingNavigationMinimumIndicatorWidth,
                height: indicatorHeight,
                decoration: ShapeDecoration(
                  color: selected
                      ? scheme.primaryContainer
                      : Colors.transparent,
                  shape: shape,
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    selected ? destination.selectedIcon : destination.icon,
                    size: _floatingNavigationIconSize,
                    color: foreground,
                  ),
                  const SizedBox(height: _floatingNavigationLabelGap),
                  SizedBox(
                    height: _floatingNavigationLabelHeight(
                      context,
                      labelLineCount,
                    ),
                    child: AnimatedOpacity(
                      duration: duration,
                      opacity: showLabel ? 1 : 0,
                      child: Text(
                        destination.label,
                        maxLines: labelLineCount,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: foreground,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
