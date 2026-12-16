import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;

import 'cove_cupertino_design.dart';
import 'cove_design.dart';
import 'cove_design_system.dart';
import 'cove_interactive.dart';
import 'cove_localizations.dart';
import 'cove_modal.dart';
import 'cove_navigation.dart';
import 'cove_tv_focus.dart';
import 'cove_fluent.dart';
import 'device_layout.dart';
import '../ui/typography.dart';
import '../ui/cove_cupertino_switch.dart';

bool _useCompactMaterialSettings(BuildContext context) =>
    !kIsWeb &&
    defaultTargetPlatform == TargetPlatform.android &&
    CoveDesignSystemScope.of(context) == CoveInterfaceStyle.material3 &&
    !DeviceLayout.isTv(context);

class CoveSettingsIconScope extends InheritedWidget {
  const CoveSettingsIconScope({
    super.key,
    required super.child,
    this.hideLeadingIcons = true,
  });

  CoveSettingsIconScope.materialDetail({
    Key? key,
    required BuildContext context,
    required Widget child,
  }) : this(
         key: key,
         hideLeadingIcons: _useCompactMaterialSettings(context),
         child: child,
       );

  final bool hideLeadingIcons;

  static bool hideLeadingIconsOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CoveSettingsIconScope>()
          ?.hideLeadingIcons ??
      false;

  @override
  bool updateShouldNotify(CoveSettingsIconScope oldWidget) =>
      hideLeadingIcons != oldWidget.hideLeadingIcons;
}

