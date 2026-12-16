import 'dart:async';

import 'package:flutter/cupertino.dart' as cupertino;
import 'package:flutter/material.dart';

import '../../../app/cove_cupertino_design.dart';
import '../../../app/cove_design_system.dart';
import '../../../app/cove_feedback.dart';
import '../../../app/cove_localizations.dart';
import '../../../app/cove_modal.dart';
import '../../../app/cove_settings.dart';
import '../../../app/cove_tv_focus.dart';
import '../../../core/storage/app_preferences.dart';
import 'danmaku_models.dart';

/// Edits local-only danmaku rules. The result is written to preferences only
/// after the user confirms the complete list.
Future<void> showDanmakuFilterRulesEditor(
  BuildContext context,
  AppPreferences preferences,
) async {
  await showCoveDialog<void>(
    context,
    builder: (_) => _DanmakuFilterRulesDialog(
      initialRules: preferences.danmakuFilterRules,
      onSaved: preferences.setDanmakuFilterRules,
    ),
  );
}

/// Edits the global danmaku clock offset in tenths of a second. It is stored
/// as integer milliseconds so existing playback and ASS paths keep their API.
Future<void> showDanmakuTimeOffsetEditor(
  BuildContext context,
  AppPreferences preferences, {
  int? initialValue,
  String? title,
  Future<void> Function(int)? onSaved,
}) async {
  final initial = initialValue ?? preferences.danmakuTimeOffsetMilliseconds;
  final controller = TextEditingController(
    text: _danmakuOffsetSecondsLabel(initial),
  );
  String? validationError;
  String? saveError;
  var saving = false;
  await showCoveDialog<void>(
    context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) {
        Future<void> save(int value) async {
          if (saving) return;
          setDialogState(() {
            saving = true;
            saveError = null;
          });
          try {
            await (onSaved ?? preferences.setDanmakuTimeOffsetMilliseconds)(
              value,
            );
            if (dialogContext.mounted) Navigator.of(dialogContext).pop();
          } on Object {
            if (dialogContext.mounted) {
              setDialogState(() {
                saving = false;
                saveError = '保存失败，请重试';
              });
            }
          }
        }

        return PopScope(
          canPop: !saving,
          child: CoveDialog(
            title: Text(dialogContext.l10n.text(title ?? '时间偏移')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CoveTextField(
                  controller: controller,
                  autofocus: true,
                  label: dialogContext.l10n.text('秒'),
                  placeholder: '-10.0 至 +10.0',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  errorText: validationError == null
                      ? null
                      : dialogContext.l10n.text(validationError!),
                  onChanged: (value) => setDialogState(() {
                    validationError = _danmakuOffsetError(value);
                    saveError = null;
                  }),
                ),
                if (saveError != null)
                  Text(
                    dialogContext.l10n.text(saveError!),
                    style: const TextStyle(color: Colors.redAccent),
                  ),
              ],
            ),
            actions: [
              CoveDialogAction(
                label: dialogContext.l10n.text('重置'),
                onPressed: saving ? null : () => unawaited(save(0)),
              ),
              CoveDialogAction(
                label: dialogContext.l10n.text('取消'),
                onPressed: saving
                    ? null
                    : () => Navigator.of(dialogContext).pop(),
              ),
              CoveDialogAction(
                label: dialogContext.l10n.text('保存'),
                tone: CoveButtonTone.filled,
                onPressed: saving
                    ? null
                    : () {
                        final error = _danmakuOffsetError(controller.text);
                        if (error != null) {
                          setDialogState(() => validationError = error);
                          return;
                        }
                        final seconds = double.parse(controller.text.trim());
                        unawaited(save((seconds * 10).round() * 100));
                      },
              ),
            ],
          ),
        );
      },
    ),
  ).whenComplete(controller.dispose);
}

String? _danmakuOffsetError(String value) {
  final seconds = double.tryParse(value.trim());
  if (seconds == null || !seconds.isFinite) return '请输入有效数字';
  if (seconds < -10 || seconds > 10) return '范围必须在 -10 至 +10 秒';
  return null;
}

