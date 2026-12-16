import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_settings.dart';
import '../../core/diagnostics/crash_report.dart';
import '../../core/diagnostics/crash_reporter.dart';
import '../../core/diagnostics/diagnostic_export.dart';
import 'runtime_diagnostics_page.dart';
import 'network_diagnostics_page.dart';
import '../servers/session_controller.dart';

class DiagnosticsCenterPage extends StatefulWidget {
  const DiagnosticsCenterPage({
    super.key,
    this.reporter,
    required this.sessionController,
  });

  final CrashReporter? reporter;
  final SessionController sessionController;

  @override
  State<DiagnosticsCenterPage> createState() => _DiagnosticsCenterPageState();
}

class _DiagnosticsCenterPageState extends State<DiagnosticsCenterPage> {
  late final CrashReporter _reporter;

  @override
  void initState() {
    super.initState();
    _reporter = widget.reporter ?? CrashReporter.instance;
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _reporter,
    builder: (context, _) {
      final reports = _reporter.reports;
      return CoveSettingsPage(
        title: context.l10n.text('诊断中心'),
        children: [
          CoveSettingsSection(
            children: [
              CoveSettingsTile(
                icon: Icons.network_check_rounded,
                title: context.l10n.text('网络诊断'),
                description: context.l10n.text('分阶段检查当前服务器连接'),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => NetworkDiagnosticsPage(
                      sessionController: widget.sessionController,
                    ),
                  ),
                ),
              ),
              CoveSettingsTile(
                icon: Icons.article_outlined,
                title: context.l10n.text('运行日志'),
                description: context.l10n.text('筛选、复制、导出运行日志与支持包'),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const RuntimeDiagnosticsPage(),
                  ),
                ),
              ),
              CoveSettingsTile(
                icon: Icons.bug_report_outlined,
                title: context.l10n.text('本地崩溃报告'),
                description: reports.isEmpty
                    ? context.l10n.text('没有崩溃报告')
                    : context.l10n.format('本地报告（{count}）', {
                        'count': reports.length,
                      }),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const CrashDiagnosticsPage(),
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
}

class CrashDiagnosticsPage extends StatefulWidget {
  const CrashDiagnosticsPage({super.key, this.reporter});

  final CrashReporter? reporter;

  @override
  State<CrashDiagnosticsPage> createState() => _CrashDiagnosticsPageState();
}

class _CrashDiagnosticsPageState extends State<CrashDiagnosticsPage> {
  late final CrashReporter _reporter;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _reporter = widget.reporter ?? CrashReporter.instance;
    _reporter.recordBreadcrumb(CrashBreadcrumbKind.settingsOpened);
    unawaited(_reporter.markReviewed());
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _reporter,
    builder: (context, _) {
      final reports = _reporter.reports;
      return CoveSettingsPage(
        title: context.l10n.text('本地崩溃报告'),
        children: [
          CoveSettingsSection(
            title: context.l10n.format('本地报告（{count}）', {
              'count': reports.length,
            }),
            children: [
              if (reports.isEmpty)
                CoveSettingsTile(
                  icon: Icons.check_circle_outline,
                  title: context.l10n.text('没有崩溃报告'),
                )
              else ...[
                for (final report in reports)
                  CoveSettingsTile(
                    key: ValueKey('crash-report-${report.id}'),
                    icon: Icons.bug_report_outlined,
                    title: _formatDateTime(report.occurredAt.toLocal()),
                    description: report.exceptionType,
                    value: context.l10n.text(_sourceLabel(report.source)),
                    onTap: () => _openReport(report),
                  ),
                CoveSettingsTile(
                  icon: Icons.copy_all_outlined,
                  title: context.l10n.text('复制全部报告'),
                  enabled: !_busy,
                  onTap: _busy ? null : _copyAll,
                ),
                CoveSettingsTile(
                  icon: Icons.save_alt_outlined,
                  title: context.l10n.text('导出报告'),
                  enabled: !_busy,
                  onTap: _busy ? null : _export,
                ),
                CoveSettingsTile(
                  icon: Icons.delete_outline,
                  title: context.l10n.text('清除全部报告'),
                  enabled: !_busy,
                  onTap: _busy ? null : _clearAll,
                ),
              ],
            ],
          ),
          CoveSettingsSection(
            title: context.l10n.text('匿名上报'),
            children: [
              CoveSettingsSwitchTile(
                icon: Icons.cloud_upload_outlined,
                title: context.l10n.text('匿名崩溃报告'),
                description: context.l10n.text(_remoteStatus),
                value: _reporter.remoteEnabled,
                enabled: !_busy && _reporter.remoteAvailable,
                onChanged: _setRemoteEnabled,
              ),
            ],
          ),
        ],
      );
    },
  );

  String get _remoteStatus {
    if (!_reporter.remoteConfigured) return '未配置接收服务';
    if (!_reporter.remoteAvailable) return '仅正式版可用';
    return _reporter.remoteEnabled ? '已开启' : '已关闭';
  }

  Future<void> _setRemoteEnabled(bool enabled) async {
    setState(() => _busy = true);
    final changed = await _reporter.setRemoteEnabled(enabled);
    if (!mounted) return;
    setState(() => _busy = false);
    showCoveFeedback(
      context,
      context.l10n.text(
        changed
            ? enabled
                  ? '匿名崩溃报告已开启'
                  : '匿名崩溃报告已关闭'
            : '无法更改匿名上报设置',
      ),
      severity: changed
          ? CoveFeedbackSeverity.success
          : CoveFeedbackSeverity.error,
    );
  }

  Future<void> _copyAll() async {
    setState(() => _busy = true);
    try {
      await Clipboard.setData(ClipboardData(text: _reporter.exportPlainText()));
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('崩溃报告已复制'),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('无法访问剪贴板'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final fileName =
          'CovePlayer-crash-reports-${DateTime.now().millisecondsSinceEpoch}.txt';
      final content = _reporter.exportPlainText();
      final saved = await exportDiagnosticText(
        fileName: fileName,
        content: content,
      );
      if (saved && mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('崩溃报告已导出'),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('导出崩溃报告失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearAll() async {
    final confirmed = await showCoveConfirmationDialog(
      context,
      title: context.l10n.text('清除全部报告'),
      message: context.l10n.text('清除后无法恢复，远程上报设置不会改变。'),
      confirmLabel: context.l10n.text('清除'),
      icon: Icons.delete_outline,
    );
    if (!confirmed || !mounted) return;
    _reporter.clearReports();
    showCoveFeedback(
      context,
      context.l10n.text('崩溃报告已清除'),
      severity: CoveFeedbackSeverity.success,
    );
  }

  void _openReport(CrashReport report) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _CrashReportDetailPage(report: report),
      ),
    );
  }
}

class _CrashReportDetailPage extends StatelessWidget {
  const _CrashReportDetailPage({required this.report});

  final CrashReport report;

  @override
  Widget build(BuildContext context) => CoveSettingsPage(
    title: context.l10n.text('崩溃报告'),
    actions: [
      IconButton(
        tooltip: context.l10n.text('复制报告'),
        icon: const Icon(Icons.copy_outlined),
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: report.toPlainText()));
          if (context.mounted) {
            showCoveFeedback(
              context,
              context.l10n.text('崩溃报告已复制'),
              severity: CoveFeedbackSeverity.success,
            );
          }
        },
      ),
    ],
    children: [
      CoveSettingsSection(
        title: context.l10n.text('报告信息'),
        children: [
          CoveSettingsTile(
            icon: Icons.schedule_outlined,
            title: context.l10n.text('发生时间'),
            value: _formatDateTime(report.occurredAt.toLocal()),
          ),
          CoveSettingsTile(
            icon: Icons.source_outlined,
            title: context.l10n.text('来源'),
            value: context.l10n.text(_sourceLabel(report.source)),
          ),
          CoveSettingsTile(
            icon: Icons.error_outline,
            title: context.l10n.text('异常类型'),
            value: report.exceptionType,
          ),
        ],
      ),
      CoveSettingsSection(
        title: context.l10n.text('脱敏报告内容'),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: SelectableText(
              report.toPlainText(),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(fontFamily: 'monospace', height: 1.45),
            ),
          ),
        ],
      ),
    ],
  );
}

String _sourceLabel(CrashReportSource source) => switch (source) {
  CrashReportSource.flutterFramework => 'Flutter 界面异常',
  CrashReportSource.platformDispatcher => 'Flutter 异步异常',
  CrashReportSource.zone => 'Dart 异步异常',
  CrashReportSource.androidUncaught => 'Android 原生异常',
  CrashReportSource.androidExitReason => 'Android 系统退出记录',
  CrashReportSource.windowsExitReason => 'Windows 原生退出记录',
};

String _formatDateTime(DateTime value) {
  String twoDigits(int number) => number.toString().padLeft(2, '0');
  return '${value.year}-${twoDigits(value.month)}-${twoDigits(value.day)} '
      '${twoDigits(value.hour)}:${twoDigits(value.minute)}:${twoDigits(value.second)}';
}