/// A compact page frame for preference pages.  It keeps the hierarchy in the
/// page content instead of turning every section into a floating card.
class CoveSettingsPage extends StatelessWidget {
  const CoveSettingsPage({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.actions,
    this.showCupertinoLeadingIcons = false,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;
  final List<Widget>? actions;
  final bool showCupertinoLeadingIcons;

  @override
  Widget build(BuildContext context) {
    final interfaceStyle = CoveDesignSystemScope.of(context);
    if (interfaceStyle == CoveInterfaceStyle.fluent) {
      return CoveWindowsFluentTheme(
        child: fluent.ScaffoldPage.scrollable(
          header: fluent.PageHeader(
            leading: Navigator.canPop(context)
                ? Padding(
                    padding: EdgeInsetsDirectional.only(
                      start: fluent.PageHeader.horizontalPadding(context),
                      end: 8,
                    ),
                    child: fluent.Tooltip(
                      message: MaterialLocalizations.of(context)
                          .backButtonTooltip,
                      child: SizedBox.square(
                        dimension: 40,
                        child: fluent.IconButton(
                          onPressed: () => Navigator.maybePop(context),
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                      ),
                    ),
                  )
                : null,
            title: Text(title),
            commandBar: actions == null
                ? null
                : Row(mainAxisSize: MainAxisSize.min, children: actions!),
          ),
          children: [
            if (subtitle != null) ...[
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: CoveDesign.space16,
                ),
                child: Text(
                  subtitle!,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              const SizedBox(height: CoveDesign.sectionGap),
            ],
            ...children,
          ],
        ),
      );
    }
    final bottomInset = CoveFloatingNavigationInsets.bottomOf(context);
    if (interfaceStyle == CoveInterfaceStyle.cupertino) {
      final canPop = Navigator.canPop(context);
      final background = CoveCupertinoColors.background(context);
      final page = Material(
        color: background,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const CoveCupertinoBackdrop(),
            SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: CoveCupertinoTokens.pageHorizontalInset,
                    ),
                    child: SizedBox(
                      height: CoveCupertinoTypography.navigationBarHeight(context) +
                          CoveCupertinoTokens.pageTopInset,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 56),
                            child: Text(
                              context.l10n.text(title),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: CoveCupertinoTypography.navigationTitle(
                                context,
                              ),
                            ),
                          ),
                          if (canPop)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: CoveCupertinoFloatingSurface(
                                shape: BoxShape.circle,
                                child: SizedBox.square(
                                  dimension: CoveCupertinoTokens.controlSize,
                                  child: IconButton(
                                    tooltip: context.l10n.text('返回'),
                                    onPressed: () => Navigator.maybePop(context),
                                    icon: const Icon(
                                      CupertinoIcons.back,
                                      size: 20,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (actions != null && actions!.isNotEmpty)
                            Align(
                              alignment: Alignment.centerRight,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: actions!,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Scrollbar(
                      child: ListView(
                        physics: const BouncingScrollPhysics(),
                        padding: EdgeInsets.only(
                          top: CoveDesign.space12,
                          bottom: CoveDesign.space32 + bottomInset,
                        ),
                        children: [
                          if (subtitle != null) ...[
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: CoveCupertinoTokens.pageHorizontalInset,
                              ),
                              child: Text(
                                subtitle!,
                                style: CoveCupertinoTypography.status(context),
                              ),
                            ),
                            const SizedBox(height: CoveDesign.sectionGap),
                          ],
                          ...children,
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: (background.computeLuminance() > .35
                ? SystemUiOverlayStyle.dark
                : SystemUiOverlayStyle.light)
            .copyWith(statusBarColor: Colors.transparent),
        child: CoveSettingsIconScope(
          hideLeadingIcons: !showCupertinoLeadingIcons,
          child: page,
        ),
      );
    }
    return CoveSettingsIconScope.materialDetail(
      context: context,
      child: Scaffold(
        appBar: AppBar(title: Text(title), actions: actions),
        body: Scrollbar(
          child: ListView(
            // Rows already own their 16dp inset. Keep the scroll view edge-to-edge
            // so the first setting does not sit 36dp away from the screen edge.
            padding: EdgeInsets.only(
              top: CoveDesign.space12,
              bottom: CoveDesign.space32 + bottomInset,
            ),
            children: [
              if (subtitle != null) ...[
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: CoveDesign.space16),
                  child: Text(
                    subtitle!,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(height: CoveDesign.sectionGap),
              ],
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

/// A grouped set of related preference rows, with an optional label.
class CoveSettingsSection extends StatelessWidget {
  const CoveSettingsSection({
    super.key,
    this.title,
    required this.children,
    this.description,
  });

  final String? title;
  final String? description;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final interfaceStyle = CoveDesignSystemScope.of(context);
    final isWindows = interfaceStyle == CoveInterfaceStyle.fluent;
    final isCupertino = interfaceStyle == CoveInterfaceStyle.cupertino;
    final useAndroidStyle = isCupertino && CoveCupertinoLayout.usesAndroidStyle(context);
    final hideLeadingIcons = CoveSettingsIconScope.hideLeadingIconsOf(context);
    final scheme = Theme.of(context).colorScheme;
    final fluentTheme = isWindows ? fluent.FluentTheme.of(context) : null;
    final hasTitle = title != null && title!.isNotEmpty;
    final hasDescription = description != null && description!.isNotEmpty;
    final compactMaterial = _useCompactMaterialSettings(context);
    final rows = Column(
      children: [
        for (var index = 0; index < children.length; index++) ...[
          if (isWindows)
            fluent.Card(
              padding: EdgeInsets.zero,
              margin: EdgeInsets.only(
                bottom: index < children.length - 1 ? CoveDesign.space8 : 0,
              ),
              borderRadius: CoveWindowsFluentTokens.sectionBorderRadius,
              child: children[index],
            )
          else ...[
            children[index],
            if (index < children.length - 1)
              Divider(
                height: isCupertino ? .5 : 1,
                thickness: isCupertino ? .5 : 1,
                indent: hideLeadingIcons
                    ? (useAndroidStyle ? 14 : CoveDesign.space16)
                    : useAndroidStyle
                    ? 56
                    : isCupertino
                    ? 16
                    : 56,
                endIndent: CoveDesign.space16,
                color: isCupertino
                    ? scheme.onSurface.withValues(alpha: .14)
                    : scheme.outlineVariant.withValues(alpha: .62),
              ),
          ],
        ],
      ],
    );
    return Padding(
      padding: EdgeInsets.only(
        left: isWindows
            ? CoveDesign.space16
            : CoveCupertinoTokens.pageHorizontalInset,
        right: isWindows
            ? CoveDesign.space16
            : CoveCupertinoTokens.pageHorizontalInset,
        bottom: isWindows ? CoveDesign.space16 : CoveDesign.sectionGap,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasTitle)
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isCupertino ? 14 : CoveDesign.space16,
              ),
              child: Text(
                title!,
                style: useAndroidStyle
                    ? CoveTextStyle.caption1.of(context).copyWith(
                        color: scheme.onSurfaceVariant.withValues(alpha: .82),
                      )
                    : isCupertino
                    ? CoveTextStyle.caption1.of(context).copyWith(
                        color: scheme.onSurfaceVariant,
                      )
                    : isWindows
                    ? fluentTheme!.typography.bodyStrong?.copyWith(
                        color: fluentTheme.resources.textFillColorSecondary,
                      )
                    : Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: compactMaterial
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
              ),
            ),
          if (hasDescription && !useAndroidStyle) ...[
            const SizedBox(height: CoveDesign.space4),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isCupertino ? 0 : CoveDesign.space16,
              ),
              child: Text(
                description!,
                style: useAndroidStyle
                    ? CoveCupertinoTypography.settingsDescription(context)
                    : isWindows
                    ? fluentTheme!.typography.caption?.copyWith(
                        color: fluentTheme.resources.textFillColorSecondary,
                      )
                    : Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
          if (hasTitle || (hasDescription && !useAndroidStyle))
            const SizedBox(height: CoveDesign.space8),
          if (isWindows)
            rows
          else if (isCupertino)
            CoveCupertinoGroupedSurface(child: rows)
          else
            Material(
              color: compactMaterial
                  ? scheme.surfaceContainerLow.withValues(alpha: .5)
                  : scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(
                isWindows ? 4 : CoveDesign.contentSurfaceRadius,
              ),
              clipBehavior: Clip.antiAlias,
              child: rows,
            ),
          if (useAndroidStyle && hasDescription)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 7, 14, 0),
              child: Text(description!, style: CoveCupertinoTypography.settingsDescription(context)),
            ),
        ],
      ),
    );
  }
}

/// One navigation or selection row inside [CoveSettingsSection].
class CoveSettingsTile extends StatelessWidget {
  const CoveSettingsTile({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.subtitle,
    this.value,
    this.badge,
    this.onTap,
    this.enabled = true,
    this.requiresRestart = false,
    this.trailing,
    this.trailingInset,
    this.autofocus = false,
    this.toggled,
  });

  final IconData icon;
  final String title;
  final String? description;
  final String? subtitle;
  final String? value;
  final String? badge;
  final VoidCallback? onTap;
  final bool enabled;
  final bool requiresRestart;
  final Widget? trailing;
  final double? trailingInset;
  final bool autofocus;
  final bool? toggled;

  @override
  Widget build(BuildContext context) {
    final interfaceStyle = CoveDesignSystemScope.of(context);
    final isWindows = interfaceStyle == CoveInterfaceStyle.fluent;
    final isCupertino = interfaceStyle == CoveInterfaceStyle.cupertino;
    final useAndroidStyle = isCupertino && CoveCupertinoLayout.usesAndroidStyle(context);
    final hideLeadingIcons = CoveSettingsIconScope.hideLeadingIconsOf(context);
    final showAndroidIcon = useAndroidStyle && !hideLeadingIcons;
    final showMaterialOrFluentIcon = !isCupertino && !hideLeadingIcons;
    final scheme = Theme.of(context).colorScheme;
    final fluentTheme = isWindows ? fluent.FluentTheme.of(context) : null;
    final active = enabled && onTap != null;
    final compactMaterial = _useCompactMaterialSettings(context);
    final foreground = useAndroidStyle
        ? enabled
              ? scheme.onSurface
              : scheme.onSurfaceVariant
        : isCupertino
        ? enabled
              ? CupertinoColors.label.resolveFrom(context)
              : CupertinoColors.secondaryLabel.resolveFrom(context)
        : isWindows
        ? enabled
              ? fluentTheme!.resources.textFillColorPrimary
              : fluentTheme!.resources.textFillColorSecondary
        : enabled
        ? scheme.onSurface
        : scheme.onSurfaceVariant;
    final secondary = useAndroidStyle
        ? enabled
              ? scheme.onSurfaceVariant
              : scheme.onSurfaceVariant.withValues(alpha: .6)
        : isCupertino
        ? enabled
              ? CupertinoColors.secondaryLabel.resolveFrom(context)
              : CupertinoColors.tertiaryLabel.resolveFrom(context)
        : isWindows
        ? fluentTheme!.resources.textFillColorSecondary
        : enabled
        ? scheme.onSurfaceVariant
        : scheme.onSurfaceVariant.withValues(alpha: .6);
    final details = <String>[
      if ((description ?? subtitle)?.isNotEmpty ?? false)
        (description ?? subtitle)!,
      if (requiresRestart) context.l10n.text('重启后生效'),
    ];
    final row = ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: isWindows
            ? 66
            : isCupertino
            ? 48
            : compactMaterial
            ? 56
            : 64,
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          useAndroidStyle ? 14 : CoveDesign.space16,
          isWindows
              ? 8
              : isCupertino
              ? 9
              : compactMaterial
              ? CoveDesign.space8
              : CoveDesign.space12,
          useAndroidStyle ? (trailingInset ?? 14) : CoveDesign.space16,
          isWindows
              ? 8
              : isCupertino
              ? 9
              : compactMaterial
              ? CoveDesign.space8
              : CoveDesign.space12,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (showAndroidIcon)
                Opacity(
                  opacity: enabled ? 1 : .45,
                  child: CoveCupertinoSettingsIcon(icon: icon),
                )
              else if (showMaterialOrFluentIcon)
                Icon(
                  icon,
                  size: isWindows ? 20 : 24,
                  color: isWindows
                      ? fluentTheme!.resources.textFillColorSecondary
                      : secondary,
                ),
              if (showAndroidIcon)
                const SizedBox(width: 12)
              else if (showMaterialOrFluentIcon)
                const SizedBox(width: CoveDesign.space16 - 2),
              Expanded(
                child: Builder(
                  builder: (context) {
                    final joinedDetails = details.join(' · ');
                    final collapseHint =
                        useAndroidStyle && joinedDetails.length > 10;
                    void showHintDialog() {
                      showCupertinoDialog<void>(
                        context: context,
                        barrierDismissible: true,
                        builder: (dialogContext) => Center(
                          child: CoveCupertinoAlert(
                            title: Text(title),
                            content: Text(joinedDetails),
                            actions: [
                              CoveCupertinoAlertAction(
                                primary: true,
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(),
                                child: Text(context.l10n.text('知道了')),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    final titleWidget = Text(
                      title,
                      maxLines: useAndroidStyle ? null : 2,
                      overflow: useAndroidStyle ? null : TextOverflow.ellipsis,
                      style: useAndroidStyle
                          ? CoveCupertinoTypography.settingsTitle(context)
                                .copyWith(color: foreground)
                          : isCupertino
                          ? CoveTextStyle.subheadline
                                .of(context, emphasized: true)
                                .copyWith(color: foreground)
                          : isWindows
                          ? fluentTheme!.typography.body?.copyWith(
                              color: foreground,
                              fontWeight: FontWeight.w500,
                            )
                          : Theme.of(context).textTheme.bodyLarge?.copyWith(
                              color: foreground,
                              fontWeight: FontWeight.w600,
                            ),
                    );
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (collapseHint)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(child: titleWidget),
                              const SizedBox(width: 5),
                              Semantics(
                                button: true,
                                label: '$title说明',
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: showHintDialog,
                                  child: Padding(
                                    padding: const EdgeInsets.all(2),
                                    child: Icon(
                                      CupertinoIcons.info_circle,
                                      size: 16,
                                      color: secondary.withValues(alpha: .72),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        else
                          titleWidget,
                        if (details.isNotEmpty && !collapseHint) ...[
                          const SizedBox(height: 2),
                          Text(
                            joinedDetails,
                            maxLines: useAndroidStyle ? null : 2,
                            overflow: useAndroidStyle
                                ? null
                                : TextOverflow.ellipsis,
                            style: useAndroidStyle
                                ? CoveCupertinoTypography.settingsDescription(
                                    context,
                                  ).copyWith(color: secondary)
                                : isCupertino
                                ? CoveTextStyle.caption1.of(context).copyWith(
                                    color: secondary,
                                  )
                                : isWindows
                                ? fluentTheme!.typography.caption?.copyWith(
                                    color: secondary,
                                  )
                                : Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: secondary),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(width: CoveDesign.space8),
              if (trailing != null)
                isCupertino
                    ? ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: constraints.maxWidth / 2,
                        ),
                        child: trailing!,
                      )
                    : trailing!
              else
                _CoveSettingsValue(
                  value: value,
                  badge: badge,
                  color: secondary,
                  showChevron: onTap != null,
                ),
            ],
          ),
        ),
      ),
    );
    if (!active) return row;
    if (isWindows) {
      return fluent.HoverButton(
        onPressed: onTap,
        semanticLabel: value == null
            ? title
            : '$title，${context.l10n.text('当前')}$value',
        builder: (context, states) => DecoratedBox(
          decoration: BoxDecoration(
            color: states.contains(WidgetState.hovered)
                ? scheme.primary.withValues(alpha: .08)
                : states.contains(WidgetState.pressed)
                ? scheme.primary.withValues(alpha: .14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
          ),
          child: row,
        ),
      );
    }
    if (isCupertino) {
      return Semantics(
        button: toggled == null,
        label: value == null ? title : '$title，${context.l10n.text('当前')}$value',
        toggled: toggled,
        enabled: enabled,
        onTap: toggled == null ? null : onTap,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            autofocus: autofocus,
            excludeFromSemantics: toggled != null,
            child: toggled == null ? row : ExcludeSemantics(child: row),
          ),
        ),
      );
    }
    return Semantics(
      button: true,
      enabled: enabled,
      label: value == null ? title : '$title，${context.l10n.text('当前')}$value',
      child: CoveInteractiveSurface(
        onTap: onTap,
        autofocus: autofocus,
        borderRadius: BorderRadius.zero,
        child: row,
      ),
    );
  }
}

/// A short setting choice.
///
/// Material uses a compact anchored choice menu.
class CoveSettingsChoiceTile<T> extends StatelessWidget {
  const CoveSettingsChoiceTile({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.choices,
    required this.onSelected,
    this.description,
    this.subtitle,
  }) : assert(choices.length >= 2);

  final IconData icon;
  final String title;
  final String? description;
  final String? subtitle;
  final T value;
  final List<CoveSettingsChoice<T>> choices;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final currentLabel = choices
        .firstWhere((choice) => choice.value == value)
        .label;
    final interfaceStyle = CoveDesignSystemScope.of(context);
    if (interfaceStyle == CoveInterfaceStyle.fluent) {
      return CoveSettingsTile(
        icon: icon,
        title: title,
        description: description,
        subtitle: subtitle,
        trailing: SizedBox(
          width: 196,
          child: fluent.ComboBox<T>(
            value: value,
            isExpanded: true,
            onChanged: (next) {
              if (next != null) onSelected(next);
            },
            items: [
              for (final choice in choices)
                fluent.ComboBoxItem<T>(
                  value: choice.value,
                  child: Text(
                    choice.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
        ),
      );
    }
    if (interfaceStyle == CoveInterfaceStyle.cupertino) {
      final android = CoveCupertinoLayout.usesAndroidStyle(context);
      if (android && choices.length <= 3 &&
          choices.every((choice) => choice.label.runes.length <= 4) &&
          MediaQuery.textScalerOf(context).scale(15) <= 18 &&
          MediaQuery.sizeOf(context).width >= 340) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: CoveCupertinoTypography.settingsTitle(context)),
              const SizedBox(height: 8),
              CoveSegmentedControl<int>(
                expanded: true,
                value: choices.indexWhere((choice) => choice.value == value),
                items: [
                  for (var index = 0; index < choices.length; index++)
                    CoveSegmentedItem(value: index, label: choices[index].label),
                ],
                onChanged: (index) => onSelected(choices[index].value),
              ),
              if ((description ?? subtitle)?.isNotEmpty == true) ...[
                const SizedBox(height: 6),
                Text((description ?? subtitle)!, style: CoveCupertinoTypography.settingsDescription(context)),
              ],
            ],
          ),
        );
      }
      if (choices.length > (android ? 8 : 4)) {
        return CoveSettingsTile(
          icon: icon,
          title: title,
          description: description,
          subtitle: subtitle,
          value: currentLabel,
          onTap: () async {
            final selected = await showCoveChoiceDialog<T>(
              context,
              title: title,
              value: value,
              presentation: CoveChoicePresentation.adaptiveSheet,
              choices: [
                for (final choice in choices)
                  CoveChoiceOption(value: choice.value, label: choice.label),
              ],
            );
            if (selected != null) onSelected(selected);
          },
        );
      }
      if (CoveCupertinoLayout.usesAndroidStyle(context)) {
        BuildContext? valueAnchor;

        Future<void> showChoices(BuildContext anchorContext) async {
          final selected = await showCoveCupertinoAnchoredMenu<T>(
            context,
            anchorContext: anchorContext,
            barrierLabel: context.l10n.text('关闭选项'),
            items: [
              for (final choice in choices)
                CoveCupertinoAnchoredMenuItem<T>(
                  value: choice.value,
                  label: choice.label,
                  selected: choice.value == value,
                ),
            ],
          );
          if (selected != null && context.mounted) onSelected(selected);
        }

        return CoveSettingsTile(
          icon: icon,
          title: title,
          description: description,
          subtitle: subtitle,
          value: currentLabel,
          onTap: () {
            final anchor = valueAnchor;
            if (anchor != null) showChoices(anchor);
          },
          trailing: CoveCupertinoMenuAnchor(
            onPointerOpen: showChoices,
            builder: (anchorContext) {
              valueAnchor = anchorContext;
              return CupertinoButton(
                minimumSize: const Size(0, 40),
                padding: EdgeInsets.zero,
                onPressed: () => showChoices(anchorContext),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        currentLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: CoveCupertinoTypography.settingsValue(context),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      CupertinoIcons.chevron_up_chevron_down,
                      size: 15,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              );
            },
          ),
        );
      }
      return Builder(
        builder: (anchorContext) => CoveSettingsTile(
          icon: icon,
          title: title,
          description: description,
          subtitle: subtitle,
          value: currentLabel,
          onTap: () async {
            final selected = await showCoveCupertinoAnchoredMenu<T>(
              context,
              anchorContext: anchorContext,
              barrierLabel: context.l10n.text('关闭选项'),
              items: [
                for (final choice in choices)
                  CoveCupertinoAnchoredMenuItem<T>(
                    value: choice.value,
                    label: choice.label,
                    selected: choice.value == value,
                  ),
              ],
            );
            if (selected != null && context.mounted) onSelected(selected);
          },
        ),
      );
    }
    const menuWidth = 168.0;
    return MenuAnchor(
      style: coveAnchoredMenuStyle(context, minimumWidth: menuWidth),
      alignmentOffset: const Offset(-CoveDesign.space8, -CoveDesign.space4),
      consumeOutsideTap: true,
      menuChildren: [
        for (final choice in choices)
          coveTvControl(
            context,
            onActivate: () => onSelected(choice.value),
            autofocus: choice.value == value,
            borderRadius: BorderRadius.circular(12),
            child: MenuItemButton(
              onPressed: () => onSelected(choice.value),
              semanticsLabel: choice.label,
              style: ButtonStyle(
                minimumSize: WidgetStatePropertyAll(Size(menuWidth, 48)),
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: CoveDesign.space12),
                ),
                alignment: Alignment.centerLeft,
                foregroundColor: WidgetStatePropertyAll(
                  choice.value == value
                      ? scheme.onPrimaryContainer
                      : scheme.onSurface,
                ),
                backgroundColor: WidgetStatePropertyAll(
                  choice.value == value
                      ? scheme.primaryContainer
                      : Colors.transparent,
                ),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                  ),
                ),
              ),
              trailingIcon: choice.value == value
                  ? const Icon(Icons.check_rounded, size: 20)
                  : null,
              child: Text(
                choice.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
      ],
      builder: (context, controller, child) => CoveSettingsTile(
        icon: icon,
        title: title,
        description: description,
        subtitle: subtitle,
        value: currentLabel,
        onTap: () {
          if (controller.isOpen) {
            controller.close();
          } else {
            controller.open();
          }
        },
        trailing: _CoveSettingsMenuValue(
          value: currentLabel,
          active: controller.isOpen,
        ),
      ),
    );
  }
}

/// A bounded numeric preference with immediate visual feedback.
class CoveSettingsSliderTile extends StatelessWidget {
  const CoveSettingsSliderTile({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.valueLabel,
    required this.onChanged,
    this.divisions,
    this.description,
  }) : assert(min < max);

  final IconData icon;
  final String title;
  final String? description;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final String valueLabel;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final isCupertino =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    final isWindows =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.fluent;
    final clampedValue = value.clamp(min, max).toDouble();
    if (isCupertino) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 11, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: CoveCupertinoLayout.usesAndroidStyle(context)
                        ? CoveCupertinoTypography.settingsTitle(context)
                        : CoveTextStyle.subheadline
                              .of(context, emphasized: true)
                              .copyWith(
                                color: CupertinoColors.label.resolveFrom(context),
                              ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  valueLabel,
                  style: CoveCupertinoLayout.usesAndroidStyle(context)
                      ? CoveCupertinoTypography.settingsValue(context)
                      : CoveCupertinoTypography.status(context),
                ),
              ],
            ),
            if (description != null && description!.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                description!,
                style: CoveCupertinoLayout.usesAndroidStyle(context)
                    ? CoveCupertinoTypography.settingsDescription(context)
                    : CoveTextStyle.caption1.of(context).copyWith(
                        color: CoveCupertinoColors.secondaryText(context),
                      ),
              ),
            ],
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: CupertinoSlider(
                value: clampedValue,
                min: min,
                max: max,
                divisions: divisions,
                activeColor: CoveCupertinoColors.controlAccent(context),
                onChanged: onChanged,
              ),
            ),
          ],
        ),
      );
    }
    final valueStyle = isWindows
        ? fluent.FluentTheme.of(context).typography.caption
        : Theme.of(context).textTheme.bodySmall;
    return CoveSettingsTile(
      icon: icon,
      title: title,
      description: description,
      trailing: SizedBox(
        width: isWindows ? 220 : 176,
        child: Row(
          children: [
            Expanded(
              child: Slider(
                value: clampedValue,
                min: min,
                max: max,
                divisions: divisions,
                label: valueLabel,
                onChanged: onChanged,
              ),
            ),
            SizedBox(
              width: 48,
              child: Text(
                valueLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: valueStyle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

MenuStyle coveAnchoredMenuStyle(
  BuildContext context, {
  double minimumWidth = 168,
  double? maximumWidth,
  double? maximumHeight,
}) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  return MenuStyle(
    alignment: AlignmentDirectional.bottomEnd,
    backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
    surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
    shadowColor: WidgetStatePropertyAll(scheme.shadow),
    elevation: const WidgetStatePropertyAll(5),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(vertical: CoveDesign.space4),
    ),
    minimumSize: WidgetStatePropertyAll(Size(minimumWidth, 0)),
    maximumSize: maximumWidth == null && maximumHeight == null
        ? null
        : WidgetStatePropertyAll(
            Size(
              maximumWidth ?? double.infinity,
              maximumHeight ?? double.infinity,
            ),
          ),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)),
      ),
    ),
  );
}

class CoveSettingsChoice<T> {
  const CoveSettingsChoice({required this.value, required this.label});

  final T value;
  final String label;
}

class _CoveSettingsMenuValue extends StatelessWidget {
  const _CoveSettingsMenuValue({required this.value, required this.active});

  final String value;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = active ? scheme.primary : scheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 112),
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: color,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: CoveDesign.space4),
        Icon(
          active
              ? Icons.keyboard_arrow_up_rounded
              : Icons.keyboard_arrow_down_rounded,
          color: color,
        ),
      ],
    );
  }
}

