import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app/cove_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import 'server_setup_models.dart';
import 'server_setup_service.dart';
import 'session_controller.dart';

class ServerSetupPage extends StatefulWidget {
  const ServerSetupPage({super.key, required this.sessionController});

  final SessionController sessionController;

  @override
  State<ServerSetupPage> createState() => _ServerSetupPageState();
}

class _ServerSetupPageState extends State<ServerSetupPage>
    with WidgetsBindingObserver {
  final _service = ServerSetupService.shared;
  Timer? _clock;
  var _starting = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _service.addListener(_onChanged);
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _service.status == ServerSetupStatus.waiting) {
        setState(() {});
      }
    });
    unawaited(_start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _service.removeListener(_onChanged);
    _clock?.cancel();
    if (_service.status != ServerSetupStatus.importing) {
      unawaited(_service.stop());
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed &&
        _service.status == ServerSetupStatus.waiting) {
      unawaited(_service.stop());
    }
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _start() async {
    setState(() => _starting = true);
    try {
      await _service.start(
        widget.sessionController.importBatch,
        widget.sessionController.importTransferredSessions,
      );
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          '无法启动手机配置，请检查网络与防火墙设置',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _copyAddress() async {
    final uri = _service.pairingUri;
    if (uri == null) return;
    await Clipboard.setData(ClipboardData(text: uri.toString()));
    if (mounted) showCoveFeedback(context, '配置地址已复制');
  }

  int get _remainingSeconds {
    final expiresAt = _service.expiresAt;
    if (expiresAt == null) return 0;
    return expiresAt.difference(DateTime.now()).inSeconds.clamp(0, 300);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _service.status != ServerSetupStatus.importing,
      child: CovePageScaffold(
        title: '用手机添加服务器',
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(CoveDesign.space24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: _buildContent(context),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    if (_starting) {
      return const Center(child: CircularProgressIndicator());
    }
    return switch (_service.status) {
      ServerSetupStatus.waiting => _waitingContent(context),
      ServerSetupStatus.importing => _messageCard(
        icon: Icons.sync_rounded,
        title: '正在验证服务器',
        message: '请保持此页面打开，完成后会显示每台服务器的结果。',
        progress: true,
      ),
      ServerSetupStatus.completed => _resultsContent(context),
      ServerSetupStatus.expired => _restartContent(
        title: '二维码已失效',
        message: '配置二维码仅在 5 分钟内有效。',
      ),
      ServerSetupStatus.failed => _restartContent(
        title: '无法完成手机配置',
        message: _service.lastError ?? '请检查网络后重试。',
      ),
      ServerSetupStatus.idle => _restartContent(
        title: '配置已停止',
        message: '重新开始后会生成新的二维码。',
      ),
    };
  }

  Widget _waitingContent(BuildContext context) {
    final uri = _service.pairingUri!;
    final minutes = _remainingSeconds ~/ 60;
    final seconds = _remainingSeconds % 60;
    return Column(
      children: [
        Text(
          '使用同一家庭局域网中的手机扫描二维码',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Text(
          '可以直接转移手机 CovePlayer 中已登录的服务器，也可以手动填写。',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 24),
        CoveCard(
          padding: const EdgeInsets.all(18),
          child: ColoredBox(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: QrImageView(
                data: uri.toString(),
                size: 280,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: Colors.black,
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: Colors.black,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        SelectableText(
          uri.toString(),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        Text(
          '有效时间 $minutes:${seconds.toString().padLeft(2, '0')}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (_service.discoveredServers.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('已发现 ${_service.discoveredServers.length} 台局域网媒体服务器'),
        ],
        const SizedBox(height: 20),
        CoveButton(
          tone: CoveButtonTone.outlined,
          icon: const Icon(Icons.copy_rounded),
          onPressed: _copyAddress,
          child: const Text('复制地址'),
        ),
        const SizedBox(height: 18),
        Text(
          '此功能会传输服务器登录令牌，仅在可信的家庭局域网中使用。',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _resultsContent(BuildContext context) {
    final successes = _service.results
        .where((result) => result.isSuccess)
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '已添加 $successes 台，${_service.results.length - successes} 台失败',
          style: Theme.of(context).textTheme.headlineSmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        CoveCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var index = 0; index < _service.results.length; index++) ...[
                _resultTile(_service.results[index]),
                if (index != _service.results.length - 1)
                  const Divider(height: 1),
              ],
            ],
          ),
        ),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CoveButton(
              tone: CoveButtonTone.outlined,
              onPressed: _start,
              child: const Text('继续添加'),
            ),
            const SizedBox(width: 12),
            CoveButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('完成'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _resultTile(ServerSetupResult result) {
    return ListTile(
      leading: Icon(
        result.isSuccess ? Icons.check_circle_rounded : Icons.error_rounded,
        color: result.isSuccess
            ? Colors.green
            : Theme.of(context).colorScheme.error,
      ),
      title: Text(result.url, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        result.isSuccess
            ? '${result.username} · ${result.kind.name}'
            : result.error ?? '添加失败',
      ),
    );
  }

  Widget _restartContent({required String title, required String message}) {
    return _messageCard(
      icon: Icons.phonelink_erase_rounded,
      title: title,
      message: message,
      action: CoveButton(onPressed: _start, child: const Text('重新开始')),
    );
  }

  Widget _messageCard({
    required IconData icon,
    required String title,
    required String message,
    bool progress = false,
    Widget? action,
  }) {
    return CoveCard(
      child: Column(
        children: [
          if (progress)
            const SizedBox.square(
              dimension: 48,
              child: CircularProgressIndicator(strokeWidth: 4),
            )
          else
            Icon(icon, size: 56),
          const SizedBox(height: 18),
          Text(title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 20), action],
        ],
      ),
    );
  }
}
