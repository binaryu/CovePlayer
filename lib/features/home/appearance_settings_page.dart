import 'package:flutter/material.dart';

import '../../app/cove_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/platform_interactions.dart';
import '../../app/cove_settings.dart';
import '../../app/device_layout.dart';
import '../../core/storage/app_preferences.dart';
import 'cupertino_general_settings_page.dart'
    show cupertinoSettingsSectionDensity;

/// Reusable appearance sections for a route or a wide settings detail pane.
class AppearanceSettingsContent extends StatelessWidget {
  const AppearanceSettingsContent({super.key, required this.preferences});

  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: preferences,
    builder: (context, _) {
      final l10n = context.l10n;
      final isWindows = isWindowsDesktop;
      final isCupertino =
          CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
      final useCupertinoDensity =
          isCupertino && !isWindows && !DeviceLayout.isTv(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          CoveSettingsSection(
            title: l10n.text(isWindows ? '主题' : '颜色'),
            children: [
              _ThemeModeTile(preferences: preferences),
              if (!isWindows && !isCupertino)
                CoveSettingsSwitchTile(
                  icon: Icons.wallpaper_outlined,
                  title: l10n.text('系统动态色（Monet）'),
                  value: preferences.materialDynamicColorEnabled,
                  onChanged: preferences.setMaterialDynamicColorEnabled,
                ),
              if (!isWindows && !isCupertino)
                CoveSettingsSwitchTile(
                  icon: Icons.contrast_outlined,
                  title: l10n.text('AMOLED 深色模式'),
                  value: preferences.amoledDarkMode,
                  onChanged: preferences.setAmoledDarkMode,
                ),
            ],
          ),
          CoveSettingsSection(
            title: l10n.text('界面'),
            children: [
              CoveSettingsChoiceTile<AppLocalePreference>(
                icon: Icons.language_outlined,
                title: l10n.text('界面语言'),
                value: preferences.appLocalePreference,
                choices: [
                  for (final value in AppLocalePreference.values)
                    CoveSettingsChoice(
                      value: value,
                      label: l10n.localeLabel(value),
                    ),
                ],
                onSelected: preferences.setAppLocalePreference,
              ),
            ],
          ),
          if (!isWindows && !isCupertino)
            CoveSettingsSection(
              title: l10n.text('配色'),
              children: [
                _AccentColorTile(preferences: preferences),
                _PaletteStyleTile(preferences: preferences),
                _ColorSpecTile(preferences: preferences),
              ],
            ),
        ]
            .map(
              (section) => useCupertinoDensity
                  ? cupertinoSettingsSectionDensity(section)
                  : section,
            )
            .toList(),
      );
    },
  );
}

class _PaletteStyleTile extends StatelessWidget {
  const _PaletteStyleTile({required this.preferences});

  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => CoveSettingsChoiceTile<AppPaletteStyle>(
    icon: Icons.palette_outlined,
    title: context.l10n.text('色彩风格'),
    value: preferences.paletteStyle,
    choices: [
      for (final value in AppPaletteStyle.values)
        CoveSettingsChoice(
          value: value,
          label: context.l10n.text(_paletteStyleLabel(value)),
        ),
    ],
    onSelected: preferences.setPaletteStyle,
  );
}

class _ColorSpecTile extends StatelessWidget {
  const _ColorSpecTile({required this.preferences});

  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => CoveSettingsChoiceTile<AppColorSpec>(
    icon: Icons.construction_outlined,
    title: context.l10n.text('色彩标准'),
    value: preferences.colorSpec,
    choices: [
      CoveSettingsChoice(
        value: AppColorSpec.spec2021,
        label: context.l10n.text('Material 2021'),
      ),
      CoveSettingsChoice(
        value: AppColorSpec.spec2025,
        label: context.l10n.text('Material 2025（兼容）'),
      ),
    ],
    onSelected: preferences.setColorSpec,
  );
}

class AppearanceSettingsPage extends StatelessWidget {
  const AppearanceSettingsPage({super.key, required this.preferences});

  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => CoveSettingsPage(
    title: context.l10n.text('主题'),
    children: [AppearanceSettingsContent(preferences: preferences)],
  );
}

