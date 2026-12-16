import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_modal.dart';
import '../../player/platform_channel_contract.dart';
import 'server.dart';
import 'session_controller.dart';

abstract final class ServerTransferLinkBridge {
  static const _channel = MethodChannel(
    CovePlatformChannels.serverTransferLink,
  );

  static Future<void> initialize(void Function(Uri) onLink) async {
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'open' || call.arguments is! String) return;
      final link = Uri.tryParse(call.arguments as String);
      if (link != null) onLink(link);
    });
    try {
      final raw = await _channel.invokeMethod<String>('takePendingLink');
      final link = raw == null ? null : Uri.tryParse(raw);
      if (link != null) onLink(link);
    } on MissingPluginException {
      // Other platforms do not provide the Android deep-link channel.
    }
  }
}

class ServerTransferOutcome {
  const ServerTransferOutcome({
    required this.successes,
    required this.failures,
  });

  final int successes;
  final int failures;
}

class ServerTransferLinkPage extends StatefulWidget {
  const ServerTransferLinkPage({
    super.key,
    required this.link,
    required this.sessionController,
  });

  final Uri link;
  final SessionController sessionController;

  @override
  State<ServerTransferLinkPage> createState() => _ServerTransferLinkPageState();
}

class _ServerTransferLinkPageState extends State<ServerTransferLinkPage> {
  String? _error;
  var _opened = false;

  @override
  void initState() {
    super.initState();
    widget.sessionController.addListener(_tryOpen);
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryOpen());
  }

  @override
  void dispose() {
    widget.sessionController.removeListener(_tryOpen);
    super.dispose();
  }

  void _tryOpen() {
    if (!mounted || _opened || widget.sessionController.isLoading) return;
    _opened = true;
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      final outcome = await showServerTransferDialog(
        context,
        link: widget.link,
        sessionController: widget.sessionController,
      );
      if (!mounted) return;
      if (outcome != null) {
        showCoveFeedback(
          context,
          outcome.failures == 0
              ? '已发送 ${outcome.successes} 台服务器到电视'
              : '已发送 ${outcome.successes} 台，${outcome.failures} 台验证失败',
          severity: outcome.failures == 0
              ? CoveFeedbackSeverity.success
              : CoveFeedbackSeverity.warning,
        );
      }
      Navigator.of(context).pop();
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('发送服务器到电视')),
    body: Center(
      child: _error == null
          ? const CircularProgressIndicator()
          : Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.link_off_rounded,
                    size: 48,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  const SizedBox(height: 16),
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 20),
                  CoveButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('返回'),
                  ),
                ],
              ),
            ),
    ),
  );
}

Future<ServerTransferOutcome?> showServerTransferDialog(
  BuildContext context, {
  required Uri link,
  required SessionController sessionController,
}) {
  final target = _serverTransferTarget(link);
  if (target == null) {
    return Future<ServerTransferOutcome?>.error(
      const FormatException('电视配对地址无效，请重新扫描二维码'),
    );
  }
  return showCoveDialog<ServerTransferOutcome>(
    context,
    barrierDismissible: false,
    builder: (dialogContext) => _ServerTransferDialog(
      target: target,
      servers: sessionController.servers,
    ),
  );
}

Uri? _serverTransferTarget(Uri link) {
  if (link.scheme != 'coveplayer-transfer' || link.host != 'send') return null;
  final rawTarget = link.queryParameters['target'];
  final target = rawTarget == null ? null : Uri.tryParse(rawTarget);
  if (target == null ||
      target.scheme != 'http' ||
      target.path != '/setup' ||
      target.userInfo.isNotEmpty ||
      target.fragment.isNotEmpty ||
      target.queryParameters['token']?.isNotEmpty != true ||
      !_isPrivateIpv4(target.host)) {
    return null;
  }
  return target;
}

