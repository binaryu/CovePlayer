import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/app_version.dart';
import '../../app/cove_design.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_motion.dart';
import '../../app/cove_settings.dart';
import '../../app/windows_window_controls.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/update/release_update_checker.dart';
import '../servers/session_controller.dart';
import 'crash_diagnostics_page.dart';

const _channelLabels = {
  UpdateChannel.stable: '稳定版',
  UpdateChannel.daily: '每日版',
  UpdateChannel.preview: '尝鲜版',
};

class AboutPage extends StatefulWidget {
  const AboutPage({
    super.key,
    this.preferences,
    this.updateChecker,
    this.sessionController,
  });

  final AppPreferences? preferences;
  final ReleaseUpdateChecker? updateChecker;
  final SessionController? sessionController;

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  var _version = CoveAppVersion.fallback;
  var _checkForUpdatesOnStartup = false;
  var _checkingForUpdates = false;
  WindowsOpenMediaAssociationStatus? _associationStatus;
  var _associationBusy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadVersion());
    if (CoveWindowsWindowControls.supportsOpenMediaAssociations) {
      unawaited(_refreshAssociationStatus());
    }
  }

  Future<void> _loadVersion() async {
    final version = await CoveAppVersion.load();
    if (mounted) {
      setState(
        () => _version = version.contains('-dev.')
            ? version.split('+').first
            : version,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final preferences = widget.preferences;
    return AnimatedBuilder(
      animation: preferences ?? const AlwaysStoppedAnimation<void>(null),
      builder: (context, _) => CoveSettingsPage(
        title: context.l10n.text('关于'),
        children: [
          const _AboutBrandHeader(),
          CoveSettingsSection(
            children: [
              CoveSettingsTile(
                icon: Icons.system_update_alt_rounded,
                title: context.l10n.text('版本信息'),
                description: _version,
                value: context.l10n.text(_checkingForUpdates ? '正在检查' : '检查更新'),
                onTap: _checkingForUpdates ? null : _checkForUpdates,
              ),
              if (preferences != null)
                CoveSettingsTile(
                  icon: Icons.alt_route_rounded,
                  title: context.l10n.text('更新渠道'),
                  value: context.l10n.text(
                    _channelLabels[preferences.updateChannel]!,
                  ),
                  onTap: _checkingForUpdates
                      ? null
                      : () => _selectChannel(preferences),
                ),
              CoveSettingsSwitchTile(
                icon: Icons.update_rounded,
                title: context.l10n.text('每次启动时检查更新'),
                description: context.l10n.text('按所选渠道检查，不自动下载或安装。'),
                value:
                    preferences?.checkForUpdatesOnStartup ??
                    _checkForUpdatesOnStartup,
                onChanged: (value) => _setCheckForUpdatesOnStartup(value),
              ),
              if (CoveWindowsWindowControls.supportsOpenMediaAssociations)
                CoveSettingsTile(
                  icon: Icons.video_file_outlined,
                  title: context.l10n.text('Windows 文件关联'),
                  description: context.l10n.text(
                    _associationDescription(_associationStatus),
                  ),
                  value: context.l10n.text(
                    _associationBusy
                        ? '处理中'
                        : _associationStatus?.isRegistered == true
                        ? '取消注册'
                        : '注册',
                  ),
                  onTap: _associationBusy ? null : _toggleAssociations,
                ),
              CoveSettingsTile(
                icon: Icons.send_outlined,
                title: context.l10n.text('Telegram 频道'),
                value: context.l10n.text('官方频道'),
                onTap: () => _openUrl(Uri.parse('https://t.me/CovePlayer_App')),
              ),
              CoveSettingsTile(
                icon: Icons.favorite_border_rounded,
                title: context.l10n.text('开源致谢'),
                value: context.l10n.text('查看使用的项目'),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const OpenSourcePage(),
                  ),
                ),
              ),
              if (widget.sessionController != null)
                CoveSettingsTile(
                  icon: Icons.troubleshoot_outlined,
                  title: context.l10n.text('诊断中心'),
                  description: context.l10n.text('运行日志、播放问题与本地崩溃报告'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => DiagnosticsCenterPage(
                        sessionController: widget.sessionController!,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _selectChannel(AppPreferences preferences) async {
    final selected = await Navigator.of(context).push(
      CoveRoute<UpdateChannel>(
        preference: preferences.motionPreference,
        pageTransition: preferences.pageTransition,
        builder: (context) => CoveSettingsPage(
          title: context.l10n.text('更新渠道'),
          children: [
            CoveSettingsSection(
              children: [
                for (final channel in UpdateChannel.values)
                  CoveSettingsTile(
                    icon: switch (channel) {
                      UpdateChannel.stable => Icons.verified_outlined,
                      UpdateChannel.daily => Icons.today_outlined,
                      UpdateChannel.preview => Icons.science_outlined,
                    },
                    title: context.l10n.text(_channelLabels[channel]!),
                    description: context.l10n.text(switch (channel) {
                      UpdateChannel.stable => '只接收正式发布的版本。',
                      UpdateChannel.daily => '每天选取通过检查的尝鲜版。',
                      UpdateChannel.preview => '第一时间体验新功能，可能不稳定。',
                    }),
                    trailing: channel == preferences.updateChannel
                        ? const Icon(Icons.check_rounded)
                        : const SizedBox.shrink(),
                    onTap: () => Navigator.of(context).pop(channel),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    if (!mounted || selected == null) return;
    try {
      await preferences.setUpdateChannel(selected);
    } on Object {
      if (mounted) showCoveFeedback(context, context.l10n.text('更新渠道保存失败'));
    }
  }

  Future<void> _setCheckForUpdatesOnStartup(bool value) async {
    final preferences = widget.preferences;
    if (preferences != null) {
      await preferences.setCheckForUpdatesOnStartup(value);
      return;
    }
    if (mounted) setState(() => _checkForUpdatesOnStartup = value);
  }

  Future<void> _refreshAssociationStatus() async {
    final status = await CoveWindowsWindowControls.openMediaAssociationStatus();
    if (mounted) setState(() => _associationStatus = status);
  }

  String _associationDescription(WindowsOpenMediaAssociationStatus? status) {
    if (status == null) return '正在读取 Windows 注册状态';
    if (status.isRegistered) return '已注册，可在 Windows 默认应用中选择';
    if (status.isPartial) return 'Windows 文件关联注册不完整';
    return '未注册到 Windows 打开方式';
  }

  Future<void> _toggleAssociations() async {
    setState(() => _associationBusy = true);
    final unregister = _associationStatus?.isRegistered == true;
    final succeeded = unregister
        ? await CoveWindowsWindowControls.unregisterOpenMediaAssociations()
        : await CoveWindowsWindowControls.registerOpenMediaAssociations();
    final status = await CoveWindowsWindowControls.openMediaAssociationStatus();
    if (!mounted) return;
    setState(() {
      _associationStatus = status;
      _associationBusy = false;
    });
    showCoveFeedback(
      context,
      context.l10n.text(
        succeeded
            ? unregister
                  ? 'Windows 文件关联已取消注册'
                  : 'Windows 文件关联已注册'
            : 'Windows 文件关联操作失败',
      ),
      severity: succeeded
          ? CoveFeedbackSeverity.info
          : CoveFeedbackSeverity.error,
    );
  }

  Future<void> _checkForUpdates() async {
    if (_checkingForUpdates) return;
    setState(() => _checkingForUpdates = true);
    ReleaseUpdateCheck result;
    try {
      final currentVersion = await CoveAppVersion.loadReleaseVersion();
      result =
          await (widget.updateChecker ??
                  GitHubReleaseUpdateChecker(
                    channel:
                        widget.preferences?.updateChannel ??
                        UpdateChannel.stable,
                  ))
              .check(currentVersion: currentVersion);
    } on Object {
      result = const ReleaseUpdateCheck.unavailable();
    }
    if (!mounted) return;
    setState(() => _checkingForUpdates = false);
    switch (result.status) {
      case ReleaseUpdateStatus.updateAvailable:
        final releasePage = result.releasePage;
        if (releasePage == null || result.latestVersion == null) {
          showCoveFeedback(context, context.l10n.text('暂时无法检查更新'));
          return;
        }
        showCoveFeedback(
          context,
          context.l10n.format('发现新版本 {version}', {
            'version': result.latestVersion,
          }),
          action: CoveFeedbackAction(
            label: context.l10n.text('查看发布页'),
            onPressed: () => unawaited(_openUrl(releasePage)),
          ),
        );
      case ReleaseUpdateStatus.upToDate:
        showCoveFeedback(context, context.l10n.text('当前渠道暂无更新'));
      case ReleaseUpdateStatus.noStableRelease:
        showCoveFeedback(context, context.l10n.text('暂无正式版本'));
      case ReleaseUpdateStatus.invalidCurrentVersion:
      case ReleaseUpdateStatus.unavailable:
        showCoveFeedback(context, context.l10n.text('暂时无法检查更新'));
    }
  }

  Future<void> _openUrl(Uri url) async {
    final opened = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      showCoveFeedback(
        context,
        context.l10n.text('无法打开项目链接'),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }
}

class _AboutBrandHeader extends StatelessWidget {
  const _AboutBrandHeader();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      CoveDesign.space20,
      CoveDesign.space24,
      CoveDesign.space20,
      CoveDesign.space32,
    ),
    child: Column(
      children: [
        Semantics(
          image: true,
          label: context.l10n.text('CovePlayer 标志'),
          child: ClipRSuperellipse(
            borderRadius: BorderRadius.circular(CoveDesign.posterRadius),
            child: Image.asset(
              'assets/images/cove_logo.jpg',
              key: const ValueKey('about-brand-logo'),
              width: 116,
              height: 116,
              fit: BoxFit.cover,
            ),
          ),
        ),
        const SizedBox(height: CoveDesign.space16),
        Text(
          'CovePlayer',
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

class OpenSourcePage extends StatelessWidget {
  const OpenSourcePage({super.key});

  static const _projects = <_OpenSourceProject>[
    _OpenSourceProject(
      name: 'Flutter',
      license: 'BSD-3-Clause',
      repository: 'https://github.com/flutter/flutter',
    ),
    _OpenSourceProject(
      name: 'Android Media3',
      license: 'Apache-2.0',
      repository: 'https://github.com/androidx/media',
    ),
    _OpenSourceProject(
      name: 'media_kit',
      license: 'MIT; native libmpv: see notices',
      repository: 'https://github.com/media-kit/media-kit',
    ),
    _OpenSourceProject(
      name: 'AndroidLiquidGlass',
      license: 'Apache-2.0',
      repository: 'https://github.com/Kyant0/AndroidLiquidGlass',
    ),
    _OpenSourceProject(
      name: 'liquid_glass_widgets',
      license: 'MIT',
      repository: 'https://pub.dev/packages/liquid_glass_widgets',
    ),
    _OpenSourceProject(
      name: 'Google Cast SDK',
      license: 'Google Play services terms',
      repository: 'https://developers.google.com/android/guides/overview',
    ),
    _OpenSourceProject(
      name: 'canvas_danmaku',
      license: 'MIT',
      repository: 'https://github.com/bggRGjQaUbCoE/canvas_danmaku',
    ),
    _OpenSourceProject(
      name: 'cached_network_image',
      license: 'MIT',
      repository: 'https://github.com/Baseflow/flutter_cached_network_image',
    ),
    _OpenSourceProject(
      name: 'flutter_cache_manager',
      license: 'MIT',
      repository: 'https://github.com/Baseflow/flutter_cache_manager',
    ),
    _OpenSourceProject(
      name: 'flutter_secure_storage',
      license: 'BSD-3-Clause',
      repository: 'https://github.com/juliansteenbakker/flutter_secure_storage',
    ),
    _OpenSourceProject(
      name: 'http',
      license: 'BSD-3-Clause',
      repository: 'https://github.com/dart-lang/http',
    ),
    _OpenSourceProject(
      name: 'path_provider / file',
      license: 'BSD-3-Clause',
      repository: 'https://github.com/flutter/packages',
    ),
    _OpenSourceProject(
      name: 'connectivity_plus / package_info_plus',
      license: 'BSD-3-Clause',
      repository: 'https://github.com/fluttercommunity/plus_plugins',
    ),
    _OpenSourceProject(
      name: 'dynamic_color',
      license: 'Apache-2.0',
      repository: 'https://github.com/material-foundation/flutter-packages',
    ),
    _OpenSourceProject(
      name: 'url_launcher / file_selector',
      license: 'BSD-3-Clause',
      repository: 'https://github.com/flutter/packages',
    ),
    _OpenSourceProject(
      name: 'xml',
      license: 'MIT',
      repository: 'https://github.com/rrousselGit/xml',
    ),
    _OpenSourceProject(
      name: 'cupertino_icons',
      license: 'MIT',
      repository: 'https://github.com/flutter/packages',
    ),
    _OpenSourceProject(
      name: 'Anime4K',
      license: 'MIT',
      repository: 'https://github.com/bloc97/Anime4K',
    ),
    _OpenSourceProject(
      name: 'The Movie Database (TMDB)',
      license: 'TMDB attribution',
      repository: 'https://www.themoviedb.org/about/logos-attribution',
    ),
  ];

  @override
  Widget build(BuildContext context) => CoveSettingsPage(
    title: context.l10n.text('开源致谢'),
    subtitle: context.l10n.text('点按项目可在浏览器打开其仓库或官方网站。'),
    children: [
      CoveSettingsSection(
        title: context.l10n.text('第三方许可'),
        children: [
          CoveSettingsTile(
            icon: Icons.article_outlined,
            title: context.l10n.text('第三方许可证与归属'),
            description: context.l10n.text('随当前版本分发的直接依赖、原生组件和资源许可清单。'),
            value: context.l10n.text('查看清单'),
            onTap: () => _showThirdPartyNotices(context),
          ),
        ],
      ),
      CoveSettingsSection(
        title: context.l10n.text('字体许可'),
        children: [
          CoveSettingsTile(
            icon: Icons.font_download_outlined,
            title: context.l10n.text('HarmonyOS Sans SC'),
            description: context.l10n.text(
              'Windows 端界面使用 HarmonyOS Sans SC，随包保留华为字体许可文本。',
            ),
            value: context.l10n.text('查看许可'),
            onTap: () => _showHarmonyLicense(context),
          ),
        ],
      ),
      CoveSettingsSection(
        title: context.l10n.text('开源项目'),
        children: [
          for (final project in _projects)
            CoveSettingsTile(
              icon: Icons.open_in_new_rounded,
              title: project.name,
              value: project.license,
              onTap: () => _openRepository(context, project.repository),
            ),
        ],
      ),
    ],
  );

  Future<void> _showHarmonyLicense(BuildContext context) async {
    await _showTextNotice(
      context,
      asset: 'assets/fonts/HarmonyOS_Sans_SC_LICENSE.txt',
      title: 'HarmonyOS Sans SC 许可',
    );
  }

  Future<void> _showThirdPartyNotices(BuildContext context) async {
    await _showTextNotice(
      context,
      asset: 'docs/THIRD_PARTY_NOTICES.md',
      title: '第三方许可证与归属',
    );
  }

  Future<void> _showTextNotice(
    BuildContext context, {
    required String asset,
    required String title,
  }) async {
    String notice;
    try {
      notice = (await rootBundle.loadString(asset))
          .replaceAll('\u0000', '')
          .trim();
    } on Object {
      if (context.mounted) {
        showCoveFeedback(context, context.l10n.text('无法读取许可证清单'));
      }
      return;
    }
    if (!context.mounted) return;
    await showCoveDialog<void>(
      context,
      builder: (_) => AlertDialog(
        title: Text(context.l10n.text(title)),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(child: SelectableText(notice)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.text('关闭')),
          ),
        ],
      ),
    );
  }

  Future<void> _openRepository(BuildContext context, String rawUrl) async {
    final opened = await launchUrl(
      Uri.parse(rawUrl),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && context.mounted) {
      showCoveFeedback(
        context,
        context.l10n.text('无法打开项目链接'),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }
}

class _OpenSourceProject {
  const _OpenSourceProject({
    required this.name,
    required this.license,
    required this.repository,
  });

  final String name;
  final String license;
  final String repository;
}
