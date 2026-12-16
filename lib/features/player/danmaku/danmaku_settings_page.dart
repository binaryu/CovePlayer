import 'package:flutter/cupertino.dart' as cupertino;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../../../app/cove_localizations.dart';
import '../../../app/cove_modal.dart';
import '../../../app/cove_motion.dart';
import '../../../app/cove_design_system.dart';
import '../../../app/cove_feedback.dart';
import '../../../app/cove_settings.dart';
import '../../../core/storage/app_preferences.dart';
import 'danmu_api.dart';
import 'danmaku_filter_rules_editor.dart';

class DanmakuSettingsPage extends StatelessWidget {
  const DanmakuSettingsPage({super.key, required this.preferences});

  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => CoveSettingsPage(
    title: context.l10n.text('弹幕'),
    children: [DanmakuSettingsContent(preferences: preferences)],
  );
}

/// Shared so the wide settings layout and the phone route present the same
/// working controls instead of maintaining two divergent settings trees.
class DanmakuSettingsContent extends StatelessWidget {
  const DanmakuSettingsContent({super.key, required this.preferences});

  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: preferences,
    builder: (context, _) => Column(
      children: [
        CoveSettingsSection(
          title: context.l10n.text('显示'),
          children: [
            CoveSettingsSwitchTile(
              icon: Icons.comment_outlined,
              title: context.l10n.text('启用弹幕'),
              value: preferences.danmakuEnabled,
              onChanged: preferences.setDanmakuEnabled,
            ),
            if (defaultTargetPlatform == TargetPlatform.android)
              CoveSettingsChoiceTile<DanmakuRenderer>(
                icon: Icons.layers_outlined,
                title: context.l10n.text('弹幕渲染模式'),
                value: preferences.playerUiPreferences.danmakuRenderer,
                choices: [
                  CoveSettingsChoice(
                    value: DanmakuRenderer.canvas,
                    label: context.l10n.text('Canvas'),
                  ),
                  CoveSettingsChoice(
                    value: DanmakuRenderer.surfaceView,
                    label: context.l10n.text('SurfaceView'),
                  ),
                ],
                onSelected: (value) => preferences.setPlayerUiPreferences(
                  preferences.playerUiPreferences.copyWith(
                    danmakuRenderer: value,
                  ),
                ),
              ),
            CoveSettingsSliderTile(
              icon: Icons.format_size_outlined,
              title: context.l10n.text('弹幕字号'),
              value: preferences.danmakuFontSize,
              min: 10,
              max: 48,
              divisions: 38,
              valueLabel: '${preferences.danmakuFontSize.toStringAsFixed(0)}sp',
              onChanged: (value) => preferences.setDanmakuFontSize(value),
            ),
            CoveSettingsSliderTile(
              icon: Icons.vertical_align_top_outlined,
              title: context.l10n.text('垂直位置'),
              value: preferences.danmakuVerticalPosition,
              min: 0,
              max: .2,
              divisions: 20,
              valueLabel:
                  '${(preferences.danmakuVerticalPosition * 100).round()}%',
              onChanged: (value) =>
                  preferences.setDanmakuVerticalPosition(value),
            ),
            CoveSettingsChoiceTile<double>(
              icon: Icons.height_outlined,
              title: context.l10n.text('弹幕显示区域'),
              value: preferences.danmakuArea,
              choices: const [
                CoveSettingsChoice(value: .25, label: '25%'),
                CoveSettingsChoice(value: .5, label: '50%'),
                CoveSettingsChoice(value: .66, label: '66%'),
                CoveSettingsChoice(value: .82, label: '82%'),
                CoveSettingsChoice(value: 1, label: '100%'),
              ],
              onSelected: preferences.setDanmakuArea,
            ),
            CoveSettingsSliderTile(
              icon: Icons.view_stream_outlined,
              title: context.l10n.text('滚动弹幕最大行数'),
              value: preferences.danmakuScrollMaxRows.toDouble(),
              min: 0,
              max: 20,
              divisions: 20,
              valueLabel: preferences.danmakuScrollMaxRows == 0
                  ? context.l10n.text('自动')
                  : '${preferences.danmakuScrollMaxRows}',
              onChanged: (value) =>
                  preferences.setDanmakuScrollMaxRows(value.round()),
            ),
            CoveSettingsSliderTile(
              icon: Icons.vertical_align_top_outlined,
              title: context.l10n.text('顶部弹幕最大行数'),
              value: preferences.danmakuTopMaxRows.toDouble(),
              min: 0,
              max: 20,
              divisions: 20,
              valueLabel: preferences.danmakuTopMaxRows == 0
                  ? context.l10n.text('自动')
                  : '${preferences.danmakuTopMaxRows}',
              onChanged: (value) =>
                  preferences.setDanmakuTopMaxRows(value.round()),
            ),
            CoveSettingsSliderTile(
              icon: Icons.vertical_align_bottom_outlined,
              title: context.l10n.text('底部弹幕最大行数'),
              value: preferences.danmakuBottomMaxRows.toDouble(),
              min: 0,
              max: 20,
              divisions: 20,
              valueLabel: preferences.danmakuBottomMaxRows == 0
                  ? context.l10n.text('自动')
                  : '${preferences.danmakuBottomMaxRows}',
              onChanged: (value) =>
                  preferences.setDanmakuBottomMaxRows(value.round()),
            ),
            CoveSettingsSliderTile(
              icon: Icons.slow_motion_video_outlined,
              title: context.l10n.text('弹幕滚动速度'),
              value: 8 / preferences.danmakuDuration,
              min: .5,
              max: 2,
              divisions: 150,
              valueLabel:
                  '${(8 / preferences.danmakuDuration).toStringAsFixed(2)}x',
              onChanged: (value) => preferences.setDanmakuDuration(8 / value),
            ),
            CoveSettingsSliderTile(
              icon: Icons.opacity_outlined,
              title: context.l10n.text('透明度'),
              value: preferences.danmakuOpacity,
              min: 0,
              max: 1,
              divisions: 100,
              valueLabel: '${(preferences.danmakuOpacity * 100).round()}%',
              onChanged: (value) => preferences.setDanmakuOpacity(value),
            ),
            CoveSettingsSwitchTile(
              icon: Icons.format_bold_outlined,
              title: context.l10n.text('粗体'),
              value: preferences.danmakuBold,
              onChanged: preferences.setDanmakuBold,
            ),
            CoveSettingsChoiceTile<double>(
              icon: Icons.border_color_outlined,
              title: context.l10n.text('弹幕描边'),
              value: preferences.danmakuStrokeWidth,
              choices: const [
                CoveSettingsChoice(value: 0, label: '0'),
                CoveSettingsChoice(value: 1, label: '1'),
                CoveSettingsChoice(value: 1.5, label: '1.5'),
                CoveSettingsChoice(value: 2, label: '2'),
                CoveSettingsChoice(value: 3, label: '3'),
              ],
              onSelected: preferences.setDanmakuStrokeWidth,
            ),
            CoveSettingsSliderTile(
              icon: Icons.format_line_spacing_outlined,
              title: context.l10n.text('弹幕行高'),
              value: preferences.danmakuLineHeight,
              min: 1,
              max: 2.5,
              divisions: 150,
              valueLabel:
                  '${preferences.danmakuLineHeight.toStringAsFixed(2)}x',
              onChanged: (value) => preferences.setDanmakuLineHeight(value),
            ),
            CoveSettingsChoiceTile<double>(
              icon: Icons.blur_on_outlined,
              title: context.l10n.text('弹幕阴影'),
              value: preferences.danmakuShadow,
              choices: const [
                CoveSettingsChoice(value: 0, label: '0'),
                CoveSettingsChoice(value: 1, label: '1'),
                CoveSettingsChoice(value: 2, label: '2'),
                CoveSettingsChoice(value: 3, label: '3'),
                CoveSettingsChoice(value: 4, label: '4'),
              ],
              onSelected: preferences.setDanmakuShadow,
            ),
            CoveSettingsSwitchTile(
              icon: Icons.crop_free_outlined,
              title: context.l10n.text('弹幕可显示在黑边上'),
              value: preferences.danmakuOnBlackBars,
              onChanged: preferences.setDanmakuOnBlackBars,
            ),
            CoveSettingsSwitchTile(
              icon: Icons.layers_clear_outlined,
              title: context.l10n.text('防止弹幕重叠'),
              value: preferences.danmakuAvoidOverlap,
              onChanged: preferences.setDanmakuAvoidOverlap,
            ),
          ],
        ),
        CoveSettingsSection(
          title: context.l10n.text('类型过滤'),
          children: [
            CoveSettingsSwitchTile(
              icon: Icons.sync_alt_outlined,
              title: context.l10n.text('滚动弹幕'),
              value: preferences.danmakuShowScroll,
              onChanged: preferences.setDanmakuShowScroll,
            ),
            CoveSettingsSwitchTile(
              icon: Icons.vertical_align_top_outlined,
              title: context.l10n.text('顶部弹幕'),
              value: preferences.danmakuShowTop,
              onChanged: preferences.setDanmakuShowTop,
            ),
            CoveSettingsSwitchTile(
              icon: Icons.vertical_align_bottom_outlined,
              title: context.l10n.text('底部弹幕'),
              value: preferences.danmakuShowBottom,
              onChanged: preferences.setDanmakuShowBottom,
            ),
          ],
        ),
        CoveSettingsSection(
          title: context.l10n.text('内容'),
          children: [
            CoveSettingsSwitchTile(
              icon: Icons.show_chart_outlined,
              title: context.l10n.text('弹幕热力图'),
              value: preferences.danmakuHeatmapEnabled,
              onChanged: preferences.setDanmakuHeatmapEnabled,
            ),
            if (preferences.danmakuHeatmapEnabled)
              CoveSettingsChoiceTile<DanmakuHeatmapStyle>(
                icon: Icons.stacked_line_chart_outlined,
                title: context.l10n.text('热力图显示形式'),
                value: preferences.playerUiPreferences.danmakuHeatmapStyle,
                choices: [
                  CoveSettingsChoice(
                    value: DanmakuHeatmapStyle.area,
                    label: context.l10n.text('面积'),
                  ),
                  CoveSettingsChoice(
                    value: DanmakuHeatmapStyle.line,
                    label: context.l10n.text('曲线'),
                  ),
                  CoveSettingsChoice(
                    value: DanmakuHeatmapStyle.bars,
                    label: context.l10n.text('柱形'),
                  ),
                ],
                onSelected: (value) => preferences.setPlayerUiPreferences(
                  preferences.playerUiPreferences.copyWith(
                    danmakuHeatmapStyle: value,
                  ),
                ),
              ),
            CoveSettingsSwitchTile(
              icon: Icons.bookmark_outline,
              title: context.l10n.text('记住弹幕来源'),
              subtitle: context.l10n.text('记住手动匹配和每部影片的弹幕轨道开关'),
              value: preferences.playerUiPreferences.rememberDanmakuSources,
              onChanged: (value) => preferences.setPlayerUiPreferences(
                preferences.playerUiPreferences.copyWith(
                  rememberDanmakuSources: value,
                ),
              ),
            ),
            CoveSettingsSwitchTile(
              icon: Icons.translate_outlined,
              title: context.l10n.text('繁体转简体'),
              value: preferences.danmakuConvertToSimplified,
              onChanged: preferences.setDanmakuConvertToSimplified,
            ),
            CoveSettingsSwitchTile(
              icon: Icons.merge_type_outlined,
              title: context.l10n.text('合并重复弹幕'),
              value: preferences.danmakuMergeDuplicates,
              onChanged: preferences.setDanmakuMergeDuplicates,
            ),
            CoveSettingsTile(
              icon: Icons.block_outlined,
              title: context.l10n.text('屏蔽规则'),
              description: preferences.danmakuFilterRules.isEmpty
                  ? context.l10n.text('未设置')
                  : context.l10n.format('{count} 个', {
                      'count': preferences.danmakuFilterRules.length,
                    }),
              onTap: () => _editBlockedWords(context, preferences),
            ),
            CoveSettingsTile(
              icon: Icons.av_timer_outlined,
              title: context.l10n.text('时间偏移'),
              value: _timeOffsetLabel(
                preferences.danmakuTimeOffsetMilliseconds,
              ),
              onTap: () => showDanmakuTimeOffsetEditor(context, preferences),
            ),
          ],
        ),
        CoveSettingsSection(
          title: context.l10n.text('弹幕来源'),
          children: [
            CoveSettingsChoiceTile<DanmakuMatchPolicy>(
              icon: Icons.manage_search_outlined,
              title: context.l10n.text('匹配策略'),
              value: preferences.danmakuMatchPolicy,
              choices: [
                CoveSettingsChoice(
                  value: DanmakuMatchPolicy.automatic,
                  label: context.l10n.text('自动匹配'),
                ),
                CoveSettingsChoice(
                  value: DanmakuMatchPolicy.ask,
                  label: context.l10n.text('每次询问'),
                ),
                CoveSettingsChoice(
                  value: DanmakuMatchPolicy.manualOnly,
                  label: context.l10n.text('仅手动匹配'),
                ),
              ],
              onSelected: preferences.setDanmakuMatchPolicy,
            ),
            CoveSettingsTile(
              icon: Icons.dns_outlined,
              title: context.l10n.text('弹幕 API URL'),
              value: preferences.danmuApiEndpoints.isEmpty
                  ? context.l10n.text('未配置')
                  : context.l10n.format('{count} 个', {
                      'count': preferences.danmuApiEndpoints.length,
                    }),
              onTap: () => Navigator.of(context).push(
                CoveRoute<void>(
                  preference: preferences.motionPreference,
                  pageTransition: preferences.pageTransition,
                  builder: (_) =>
                      DanmuApiEndpointsPage(preferences: preferences),
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  static Future<void> _editBlockedWords(
    BuildContext context,
    AppPreferences preferences,
  ) async {
    await showDanmakuFilterRulesEditor(context, preferences);
  }

  static String _timeOffsetLabel(int value) {
    if (value == 0) return '0 s';
    final seconds = value / 1000;
    return '${seconds > 0 ? '+' : ''}${seconds.toStringAsFixed(1)} s';
  }
}

class DanmuApiEndpointsPage extends StatefulWidget {
  const DanmuApiEndpointsPage({super.key, required this.preferences});

  final AppPreferences preferences;

  @override
  State<DanmuApiEndpointsPage> createState() => _DanmuApiEndpointsPageState();
}

class _DanmuApiEndpointsPageState extends State<DanmuApiEndpointsPage> {
  AppPreferences get preferences => widget.preferences;

  Future<void> _addEndpoint() async {
    final endpoint = await _showEditor();
    if (!mounted || endpoint == null) return;
    await preferences.setDanmuApiEndpoints([
      ...preferences.danmuApiEndpoints,
      endpoint,
    ]);
  }

  Future<void> _editEndpoint(int index) async {
    final endpoints = preferences.danmuApiEndpoints;
    final endpoint = await _showEditor(initial: endpoints[index]);
    if (!mounted || endpoint == null) return;
    final updated = [...endpoints]..[index] = endpoint;
    await preferences.setDanmuApiEndpoints(updated);
  }

  Future<DanmuApiEndpoint?> _showEditor({DanmuApiEndpoint? initial}) {
    if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
      return showCoveAdaptiveSheet<DanmuApiEndpoint>(
        context,
        builder: (_) => _DanmuApiEndpointEditor(initial: initial),
      );
    }
    return showCoveDialog<DanmuApiEndpoint>(
      context,
      useBackdropBlur: true,
      builder: (_) => _DanmuApiEndpointEditor(initial: initial),
    );
  }

  Future<void> _removeEndpoint(int index) async {
    final endpoint = preferences.danmuApiEndpoints[index];
    final confirmed = await showCoveConfirmationDialog(
      context,
      title: context.l10n.text('移除弹幕 API'),
      message: context.l10n.format('移除“{name}”后，播放器将不再请求此地址。', {
        'name': endpoint.displayName,
      }),
      confirmLabel: context.l10n.text('移除'),
      icon: Icons.delete_outline,
    );
    if (!mounted || !confirmed) return;
    final endpoints = [...preferences.danmuApiEndpoints]..removeAt(index);
    await preferences.setDanmuApiEndpoints(endpoints);
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    final endpoints = [...preferences.danmuApiEndpoints];
    final moved = endpoints.removeAt(oldIndex);
    endpoints.insert(newIndex, moved);
    await preferences.setDanmuApiEndpoints(endpoints);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: preferences,
    builder: (context, _) {
      final endpoints = preferences.danmuApiEndpoints;
      final isCupertino =
          CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
      final addAction = endpoints.length >= AppPreferences.maxDanmuApiEndpoints
          ? null
          : _addEndpoint;
      return CoveSettingsPage(
        title: context.l10n.text('弹幕 API URL'),
        actions: [
          if (isCupertino)
            Semantics(
              button: true,
              label: context.l10n.text('添加弹幕 API'),
              child: CoveIconButton(
                onPressed: addAction,
                icon: const Icon(cupertino.CupertinoIcons.plus),
              ),
            )
          else
            IconButton(
              tooltip: context.l10n.text('添加弹幕 API'),
              onPressed: addAction,
              icon: const Icon(Icons.add_rounded),
            ),
        ],
        children: [
          CoveSettingsSection(
            title: context.l10n.text('已配置地址'),
            children: [
              if (endpoints.isEmpty)
                CoveSettingsTile(
                  icon: Icons.dns_outlined,
                  title: context.l10n.text('暂无弹幕 API'),
                  value: context.l10n.text('添加'),
                  onTap: _addEndpoint,
                )
              else
                ReorderableListView.builder(
                  shrinkWrap: true,
                  primary: false,
                  buildDefaultDragHandles: false,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: endpoints.length,
                  onReorderItem: _reorder,
                  itemBuilder: (context, index) {
                    final endpoint = endpoints[index];
                    return CoveSettingsTile(
                      key: ValueKey(endpoint.baseUrl),
                      icon: Icons.dns_outlined,
                      title: endpoint.displayName,
                      description: endpoint.baseUrl,
                      value: endpoint.enabled
                          ? context.l10n.text('已启用')
                          : context.l10n.text('已停用'),
                      onTap: () => _editEndpoint(index),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isCupertino)
                            Semantics(
                              button: true,
                              label: context.l10n.text('移除'),
                              child: CoveIconButton(
                                onPressed: () => _removeEndpoint(index),
                                icon: const Icon(cupertino.CupertinoIcons.delete),
                              ),
                            )
                          else
                            IconButton(
                              tooltip: context.l10n.text('移除'),
                              onPressed: () => _removeEndpoint(index),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ReorderableDragStartListener(
                            index: index,
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Icon(
                                isCupertino
                                    ? cupertino.CupertinoIcons.line_horizontal_3
                                    : Icons.drag_handle_rounded,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        ],
      );
    },
  );
}

class _DanmuApiEndpointEditor extends StatefulWidget {
  const _DanmuApiEndpointEditor({this.initial});

  final DanmuApiEndpoint? initial;

  @override
  State<_DanmuApiEndpointEditor> createState() =>
      _DanmuApiEndpointEditorState();
}

class _DanmuApiEndpointEditorState extends State<_DanmuApiEndpointEditor> {
  late final TextEditingController _name;
  late final TextEditingController _url;
  late final TextEditingController _appId;
  late final TextEditingController _appSecret;
  late bool _enabled;
  var _testing = false;
  String? _testResult;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _name = TextEditingController(text: initial?.name ?? '');
    _url = TextEditingController(text: initial?.baseUrl ?? '');
    _appId = TextEditingController(text: initial?.appId ?? '');
    _appSecret = TextEditingController(text: initial?.appSecret ?? '');
    _enabled = initial?.enabled ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _appId.dispose();
    _appSecret.dispose();
    super.dispose();
  }

  DanmuApiEndpoint? get _endpoint => DanmuApiEndpoint.tryParse(
    name: _name.text,
    baseUrl: _url.text,
    enabled: _enabled,
    appId: _appId.text,
    appSecret: _appSecret.text,
  );

  void _showTestResult(String message, {bool success = false}) {
    if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
      showCoveFeedback(
        context,
        context.l10n.text(message),
        severity: success
            ? CoveFeedbackSeverity.success
            : CoveFeedbackSeverity.error,
      );
    } else {
      setState(() => _testResult = message);
    }
  }

  Future<void> _test() async {
    final endpoint = _endpoint;
    if (endpoint == null) {
      _showTestResult('请输入有效的 http 或 https 基础地址');
      return;
    }
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final client = DanmuApiClient();
    try {
      await client.test(endpoint);
      if (mounted) _showTestResult('连接成功', success: true);
    } on DanmuApiException catch (error) {
      if (mounted) _showTestResult(error.message);
    } on Object {
      if (mounted) _showTestResult('无法连接到弹幕 API');
    } finally {
      client.close();
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCupertino =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    final help = context.l10n.text('基础地址可包含部署时的 token 路径，不要填入查询参数或账号密码。');
    final content = CoveModalSheetContent(
        title: context.l10n.text(
          widget.initial == null ? '添加弹幕 API' : '编辑弹幕 API',
        ),
        subtitle: isCupertino ? null : help,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isCupertino) ...[
              Text(help, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 16),
            ],
            CoveTextField(
              controller: _name,
              label: context.l10n.text('名称（可选）'),
              placeholder: context.l10n.text('例如：家庭弹幕服务'),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 16),
            CoveTextField(
              controller: _url,
              label: context.l10n.text('基础地址'),
              placeholder: 'https://danmu.example/87654321',
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              enableSuggestions: false,
            ),
            const SizedBox(height: 12),
            CoveTextField(
              controller: _appId,
              label: context.l10n.text('AppId（弹弹Play 可选）'),
              placeholder: context.l10n.text('普通 danmu_api 可留空'),
              textInputAction: TextInputAction.next,
              autocorrect: false,
              enableSuggestions: false,
            ),
            const SizedBox(height: 12),
            CoveTextField(
              controller: _appSecret,
              label: context.l10n.text('AppSecret（弹弹Play 可选）'),
              placeholder: context.l10n.text('普通 danmu_api 可留空'),
              textInputAction: TextInputAction.done,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: Text(context.l10n.text('启用此地址'))),
                CoveSwitch(
                  value: _enabled,
                  label: context.l10n.text('启用此地址'),
                  onChanged: (value) => setState(() => _enabled = value),
                ),
              ],
            ),
            if (_testResult != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  context.l10n.text(_testResult!),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: _testResult == '连接成功'
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
          ],
        ),
        footer: Row(
          children: [
            CoveButton(
              tone: CoveButtonTone.text,
              onPressed: _testing ? null : _test,
              child: _testing
                  ? SizedBox.square(
                      dimension: 18,
                      child: isCupertino
                          ? const cupertino.CupertinoActivityIndicator(
                              radius: 9,
                            )
                          : const CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(context.l10n.text('测试')),
            ),
            const Spacer(),
            CoveButton(
              tone: CoveButtonTone.text,
              onPressed: () => Navigator.of(context).pop(),
              child: Text(context.l10n.text('取消')),
            ),
            const SizedBox(width: 8),
            CoveButton(
              onPressed: () {
                final endpoint = _endpoint;
                if (endpoint == null) {
                  _showTestResult('请输入有效的 http 或 https 基础地址');
                  return;
                }
                Navigator.of(context).pop(endpoint);
              },
              child: Text(context.l10n.text('保存')),
            ),
          ],
        ),
      );
    if (isCupertino) return content;
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: content,
      ),
    );
  }
}
