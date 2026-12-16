import 'package:flutter/material.dart';

import '../../app/cove_localizations.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_modal.dart';
import '../../app/device_layout.dart';
import '../../app/platform_interactions.dart';
import '../../app/cove_settings.dart';
import '../../core/storage/app_preferences.dart';

/// Reusable display sections for a route or a wide settings detail pane.
class DisplayPreferencesContent extends StatelessWidget {
  const DisplayPreferencesContent({
    super.key,
    required this.preferences,
    this.showStartupPreference = true,
  });

  final AppPreferences preferences;
  final bool showStartupPreference;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: preferences,
    builder: (context, _) {
      final l10n = context.l10n;
      final usesSidebar = DeviceLayout.useSidebar(
        context,
        preferences.navigationMode,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CoveSettingsSection(
            title: l10n.text('显示'),
            children: [
              CoveSettingsChoiceTile<AppFontScale>(
                icon: Icons.format_size_outlined,
                title: l10n.text('字体大小'),
                value: preferences.fontScale,
                choices: [
                  for (final value in AppFontScale.values)
                    CoveSettingsChoice(
                      value: value,
                      label: l10n.text(switch (value) {
                        AppFontScale.small => '小',
                        AppFontScale.standard => '标准',
                        AppFontScale.large => '大',
                        AppFontScale.extraLarge => '特大',
                      }),
                    ),
                ],
                onSelected: preferences.setFontScale,
              ),
              CoveSettingsChoiceTile<PosterSize>(
                icon: Icons.photo_size_select_large_outlined,
                title: l10n.text('海报大小'),
                value: preferences.posterSize,
                choices: [
                  for (final value in PosterSize.values)
                    CoveSettingsChoice(
                      value: value,
                      label: l10n.text(switch (value) {
                        PosterSize.small => '小',
                        PosterSize.standard => '标准',
                        PosterSize.large => '大',
                      }),
                    ),
                ],
                onSelected: preferences.setPosterSize,
              ),
              CoveSettingsSwitchTile(
                icon: Icons.star_outline_rounded,
                title: l10n.text('显示评分角标'),
                value: preferences.showPosterRatings,
                onChanged: preferences.setShowPosterRatings,
              ),
              CoveSettingsSwitchTile(
                icon: Icons.live_tv_outlined,
                title: l10n.text('显示未观看集数角标'),
                value: preferences.showSeriesEpisodeCounts,
                onChanged: preferences.setShowSeriesEpisodeCounts,
              ),
              CoveSettingsChoiceTile<ListDensity>(
                icon: Icons.density_medium_outlined,
                title: l10n.text('列表密度'),
                value: preferences.listDensity,
                choices: [
                  for (final value in ListDensity.values)
                    CoveSettingsChoice(
                      value: value,
                      label: l10n.text(switch (value) {
                        ListDensity.compact => '紧凑',
                        ListDensity.standard => '标准',
                        ListDensity.comfortable => '宽松',
                      }),
                    ),
                ],
                onSelected: preferences.setListDensity,
              ),
              CoveSettingsSwitchTile(
                icon: Icons.view_carousel_outlined,
                title: l10n.text('首页轮播图'),
                value: preferences.showFeaturedCarousel,
                onChanged: preferences.setShowFeaturedCarousel,
              ),
              if (showStartupPreference)
                CoveSettingsSwitchTile(
                  icon: Icons.history_rounded,
                  title: l10n.text('启动时自动打开上次的服务器首页'),
                  value: preferences.autoOpenLastLibraryOnStartup,
                  onChanged: preferences.setAutoOpenLastLibraryOnStartup,
                ),
            ],
          ),
          if (!isWindowsDesktop)
            CoveSettingsSection(
              title: l10n.text('导航'),
              children: [
                CoveSettingsChoiceTile<AppNavigationMode>(
                  icon: Icons.navigation_outlined,
                  title: l10n.text('导航布局'),
                  value: preferences.navigationMode,
                  choices: [
                    for (final value in AppNavigationMode.values)
                      CoveSettingsChoice(
                        value: value,
                        label: l10n.text(switch (value) {
                          AppNavigationMode.automatic => '自动',
                          AppNavigationMode.bottomBar => '底栏',
                          AppNavigationMode.sideRail => '侧栏',
                        }),
                      ),
                  ],
                  onSelected: preferences.setNavigationMode,
                ),
                CoveSettingsChoiceTile<AppBottomNavigationStyle>(
                  icon: Icons.space_dashboard_outlined,
                  title: l10n.text('底栏样式'),
                  description: l10n.text('使用底栏布局时生效'),
                  value: preferences.bottomNavigationStyle,
                  choices: [
                    for (final value in AppBottomNavigationStyle.values)
                      CoveSettingsChoice(
                        value: value,
                        label: l10n.text(switch (value) {
                          AppBottomNavigationStyle.standard => '标准',
                          AppBottomNavigationStyle.floating => '悬浮',
                        }),
                      ),
                  ],
                  onSelected: preferences.setBottomNavigationStyle,
                ),
                CoveSettingsSwitchTile(
                  icon: Icons.visibility_off_outlined,
                  title: l10n.text('自动隐藏底栏'),
                  subtitle: l10n.text(
                    usesSidebar ? '当前为侧栏布局，切换到底栏后生效' : '仅在使用悬浮底栏时生效',
                  ),
                  value: preferences.autoHideBottomNavigation,
                  enabled: preferences.bottomNavigationStyle ==
                          AppBottomNavigationStyle.floating &&
                      !usesSidebar,
                  onChanged: preferences.setAutoHideBottomNavigation,
                ),
              ],
            ),
          CoveSettingsSection(
            title: l10n.text('动效'),
            children: [
              CoveSettingsTile(
                icon: Icons.auto_awesome_motion_outlined,
                title: l10n.text('页面切换'),
                value: pageTransitionLabel(l10n, preferences.pageTransition),
                onTap: () => showPageTransitionPicker(context, preferences),
              ),
              CoveSettingsChoiceTile<AppMotionPreference>(
                icon: Icons.animation_outlined,
                title: l10n.text('动效强度'),
                value: preferences.motionPreference,
                choices: [
                  for (final value in AppMotionPreference.values)
                    CoveSettingsChoice(
                      value: value,
                      label: l10n.text(switch (value) {
                        AppMotionPreference.system => '跟随系统',
                        AppMotionPreference.standard => '标准',
                        AppMotionPreference.reduced => '减弱',
                      }),
                    ),
                ],
                onSelected: preferences.setMotionPreference,
              ),
            ],
          ),
        ],
      );
    },
  );
}

