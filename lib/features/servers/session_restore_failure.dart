import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/cove_design_system.dart';
import '../../app/cove_localizations.dart';

class SessionRestoreFailure extends StatelessWidget {
  const SessionRestoreFailure({super.key, required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.lock_clock_outlined,
              size: 56,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 20),
            Text(
              context.l10n.text('无法读取服务器数据'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              context.l10n.text('本地服务器数据暂时无法读取，请重试。'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            CoveButton(
              onPressed: () => unawaited(onRetry()),
              icon: const Icon(Icons.refresh_rounded),
              child: Text(context.l10n.text('重试')),
            ),
          ],
        ),
      ),
    ),
  );
}