String _danmakuOffsetSecondsLabel(int milliseconds) {
  final seconds = milliseconds / 1000;
  if (seconds == 0) return '0';
  return seconds.toStringAsFixed(1);
}

class _DanmakuFilterRulesDialog extends StatefulWidget {
  const _DanmakuFilterRulesDialog({
    required this.initialRules,
    required this.onSaved,
  });

  final List<DanmakuFilterRule> initialRules;
  final Future<void> Function(List<DanmakuFilterRule>) onSaved;

  @override
  State<_DanmakuFilterRulesDialog> createState() =>
      _DanmakuFilterRulesDialogState();
}

class _DanmakuFilterRulesDialogState extends State<_DanmakuFilterRulesDialog> {
  late final List<DanmakuFilterRule> _rules = [...widget.initialRules];
  bool _saving = false;
  String? _saveError;

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      await widget.onSaved(List.of(_rules));
      if (mounted) Navigator.of(context).pop();
    } on Object {
      if (mounted) {
        final cupertino =
            CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
        setState(() {
          _saving = false;
          if (!cupertino) _saveError = '保存失败，请重试';
        });
        if (cupertino) {
          showCoveFeedback(
            context,
            context.l10n.text('保存失败，请重试'),
            severity: CoveFeedbackSeverity.error,
          );
        }
      }
    }
  }

  Future<void> _addRule() async {
    final rule = await _showRuleEditor(context);
    if (!mounted || rule == null) return;
    setState(() => _rules.add(rule));
  }

  Future<void> _editRule(int index) async {
    final rule = await _showRuleEditor(context, initial: _rules[index]);
    if (!mounted || rule == null) return;
    setState(() => _rules[index] = rule);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: CoveDialog(
      title: Text(context.l10n.text('屏蔽规则')),
      content: SizedBox(
        width: 480,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: CoveButton(
                  tone: CoveButtonTone.outlined,
                  icon: const Icon(Icons.add_rounded),
                  onPressed: _saving ? null : _addRule,
                  child: Text(context.l10n.text('添加规则')),
                ),
              ),
              const SizedBox(height: 12),
              if (_rules.isEmpty)
                Text(context.l10n.text('尚未添加屏蔽规则'))
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _rules.length,
                    separatorBuilder: (context, _) =>
                        CoveDesignSystemScope.of(context) ==
                            CoveInterfaceStyle.cupertino
                        ? Divider(
                            height: .5,
                            thickness: .5,
                            color: cupertino.CupertinoColors.separator
                                .resolveFrom(context),
                          )
                        : const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final rule = _rules[index];
                      if (CoveDesignSystemScope.of(context) ==
                          CoveInterfaceStyle.cupertino) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      context.l10n.text(
                                        rule.type == DanmakuFilterRuleType.regex
                                            ? '正则表达式'
                                            : '文本包含',
                                      ),
                                      style: CoveCupertinoTypography.body(context),
                                    ),
                                    Text(
                                      rule.pattern,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: CoveCupertinoTypography.metadata(
                                        context,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Semantics(
                                button: true,
                                enabled: !_saving,
                                label: context.l10n.text('编辑'),
                                child: CoveIconButton(
                                  onPressed: _saving
                                      ? null
                                      : () => _editRule(index),
                                  icon: const Icon(
                                    cupertino.CupertinoIcons.pencil,
                                  ),
                                ),
                              ),
                              Semantics(
                                button: true,
                                enabled: !_saving,
                                label: context.l10n.text('移除'),
                                child: CoveIconButton(
                                  onPressed: _saving
                                      ? null
                                      : () => setState(
                                          () => _rules.removeAt(index),
                                        ),
                                  icon: const Icon(
                                    cupertino.CupertinoIcons.delete,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          rule.type == DanmakuFilterRuleType.regex
                              ? Icons.code_rounded
                              : Icons.text_fields_rounded,
                        ),
                        title: Text(
                          rule.type == DanmakuFilterRuleType.regex
                              ? context.l10n.text('正则表达式')
                              : context.l10n.text('文本包含'),
                        ),
                        subtitle: Text(
                          rule.pattern,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CoveIconButton(
                              tooltip: context.l10n.text('编辑'),
                              onPressed: _saving
                                  ? null
                                  : () => _editRule(index),
                              icon: const Icon(Icons.edit_outlined),
                            ),
                            CoveIconButton(
                              tooltip: context.l10n.text('移除'),
                              onPressed: _saving
                                  ? null
                                  : () =>
                                        setState(() => _rules.removeAt(index)),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              if (_saveError != null)
                Text(
                  context.l10n.text(_saveError!),
                  style: const TextStyle(color: Colors.redAccent),
                ),
            ],
          ),
        ),
      ),
      actions: [
        CoveDialogAction(
          label: context.l10n.text('取消'),
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
        ),
        CoveDialogAction(
          label: context.l10n.text('保存'),
          tone: CoveButtonTone.filled,
          onPressed: _saving ? null : () => unawaited(_save()),
        ),
      ],
    ),
  );
}

