import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/cove_design_system.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';

const _seekStepPresets = [5, 10, 15, 30, 60];
const _customSeekStep = 0;

Future<int?> showSeekStepPicker(
  BuildContext context, {
  required String title,
  required int value,
}) async {
  final selected = await showCoveChoiceDialog<int>(
    context,
    title: title,
    value: _seekStepPresets.contains(value) ? value : _customSeekStep,
    presentation: CoveChoicePresentation.adaptiveSheet,
    choices: [
      for (final seconds in _seekStepPresets)
        CoveChoiceOption(
          value: seconds,
          label: context.l10n.format('{seconds} 秒', {'seconds': seconds}),
        ),
      CoveChoiceOption(
        value: _customSeekStep,
        label: context.l10n.text('自定义'),
        description: _seekStepPresets.contains(value)
            ? null
            : context.l10n.format('{seconds} 秒', {'seconds': value}),
      ),
    ],
  );
  if (selected != _customSeekStep || !context.mounted) return selected;

  final controller = TextEditingController(text: value.toString());
  String? error;
  try {
    return await showCoveDialog<int>(
      context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          void submit() {
            final seconds = int.tryParse(controller.text);
            if (seconds == null || seconds < 1 || seconds > 60) {
              setDialogState(() => error = '请输入 1 至 60 秒');
              return;
            }
            Navigator.of(dialogContext).pop(seconds);
          }

          return CoveDialog(
            title: Text(dialogContext.l10n.text('自定义秒数')),
            content: CoveTextField(
              controller: controller,
              autofocus: true,
              label: dialogContext.l10n.text('秒'),
              helperText: dialogContext.l10n.text('范围：1 至 60 秒'),
              errorText: error == null ? null : dialogContext.l10n.text(error!),
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) {
                if (error != null) setDialogState(() => error = null);
              },
              onSubmitted: (_) => submit(),
            ),
            actions: [
              CoveDialogAction(
                label: dialogContext.l10n.text('取消'),
                onPressed: () => Navigator.of(dialogContext).pop(),
              ),
              CoveDialogAction(
                label: dialogContext.l10n.text('确定'),
                tone: CoveButtonTone.filled,
                onPressed: submit,
              ),
            ],
          );
        },
      ),
    );
  } finally {
    controller.dispose();
  }
}
