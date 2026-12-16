part of 'cove_modal.dart';

Future<bool> showCoveConfirmationDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  IconData icon = Icons.info_outline,
  Future<void> Function()? onConfirm,
  String failureMessage = '操作失败，请重试',
  bool destructive = false,
}) async {
  final confirmed = await showCoveDialog<bool>(
    context,
    barrierDismissible: onConfirm == null,
    builder: (context) => _CoveConfirmationDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      icon: icon,
      onConfirm: onConfirm,
      failureMessage: failureMessage,
      destructive: destructive,
    ),
  );
  return confirmed ?? false;
}

class _CoveConfirmationDialog extends StatefulWidget {
  const _CoveConfirmationDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.icon,
    required this.onConfirm,
    required this.failureMessage,
    required this.destructive,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final IconData icon;
  final Future<void> Function()? onConfirm;
  final String failureMessage;
  final bool destructive;

  @override
  State<_CoveConfirmationDialog> createState() =>
      _CoveConfirmationDialogState();
}

class _CoveConfirmationDialogState extends State<_CoveConfirmationDialog> {
  var _submitting = false;
  var _failed = false;

  Future<void> _confirm() async {
    if (_submitting) return;
    final action = widget.onConfirm;
    if (action == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _submitting = true;
      _failed = false;
    });
    try {
      await action();
      if (mounted) Navigator.of(context).pop(true);
    } on Object {
      if (mounted) {
        setState(() {
          _submitting = false;
          _failed = true;
        });
      }
    }
  }

  Widget get _confirmContent => widget.onConfirm == null
      ? Text(widget.confirmLabel)
      : IndexedStack(
          alignment: Alignment.center,
          index: _submitting ? 1 : 0,
          children: [
            Text(widget.confirmLabel),
            Text(context.l10n.text('正在处理…')),
          ],
        );

  Widget _message(BuildContext context, {bool cupertino = false}) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        widget.message,
        textAlign: cupertino ? TextAlign.center : TextAlign.start,
        style: cupertino
            ? null
            : Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
      ),
      if (_failed) ...[
        const SizedBox(height: 12),
        Text(
          context.l10n.text(widget.failureMessage),
          textAlign: cupertino ? TextAlign.center : TextAlign.start,
          style: TextStyle(
            color: cupertino
                ? CupertinoColors.systemRed.resolveFrom(context)
                : Theme.of(context).colorScheme.error,
          ),
        ),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) =>
      PopScope(canPop: !_submitting, child: _buildDialog(context));

  Widget _buildDialog(BuildContext context) {
    if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
      if (CoveCupertinoLayout.usesAndroidStyle(context)) {
        return CoveCupertinoAlert(
          title: Text(widget.title),
          content: _message(context),
          actions: [
            CoveCupertinoAlertAction(
              onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
              child: Text(context.l10n.text('取消')),
            ),
            CoveCupertinoAlertAction(
              primary: !widget.destructive,
              destructive: widget.destructive,
              onPressed: _submitting ? null : _confirm,
              child: _confirmContent,
            ),
          ],
        );
      }
      return CupertinoAlertDialog(
        title: Text(widget.title),
        content: _message(context, cupertino: true),
        actions: [
          CupertinoDialogAction(
            onPressed: _submitting
                ? null
                : () => Navigator.of(context).pop(false),
            child: Text(context.l10n.text('取消')),
          ),
          CupertinoDialogAction(
            isDefaultAction: !widget.destructive,
            isDestructiveAction: widget.destructive,
            onPressed: _submitting ? null : _confirm,
            child: _confirmContent,
          ),
        ],
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return _CoveCompactDialogSurface(
      semanticLabel: widget.title,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(widget.icon, size: 22, color: scheme.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Flexible(
              fit: FlexFit.loose,
              child: SingleChildScrollView(child: _message(context)),
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  CoveButton(
                    tone: CoveButtonTone.text,
                    onPressed: _submitting
                        ? null
                        : () => Navigator.of(context).pop(false),
                    child: Text(context.l10n.text('取消')),
                  ),
                  CoveButton(
                    tone: widget.destructive
                        ? CoveButtonTone.destructive
                        : CoveButtonTone.filled,
                    onPressed: _submitting ? null : _confirm,
                    child: _confirmContent,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