bool _isPrivateIpv4(String host) {
  final parts = host.split('.').map(int.tryParse).toList();
  if (parts.length != 4 || parts.any((part) => part == null)) return false;
  return parts[0] == 10 ||
      (parts[0] == 172 && parts[1]! >= 16 && parts[1]! <= 31) ||
      (parts[0] == 192 && parts[1] == 168);
}

class _ServerTransferDialog extends StatefulWidget {
  const _ServerTransferDialog({required this.target, required this.servers});

  final Uri target;
  final List<Server> servers;

  @override
  State<_ServerTransferDialog> createState() => _ServerTransferDialogState();
}

class _ServerTransferDialogState extends State<_ServerTransferDialog> {
  late final Set<String> _selectedIds = {
    for (final server in widget.servers) server.id,
  };
  var _sending = false;
  String? _error;

  Future<void> _send() async {
    if (_sending || _selectedIds.isEmpty) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final token = widget.target.queryParameters['token']!;
      final endpoint = widget.target.replace(
        path: '/api/setup/sessions',
        query: null,
      );
      final selected = widget.servers
          .where((server) => _selectedIds.contains(server.id))
          .toList(growable: false);
      final response = await http
          .post(
            endpoint,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'protocolVersion': 1,
              'servers': selected.map((server) => server.toJson()).toList(),
            }),
          )
          .timeout(const Duration(minutes: 5));
      final body = jsonDecode(response.body);
      if (body is! Map) throw const FormatException('电视返回了无效结果');
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError(body['error']?.toString() ?? '电视拒绝了服务器配置');
      }
      final results = body['results'];
      if (results is! List) throw const FormatException('电视返回了无效结果');
      final successes = results
          .where((item) => item is Map && item['ok'] == true)
          .length;
      if (!mounted) return;
      Navigator.of(context).pop(
        ServerTransferOutcome(
          successes: successes,
          failures: results.length - successes,
        ),
      );
    } on Object catch (error) {
      if (!mounted) return;
      final message = switch (error) {
        TimeoutException() => '电视验证超时，请确认两台设备仍在同一局域网',
        StateError(message: final message) => message,
        _ => '无法发送到电视，请确认配对二维码仍然有效',
      };
      final cupertino =
          CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
      setState(() {
        _sending = false;
        if (!cupertino) _error = message;
      });
      if (cupertino) {
        showCoveFeedback(
          context,
          message,
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasServers = widget.servers.isNotEmpty;
    return CoveDialog(
      title: const Text('发送服务器到电视'),
      constraints: const BoxConstraints(maxWidth: 520),
      content: SizedBox(
        width: 440,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .48,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  hasServers ? '选择要转移的已登录服务器。电视验证成功后才会保存。' : '手机端还没有已登录的服务器。',
                ),
                if (hasServers) ...[
                  const SizedBox(height: 12),
                  for (final server in widget.servers)
                    CheckboxListTile(
                      value: _selectedIds.contains(server.id),
                      onChanged: _sending
                          ? null
                          : (selected) => setState(() {
                              if (selected == true) {
                                _selectedIds.add(server.id);
                              } else {
                                _selectedIds.remove(server.id);
                              }
                            }),
                      title: Text(
                        server.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${server.kind == ServerKind.emby ? 'Emby' : 'Jellyfin'} · ${server.userName} · ${server.hostName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      contentPadding: EdgeInsets.zero,
                    ),
                ],
                if (_sending) ...[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(),
                  const SizedBox(height: 8),
                  const Text('电视正在逐台验证，请保持两台设备联网。'),
                ],
                if (_error case final error?) ...[
                  const SizedBox(height: 12),
                  Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  '登录令牌会通过当前家庭局域网发送，不会传输或保存密码。',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        CoveDialogAction(
          label: '取消',
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
        ),
        CoveDialogAction(
          label: '发送 ${_selectedIds.length} 台',
          tone: CoveButtonTone.filled,
          onPressed: hasServers && _selectedIds.isNotEmpty && !_sending
              ? _send
              : null,
        ),
      ],
    );
  }
}
