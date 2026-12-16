import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_settings.dart';
import '../../core/diagnostics/crash_reporter.dart';
import '../../core/diagnostics/diagnostic_export.dart';
import '../../core/diagnostics/runtime_diagnostic_log.dart';
import '../player/playback_inspector.dart';
import '../../ui/apple_material.dart';
import 'home_artwork_palette.dart';

class RuntimeDiagnosticsPage extends StatefulWidget {
  const RuntimeDiagnosticsPage({super.key, this.log, this.reporter});

  final RuntimeDiagnosticLog? log;
  final CrashReporter? reporter;

  @override
  State<RuntimeDiagnosticsPage> createState() => _RuntimeDiagnosticsPageState();
}

class _RuntimeDiagnosticsPageState extends State<RuntimeDiagnosticsPage> {
  late final RuntimeDiagnosticLog _log;
  late final CrashReporter _reporter;
  var _level = 'all';
  var _category = 'all';
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _log = widget.log ?? RuntimeDiagnosticLog.instance;
    _reporter = widget.reporter ?? CrashReporter.instance;
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([
      _log,
      AppleMaterialDiagnostics.snapshots,
      AppleMaterialDiagnostics.frameTracing,
      AppleHomeArtworkDiagnostics.latest,
    ]),
    builder: (context, _) {
      final events = _visibleEvents;
      return CoveSettingsPage(
        title: context.l10n.text('运行日志'),
        children: [
          CoveSettingsSection(
            children: [
              CoveSettingsSwitchTile(
                icon: Icons.bolt_outlined,
                title: context.l10n.text('增强日志模式'),
                description: _enhancedDescription(context),
                value: _log.enhancedLogging,
                onChanged: _busy ? null : _setEnhancedLogging,
              ),
            ],
          ),
          if (AppleMaterialDiagnostics.snapshots.value.isNotEmpty ||
              AppleHomeArtworkDiagnostics.latest.value != null)
            CoveSettingsSection(
              title: 'Apple 展示诊断（当前快照）',
              children: [
                CoveSettingsTile(
                  icon: Icons.info_outline,
                  title: '不受下方日志分类或增强日志开关影响',
                  description: '仅报告本次进程已观察到的状态；候选路径不等于光学或性能通过。',
                ),
                CoveSettingsSwitchTile(
                  icon: Icons.speed_outlined,
                  title: '临时采集 Apple 滚动帧耗时',
                  description: '开启后15分钟内，每次真实纵向滚动开始采集10秒；仅内存记录，不判定性能通过。',
                  value: AppleMaterialDiagnostics.frameTracing.value,
                  onChanged: AppleMaterialDiagnostics.setFrameTracing,
                ),
                CoveSettingsTile(
                  icon: Icons.article_outlined,
                  title: '查看 Apple 专项记录',
                  description: '仅展示 Apple 材质、图片与滚动诊断，不含其它业务日志；支持完整字段查看与专项导出。',
                  onTap: _showAppleRecords,
                ),
                for (final entry
                    in AppleMaterialDiagnostics.snapshots.value.entries)
                  CoveSettingsTile(
                    icon: Icons.layers_outlined,
                    title: '材质 · ${entry.key}',
                    description: entry.value.entries
                        .map(
                          (field) => '${field.key}=${field.value ?? 'unknown'}',
                        )
                        .join('\n'),
                    onTap: () => _showAppleDetails(
                      'Apple · ${entry.key}',
                      entry.value.entries
                          .map(
                            (field) =>
                                '${field.key}=${field.value ?? 'unknown'}',
                          )
                          .join('\n'),
                    ),
                  ),
                if (AppleHomeArtworkDiagnostics.latest.value
                    case final artwork?)
                  CoveSettingsTile(
                    icon: Icons.image_outlined,
                    title: '图片 · ${artwork.role} · ${artwork.phase.name}',
                    description:
                        'kind=${artwork.imageKind}\n'
                        'height=${artwork.requestedHeight ?? 'unknown'}\n'
                        'backdropTag=${artwork.hasBackdropTag}\n'
                        'primaryTag=${artwork.hasPrimaryTag}\n'
                        'logoTag=${artwork.hasLogoTag}\n'
                        'elapsedMs=${artwork.elapsedMs ?? 'unknown'}',
                  ),
              ],
            ),
          CoveSettingsSection(
            title: context.l10n.text('筛选'),
            children: [
              CoveSettingsChoiceTile<String>(
                icon: Icons.flag_outlined,
                title: context.l10n.text('日志级别'),
                value: _level,
                choices: [
                  CoveSettingsChoice(
                    value: 'all',
                    label: context.l10n.text('全部'),
                  ),
                  CoveSettingsChoice(
                    value: 'info',
                    label: context.l10n.text('信息'),
                  ),
                  CoveSettingsChoice(
                    value: 'warning',
                    label: context.l10n.text('警告'),
                  ),
                  CoveSettingsChoice(
                    value: 'error',
                    label: context.l10n.text('错误'),
                  ),
                ],
                onSelected: (value) => setState(() => _level = value),
              ),
              CoveSettingsChoiceTile<String>(
                icon: Icons.category_outlined,
                title: context.l10n.text('日志分类'),
                value: _category,
                choices: [
                  CoveSettingsChoice(
                    value: 'all',
                    label: context.l10n.text('全部'),
                  ),
                  CoveSettingsChoice(
                    value: 'app',
                    label: context.l10n.text('应用'),
                  ),
                  CoveSettingsChoice(
                    value: 'network',
                    label: context.l10n.text('网络'),
                  ),
                  CoveSettingsChoice(
                    value: 'playback',
                    label: context.l10n.text('播放'),
                  ),
                  CoveSettingsChoice(
                    value: 'library',
                    label: context.l10n.text('媒体库'),
                  ),
                  CoveSettingsChoice(
                    value: 'platform',
                    label: context.l10n.text('平台'),
                  ),
                ],
                onSelected: (value) => setState(() => _category = value),
              ),
            ],
          ),
          CoveSettingsSection(
            title: context.l10n.format('日志（{count}）', {'count': events.length}),
            children: events.isEmpty
                ? [
                    CoveSettingsTile(
                      icon: Icons.check_circle_outline,
                      title: context.l10n.text('没有匹配的诊断日志'),
                    ),
                  ]
                : [
                    for (final event in events)
                      CoveSettingsTile(
                        key: ValueKey(
                          '${event.occurredAt.microsecondsSinceEpoch}-${event.event}',
                        ),
                        icon: _iconFor(event.level),
                        title: event.event,
                        description: _eventDescription(event),
                        value: context.l10n.text(_levelLabel(event.level)),
                        onTap: () => _isAppleEvent(event)
                            ? _showAppleDetails(
                                event.event,
                                _appleEventDetails(event),
                              )
                            : _copyEvent(event),
                      ),
                  ],
          ),
          CoveSettingsSection(
            title: context.l10n.text('日志操作'),
            children: [
              CoveSettingsTile(
                icon: Icons.copy_all_outlined,
                title: context.l10n.text('复制日志'),
                enabled: !_busy,
                onTap: _busy ? null : _copyLogs,
              ),
              CoveSettingsTile(
                icon: Icons.save_alt_outlined,
                title: context.l10n.text('导出日志'),
                enabled: !_busy,
                onTap: _busy ? null : _exportLogs,
              ),
              CoveSettingsTile(
                icon: Icons.inventory_2_outlined,
                title: context.l10n.text('导出完整支持包'),
                enabled: !_busy,
                onTap: _busy ? null : _exportSupportBundle,
              ),
              CoveSettingsTile(
                icon: Icons.delete_outline,
                title: context.l10n.text('清除日志'),
                enabled: !_busy,
                onTap: _busy ? null : _clearLogs,
              ),
            ],
          ),
        ],
      );
    },
  );

  List<RuntimeDiagnosticEvent> get _visibleEvents {
    final values = _log.events
        .where((event) {
          final levelMatches = _level == 'all' || event.level.name == _level;
          final categoryMatches =
              _category == 'all' || event.category.name == _category;
          return levelMatches && categoryMatches;
        })
        .toList(growable: false);
    return values.reversed.take(80).toList(growable: false);
  }

  String _enhancedDescription(BuildContext context) {
    final until = _log.enhancedUntil;
    if (until == null) return context.l10n.text('未开启');
    final minutes = until.difference(DateTime.now()).inMinutes + 1;
    return context.l10n.format('剩余 {minutes} 分钟', {
      'minutes': minutes.clamp(1, 15),
    });
  }

  Future<void> _setEnhancedLogging(bool enabled) async {
    if (enabled) {
      _log.enableEnhancedLogging();
    } else {
      _log.disableEnhancedLogging();
    }
    if (!mounted) return;
    showCoveFeedback(
      context,
      context.l10n.text(enabled ? '增强日志已开启' : '增强日志已关闭'),
      severity: CoveFeedbackSeverity.success,
    );
  }

  bool _isAppleEvent(RuntimeDiagnosticEvent event) => const {
    'apple_material_path',
    'apple_home_scroll',
    'apple_artwork_state',
    'apple_frame_window_start',
    'apple_frame_window',
  }.contains(event.event);

  String _appleEventDetails(RuntimeDiagnosticEvent event) => [
    event.occurredAt.toUtc().toIso8601String(),
    event.event,
    ...event.fields.entries.map((field) => '${field.key}=${field.value}'),
  ].join('\n');

  void _showAppleRecords() {
    final content = [
      'Apple 专项诊断（仅当前进程内存）',
      '候选路径、采样刷新率和帧耗时不等于光学或性能通过。',
      for (final entry in AppleMaterialDiagnostics.snapshots.value.entries) ...[
        '\n[${entry.key}]',
        ...entry.value.entries.map(
          (field) => '${field.key}=${field.value ?? 'unknown'}',
        ),
      ],
      for (final event in _log.events.where(_isAppleEvent))
        '\n${_appleEventDetails(event)}',
    ].join('\n');
    _showAppleDetails('Apple 专项记录', content, exportable: true);
  }

  Future<void> _showAppleDetails(
    String title,
    String content, {
    bool exportable = false,
  }) => showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      scrollable: true,
      content: SelectableText(content),
      actions: [
        if (exportable)
          TextButton(
            onPressed: _busy
                ? null
                : () {
                    Navigator.of(dialogContext).pop();
                    _exportText(
                      fileName:
                          'CovePlayer-apple-diagnostics-${DateTime.now().millisecondsSinceEpoch}.txt',
                      content: content,
                      successMessage: 'Apple 专项记录已导出',
                    );
                  },
            child: const Text('导出专项记录'),
          ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('关闭'),
        ),
      ],
    ),
  );

  Future<void> _copyEvent(RuntimeDiagnosticEvent event) async {
    try {
      await Clipboard.setData(ClipboardData(text: event.toPlainText()));
      if (!mounted) return;
      showCoveFeedback(
        context,
        context.l10n.text('日志已复制'),
        severity: CoveFeedbackSeverity.success,
      );
    } on Object {
      if (!mounted) return;
      showCoveFeedback(
        context,
        context.l10n.text('无法访问剪贴板'),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  Future<void> _copyLogs() async {
    try {
      await Clipboard.setData(ClipboardData(text: _log.exportPlainText()));
      if (!mounted) return;
      showCoveFeedback(
        context,
        context.l10n.text('日志已复制'),
        severity: CoveFeedbackSeverity.success,
      );
    } on Object {
      if (!mounted) return;
      showCoveFeedback(
        context,
        context.l10n.text('无法访问剪贴板'),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  Future<void> _exportLogs() => _exportText(
    fileName:
        'CovePlayer-runtime-diagnostics-${DateTime.now().millisecondsSinceEpoch}.txt',
    content: _log.exportPlainText(),
    successMessage: '诊断日志已导出',
  );

  Future<void> _exportSupportBundle() {
    final playback = PlaybackSupportBundle.captureForExport();
    final content = [
      'CovePlayer support bundle',
      'Generated at: ${DateTime.now().toUtc().toIso8601String()}',
      '',
      _log.exportPlainText(title: 'Runtime diagnostics'),
      '',
      playback?.toPlainText() ??
          'CovePlayer playback support bundle\nNo session recorded.',
      '',
      _reporter.exportPlainText(),
    ].join('\n');
    return _exportText(
      fileName:
          'CovePlayer-support-bundle-${DateTime.now().millisecondsSinceEpoch}.txt',
      content: content,
      successMessage: '支持包已导出',
    );
  }

  Future<void> _exportText({
    required String fileName,
    required String content,
    required String successMessage,
  }) async {
    setState(() => _busy = true);
    try {
      final saved = await exportDiagnosticText(
        fileName: fileName,
        content: content,
      );
      if (saved && mounted) {
        showCoveFeedback(
          context,
          context.l10n.text(successMessage),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('导出诊断信息失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearLogs() async {
    final confirmed = await showCoveConfirmationDialog(
      context,
      title: context.l10n.text('清除日志'),
      message: context.l10n.text('清除后无法恢复，仅影响当前运行内的诊断日志。'),
      confirmLabel: context.l10n.text('清除'),
      icon: Icons.delete_outline,
    );
    if (!confirmed || !mounted) return;
    _log.clear();
    showCoveFeedback(
      context,
      context.l10n.text('诊断日志已清除'),
      severity: CoveFeedbackSeverity.success,
    );
  }

  String _eventDescription(RuntimeDiagnosticEvent event) {
    final timestamp = event.occurredAt
        .toLocal()
        .toIso8601String()
        .split('.')
        .first;
    return timestamp;
  }

  IconData _iconFor(RuntimeDiagnosticLevel level) => switch (level) {
    RuntimeDiagnosticLevel.error => Icons.error_outline,
    RuntimeDiagnosticLevel.warning => Icons.warning_amber_outlined,
    RuntimeDiagnosticLevel.info => Icons.info_outline,
  };

  String _levelLabel(RuntimeDiagnosticLevel level) => switch (level) {
    RuntimeDiagnosticLevel.error => '错误',
    RuntimeDiagnosticLevel.warning => '警告',
    RuntimeDiagnosticLevel.info => '信息',
  };
}
