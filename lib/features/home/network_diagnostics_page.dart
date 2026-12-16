import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/cove_localizations.dart';
import '../../app/cove_settings.dart';
import '../../core/diagnostics/network_diagnostic.dart';
import '../../core/diagnostics/network_diagnostic_models.dart';
import '../servers/session_controller.dart';
import '../servers/server.dart';

class NetworkDiagnosticsPage extends StatefulWidget {
  const NetworkDiagnosticsPage({super.key, required this.sessionController});

  final SessionController sessionController;

  @override
  State<NetworkDiagnosticsPage> createState() => _NetworkDiagnosticsPageState();
}

class _NetworkDiagnosticsPageState extends State<NetworkDiagnosticsPage> {
  final Map<NetworkDiagnosticStage, NetworkDiagnosticResult> _results = {};
  Completer<void>? _abort;
  var _running = false;

  @override
  void dispose() {
    _abort?.complete();
    super.dispose();
  }

  Future<void> _run() async {
    if (_running) return;
    final abort = Completer<void>();
    _abort = abort;
    setState(() {
      _running = true;
      _results.clear();
    });
    try {
      await for (final result in runNetworkDiagnostics(
        serverBase: Uri.tryParse(
          widget.sessionController.activeServer?.url ?? '',
        ),
        userId: widget.sessionController.activeServer?.userId,
        headers: widget.sessionController.activeServer == null
            ? const {}
            : mediaServerAuthorizationHeaders(
                widget.sessionController.activeServer!,
              ),
        abortTrigger: abort.future,
      )) {
        if (!mounted || !identical(_abort, abort)) return;
        setState(() => _results[result.stage] = result);
      }
    } on Object {
      if (mounted && identical(_abort, abort)) {
        setState(
          () => _results[NetworkDiagnosticStage.network] =
              const NetworkDiagnosticResult(
                stage: NetworkDiagnosticStage.network,
                status: NetworkDiagnosticStatus.failed,
                message: '诊断未能完成，请检查设备网络状态后重试',
              ),
        );
      }
    } finally {
      if (mounted && identical(_abort, abort)) {
        setState(() {
          _running = false;
          _abort = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => CoveSettingsPage(
    title: context.l10n.text('网络诊断'),
    showCupertinoLeadingIcons: true,
    actions: [
      IconButton(
        tooltip: context.l10n.text(_running ? '诊断运行中' : '开始诊断'),
        onPressed: _running ? null : _run,
        icon: _running
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.play_arrow_rounded),
      ),
    ],
    children: [
      CoveSettingsSection(
        children: [
          for (final stage in NetworkDiagnosticStage.values)
            _NetworkDiagnosticTile(stage: stage, result: _results[stage]),
        ],
      ),
    ],
  );
}

class _NetworkDiagnosticTile extends StatelessWidget {
  const _NetworkDiagnosticTile({required this.stage, this.result});

  final NetworkDiagnosticStage stage;
  final NetworkDiagnosticResult? result;

  @override
  Widget build(BuildContext context) {
    final value = result;
    final status = value?.status;
    return CoveSettingsTile(
      icon: status == NetworkDiagnosticStatus.running
          ? Icons.sync_rounded
          : status == NetworkDiagnosticStatus.succeeded
          ? Icons.check_circle_outline_rounded
          : status == NetworkDiagnosticStatus.failed
          ? Icons.error_outline_rounded
          : status == NetworkDiagnosticStatus.unsupported
          ? Icons.info_outline_rounded
          : Icons.radio_button_unchecked_rounded,
      title: context.l10n.text(_stageLabel(stage)),
      description: context.l10n.text(value?.message ?? '等待运行'),
      value: value?.elapsed == null
          ? null
          : '${value!.elapsed!.inMilliseconds} ms',
    );
  }
}

String _stageLabel(NetworkDiagnosticStage stage) => switch (stage) {
  NetworkDiagnosticStage.network => '网络可用性',
  NetworkDiagnosticStage.resolution => '服务器地址解析',
  NetworkDiagnosticStage.connection => '服务器连接',
  NetworkDiagnosticStage.authentication => '登录会话',
  NetworkDiagnosticStage.media => '媒体接口',
};