class _ThemeModeTile extends StatelessWidget {
  const _ThemeModeTile({required this.preferences});

  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) {
    final interfaceStyle = CoveDesignSystemScope.of(context);
    if (interfaceStyle == CoveInterfaceStyle.fluent ||
        interfaceStyle == CoveInterfaceStyle.cupertino) {
      return CoveSettingsChoiceTile<ThemeMode>(
        icon: Icons.brightness_6_outlined,
        title: context.l10n.text('主题模式'),
        value: preferences.themeMode,
        choices: [
          CoveSettingsChoice(
            value: ThemeMode.system,
            label: context.l10n.text('跟随系统'),
          ),
          CoveSettingsChoice(
            value: ThemeMode.light,
            label: context.l10n.text('浅色'),
          ),
          CoveSettingsChoice(
            value: ThemeMode.dark,
            label: context.l10n.text('深色'),
          ),
        ],
        onSelected: preferences.setThemeMode,
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (!CoveSettingsIconScope.hideLeadingIconsOf(context)) ...[
                Icon(Icons.brightness_6_outlined, color: scheme.onSurface),
                const SizedBox(width: 14),
              ],
              Text(
                l10n.text('主题模式'),
                style: Theme.of(context).textTheme.bodyLarge
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SegmentedButton<ThemeMode>(
            expandedInsets: EdgeInsets.zero,
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: ThemeMode.system,
                tooltip: l10n.text('跟随系统'),
                icon: const Icon(Icons.brightness_auto_outlined),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                tooltip: l10n.text('浅色'),
                icon: const Icon(Icons.light_mode_outlined),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                tooltip: l10n.text('深色'),
                icon: const Icon(Icons.dark_mode_outlined),
              ),
            ],
            selected: {preferences.themeMode},
            onSelectionChanged: (selection) =>
                preferences.setThemeMode(selection.first),
          ),
        ],
      ),
    );
  }
}

String _paletteStyleLabel(AppPaletteStyle value) => switch (value) {
  AppPaletteStyle.tonalSpot => '色调聚焦',
  AppPaletteStyle.fidelity => '保真',
  AppPaletteStyle.monochrome => '单色',
  AppPaletteStyle.neutral => '中性',
  AppPaletteStyle.vibrant => '鲜艳',
  AppPaletteStyle.expressive => '表现力',
  AppPaletteStyle.content => '内容',
  AppPaletteStyle.rainbow => '彩虹',
  AppPaletteStyle.fruitSalad => '水果沙拉',
};

DynamicSchemeVariant _dynamicSchemeVariant(AppPaletteStyle value) =>
    switch (value) {
      AppPaletteStyle.tonalSpot => DynamicSchemeVariant.tonalSpot,
      AppPaletteStyle.fidelity => DynamicSchemeVariant.fidelity,
      AppPaletteStyle.monochrome => DynamicSchemeVariant.monochrome,
      AppPaletteStyle.neutral => DynamicSchemeVariant.neutral,
      AppPaletteStyle.vibrant => DynamicSchemeVariant.vibrant,
      AppPaletteStyle.expressive => DynamicSchemeVariant.expressive,
      AppPaletteStyle.content => DynamicSchemeVariant.content,
      AppPaletteStyle.rainbow => DynamicSchemeVariant.rainbow,
      AppPaletteStyle.fruitSalad => DynamicSchemeVariant.fruitSalad,
    };

class _AccentColorTile extends StatelessWidget {
  const _AccentColorTile({required this.preferences});

  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = preferences.accentColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        CoveDesign.space16,
        CoveDesign.space10,
        CoveDesign.space12,
        CoveDesign.space10,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!CoveSettingsIconScope.hideLeadingIconsOf(context)) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Icon(Icons.palette_outlined, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(width: CoveDesign.space16 - 2),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.text('应用强调色'),
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: CoveDesign.space12),
                SizedBox(
                  height: 96,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount:
                        1 +
                        colors.length +
                        (colors.length < AppPreferences.maxAccentColors
                            ? 1
                            : 0) +
                        1,
                    separatorBuilder: (_, _) =>
                        const SizedBox(width: CoveDesign.space8),
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return _AccentSwatchButton(
                          icon: Icons.auto_awesome_outlined,
                          selected: preferences.accentColor == null,
                          tooltip: context.l10n.text('跟随系统颜色'),
                          paletteStyle: preferences.paletteStyle,
                          colorSpec: preferences.colorSpec,
                          onTap: () => preferences.setAccentColor(null),
                        );
                      }
                      final colorIndex = index - 1;
                      if (colorIndex < colors.length) {
                        final color = colors[colorIndex];
                        return _AccentSwatchButton(
                          color: color,
                          selected: preferences.accentColor == color,
                          tooltip: context.l10n.format('使用 #{hex}，长按可移除', {
                            'hex': _hex(color),
                          }),
                          paletteStyle: preferences.paletteStyle,
                          colorSpec: preferences.colorSpec,
                          onTap: () => preferences.setAccentColor(color),
                          onLongPress: supportsDesktopPointerInteractions
                              ? null
                              : () => _removeColor(context, color),
                          onSecondaryTap: supportsDesktopPointerInteractions
                              ? () => _removeColor(context, color)
                              : null,
                        );
                      }
                      final canAdd =
                          colors.length < AppPreferences.maxAccentColors;
                      if (canAdd && colorIndex == colors.length) {
                        return _AccentToolButton(
                          icon: Icons.add_rounded,
                          tooltip: context.l10n.text('添加颜色'),
                          onPressed: () => _addColor(context, colors),
                        );
                      }
                      return _AccentToolButton(
                        icon: Icons.restart_alt_rounded,
                        tooltip: context.l10n.text('恢复默认色板'),
                        onPressed: preferences.resetAccentColors,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _addColor(BuildContext context, List<Color> colors) async {
    final initial =
        preferences.accentColor ??
        (colors.isEmpty
            ? Color(AppPreferences.defaultAccentColors.first)
            : colors.first);
    final color = await showCoveDialog<Color>(
      context,
      builder: (context) => _AccentColorEditor(initial: initial),
    );
    if (color != null) await preferences.addAccentColor(color);
  }

  Future<void> _removeColor(BuildContext context, Color color) async {
    final remove = await showCoveConfirmationDialog(
      context,
      title: context.l10n.text('移除颜色'),
      message: context.l10n.format('移除 #{hex}？', {'hex': _hex(color)}),
      confirmLabel: context.l10n.text('移除'),
      icon: Icons.remove_circle_outline,
    );
    if (remove) await preferences.removeAccentColor(color);
  }
}

