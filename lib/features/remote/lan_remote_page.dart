import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app/cove_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_settings.dart';
import 'lan_remote_service.dart';

class LanRemotePage extends StatelessWidget {
  const LanRemotePage({super.key});

  @override
  Widget build(BuildContext context) => CoveSettingsPage(
    title: context.l10n.text('局域网遥控'),
    children: const [LanRemoteSettingsContent()],
  );
}

class LanRemoteSettingsContent extends StatefulWidget {
  const LanRemoteSettingsContent({super.key});

  @override
  State<LanRemoteSettingsContent> createState() =>
      _LanRemoteSettingsContentState();
}

class _LanRemoteSettingsContentState extends State<LanRemoteSettingsContent> {
  final _service = LanRemoteService.shared;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _service.addListener(_onServiceChanged);
  }

  @override
  void dispose() {
    _service.removeListener(_onServiceChanged);
    super.dispose();
  }

  void _onServiceChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _start() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _service.start();
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('无法启动局域网遥控，请检查网络与防火墙设置'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stop() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _service.stop();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyAddress() async {
    final uri = _service.pairingUri;
    if (uri == null) return;
    await Clipboard.setData(ClipboardData(text: uri.toString()));
    if (mounted) {
      showCoveFeedback(context, context.l10n.text('配对地址已复制'));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_service.isSupported) {
      return CoveSettingsSection(
        children: [
          CoveSettingsTile(
            icon: Icons.phonelink_erase_outlined,
            title: context.l10n.text('当前平台不支持局域网遥控'),
            enabled: false,
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CoveSettingsSection(
          title: context.l10n.text('遥控服务'),
          children: [
            CoveSettingsTile(
              icon: _service.isRunning
                  ? Icons.wifi_tethering_rounded
                  : Icons.wifi_tethering_off_rounded,
              title: context.l10n.text(
                _service.isRunning ? '局域网遥控已开启' : '局域网遥控未开启',
              ),
              description: _service.isRunning
                  ? context.l10n.format('{count} 台设备已连接', {
                      'count': _service.connectedClients,
                    })
                  : context.l10n.text('启动后，使用同一局域网中的手机扫码配对'),
              trailing: CoveButton(
                tone: _service.isRunning
                    ? CoveButtonTone.destructive
                    : CoveButtonTone.filled,
                onPressed: _busy
                    ? null
                    : () => _service.isRunning ? _stop() : _start(),
                icon: _busy
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        _service.isRunning
                            ? Icons.stop_rounded
                            : Icons.play_arrow_rounded,
                      ),
                child: Text(
                  context.l10n.text(_service.isRunning ? '停止服务' : '启动服务'),
                ),
              ),
            ),
          ],
        ),
        if (_service.isRunning && _service.pairingUri != null) ...[
          const SizedBox(height: CoveDesign.sectionGap),
          CoveSettingsSection(
            title: context.l10n.text('扫码配对'),
            description: context.l10n.text('手机与 CovePlayer 需要连接同一局域网'),
            children: [
              Padding(
                padding: const EdgeInsets.all(CoveDesign.space20),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final content = [
                      _PairingQrCode(uri: _service.pairingUri!),
                      const SizedBox(width: CoveDesign.space24),
                      Expanded(
                        child: _PairingAddress(
                          uri: _service.pairingUri!,
                          onCopy: _copyAddress,
                        ),
                      ),
                    ];
                    if (constraints.maxWidth >= 560) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: content,
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _PairingQrCode(uri: _service.pairingUri!),
                        const SizedBox(height: CoveDesign.space20),
                        _PairingAddress(
                          uri: _service.pairingUri!,
                          onCopy: _copyAddress,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ],
        if (_service.lastError case final error?) ...[
          const SizedBox(height: CoveDesign.sectionGap),
          CoveSettingsSection(
            children: [
              CoveSettingsTile(
                icon: Icons.error_outline_rounded,
                title: context.l10n.text(error),
                enabled: false,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _PairingQrCode extends StatelessWidget {
  const _PairingQrCode({required this.uri});

  final Uri uri;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.center,
    child: Semantics(
      label: context.l10n.text('局域网遥控配对二维码'),
      image: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(CoveDesign.shapeSmall),
        ),
        child: Padding(
          padding: const EdgeInsets.all(CoveDesign.space10),
          child: QrImageView(
            data: uri.toString(),
            version: QrVersions.auto,
            size: 216,
            padding: EdgeInsets.zero,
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
  );
}

class _PairingAddress extends StatelessWidget {
  const _PairingAddress({required this.uri, required this.onCopy});

  final Uri uri;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.text('在手机浏览器中打开'),
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: CoveDesign.space8),
        SelectableText(
          uri.toString(),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: CoveDesign.space16),
        CoveButton(
          tone: CoveButtonTone.outlined,
          onPressed: onCopy,
          icon: const Icon(Icons.copy_rounded),
          child: Text(context.l10n.text('复制配对地址')),
        ),
      ],
    );
  }
}
