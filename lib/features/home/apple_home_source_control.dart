import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../app/cove_cupertino_design.dart';
import '../../ui/apple_material.dart';
import '../../ui/shape.dart';
import '../../ui/typography.dart';
import 'apple_home_layout.dart';

/// Material source capsule for configured home pages; the existing coordinator
/// still owns page/source selection and persistence.
class AppleHomeSourceControl extends StatelessWidget {
  const AppleHomeSourceControl({
    super.key,
    required this.label,
    required this.onPressed,
    this.leading,
  });

  final String label;
  final VoidCallback onPressed;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (AppleHomeCanvas.usesPhoneLayout(context)) {
      final onMedia = AppleHomeSourceBackdrop.of(context);
      return CoveCupertinoFloatingSurface(
        borderRadius: CoveRadius.full,
        style: onMedia
            ? CoveCupertinoFloatingSurfaceStyle.onMedia
            : CoveCupertinoFloatingSurfaceStyle.neutral,
        child: TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: onMedia
                ? CoveCupertinoColors.mediaFloatingInk
                : scheme.onSurface,
            minimumSize: const Size(44, 44),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsetsDirectional.fromSTEB(8, 5, 12, 5),
            textStyle: CoveTextStyle.footnote.of(context, emphasized: true),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              leading ?? const Icon(CupertinoIcons.sparkles, size: 22),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              const Icon(CupertinoIcons.chevron_down, size: 11),
            ],
          ),
        ),
      );
    }
    if (CoveCupertinoLayout.usesAndroidStyle(context)) {
      return TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: scheme.onSurfaceVariant,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          textStyle: CoveTextStyle.footnote.of(context, emphasized: true),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            const SizedBox(width: 5),
            const Icon(CupertinoIcons.chevron_down, size: 11),
          ],
        ),
      );
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AppleMaterialSurface(
      role: 'home-source',
      borderRadius: CoveRadius.full,
      fillColor: dark ? const Color(0x8A1F2126) : const Color(0x99FFFFFF),
      borderColor: dark ? const Color(0x38FFFFFF) : const Color(0xE0FFFFFF),
      blur: 20,
      elevated: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          customBorder: CoveShape.full,
          splashFactory: NoSplash.splashFactory,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 7, 14, 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                leading ?? const Icon(Icons.dns_rounded, size: 28),
                const SizedBox(width: 7),
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 180),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
