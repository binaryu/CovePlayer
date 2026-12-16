import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app/cove_design_system.dart';
import 'cloud115_api.dart';
import 'remote_media_connection.dart';

class Cloud115AuthDialog extends StatefulWidget {
  const Cloud115AuthDialog({
    super.key,
    required this.clientId,
    this.connection,
  });

  final String clientId;
  final RemoteMediaConnection? connection;

  @override
  State<Cloud115AuthDialog> createState() => _Cloud115AuthDialogState();
}

class _Cloud115AuthDialogState extends State<Cloud115AuthDialog> {
  final _client = Cloud115AuthClient();
  Cloud115DeviceCode? _code;
  String? _error;
  String _status = '正在获取二维码';
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    if (widget.clientId.trim().isEmpty) {
      _error = '此版本尚未配置 115 开放平台 AppID，暂时无法授权。';
    } else {
      unawaited(_start());
    }
  }

  @override
  void dispose() {
    _generation++;
    _client.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final generation = ++_generation;
    setState(() {
      _code = null;
      _error = null;
      _status = '正在获取二维码';
    });
    try {
      final code = await _client.createDeviceCode(widget.clientId.trim());
      if (!mounted || generation != _generation) return;
      setState(() {
        _code = code;
        _status = '请使用 115 客户端扫码并确认授权';
      });
      while (mounted && generation == _generation) {
        int status;
        try {
          status = await _client.poll(code);
        } on TimeoutException {
          continue;
        }
        if (!mounted || generation != _generation) return;
        if (status == 2) {
          setState(() => _status = '正在确认账号');
          final tokens = await _client.exchange(code);
          final account = await _client.userInfo(tokens.accessToken);
          if (!mounted || generation != _generation) return;
          final existing = widget.connection;
          if (existing != null && existing.cloud115UserId != account.id) {
            throw const Cloud115Exception('请使用原来的 115 账号重新授权；其他账号请添加为新连接。');
          }
          final suffix = account.name.isEmpty ? '' : ' · ${account.name}';
          final name = '115 网盘$suffix';
          Navigator.of(context).pop(
            RemoteMediaConnection(
              id: existing?.id,
              protocol: RemoteMediaProtocol.cloud115,
              name:
                  existing?.name ??
                  (name.length > 120 ? name.substring(0, 120) : name),
              endpoint: 'https://proapi.115.com',
              accessToken: tokens.accessToken,
              refreshToken: tokens.refreshToken,
              tokenExpiresAt: tokens.expiresAt,
              cloud115UserId: account.id,
            ),
          );
          return;
        }
        if (status == 1) setState(() => _status = '已扫码，请在 115 客户端确认授权');
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    } on Cloud115Exception catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = error.message);
      }
    } on Object {
      if (mounted && generation == _generation) {
        setState(() => _error = '无法连接 115，请检查网络后重试。');
      }
    }
  }

  @override
  Widget build(BuildContext context) => CoveDialog(
    title: Text(widget.connection == null ? '添加 115 网盘' : '重新授权 115 网盘'),
    constraints: const BoxConstraints(maxWidth: 420),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_error != null)
          Text(_error!, textAlign: TextAlign.center)
        else ...[
          if (_code == null)
            const Padding(
              padding: EdgeInsets.all(40),
              child: CircularProgressIndicator(),
            )
          else
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(8),
              child: QrImageView(
                data: _code!.qrcode,
                size: 220,
                backgroundColor: Colors.white,
              ),
            ),
          const SizedBox(height: 12),
          Text(_status, textAlign: TextAlign.center),
        ],
      ],
    ),
    actions: [
      CoveDialogAction(
        label: '取消',
        onPressed: () => Navigator.of(context).pop(),
      ),
      if (_error != null && widget.clientId.trim().isNotEmpty)
        CoveDialogAction(
          label: '重试',
          onPressed: _start,
          tone: CoveButtonTone.filled,
        ),
    ],
  );
}
