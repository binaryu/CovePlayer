import 'package:flutter/material.dart';

import '../app/cove_cupertino_design.dart';
import '../app/cove_design_system.dart';
import 'shape.dart';
import 'typography.dart';

class AppleSegmentedControl<T extends Object> extends StatelessWidget {
  const AppleSegmentedControl({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.backgroundColor,
    this.expanded = false,
  });

  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;
  final Color? backgroundColor;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    if (CoveCupertinoLayout.usesAndroidStyle(context) &&
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
      return CoveSegmentedControl<T>(
        value: value,
        items: [
          for (final option in options.entries)
            CoveSegmentedItem(value: option.key, label: option.value),
        ],
        onChanged: onChanged,
        expanded: expanded,
        backgroundColor: backgroundColor,
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: backgroundColor ?? scheme.onSurface.withValues(alpha: .08),
        shape: CoveShape.md,
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: expanded
            ? Row(
                children: [
                  for (final option in options.entries)
                    Expanded(child: _segment(context, option)),
                ],
              )
            : Wrap(
                children: [
                  for (final option in options.entries)
                    _segment(context, option),
                ],
              ),
      ),
    );
  }

  Widget _segment(BuildContext context, MapEntry<T, String> option) {
    final scheme = Theme.of(context).colorScheme;
    final selected = option.key == value;
    return Semantics(
      button: true,
      selected: selected,
      label: option.value,
      onTap: () => onChanged(option.key),
      child: ExcludeSemantics(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            customBorder: CoveShape.sm,
            onTap: () => onChanged(option.key),
            child: AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 150),
              constraints: const BoxConstraints(minHeight: 32),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: ShapeDecoration(
                color: selected ? scheme.surfaceBright : Colors.transparent,
                shape: CoveShape.sm,
              ),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  option.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CoveTextStyle.footnote
                      .of(context, emphasized: selected)
                      .copyWith(color: scheme.onSurface),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
