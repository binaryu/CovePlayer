import 'package:flutter/material.dart';

import '../../app/cove_design_system.dart';
import '../../app/cove_fluent.dart';
import '../../app/cove_interactive.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/platform_interactions.dart';
import '../../app/router.dart';
import 'session_controller.dart';
import 'session_restore_failure.dart';
import 'server.dart';

class ServersPage extends StatelessWidget {
  const ServersPage({super.key, required this.sessionController});

  final SessionController sessionController;

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    return AnimatedBuilder(
      animation: sessionController,
      builder: (context, _) {
        final restoreUnavailable =
            sessionController.hasRestoreFailure &&
            sessionController.servers.isEmpty;
        return CovePageScaffold(
          title: text.text('服务器'),
          onPrimaryAction: restoreUnavailable
              ? null
              : () => Navigator.of(context).pushNamed(AppRoutes.login),
          primaryActionTooltip: text.text('添加服务器'),
          body: restoreUnavailable
              ? SessionRestoreFailure(onRetry: sessionController.restore)
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: sessionController.servers.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final server = sessionController.servers[index];
                    final isActive =
                        server.id == sessionController.activeServer?.id;
                    return CoveWindowsContextFlyout(
                      items: [
                        CoveWindowsMenuItem(
                          label: context.l10n.text('流地址前缀覆盖'),
                          icon: Icons.link_rounded,
                          onPressed: () => _editStreamPrefix(context, server),
                        ),
                      ],
                      child: CoveInteractiveSurface(
                        semanticLabel: '${server.label}, ${server.url}',
                        onTap: () async {
                          await sessionController.select(server);
                          if (context.mounted) Navigator.of(context).pop();
                        },
                        onLongPress: supportsDesktopPointerInteractions
                            ? null
                            : () => _editStreamPrefix(context, server),
                        child: ListTile(
                          leading: CircleAvatar(
                            child: Text(server.kind.name[0].toUpperCase()),
                          ),
                          title: Text(
                            server.url,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            server.label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: isActive ? const Icon(Icons.check) : null,
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }

  Future<void> _editStreamPrefix(BuildContext context, Server server) async {
    final text = context.l10n;
    final controller = TextEditingController(text: server.streamUrlPrefix);
    final value = await showCoveDialog<String>(
      context,
      builder: (context) => CoveDialog(
        title: Text(text.text('流地址前缀覆盖')),
        content: CoveTextField(
          controller: controller,
          autocorrect: false,
          placeholder: '/smartstrm',
          helperText: text.text('仅用于要求特殊流入口的服务器；留空使用标准地址。'),
        ),
        actions: [
          CoveDialogAction(
            label: text.text('取消'),
            onPressed: () => Navigator.pop(context),
          ),
          CoveDialogAction(
            label: text.text('保存'),
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(context, controller.text),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value != null) {
      await sessionController.updateStreamUrlPrefix(server, value);
    }
  }
}
