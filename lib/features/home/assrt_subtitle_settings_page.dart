import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_settings.dart';
import '../library/assrt_subtitle_service.dart';

class AssrtSubtitleSettingsPage extends StatefulWidget {
  const AssrtSubtitleSettingsPage({super.key});

  @override
  State<AssrtSubtitleSettingsPage> createState() =>
      _AssrtSubtitleSettingsPageState();
}

class _AssrtSubtitleSettingsPageState extends State<AssrtSubtitleSettingsPage> {
  bool _configured = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final token = await AssrtSubtitleService.readToken();
      if (mounted) setState(() => _configured = token.isNotEmpty);
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          '无法读取射手网配置',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editToken() async {
    final input = TextEditingController();
    final value = await showCoveDialog<String>(
      context,
      builder: (dialogContext) => CoveDialog(
        title: const Text('射手网 Token'),
        content: SizedBox(
          width: 480,
          child: CoveTextField(
            controller: input,
            label: '个人 API Token',
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            maxLength: 32,
          ),
        ),
        actions: [
          CoveDialogAction(
            label: '取消',
            onPressed: () => Navigator.pop(dialogContext),
          ),
          CoveDialogAction(
            label: '保存',
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(dialogContext, input.text),
          ),
        ],
      ),
    );
    input.dispose();
    if (value == null || value.trim().isEmpty) return;
    try {
      await AssrtSubtitleService.setToken(value);
      if (mounted) {
        setState(() => _configured = true);
        showCoveFeedback(
          context,
          '射手网 Token 已保存',
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on AssrtSubtitleException catch (error) {
      if (mounted) {
        showCoveFeedback(
          context,
          error.message,
          severity: CoveFeedbackSeverity.error,
        );
      }
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          '无法保存射手网 Token',
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _clearToken() async {
    try {
      await AssrtSubtitleService.setToken('');
      if (mounted) {
        setState(() => _configured = false);
        showCoveFeedback(context, '射手网 Token 已移除');
      }
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          '无法移除射手网 Token',
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _openSource() async {
    final opened = await launchUrl(
      Uri.https('assrt.net'),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) {
      showCoveFeedback(
        context,
        '无法打开射手网',
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) => CoveSettingsPage(
    title: '射手网字幕',
    children: [
      CoveSettingsSection(
        title: '字幕服务由 assrt.net 提供',
        children: [
          CoveSettingsTile(
            icon: Icons.key_outlined,
            title: '个人 API Token',
            description: _loading
                ? '正在读取配置'
                : _configured
                ? '已配置'
                : '未配置',
            onTap: _loading ? null : _editToken,
          ),
          if (_configured)
            CoveSettingsTile(
              icon: Icons.delete_outline,
              title: '移除 Token',
              onTap: _clearToken,
            ),
          CoveSettingsTile(
            icon: Icons.open_in_new_rounded,
            title: '访问射手网',
            description: '注册后可在用户面板获取 Token',
            onTap: _openSource,
          ),
        ],
      ),
    ],
  );
}
