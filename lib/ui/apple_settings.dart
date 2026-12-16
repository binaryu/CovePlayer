import 'package:flutter/material.dart';

import '../app/cove_cupertino_design.dart';
import 'surface.dart';
import 'typography.dart';

class AppleSettingsSection extends StatelessWidget {
  const AppleSettingsSection({
    super.key,
    required this.title,
    required this.children,
    this.dividerInset = 54,
  });

  final String title;
  final List<Widget> children;
  final double dividerInset;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final level = CoveSurfaceScope.of(context).next;
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Text(
              title,
              style: CoveTextStyle.caption1.of(context).copyWith(
                color: scheme.onSurfaceVariant.withValues(alpha: .82),
              ),
            ),
          ),
          Material(
            color: level.colorOf(scheme),
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(
                CoveCupertinoTokens.groupRadius,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: CoveSurfaceScope(
              level: level,
              child: Column(
                children: [
                  for (var index = 0; index < children.length; index++) ...[
                    if (index > 0)
                      Divider(
                        height: .5,
                        thickness: .5,
                        indent: CoveCupertinoLayout.usesAndroidStyle(context)
                            ? 56
                            : dividerInset,
                        endIndent: 12,
                        color: scheme.onSurface.withValues(alpha: .14),
                      ),
                    children[index],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AppleSettingsRow extends StatelessWidget {
  const AppleSettingsRow({
    super.key,
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.onTap,
    this.value,
  });

  final String title;
  final IconData icon;
  final Color iconColor;
  final VoidCallback onTap;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final detail = value?.trim();
    return Semantics(
      button: true,
      label: detail == null || detail.isEmpty ? title : '$title，$detail',
      onTap: onTap,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 50),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: iconColor,
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox.square(
                      dimension: 28,
                      child: Icon(icon, color: Colors.white, size: 17),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: CoveCupertinoTypography.settingsTitle(context),
                    ),
                  ),
                  if (detail != null && detail.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        detail,
                        textAlign: TextAlign.end,
                        style: CoveCupertinoTypography.settingsValue(context),
                      ),
                    ),
                  ],
                  const SizedBox(width: 6),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: scheme.onSurfaceVariant.withValues(alpha: .8),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