/// A settings row with a single boolean control.  The surrounding row and
/// switch agree on one semantic control rather than exposing duplicate taps.
class CoveSettingsSwitchTile extends StatelessWidget {
  const CoveSettingsSwitchTile({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
    this.description,
    this.subtitle,
    this.enabled = true,
    this.requiresRestart = false,
  });

  final IconData icon;
  final String title;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? description;
  final String? subtitle;
  final bool enabled;
  final bool requiresRestart;

  @override
  Widget build(BuildContext context) {
    final effectiveOnChanged = enabled ? onChanged : null;
    final interfaceStyle = CoveDesignSystemScope.of(context);
    final isWindows = interfaceStyle == CoveInterfaceStyle.fluent;
    final isCupertino = interfaceStyle == CoveInterfaceStyle.cupertino;
    final useAndroidStyle =
        isCupertino && CoveCupertinoLayout.usesAndroidStyle(context);
    return CoveSettingsTile(
      icon: icon,
      title: title,
      description: description ?? subtitle,
      enabled: effectiveOnChanged != null,
      requiresRestart: requiresRestart,
      onTap: isWindows ||
              (isCupertino && !useAndroidStyle) ||
              effectiveOnChanged == null
          ? null
          : () => effectiveOnChanged(!value),
      toggled: useAndroidStyle ? value : null,
      trailingInset: useAndroidStyle ? 8 : null,
      trailing: isWindows
          ? fluent.ToggleSwitch(
              checked: value,
              onChanged: effectiveOnChanged,
              semanticLabel: title,
            )
          : isCupertino
          ? useAndroidStyle
                ? CoveCupertinoSwitch(
                    value: value,
                    onChanged: effectiveOnChanged,
                    label: title,
                  )
                : CupertinoSwitch(
                    value: value,
                    activeTrackColor: CoveCupertinoColors.controlAccent(context),
                    onChanged: effectiveOnChanged,
                  )
          : ExcludeFocus(
              excluding: DeviceLayout.isTv(context),
              child: ExcludeSemantics(
                child: Switch(value: value, onChanged: effectiveOnChanged),
              ),
            ),
    );
  }
}

