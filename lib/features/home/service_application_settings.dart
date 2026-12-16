import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_settings.dart';
import '../../core/storage/service_credentials.dart';

Future<void> openServiceRegistration(BuildContext context, String url) async {
  try {
    if (await launchUrl(Uri.parse(url))) return;
  } on PlatformException {
    if (!context.mounted) return;
  }
  if (context.mounted) {
    showCoveFeedback(
      context,
      '无法打开申请页面，请访问 $url',
      severity: CoveFeedbackSeverity.error,
    );
  }
}

Future<(String, String)?> showServiceInputDialog(
  BuildContext context, {
  required String title,
  required String label,
  String initialValue = '',
  String? hint,
  bool obscure = false,
  bool requiresSecret = false,
  bool allowEmpty = false,
  int? maxLength,
}) {
  return showCoveDialog<(String, String)>(
    context,
    builder: (_) => _ServiceInputDialog(
      title: title,
      label: label,
      initialValue: initialValue,
      hint: hint,
      obscure: obscure,
      requiresSecret: requiresSecret,
      allowEmpty: allowEmpty,
      maxLength: maxLength,
    ),
  );
}

class _ServiceInputDialog extends StatefulWidget {
  const _ServiceInputDialog({
    required this.title,
    required this.label,
    required this.initialValue,
    required this.hint,
    required this.obscure,
    required this.requiresSecret,
    required this.allowEmpty,
    required this.maxLength,
  });

  final String title;
  final String label;
  final String initialValue;
  final String? hint;
  final bool obscure;
  final bool requiresSecret;
  final bool allowEmpty;
  final int? maxLength;

  @override
  State<_ServiceInputDialog> createState() => _ServiceInputDialogState();
}

class _ServiceInputDialogState extends State<_ServiceInputDialog> {
  late final input = TextEditingController(text: widget.initialValue);
  final secret = TextEditingController();

  @override
  void dispose() {
    input.dispose();
    secret.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hint = widget.hint;
    final cupertino =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    final valid =
        (widget.allowEmpty || input.text.trim().isNotEmpty) &&
        (!widget.requiresSecret || secret.text.trim().isNotEmpty);
    void save() =>
        Navigator.pop(context, (input.text.trim(), secret.text.trim()));
    void cancel() => Navigator.pop(context);
    Widget field(
      TextEditingController controller,
      String placeholder,
      bool hidden,
      int? limit,
    ) {
      if (!cupertino) {
        return CoveTextField(
          controller: controller,
          label: placeholder,
          obscureText: hidden,
          autocorrect: false,
          enableSuggestions: false,
          maxLength: limit,
          onChanged: (_) => setState(() {}),
        );
      }
      return CupertinoTextField(
        controller: controller,
        placeholder: placeholder,
        obscureText: hidden,
        autocorrect: false,
        enableSuggestions: false,
        maxLength: limit,
        textInputAction: widget.requiresSecret && controller == input
            ? TextInputAction.next
            : TextInputAction.done,
        style: TextStyle(
          fontSize: 15,
          color: CupertinoColors.label.resolveFrom(context),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
          borderRadius: BorderRadius.circular(10),
        ),
        onChanged: (_) => setState(() {}),
      );
    }

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hint != null) Text(hint),
        const SizedBox(height: 12),
        field(input, widget.label, widget.obscure, widget.maxLength),
        if (widget.requiresSecret) ...[
          const SizedBox(height: 8),
          field(secret, 'Client Secret', true, 1024),
        ],
      ],
    );
    if (cupertino) {
      return CupertinoAlertDialog(
        title: Text(widget.title),
        content: content,
        actions: [
          CupertinoDialogAction(onPressed: cancel, child: const Text('取消')),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: valid ? save : null,
            child: const Text('保存'),
          ),
        ],
      );
    }
    return CoveDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(child: content),
      actions: [
        CoveDialogAction(label: '取消', onPressed: cancel),
        CoveDialogAction(
          label: '保存',
          tone: CoveButtonTone.filled,
          onPressed: valid ? save : null,
        ),
      ],
    );
  }
}

class ServiceApplicationSettings extends StatelessWidget {
  const ServiceApplicationSettings({
    super.key,
    required this.name,
    required this.credentials,
    required this.builtIn,
    required this.busy,
    required this.change,
    this.redirect,
    this.registration,
    this.requiresSecret = false,
  });

  final String name;
  final ServiceCredentials credentials;
  final bool builtIn;
  final bool busy;
  final String? redirect;
  final String? registration;
  final bool requiresSecret;
  final Future<void> Function(String, String, bool) change;

  Future<void> _edit(BuildContext context) async {
    final result = await showServiceInputDialog(
      context,
      title: '自定义 $name 应用',
      label: 'Client ID',
      initialValue: credentials.id,
      requiresSecret: requiresSecret,
      maxLength: 512,
      hint: '仅保存在此设备，不随偏好备份。',
    );
    if (result != null && context.mounted) {
      await change(result.$1, result.$2, true);
    }
  }

  @override
  Widget build(BuildContext context) => CoveSettingsSection(
    title: '应用接入',
    children: [
      CoveSettingsTile(
        icon: Icons.key_outlined,
        title: '自定义 $name 应用',
        description: credentials.active
            ? '正在使用自定义应用'
            : builtIn
            ? '正在使用内置应用'
            : '未配置，点按填写凭据',
        enabled: !busy,
        onTap: () => _edit(context),
      ),
      if (builtIn && credentials.saved)
        CoveSettingsSwitchTile(
          icon: Icons.swap_horiz,
          title: '使用自定义应用',
          value: credentials.active,
          enabled: !busy,
          onChanged: (active) =>
              change(credentials.id, credentials.secret, active),
        ),
      if (registration != null)
        CoveSettingsTile(
          icon: Icons.open_in_new,
          title: '申请 $name 应用',
          onTap: () => openServiceRegistration(context, registration!),
        ),
      if (redirect != null)
        CoveSettingsTile(
          icon: Icons.copy_outlined,
          title: '复制授权回调地址',
          description: redirect!,
          onTap: () async {
            await Clipboard.setData(ClipboardData(text: redirect!));
            if (context.mounted) {
              showCoveFeedback(
                context,
                '回调地址已复制',
                severity: CoveFeedbackSeverity.success,
              );
            }
          },
        ),
      if (credentials.saved)
        CoveSettingsTile(
          icon: Icons.delete_outline,
          title: '清除自定义凭据',
          enabled: !busy,
          onTap: () async {
            if (await showCoveConfirmationDialog(
                  context,
                  title: '清除 $name 凭据？',
                  message: '删除本机保存的自定义应用信息。',
                  confirmLabel: '清除',
                  icon: Icons.delete_outline,
                ) &&
                context.mounted) {
              await change('', '', false);
            }
          },
        ),
    ],
  );
}