class _AccentSwatchButton extends StatelessWidget {
  const _AccentSwatchButton({
    this.color,
    this.icon,
    required this.selected,
    required this.tooltip,
    required this.paletteStyle,
    required this.colorSpec,
    required this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
  }) : assert(color != null || icon != null);

  final Color? color;
  final IconData? icon;
  final bool selected;
  final String tooltip;
  final AppPaletteStyle paletteStyle;
  final AppColorSpec colorSpec;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final preview = color == null
        ? scheme
        : ColorScheme.fromSeed(
            seedColor: color!,
            brightness: theme.brightness,
            dynamicSchemeVariant: _dynamicSchemeVariant(paletteStyle),
            contrastLevel: colorSpec == AppColorSpec.spec2025 ? .1 : 0,
          );
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        selected: selected,
        label: tooltip,
        onTap: onTap,
        onLongPress: onLongPress,
        child: Material(
          color: preview.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 3 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            onSecondaryTap: onSecondaryTap,
            child: SizedBox(
              width: 84,
              height: 96,
              child: Center(
                child: SizedBox.square(
                  dimension: 62,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      ClipOval(
                        child: Column(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Expanded(
                                    child: ColoredBox(
                                      color: preview.primaryContainer,
                                    ),
                                  ),
                                  Expanded(
                                    child: ColoredBox(
                                      color: preview.secondaryContainer,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Row(
                                children: [
                                  Expanded(
                                    child: ColoredBox(
                                      color: preview.tertiaryContainer,
                                    ),
                                  ),
                                  Expanded(
                                    child: ColoredBox(
                                      color: preview.surfaceContainerHighest,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      DecoratedBox(
                        decoration: ShapeDecoration(
                          color: preview.primary,
                          shape: const CircleBorder(),
                        ),
                        child: SizedBox.square(
                          dimension: 30,
                          child: Icon(
                            selected
                                ? Icons.check_rounded
                                : icon ?? Icons.circle,
                            color: preview.onPrimary,
                            size: selected || icon != null ? 19 : 12,
                          ),
                        ),
                      ),
                    ],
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

class _AccentToolButton extends StatelessWidget {
  const _AccentToolButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: 68,
            height: 96,
            child: Icon(icon, color: scheme.onSurfaceVariant),
          ),
        ),
      ),
    );
  }
}

class _AccentColorEditor extends StatefulWidget {
  const _AccentColorEditor({required this.initial});

  final Color initial;

  @override
  State<_AccentColorEditor> createState() => _AccentColorEditorState();
}

class _AccentColorEditorState extends State<_AccentColorEditor> {
  late HSLColor _color;

  @override
  void initState() {
    super.initState();
    _color = HSLColor.fromColor(widget.initial);
  }

  @override
  Widget build(BuildContext context) {
    final color = _color.toColor();
    final scheme = Theme.of(context).colorScheme;
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      color: color,
                      shape: CircleBorder(
                        side: BorderSide(color: scheme.outlineVariant),
                      ),
                    ),
                    child: const SizedBox.square(dimension: 44),
                  ),
                  const SizedBox(width: CoveDesign.space12),
                  Expanded(
                    child: Text(
                      context.l10n.text('添加强调色'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: context.l10n.text('关闭'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: CoveDesign.space12),
              _ColorSlider(
                label: context.l10n.text('色相'),
                value: _color.hue,
                max: 360,
                onChanged: (value) =>
                    setState(() => _color = _color.withHue(value)),
              ),
              _ColorSlider(
                label: context.l10n.text('色彩'),
                value: _color.saturation,
                onChanged: (value) =>
                    setState(() => _color = _color.withSaturation(value)),
              ),
              _ColorSlider(
                label: context.l10n.text('明度'),
                value: _color.lightness,
                onChanged: (value) =>
                    setState(() => _color = _color.withLightness(value)),
              ),
              const SizedBox(height: CoveDesign.space8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(context.l10n.text('取消')),
                  ),
                  const SizedBox(width: CoveDesign.space8),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(color),
                    child: Text(context.l10n.text('添加')),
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

class _ColorSlider extends StatelessWidget {
  const _ColorSlider({
    required this.label,
    required this.value,
    required this.onChanged,
    this.max = 1,
  });

  final String label;
  final double value;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(width: 54, child: Text(label)),
      Expanded(
        child: Slider(value: value, max: max, onChanged: onChanged),
      ),
    ],
  );
}

String _hex(Color color) =>
    color.toARGB32().toRadixString(16).substring(2).toUpperCase();