class _CoveSettingsValue extends StatelessWidget {
  const _CoveSettingsValue({
    required this.value,
    required this.badge,
    required this.color,
    required this.showChevron,
  });

  final String? value;
  final String? badge;
  final Color color;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final isCupertino =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (badge != null) ...[
          DecoratedBox(
            decoration: ShapeDecoration(
              color: Theme.of(context).colorScheme.secondaryContainer,
              shape: const StadiumBorder(),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              child: Text(
                badge!,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSecondaryContainer,
                ),
              ),
            ),
          ),
          if (showChevron) const SizedBox(width: CoveDesign.space8),
        ],
        if (value != null)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 108),
            child: Text(
              value!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: isCupertino && CoveCupertinoLayout.usesAndroidStyle(context)
                  ? CoveCupertinoTypography.settingsValue(context)
                        .copyWith(color: color)
                  : isCupertino
                  ? CoveCupertinoTypography.metadata(context)
                  : Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: color),
            ),
          ),
        if (showChevron && value != null)
          const SizedBox(width: CoveDesign.space4),
        if (showChevron)
          Icon(
            isCupertino
                ? CupertinoIcons.chevron_forward
                : Icons.chevron_right_rounded,
            size: isCupertino ? 15 : null,
            color: isCupertino
                ? CupertinoColors.tertiaryLabel.resolveFrom(context)
                : color,
          ),
      ],
    );
  }
}
