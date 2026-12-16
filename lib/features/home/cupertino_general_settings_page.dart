import 'package:file_selector/file_selector.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Icons, TextEditingController;
import 'package:flutter/services.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_settings.dart';
import '../../core/storage/app_preferences.dart';
import '../../ui/apple_material.dart';
import '../../player/subtitle_font_store.dart';
import '../../player/platform_channel_contract.dart';

List<Widget> androidPlaybackPlatformSettings(
  BuildContext context,
  AppPreferences preferences,
) {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return [];
  const channel = MethodChannel(CovePlatformChannels.generalAppearance);
  Future<void> setValue(String method, bool value, Future<void> Function(bool) save) async {
    try {
      await channel.invokeMethod<void>(method, value);
      await save(value);
    } on Object catch (error) {
      if (context.mounted) {
        showCoveFeedback(
          context,
          '${context.l10n.text('保存设置失败')}：$error',
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  return [
    CoveSettingsSwitchTile(
      icon: Icons.network_check_outlined,
      title: context.l10n.text('启用 HTTP/2'),
      subtitle: context.l10n.text('用于 Media3 播放和离线下载的 HTTPS 请求，其他请求不受影响'),
      value: preferences.mediaHttp2Enabled,
      onChanged: (value) => setValue('setMediaHttp2', value, preferences.setMediaHttp2Enabled),
    ),
    CoveSettingsSwitchTile(
      icon: Icons.tune_outlined,
      title: context.l10n.text('Impeller 渲染引擎'),
      subtitle: context.l10n.text('更改将在重启应用后生效'),
      value: preferences.impellerEnabled,
      onChanged: (value) => setValue('setImpeller', value, preferences.setImpellerEnabled),
    ),
  ];
}

/// Applies the settings-page row rhythm without changing shared settings UI.
Widget cupertinoSettingsSectionDensity(Widget section) {
  if (section is! CoveSettingsSection) return section;
  return CoveSettingsSection(
    key: section.key,
    title: section.title,
    description: section.description,
    children: [
      for (final child in section.children)
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: child,
        ),
    ],
  );
}

class CupertinoGeneralSettingsPage extends StatelessWidget {
  const CupertinoGeneralSettingsPage({
    super.key,
    required this.preferences,
    this.additionalSections,
  });

  final AppPreferences preferences;
  final List<Widget> Function(BuildContext)? additionalSections;
  static const _appearance = MethodChannel(
    CovePlatformChannels.generalAppearance,
  );
  static bool _fontPickerBusy = false;
  static const _icons = {
    'default': '经典',
    'mint': '薄荷',
    'coral': '珊瑚',
    'violet': '紫藤',
    'dusk': '暮色',
    'amber': '琥珀',
  };

  Future<void> _pickIcon(BuildContext context) async {
    var selected = preferences.cupertinoLauncherIcon;
    Widget iconPicker(ScrollController? scrollController) => StatefulBuilder(
        builder: (sheetContext, update) => SingleChildScrollView(
          controller: scrollController,
          physics: scrollController == null
              ? null
              : const AlwaysScrollableScrollPhysics(),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    CupertinoButton(
                      child: Text(context.l10n.text('取消')),
                      onPressed: () => Navigator.pop(sheetContext),
                    ),
                    Expanded(
                      child: Center(child: Text(context.l10n.text('APP 图标'))),
                    ),
                    CupertinoButton(
                      child: Text(context.l10n.text('保存')),
                      onPressed: () => Navigator.pop(sheetContext, selected),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _icons.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    childAspectRatio: .92,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 8,
                  ),
                  itemBuilder: (context, index) {
                    final entry = _icons.entries.elementAt(index);
                    return Semantics(
                      selected: selected == entry.key,
                      child: CupertinoButton(
                        padding: const EdgeInsets.all(4),
                        onPressed: () => update(() => selected = entry.key),
                        child: Column(
                          children: [
                            Expanded(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: selected == entry.key
                                        ? CoveCupertinoLayout.usesAndroidStyle(
                                                context,
                                              )
                                              ? CoveCupertinoColors.controlAccent(
                                                  context,
                                                )
                                              : CupertinoColors.label.resolveFrom(
                                                  context,
                                                )
                                        : CupertinoColors.separator.resolveFrom(
                                            context,
                                          ),
                                    width: selected == entry.key ? 2 : 1,
                                  ),
                                ),
                                child: ClipRSuperellipse(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.asset(
                                    entry.key == 'default'
                                        ? 'assets/images/cove_logo.jpg'
                                        : 'assets/images/cove_icon_${entry.key}.png',
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              context.l10n.text(entry.value),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      );
    final choice = await showCoveAdaptiveSheet<String>(
      context,
      builder: (sheetContext) => iconPicker(null),
      snapBuilder: (sheetContext, controller) => iconPicker(controller),
    );
    if (choice == null || choice == preferences.cupertinoLauncherIcon) return;
    try {
      await _appearance.invokeMethod<void>('setIcon', choice);
      await preferences.setCupertinoLauncherIcon(choice);
    } on Object catch (error) {
      if (context.mounted) {
        showCoveFeedback(
          context,
          '切换图标失败：$error',
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _pickFont(BuildContext context) async {
    if (_fontPickerBusy) return;
    _fontPickerBusy = true;
    final previousPath = preferences.cupertinoFontPath;
    final previousFamily = AppFontRuntime.family;
    var activated = false;
    try {
      final source = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(label: '字体', extensions: ['ttf', 'otf']),
        ],
      );
      if (source == null) return;
      final imported = await const SubtitleFontStore().import(source);
      await AppFontRuntime.load(imported.path);
      activated = true;
      await preferences.setCupertinoFont(imported.path, imported.fileName);
    } on Object catch (error) {
      if (activated) AppFontRuntime.restore(previousPath, previousFamily);
      if (context.mounted) {
        showCoveFeedback(
          context,
          '字体导入失败：$error',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      _fontPickerBusy = false;
    }
  }

  Future<void> _selectFont(BuildContext context) async {
    if (preferences.cupertinoFontPath.isEmpty) {
      await _pickFont(context);
      return;
    }
    final choice = await showCoveChoiceDialog<String>(
      context,
      title: context.l10n.text('自定义字体'),
      value: 'current',
      choices: [
        CoveChoiceOption(value: 'current', label: preferences.cupertinoFontName),
        CoveChoiceOption(value: 'system', label: context.l10n.text('系统默认')),
        CoveChoiceOption(value: 'import', label: context.l10n.text('导入其他字体')),
      ],
    );
    if (!context.mounted) return;
    if (choice == 'import') {
      await _pickFont(context);
    } else if (choice == 'system') {
      try {
        await preferences.setCupertinoFont('', '');
        AppFontRuntime.restore('', 'Cove Custom App');
      } on Object catch (error) {
        if (context.mounted) {
          showCoveFeedback(context, '字体设置失败：$error', severity: CoveFeedbackSeverity.error);
        }
      }
    }
  }

  Future<void> _editTmdbApi(BuildContext context) async {
    final address = TextEditingController(
      text: preferences.tmdbApiBaseUrl == 'https://api.themoviedb.org'
          ? ''
          : preferences.tmdbApiBaseUrl,
    );
    final token = TextEditingController();
    try {
      final save = await showCoveAdaptiveSheet<bool>(
        context,
        builder: (sheetContext) => SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    CupertinoButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      child: const Text('取消'),
                    ),
                    const Expanded(
                      child: Center(
                        child: Text(
                          'TMDB API 地址',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    CupertinoButton(
                      onPressed: () => Navigator.pop(sheetContext, true),
                      child: const Text('保存'),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                CupertinoTextField(
                  controller: address,
                  padding: const EdgeInsets.all(14),
                  placeholder: '自定义 TMDB API 地址（留空使用默认）',
                  keyboardType: TextInputType.url,
                ),
                const SizedBox(height: 12),
                CupertinoTextField(
                  controller: token,
                  padding: const EdgeInsets.all(14),
                  placeholder: 'Token（选填）',
                  obscureText: true,
                ),
                const SizedBox(height: 12),
                const Text(
                  '用于请求推荐、搜索和详情等 TMDB 数据；留空使用默认服务。',
                  style: TextStyle(color: CupertinoColors.secondaryLabel),
                ),
                const SizedBox(height: 18),
                CupertinoButton(
                  onPressed: address.clear,
                  child: const Text('重置为默认地址'),
                ),
              ],
            ),
          ),
        ),
      );
      if (save != true) return;
      await preferences.setTmdbApiBaseUrl(
        address.text.trim().isEmpty
            ? 'https://api.themoviedb.org'
            : address.text,
      );
      if (token.text.trim().isNotEmpty) {
        await preferences.setTmdbUserToken(token.text);
      }
    } on Object catch (error) {
      if (context.mounted) {
        showCoveFeedback(
          context,
          '无法保存 TMDB 配置：$error',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      address.dispose();
      token.dispose();
    }
  }

  Future<void> _editTmdbImage(BuildContext context) async {
    final address = TextEditingController(text: preferences.tmdbImageBaseUrl);
    try {
      final save = await showCoveAdaptiveSheet<bool>(
        context,
        builder: (sheetContext) => SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    CupertinoButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      child: const Text('取消'),
                    ),
                    const Expanded(
                      child: Center(
                        child: Text(
                          'TMDB 图片地址',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    CupertinoButton(
                      onPressed: () => Navigator.pop(sheetContext, true),
                      child: const Text('保存'),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                CupertinoTextField(
                  controller: address,
                  padding: const EdgeInsets.all(14),
                  placeholder: 'https://image.tmdb.org/t/p',
                  keyboardType: TextInputType.url,
                ),
                const SizedBox(height: 12),
                const Text(
                  '用于加载 TMDB 海报、背景图和 Logo 图片。',
                  style: TextStyle(color: CupertinoColors.secondaryLabel),
                ),
                const SizedBox(height: 18),
                CupertinoButton(
                  onPressed: () => address.text = 'https://image.tmdb.org/t/p',
                  child: const Text('重置为默认地址'),
                ),
              ],
            ),
          ),
        ),
      );
      if (save == true) {
        await preferences.setTmdbImageBaseUrl(address.text);
      }
    } on Object catch (error) {
      if (context.mounted) {
        showCoveFeedback(
          context,
          '无法保存 TMDB 图片地址：$error',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      address.dispose();
    }
  }

  Widget _choice<T>(
    BuildContext context, {
    required String title,
    required T value,
    required Map<T, String> options,
    required Future<void> Function(T) onSelected,
    String? subtitle,
  }) => CoveSettingsChoiceTile<T>(
    icon: Icons.tune_outlined,
    title: context.l10n.text(title),
    subtitle: subtitle,
    value: value,
    choices: [
      for (final entry in options.entries)
        CoveSettingsChoice<T>(
          value: entry.key,
          label: context.l10n.text(entry.value),
        ),
    ],
    onSelected: onSelected,
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([preferences, AppleMaterialDiagnostics.paths]),
    builder: (context, _) => CoveSettingsPage(
      title: '通用',
      children: <Widget>[
        CoveSettingsSection(
          title: context.l10n.text('常规设置'),
          children: [
            _choice(
              context,
              title: 'APP 启动时打开',
              value: preferences.autoOpenLastLibraryOnStartup,
              options: const {false: '首页', true: '资源'},
              onSelected: preferences.setAutoOpenLastLibraryOnStartup,
            ),
            _choice(
              context,
              title: '横屏模式菜单位置',
              value: preferences.cupertinoLandscapeMenuBottom,
              options: const {false: '上', true: '下'},
              onSelected: preferences.setCupertinoLandscapeMenuBottom,
            ),
          ],
        ),
        CoveSettingsSection(
          title: context.l10n.text('外观'),
          children: [
            _choice(
              context,
              title: '视觉效果',
              subtitle:
                  preferences.cupertinoGlassStyle == CupertinoGlassStyle.liquid
                  ? switch (AppleMaterialDiagnostics
                        .paths
                        .value['navigation-dock']) {
                      AppleMaterialPath.frostedLiquidFallback =>
                        context.l10n.text('当前设备暂以毛玻璃显示'),
                      AppleMaterialPath.solid => context.l10n.text('当前使用实色表面'),
                      _ => null,
                    }
                  : null,
              value: preferences.cupertinoGlassStyle,
              options: const {
                CupertinoGlassStyle.none: '无',
                CupertinoGlassStyle.frosted: '毛玻璃',
                CupertinoGlassStyle.liquid: '液态玻璃',
              },
              onSelected: preferences.setCupertinoGlassStyle,
            ),
            if (preferences.cupertinoGlassStyle == CupertinoGlassStyle.liquid)
              _choice(
                context,
                title: '液态玻璃强度',
                value: preferences.cupertinoGlassIntensity,
                options: const {
                  CupertinoGlassIntensity.standard: '标准',
                  CupertinoGlassIntensity.extreme: '极致',
                },
                onSelected: preferences.setCupertinoGlassIntensity,
              ),
            _choice(
              context,
              title: '详情页切换效果',
              value: preferences.cupertinoDetailTransition,
              options: const {
                CupertinoDetailTransition.standard: '标准切换',
                CupertinoDetailTransition.cardExpand: '卡片展开',
              },
              onSelected: preferences.setCupertinoDetailTransition,
            ),
            _choice(
              context,
              title: '底栏行为',
              subtitle: context.l10n.text('仅作用于仿 iOS 风格底栏'),
              value: preferences.cupertinoBottomBarBehavior,
              options: const {
                CupertinoBottomBarBehavior.alwaysVisible: '始终显示',
                CupertinoBottomBarBehavior.collapse: '滚动折叠',
                CupertinoBottomBarBehavior.hide: '滚动隐藏',
              },
              onSelected: preferences.setCupertinoBottomBarBehavior,
            ),
            CoveSettingsTile(
              icon: Icons.tune_outlined,
              title: context.l10n.text('APP 图标'),
              value: context.l10n.text(
                _icons[preferences.cupertinoLauncherIcon] ??
                    preferences.cupertinoLauncherIcon,
              ),
              onTap: () => _pickIcon(context),
            ),
            CoveSettingsTile(
              icon: Icons.tune_outlined,
              title: context.l10n.text('自定义字体'),
              value: preferences.cupertinoFontName.isEmpty
                  ? context.l10n.text('系统默认')
                  : preferences.cupertinoFontName,
              onTap: () => _selectFont(context),
            ),
            _choice(
              context,
              title: '背景',
              value: preferences.cupertinoBackgroundStyle,
              options: const {
                CupertinoBackgroundStyle.defaultColor: '默认颜色',
                CupertinoBackgroundStyle.artwork: '背景图',
                CupertinoBackgroundStyle.dynamicColor: '动态颜色',
              },
              onSelected: preferences.setCupertinoBackgroundStyle,
            ),
          ],
        ),
        CoveSettingsSection(
          title: context.l10n.text('网络'),
          children: [
            CoveSettingsTile(
              icon: Icons.tune_outlined,
              title: 'TMDB API 地址',
              subtitle:
                  preferences.tmdbApiBaseUrl == 'https://api.themoviedb.org'
                  ? '默认'
                  : preferences.tmdbApiBaseUrl,
              onTap: () => _editTmdbApi(context),
            ),
            CoveSettingsTile(
              icon: Icons.tune_outlined,
              title: 'TMDB 图片地址',
              subtitle: preferences.tmdbImageBaseUrl,
              onTap: () => _editTmdbImage(context),
            ),
            CoveSettingsSwitchTile(
              icon: Icons.tune_outlined,
              title: '忽略证书错误',
              subtitle: '可能降低安全性，请谨慎开启。更改会立即用于后续请求',
              value: preferences.ignoreInvalidCertificates,
              onChanged: preferences.setIgnoreInvalidCertificates,
            ),
            ...androidPlaybackPlatformSettings(context, preferences),
          ],
        ),
        ...?additionalSections?.call(context),
      ].map(cupertinoSettingsSectionDensity).toList(),
    ),
  );
}