Future<void> showPageTransitionPicker(
  BuildContext context,
  AppPreferences preferences,
) async {
  final l10n = context.l10n;
  final selection = await showCoveChoiceDialog<AppPageTransition>(
    context,
    title: l10n.text('页面切换'),
    value: preferences.pageTransition,
    presentation: CoveChoicePresentation.adaptiveSheet,
    choices: [
      for (final value in AppPageTransition.values)
        CoveChoiceOption(
          value: value,
          label: pageTransitionLabel(l10n, value),
          icon: _pageTransitionIcon(value),
        ),
    ],
  );
  if (selection != null) {
    await preferences.setPageTransition(selection);
    if (context.mounted) {
      showCoveFeedback(context, '重启后生效');
    }
  }
}

String pageTransitionLabel(CoveLocalizations l10n, AppPageTransition value) =>
    l10n.text(switch (value) {
      AppPageTransition.system => '系统转场',
      AppPageTransition.fade => '淡入',
      AppPageTransition.fadeUpwards => '淡入上浮',
      AppPageTransition.slideRight => '从右侧滑入',
      AppPageTransition.slideLeft => '从左侧滑入',
      AppPageTransition.slideUp => '从下方滑入',
      AppPageTransition.slideDown => '从上方滑入',
      AppPageTransition.slideRightFade => '右侧滑入并淡入',
      AppPageTransition.slideLeftFade => '左侧滑入并淡入',
      AppPageTransition.zoom => '缩放',
      AppPageTransition.size => '展开',
      AppPageTransition.cupertino => 'Cupertino',
      AppPageTransition.none => '无动画',
      AppPageTransition.circularReveal => '圆形揭示',
    });

IconData _pageTransitionIcon(AppPageTransition value) => switch (value) {
  AppPageTransition.system => Icons.phone_android_outlined,
  AppPageTransition.fade ||
  AppPageTransition.fadeUpwards => Icons.opacity_outlined,
  AppPageTransition.slideRight ||
  AppPageTransition.slideRightFade => Icons.arrow_forward_rounded,
  AppPageTransition.slideLeft ||
  AppPageTransition.slideLeftFade => Icons.arrow_back_rounded,
  AppPageTransition.slideUp => Icons.arrow_upward_rounded,
  AppPageTransition.slideDown => Icons.arrow_downward_rounded,
  AppPageTransition.zoom => Icons.zoom_out_map_rounded,
  AppPageTransition.size => Icons.unfold_more_rounded,
  AppPageTransition.cupertino => Icons.swipe_rounded,
  AppPageTransition.none => Icons.block_rounded,
  AppPageTransition.circularReveal => Icons.circle_outlined,
};

class DisplayPreferencesPage extends StatelessWidget {
  const DisplayPreferencesPage({super.key, required this.preferences});

  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => CoveSettingsPage(
    title: context.l10n.text('显示与布局'),
    children: [DisplayPreferencesContent(preferences: preferences)],
  );
}