Future<DanmakuFilterRule?> _showRuleEditor(
  BuildContext context, {
  DanmakuFilterRule? initial,
}) {
  final controller = TextEditingController(text: initial?.pattern ?? '');
  var type = initial?.type ?? DanmakuFilterRuleType.text;
  String? validationError = initial?.validationError;

  return showCoveDialog<DanmakuFilterRule>(
    context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => CoveDialog(
        title: Text(
          dialogContext.l10n.text(initial == null ? '添加屏蔽规则' : '编辑屏蔽规则'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (CoveDesignSystemScope.of(dialogContext) ==
                CoveInterfaceStyle.cupertino)
              CoveSettingsChoiceTile<DanmakuFilterRuleType>(
                icon: Icons.filter_alt_outlined,
                title: dialogContext.l10n.text('规则类型'),
                value: type,
                choices: [
                  CoveSettingsChoice(
                    value: DanmakuFilterRuleType.text,
                    label: dialogContext.l10n.text('文本包含'),
                  ),
                  CoveSettingsChoice(
                    value: DanmakuFilterRuleType.regex,
                    label: dialogContext.l10n.text('正则表达式'),
                  ),
                ],
                onSelected: (value) => setDialogState(() {
                  type = value;
                  validationError = DanmakuFilterRule(
                    pattern: controller.text,
                    type: type,
                  ).validationError;
                }),
              )
            else
              Shortcuts(
                shortcuts: coveActivationShortcuts,
                child: DropdownButtonFormField<DanmakuFilterRuleType>(
                  initialValue: type,
                  decoration: InputDecoration(
                    labelText: dialogContext.l10n.text('规则类型'),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: DanmakuFilterRuleType.text,
                      child: Text(dialogContext.l10n.text('文本包含')),
                    ),
                    DropdownMenuItem(
                      value: DanmakuFilterRuleType.regex,
                      child: Text(dialogContext.l10n.text('正则表达式')),
                    ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setDialogState(() {
                      type = value;
                      validationError = DanmakuFilterRule(
                        pattern: controller.text,
                        type: type,
                      ).validationError;
                    });
                  },
                ),
              ),
            const SizedBox(height: 14),
            CoveTextField(
              controller: controller,
              autofocus: true,
              maxLength: 80,
              label: dialogContext.l10n.text('匹配内容'),
              placeholder: type == DanmakuFilterRuleType.regex
                  ? r'例如：广告|联系方式'
                  : dialogContext.l10n.text('输入包含的文字'),
              errorText: validationError == null
                  ? null
                  : dialogContext.l10n.text(validationError!),
              onChanged: (value) => setDialogState(
                () => validationError = DanmakuFilterRule(
                  pattern: value,
                  type: type,
                ).validationError,
              ),
            ),
          ],
        ),
        actions: [
          CoveDialogAction(
            label: dialogContext.l10n.text('取消'),
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
          CoveDialogAction(
            label: dialogContext.l10n.text('保存'),
            tone: CoveButtonTone.filled,
            onPressed: () {
              final rule = DanmakuFilterRule(
                pattern: controller.text,
                type: type,
              );
              if (!rule.isValid) {
                setDialogState(() => validationError = rule.validationError);
                return;
              }
              Navigator.of(dialogContext).pop(rule);
            },
          ),
        ],
      ),
    ),
  ).whenComplete(controller.dispose);
}
