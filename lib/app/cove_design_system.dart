import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' as material;
import 'package:flutter/services.dart';

import 'cove_design.dart';
import 'cove_cupertino_design.dart';
import 'cove_fluent.dart';
import 'cove_localizations.dart';
import 'cove_tv_focus.dart';
import 'device_layout.dart';
import 'device_capabilities.dart';
import 'cove_motion.dart';
import '../ui/color.dart';
import '../ui/cove_cupertino_switch.dart';
import '../ui/typography.dart';

/// The presentation family selected by the application shell.
///
/// This is deliberately independent from color mode. A platform may change
/// between light and dark while retaining its established control language.
enum CoveInterfaceStyle { material3, fluent, cupertino }

/// Makes the active control language available to feature pages without
/// coupling them to Material, Fluent, or Cupertino directly.
class CoveDesignSystemScope extends InheritedWidget {
  const CoveDesignSystemScope({
    super.key,
    required this.style,
    required super.child,
  });

  final CoveInterfaceStyle style;

  static CoveInterfaceStyle of(material.BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<CoveDesignSystemScope>()
          ?.style ??
      _fallbackStyle;

  static CoveInterfaceStyle get _fallbackStyle =>
      switch (defaultTargetPlatform) {
        TargetPlatform.windows ||
        TargetPlatform.linux => CoveInterfaceStyle.fluent,
        TargetPlatform.android when !DeviceCapabilities.isTelevision => CoveInterfaceStyle.cupertino,
        TargetPlatform.iOS => CoveInterfaceStyle.cupertino,
        _ => CoveInterfaceStyle.material3,
      };

  @override
  bool updateShouldNotify(CoveDesignSystemScope oldWidget) =>
      oldWidget.style != style;
}

enum CoveButtonTone { filled, outlined, text, destructive }

/// A semantic command button whose native implementation is chosen by the
/// current [CoveDesignSystemScope].
class CoveButton extends material.StatelessWidget {
  const CoveButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.tone = CoveButtonTone.filled,
    this.icon,
    this.padding,
    this.autofocus = false,
  });

  final material.Widget child;
  final VoidCallback? onPressed;
  final CoveButtonTone tone;
  final material.Widget? icon;
  final material.EdgeInsetsGeometry? padding;
  final bool autofocus;

  @override
  material.Widget build(material.BuildContext context) {
    final content = icon == null
        ? child
        : material.Row(
            mainAxisSize: material.MainAxisSize.min,
            children: [icon!, const material.SizedBox(width: 8), child],
          );
    final button = switch (CoveDesignSystemScope.of(context)) {
      CoveInterfaceStyle.fluent => CoveWindowsFluentTheme(
        child: tone == CoveButtonTone.filled
            ? fluent.FilledButton(
                style: padding == null
                    ? null
                    : fluent.ButtonStyle(
                        padding: material.WidgetStatePropertyAll(padding),
                      ),
                onPressed: onPressed,
                child: content,
              )
            : fluent.Button(
                style: padding == null
                    ? null
                    : fluent.ButtonStyle(
                        padding: material.WidgetStatePropertyAll(padding),
                      ),
                onPressed: onPressed,
                child: content,
              ),
      ),
      CoveInterfaceStyle.cupertino =>
        tone == CoveButtonTone.filled
            ? CupertinoButton.filled(
                padding: padding,
                onPressed: onPressed,
                child: content,
              )
            : CupertinoButton(
                padding: padding,
                foregroundColor:
                    tone == CoveButtonTone.destructive &&
                        CoveCupertinoLayout.usesAndroidStyle(context)
                    ? material.Theme.of(context).colorScheme.coveDestructive
                    : null,
                onPressed: onPressed,
                child: content,
              ),
      CoveInterfaceStyle.material3 => switch (tone) {
        CoveButtonTone.filled => material.FilledButton(
          style: padding == null
              ? null
              : material.FilledButton.styleFrom(padding: padding),
          onPressed: onPressed,
          child: content,
        ),
        CoveButtonTone.outlined => material.OutlinedButton(
          style: padding == null
              ? null
              : material.OutlinedButton.styleFrom(padding: padding),
          onPressed: onPressed,
          child: content,
        ),
        CoveButtonTone.text => material.TextButton(
          style: padding == null
              ? null
              : material.TextButton.styleFrom(padding: padding),
          onPressed: onPressed,
          child: content,
        ),
        CoveButtonTone.destructive => material.FilledButton(
          style: material.FilledButton.styleFrom(
            backgroundColor: material.Theme.of(context).colorScheme.error,
            foregroundColor: material.Theme.of(context).colorScheme.onError,
            padding: padding,
          ),
          onPressed: onPressed,
          child: content,
        ),
      },
    };
    return coveTvControl(
      context,
      child: button,
      onActivate: onPressed,
      autofocus: autofocus,
      borderRadius: BorderRadius.circular(12),
    );
  }
}

/// A text input with platform-native field chrome and shared form semantics.
class CoveTextField extends material.StatelessWidget {
  const CoveTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.label,
    this.placeholder,
    this.helperText,
    this.errorText,
    this.prefix,
    this.suffix,
    this.obscureText = false,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.enabled = true,
    this.autofocus = false,
    this.minLines,
    this.maxLines = 1,
    this.maxLength,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
  });

  final material.TextEditingController? controller;
  final material.FocusNode? focusNode;
  final String? label;
  final String? placeholder;
  final String? helperText;
  final String? errorText;
  final material.Widget? prefix;
  final material.Widget? suffix;
  final bool obscureText;
  final bool autocorrect;
  final bool enableSuggestions;
  final bool enabled;
  final bool autofocus;
  final int? minLines;
  final int maxLines;
  final int? maxLength;
  final material.TextInputType? keyboardType;
  final material.TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  material.Widget build(material.BuildContext context) {
    final style = CoveDesignSystemScope.of(context);
    final nativeField = switch (style) {
      CoveInterfaceStyle.fluent => CoveWindowsFluentTheme(
        child: fluent.TextBox(
          controller: controller,
          focusNode: focusNode,
          placeholder: placeholder,
          prefix: prefix,
          suffix: suffix,
          obscureText: obscureText,
          autocorrect: autocorrect,
          enableSuggestions: enableSuggestions,
          enabled: enabled,
          autofocus: autofocus,
          minLines: minLines,
          maxLines: maxLines,
          maxLength: maxLength,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          inputFormatters: inputFormatters,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
        ),
      ),
      CoveInterfaceStyle.cupertino => CupertinoTextField(
        controller: controller,
        focusNode: focusNode,
        placeholder: placeholder,
        prefix: prefix,
        suffix: suffix,
        obscureText: obscureText,
        autocorrect: autocorrect,
        enableSuggestions: enableSuggestions,
        enabled: enabled,
        autofocus: autofocus,
        minLines: minLines,
        maxLines: maxLines,
        maxLength: maxLength,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        inputFormatters: inputFormatters,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
      ),
      CoveInterfaceStyle.material3 => material.TextField(
        controller: controller,
        focusNode: focusNode,
        obscureText: obscureText,
        autocorrect: autocorrect,
        enableSuggestions: enableSuggestions,
        enabled: enabled,
        autofocus: autofocus,
        minLines: minLines,
        maxLines: maxLines,
        maxLength: maxLength,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        inputFormatters: inputFormatters,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        decoration: material.InputDecoration(
          labelText: label,
          hintText: placeholder,
          helperText: helperText,
          errorText: errorText,
          prefixIcon: prefix,
          suffixIcon: suffix,
        ),
      ),
    };
    final field = style == CoveInterfaceStyle.fluent
        ? material.IntrinsicHeight(child: nativeField)
        : nativeField;
    if (style == CoveInterfaceStyle.material3 ||
        (label == null && helperText == null && errorText == null)) {
      return field;
    }
    return material.Column(
      mainAxisSize: style == CoveInterfaceStyle.fluent
          ? material.MainAxisSize.min
          : material.MainAxisSize.max,
      crossAxisAlignment: material.CrossAxisAlignment.start,
      children: [
        if (label != null) ...[
          material.Text(
            label!,
            style: material.Theme.of(context).textTheme.labelLarge,
          ),
          const material.SizedBox(height: 6),
        ],
        field,
        if (helperText != null) ...[
          const material.SizedBox(height: 4),
          material.Text(
            helperText!,
            style: material.Theme.of(context).textTheme.bodySmall,
          ),
        ],
        if (errorText != null) ...[
          const material.SizedBox(height: 4),
          material.Text(
            errorText!,
            style: material.TextStyle(
              color: material.Theme.of(context).colorScheme.error,
            ),
          ),
        ],
      ],
    );
  }
}

class CoveSearchField extends material.StatelessWidget {
  const CoveSearchField({
    super.key,
    this.controller,
    this.focusNode,
    required this.hintText,
    this.autofocus = false,
    this.onSubmitted,
    this.onChanged,
    this.onCancel,
    this.showCancel = false,
  });

  final material.TextEditingController? controller;
  final material.FocusNode? focusNode;
  final String hintText;
  final bool autofocus;
  final material.ValueChanged<String>? onSubmitted;
  final material.ValueChanged<String>? onChanged;
  final material.VoidCallback? onCancel;
  final bool showCancel;

  @override
  material.Widget build(material.BuildContext context) {
    final field = CoveTextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      placeholder: hintText,
      prefix: const material.Icon(material.Icons.search_rounded),
      textInputAction: material.TextInputAction.search,
      onSubmitted: onSubmitted,
      onChanged: onChanged,
    );
    if (!showCancel || onCancel == null) return field;
    return material.Row(
      children: [
        material.Expanded(child: field),
        CoveButton(
          tone: CoveButtonTone.text,
          onPressed: onCancel,
          child: material.Text(context.l10n.text('取消')),
        ),
      ],
    );
  }
}

class CoveContentState extends material.StatelessWidget {
  const CoveContentState({
    super.key,
    required this.icon,
    required this.message,
    this.title,
    this.onRetry,
    this.loading = false,
  });

  final String? title;
  final material.IconData icon;
  final String message;
  final material.VoidCallback? onRetry;
  final bool loading;

  @override
  material.Widget build(material.BuildContext context) {
    final theme = material.Theme.of(context);
    final row = material.Row(
      mainAxisSize: title == null
          ? material.MainAxisSize.min
          : material.MainAxisSize.max,
      children: [
        if (loading)
          const material.SizedBox.square(
            dimension: 22,
            child: material.CircularProgressIndicator(strokeWidth: 2.5),
          )
        else
          material.Icon(
            icon,
            size: 24,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        const material.SizedBox(width: 10),
        material.Flexible(
          child: material.Text(message, style: theme.textTheme.bodyMedium),
        ),
        if (onRetry != null) ...[
          const material.SizedBox(width: 12),
          CoveButton(
            tone: CoveButtonTone.text,
            onPressed: onRetry,
            icon: const material.Icon(material.Icons.refresh_rounded, size: 18),
            child: material.Text(context.l10n.text('重试')),
          ),
        ],
      ],
    );
    if (title == null) return material.Center(child: row);
    return material.Column(
      crossAxisAlignment: material.CrossAxisAlignment.start,
      children: [
        material.Padding(
          padding: const material.EdgeInsets.fromLTRB(20, 22, 20, 10),
          child: material.Text(title!, style: theme.textTheme.titleLarge),
        ),
        material.Padding(
          padding: const material.EdgeInsets.symmetric(horizontal: 20),
          child: row,
        ),
      ],
    );
  }
}

/// Form-aware variant of [CoveTextField] that preserves validation semantics
/// while changing the visual field implementation per platform.
class CoveTextFormField extends material.StatelessWidget {
  const CoveTextFormField({
    super.key,
    this.controller,
    this.focusNode,
    this.label,
    this.placeholder,
    this.helperText,
    this.suffix,
    this.obscureText = false,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.enabled = true,
    this.autofocus = false,
    this.maxLines = 1,
    this.maxLength,
    this.keyboardType,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.validator,
  });

  final material.TextEditingController? controller;
  final material.FocusNode? focusNode;
  final String? label;
  final String? placeholder;
  final String? helperText;
  final material.Widget? suffix;
  final bool obscureText;
  final bool autocorrect;
  final bool enableSuggestions;
  final bool enabled;
  final bool autofocus;
  final int maxLines;
  final int? maxLength;
  final material.TextInputType? keyboardType;
  final material.TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;

  @override
  material.Widget build(material.BuildContext context) {
    final style = CoveDesignSystemScope.of(context);
    if (style == CoveInterfaceStyle.material3) {
      return material.TextFormField(
        controller: controller,
        focusNode: focusNode,
        obscureText: obscureText,
        autocorrect: autocorrect,
        enableSuggestions: enableSuggestions,
        enabled: enabled,
        autofocus: autofocus,
        maxLines: maxLines,
        maxLength: maxLength,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        onChanged: onChanged,
        onFieldSubmitted: onSubmitted,
        validator: validator,
        decoration: material.InputDecoration(
          labelText: label,
          hintText: placeholder,
          helperText: helperText,
          suffixIcon: suffix,
        ),
      );
    }
    return material.FormField<String>(
      initialValue: controller?.text,
      validator: validator,
      builder: (field) => CoveTextField(
        controller: controller,
        focusNode: focusNode,
        label: label,
        placeholder: placeholder,
        helperText: helperText,
        errorText: field.errorText,
        suffix: suffix,
        obscureText: obscureText,
        autocorrect: autocorrect,
        enableSuggestions: enableSuggestions,
        enabled: enabled,
        autofocus: autofocus,
        maxLines: maxLines,
        maxLength: maxLength,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        onChanged: (value) {
          field.didChange(value);
          onChanged?.call(value);
        },
        onSubmitted: onSubmitted,
      ),
    );
  }
}

class CoveIconButton extends material.StatelessWidget {
  const CoveIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.autofocus = false,
  });

  final material.Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool autofocus;

  @override
  material.Widget build(material.BuildContext context) {
    final button = switch (CoveDesignSystemScope.of(context)) {
      CoveInterfaceStyle.fluent => CoveWindowsFluentTheme(
        child: tooltip == null
            ? material.SizedBox.square(
                dimension: 40,
                child: fluent.IconButton(icon: icon, onPressed: onPressed),
              )
            : fluent.Tooltip(
                message: tooltip!,
                child: material.SizedBox.square(
                  dimension: 40,
                  child: fluent.IconButton(icon: icon, onPressed: onPressed),
                ),
              ),
      ),
      CoveInterfaceStyle.cupertino => CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: onPressed,
        child: icon,
      ),
      CoveInterfaceStyle.material3 => material.IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: icon,
      ),
    };
    return coveTvControl(
      context,
      child: button,
      onActivate: onPressed,
      autofocus: autofocus,
      borderRadius: BorderRadius.circular(20),
    );
  }
}

class CoveMenuAction {
  const CoveMenuAction({
    required this.label,
    required this.onPressed,
    this.key,
    this.icon,
    this.selected = false,
    this.destructive = false,
    this.separatorBefore = false,
  });

  final Key? key;
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool selected;
  final bool destructive;
  final bool separatorBefore;
}

typedef CoveMenuOpener = void Function({material.Offset? position});

typedef CoveMenuButtonBuilder = material.Widget Function(
  material.BuildContext context,
  CoveMenuOpener onPressed,
  bool isOpen,
);

/// A semantic menu trigger whose popup presentation follows the active
/// platform backend: MenuAnchor, Fluent Flyout, or a Cupertino action sheet.
class CoveMenuButton extends material.StatefulWidget {
  const CoveMenuButton({
    super.key,
    required this.actions,
    required this.builder,
    this.minimumWidth = 208,
    this.maximumHeight,
    this.onOpenChanged,
    this.focusTrigger = true,
    this.cupertinoPressToOpen = false,
  });

  final List<CoveMenuAction> actions;
  final CoveMenuButtonBuilder builder;
  final double minimumWidth;
  final double? maximumHeight;
  final ValueChanged<bool>? onOpenChanged;
  final bool focusTrigger;
  final bool cupertinoPressToOpen;

  @override
  material.State<CoveMenuButton> createState() => _CoveMenuButtonState();
}

class _CoveMenuButtonState extends material.State<CoveMenuButton> {
  final _fluentController = fluent.FlyoutController();
  bool _reportedOpen = false;

  void _syncOpenState(bool open) {
    if (_reportedOpen == open) return;
    _reportedOpen = open;
    material.WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _reportedOpen == open) widget.onOpenChanged?.call(open);
    });
  }

  @override
  void dispose() {
    _fluentController.dispose();
    super.dispose();
  }

  void _invoke(CoveMenuAction action, {VoidCallback? close}) {
    if (action.onPressed == null) return;
    close?.call();
    action.onPressed!();
  }

  material.MenuStyle _menuStyle(BuildContext context) {
    final scheme = material.Theme.of(context).colorScheme;
    return material.MenuStyle(
      backgroundColor: material.WidgetStatePropertyAll(
        scheme.surfaceContainerHigh,
      ),
      surfaceTintColor: const material.WidgetStatePropertyAll(
        material.Colors.transparent,
      ),
      minimumSize: material.WidgetStatePropertyAll(
        material.Size(widget.minimumWidth, 0),
      ),
      maximumSize: widget.maximumHeight == null
          ? null
          : material.WidgetStatePropertyAll(
              material.Size(double.infinity, widget.maximumHeight!),
            ),
      padding: const material.WidgetStatePropertyAll(
        material.EdgeInsets.symmetric(vertical: 4),
      ),
      shape: const material.WidgetStatePropertyAll(
        material.RoundedRectangleBorder(
          borderRadius: material.BorderRadius.all(material.Radius.circular(12)),
        ),
      ),
    );
  }

  material.Widget _material(BuildContext context) {
    final selectedIndex = widget.actions.indexWhere(
      (action) => action.selected && action.onPressed != null,
    );
    final firstEnabledIndex = widget.actions.indexWhere(
      (action) => action.onPressed != null,
    );
    final autofocusIndex = selectedIndex >= 0
        ? selectedIndex
        : firstEnabledIndex;
    final menuChildren = <material.Widget>[];
    for (var index = 0; index < widget.actions.length; index++) {
      final action = widget.actions[index];
      if (action.separatorBefore) {
        menuChildren.add(const material.Divider(height: 9));
      }
      menuChildren.add(
        coveTvControl(
          context,
          onActivate: action.onPressed == null ? null : () => _invoke(action),
          autofocus: index == autofocusIndex,
          borderRadius: BorderRadius.circular(12),
          child: material.MenuItemButton(
            key: action.key,
            onPressed: action.onPressed == null ? null : () => _invoke(action),
            leadingIcon: action.icon == null
                ? null
                : material.Icon(action.icon),
            trailingIcon: action.selected
                ? const material.Icon(material.Icons.check_rounded)
                : null,
            child: material.Text(action.label),
          ),
        ),
      );
    }
    return material.MenuAnchor(
      style: _menuStyle(context),
      consumeOutsideTap: true,
      menuChildren: menuChildren,
      builder: (context, controller, child) {
        _syncOpenState(controller.isOpen);
        void toggle({material.Offset? position}) {
          if (controller.isOpen) {
            controller.close();
          } else {
            controller.open(position: position);
          }
        }

        final trigger = widget.builder(context, toggle, controller.isOpen);
        if (!widget.focusTrigger) return trigger;
        return coveTvControl(
          context,
          onActivate: () => toggle(),
          borderRadius: BorderRadius.circular(20),
          child: trigger,
        );
      },
    );
  }

  material.Widget _fluent(BuildContext context) => CoveWindowsFluentTheme(
    child: material.AnimatedBuilder(
      animation: _fluentController,
      builder: (context, _) {
        _syncOpenState(_fluentController.isOpen);
        return fluent.FlyoutTarget(
          controller: _fluentController,
          child: widget.builder(context, ({material.Offset? position}) {
            if (_fluentController.isOpen) {
              _fluentController.close();
              return;
            }
            final inheritedTheme = material.Theme.of(context);
            unawaited(
              _fluentController.showFlyout<void>(
                position: position,
                builder: (_) => material.Theme(
                  data: inheritedTheme,
                  child: CoveWindowsFluentTheme(
                    child: fluent.MenuFlyout(
                    items: [
                      for (final action in widget.actions) ...[
                        if (action.separatorBefore)
                          const fluent.MenuFlyoutSeparator(),
                        fluent.MenuFlyoutItem(
                          key: action.key,
                          leading: action.icon == null
                              ? null
                              : material.Icon(action.icon),
                          text: material.Text(action.label),
                          selected: action.selected,
                          onPressed: action.onPressed == null
                              ? null
                              : () => _invoke(
                                  action,
                                  close: _fluentController.close,
                                ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
          }, _fluentController.isOpen),
        );
      },
    ),
  );

  material.Widget _cupertino(BuildContext context) {
    if (widget.actions.length <= 4 ||
        CoveCupertinoLayout.usesAndroidStyle(context)) {
      void open(BuildContext anchorContext) {
        unawaited(() async {
          widget.onOpenChanged?.call(true);
          try {
            final index = await showCoveCupertinoAnchoredMenu<int>(
              context,
              anchorContext: anchorContext,
              barrierLabel: '关闭菜单',
              items: [
                for (var i = 0; i < widget.actions.length; i++)
                  CoveCupertinoAnchoredMenuItem<int>(
                    key: widget.actions[i].key,
                    value: i,
                    label: widget.actions[i].label,
                    icon: widget.actions[i].icon,
                    selected: widget.actions.any((action) => action.selected)
                        ? widget.actions[i].selected
                        : null,
                    destructive: widget.actions[i].destructive,
                    separatorBefore: widget.actions[i].separatorBefore,
                    enabled: widget.actions[i].onPressed != null,
                  ),
              ],
            );
            if (index != null) widget.actions[index].onPressed?.call();
          } finally {
            widget.onOpenChanged?.call(false);
          }
        }());
      }

      Widget trigger(BuildContext anchorContext) => widget.builder(
        anchorContext,
        ({material.Offset? position}) => open(anchorContext),
        false,
      );

      if (widget.cupertinoPressToOpen &&
          CoveCupertinoLayout.usesAndroidStyle(context)) {
        return CoveCupertinoMenuAnchor(
          onPointerOpen: open,
          builder: trigger,
        );
      }
      return material.Builder(builder: trigger);
    }
    return widget.builder(context, ({material.Offset? position}) {
      unawaited(() async {
        widget.onOpenChanged?.call(true);
        try {
          await showCupertinoModalPopup<void>(
            context: context,
            builder: (context) => CupertinoActionSheet(
              actions: [
                for (final action in widget.actions)
                  CupertinoActionSheetAction(
                    key: action.key,
                    isDestructiveAction: action.destructive,
                    onPressed: () {
                      if (action.onPressed == null) return;
                      Navigator.of(context).pop();
                      action.onPressed!();
                    },
                    child: material.Text(action.label),
                  ),
              ],
            ),
          );
        } finally {
          widget.onOpenChanged?.call(false);
        }
      }());
    }, false);
  }

  @override
  material.Widget build(material.BuildContext context) =>
      switch (CoveDesignSystemScope.of(context)) {
        CoveInterfaceStyle.fluent => _fluent(context),
        CoveInterfaceStyle.cupertino => _cupertino(context),
        CoveInterfaceStyle.material3 => _material(context),
      };
}

class CoveChoiceItem<T> {
  const CoveChoiceItem({required this.value, required this.label});

  final T value;
  final String label;
}

/// An exclusive compact choice group with native control language per backend.
class CoveSegmentedItem<T extends Object> {
  const CoveSegmentedItem({
    required this.value,
    required this.label,
    this.icon,
  });

  final T value;
  final String label;
  final material.Widget? icon;
}

class CoveSegmentedControl<T extends Object> extends material.StatelessWidget {
  const CoveSegmentedControl({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.expanded = false,
    this.backgroundColor,
  }) : assert(items.length >= 2);

  final T value;
  final List<CoveSegmentedItem<T>> items;
  final ValueChanged<T>? onChanged;
  final bool expanded;
  final material.Color? backgroundColor;

  material.Widget _label(CoveSegmentedItem<T> item) => material.Row(
    mainAxisSize: material.MainAxisSize.min,
    children: [
      if (item.icon != null) ...[item.icon!, const material.SizedBox(width: 6)],
      material.Flexible(
        child: material.Text(
          item.label,
          maxLines: 1,
          softWrap: false,
          overflow: material.TextOverflow.ellipsis,
        ),
      ),
    ],
  );

  material.Widget _cupertinoLabel(
    material.BuildContext context,
    CoveSegmentedItem<T> item,
  ) {
    final selected = item.value == value;
    final enabled = onChanged != null;
    final useAndroidStyle = CoveCupertinoLayout.usesAndroidStyle(context);
    final color = enabled
        ? selected
              ? CupertinoColors.label.resolveFrom(context)
              : CupertinoColors.secondaryLabel.resolveFrom(context)
        : CupertinoColors.tertiaryLabel.resolveFrom(context);
    return material.SizedBox(
      height: 32,
      child: material.Center(
        child: material.Padding(
          padding: material.EdgeInsets.symmetric(horizontal: useAndroidStyle ? 6 : 10),
          child: material.IconTheme.merge(
            data: material.IconThemeData(color: color, size: 16),
            child: material.DefaultTextStyle(
              style: (useAndroidStyle
                      ? CoveTextStyle.footnote.of(
                          context,
                          emphasized: selected,
                        )
                      : CoveCupertinoTypography.body(context))
                  .copyWith(
                    color: color,
                    fontWeight: selected ? material.FontWeight.w600 : material.FontWeight.w500,
                  ),
              child: _label(item),
            ),
          ),
        ),
      ),
    );
  }

  @override
  material.Widget build(material.BuildContext context) {
    final style = CoveDesignSystemScope.of(context);
    if (DeviceLayout.isTv(context) && (style == CoveInterfaceStyle.material3)) {
      final scheme = material.Theme.of(context).colorScheme;
      return material.FocusTraversalGroup(
        policy: material.WidgetOrderTraversalPolicy(),
        child: material.Row(
          mainAxisSize: expanded
              ? material.MainAxisSize.max
              : material.MainAxisSize.min,
          children: [
            for (var index = 0; index < items.length; index++)
              if (expanded)
                material.Expanded(
                  child: coveTvControl(
                    context,
                    onActivate: onChanged == null
                        ? null
                        : () => onChanged!(items[index].value),
                    autofocus: items[index].value == value,
                    borderRadius: BorderRadius.circular(10),
                    child: material.TextButton(
                      style: material.TextButton.styleFrom(
                        minimumSize: const material.Size(0, 44),
                        padding: const material.EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        tapTargetSize:
                            material.MaterialTapTargetSize.shrinkWrap,
                        foregroundColor: items[index].value == value
                            ? scheme.onSecondaryContainer
                            : scheme.onSurfaceVariant,
                        backgroundColor: items[index].value == value
                            ? scheme.secondaryContainer
                            : material.Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: onChanged == null
                          ? null
                          : () => onChanged!(items[index].value),
                      child: _label(items[index]),
                    ),
                  ),
                )
              else
                coveTvControl(
                  context,
                  onActivate: onChanged == null
                      ? null
                      : () => onChanged!(items[index].value),
                  autofocus: items[index].value == value,
                  borderRadius: BorderRadius.circular(10),
                  child: material.TextButton(
                    style: material.TextButton.styleFrom(
                      minimumSize: const material.Size(0, 44),
                      padding: const material.EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      tapTargetSize: material.MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: items[index].value == value
                          ? scheme.onSecondaryContainer
                          : scheme.onSurfaceVariant,
                      backgroundColor: items[index].value == value
                          ? scheme.secondaryContainer
                          : material.Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: onChanged == null
                        ? null
                        : () => onChanged!(items[index].value),
                    child: _label(items[index]),
                  ),
                ),
          ],
        ),
      );
    }
    return switch (style) {
      CoveInterfaceStyle.fluent => CoveWindowsFluentTheme(
        child: material.Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final item in items)
              fluent.ToggleButton(
                checked: item.value == value,
                semanticLabel: item.label,
                onChanged: onChanged == null
                    ? null
                    : (checked) {
                        if (checked) onChanged!(item.value);
                      },
                child: _label(item),
              ),
          ],
        ),
      ),
      CoveInterfaceStyle.cupertino when CoveCupertinoLayout.usesAndroidStyle(context) =>
        _androidCupertinoSegments(context),
      CoveInterfaceStyle.cupertino => material.Container(
        height: CoveCupertinoTokens.floatingPillRadius * 2,
        padding: const material.EdgeInsets.all(4),
        decoration: CoveCupertinoLayout.usesAndroidStyle(context)
            ? material.ShapeDecoration(
                color: material.Theme.of(context).colorScheme.surfaceContainerHighest,
                shape: material.RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(
                    CoveCupertinoTokens.floatingPillRadius,
                  ),
                ),
              )
            : material.BoxDecoration(
                color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
                borderRadius: BorderRadius.circular(
                  CoveCupertinoTokens.floatingPillRadius,
                ),
              ),
        child: material.Row(
          mainAxisSize: expanded
              ? material.MainAxisSize.max
              : material.MainAxisSize.min,
          children: [
            for (final item in items)
              if (expanded)
                material.Expanded(child: _cupertinoSegment(context, item))
              else
                _cupertinoSegment(context, item),
          ],
        ),
      ),
      CoveInterfaceStyle.material3 => material.SegmentedButton<T>(
        segments: [
          for (final item in items)
            material.ButtonSegment<T>(
              value: item.value,
              icon: item.icon,
              label: material.Text(
                item.label,
                maxLines: 1,
                softWrap: false,
                overflow: material.TextOverflow.ellipsis,
              ),
            ),
        ],
        selected: {value},
        showSelectedIcon: false,
        expandedInsets: expanded ? material.EdgeInsets.zero : null,
        onSelectionChanged: onChanged == null
            ? null
            : (selection) => onChanged!(selection.first),
      ),
    };
  }

  material.Widget _androidCupertinoSegments(material.BuildContext context) {
    final index = items.indexWhere((item) => item.value == value);
    final brightness = material.Theme.of(context).brightness;
    final dark = brightness == material.Brightness.dark;
    final duration = CoveMotion.duration(
      context,
      standard: const Duration(milliseconds: 250),
      reduced: Duration.zero,
    );
    final control = material.Container(
      height: 38,
      padding: const material.EdgeInsets.all(3),
      decoration: material.ShapeDecoration(
        color:
            backgroundColor ??
            CupertinoColors.tertiarySystemFill.resolveFrom(context),
        shape: material.RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(19),
          side: material.BorderSide(
            color: CupertinoColors.separator
                .resolveFrom(context)
                .withValues(alpha: dark ? .28 : .18),
            width: 0.5,
          ),
        ),
      ),
      child: material.Stack(
        children: [
          if (index >= 0)
            material.AnimatedAlign(
              duration: duration,
              curve: material.Curves.easeOutCubic,
              alignment: material.AlignmentDirectional(
                index * 2 / (items.length - 1) - 1,
                0,
              ),
              child: material.FractionallySizedBox(
                widthFactor: 1 / items.length,
                heightFactor: 1,
                child: material.DecoratedBox(
                  decoration: material.ShapeDecoration(
                    color: (dark
                            ? const material.Color(0xFF3A3A3E)
                            : CupertinoColors.white)
                        .withValues(alpha: onChanged == null ? .6 : 1),
                    shadows: const [
                      material.BoxShadow(
                        color: material.Color(0x1A000000),
                        blurRadius: 6,
                        offset: material.Offset(0, 2),
                      ),
                    ],
                    shape: material.RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: material.BorderSide(
                        color: dark
                            ? const material.Color(0x26FFFFFF)
                            : const material.Color(0x12000000),
                        width: 0.5,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          material.Row(
            children: [
              for (final item in items)
                material.Expanded(
                  child: material.Semantics(
                    selected: item.value == value,
                    child: CupertinoButton(
                      minimumSize: material.Size.zero,
                      padding: material.EdgeInsets.zero,
                      onPressed: onChanged == null
                          ? null
                          : item.value == value
                          ? () {}
                          : () => onChanged!(item.value),
                      child: _cupertinoLabel(context, item),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
    return expanded ? control : material.IntrinsicWidth(child: control);
  }

  material.Widget _cupertinoSegment(
    material.BuildContext context,
    CoveSegmentedItem<T> item,
  ) => material.Semantics(
    selected: item.value == value,
    child: material.AnimatedContainer(
      duration: CoveCupertinoTokens.stateDuration,
      curve: material.Curves.easeOutCubic,
      decoration: CoveCupertinoLayout.usesAndroidStyle(context)
          ? material.ShapeDecoration(
              color: item.value == value
                  ? material.Theme.of(context).colorScheme.primary.withValues(
                      alpha: onChanged == null ? .45 : 1,
                    )
                  : material.Colors.transparent,
              shape: material.RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(
                  CoveCupertinoTokens.floatingPillRadius - 4,
                ),
              ),
            )
          : material.BoxDecoration(
              color: item.value == value
                  ? CupertinoColors.systemBackground.resolveFrom(context)
                  : material.Colors.transparent,
              borderRadius: BorderRadius.circular(
                CoveCupertinoTokens.floatingPillRadius - 4,
              ),
            ),
      child: CupertinoButton(
        minimumSize: material.Size.zero,
        padding: material.EdgeInsets.zero,
        onPressed: onChanged == null ? null : () => onChanged!(item.value),
        child: _cupertinoLabel(context, item),
      ),
    ),
  );
}

/// A compact selectable token used for filters and other multi-select facets.
class CoveSelectionChip extends material.StatelessWidget {
  const CoveSelectionChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  material.Widget build(material.BuildContext context) =>
      switch (CoveDesignSystemScope.of(context)) {
        CoveInterfaceStyle.fluent => CoveWindowsFluentTheme(
          child: fluent.ToggleButton(
            checked: selected,
            semanticLabel: label,
            onChanged: onPressed == null ? null : (_) => onPressed!(),
            child: material.Text(label),
          ),
        ),
        CoveInterfaceStyle.cupertino => CupertinoButton(
          padding: const material.EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 6,
          ),
          minimumSize: material.Size.zero,
          color: selected
              ? CoveCupertinoLayout.usesAndroidStyle(context)
                    ? CoveCupertinoColors.selectionAccent(context).withValues(alpha: .14)
                    : CupertinoColors.activeBlue.resolveFrom(context)
              : CupertinoColors.tertiarySystemFill.resolveFrom(context),
          borderRadius: BorderRadius.circular(16),
          onPressed: onPressed,
          child: material.Text(
            label,
            style: material.TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: selected
                  ? CoveCupertinoLayout.usesAndroidStyle(context)
                        ? CoveCupertinoColors.selectionAccent(context)
                        : CupertinoColors.white
                  : CupertinoColors.label.resolveFrom(context),
            ),
          ),
        ),
        CoveInterfaceStyle.material3 => coveTvControl(
          context,
          onActivate: onPressed,
          borderRadius: BorderRadius.circular(20),
          child: material.ChoiceChip(
            label: material.Text(label),
            selected: selected,
            onSelected: onPressed == null ? null : (_) => onPressed!(),
          ),
        ),
      };
}

/// A compact command token used for history and suggestion shortcuts.
class CoveActionChip extends material.StatelessWidget {
  const CoveActionChip({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final material.Widget? icon;

  material.Widget _content() => material.Row(
    mainAxisSize: material.MainAxisSize.min,
    children: [
      if (icon != null) ...[icon!, const material.SizedBox(width: 6)],
      material.Text(label),
    ],
  );

  @override
  material.Widget build(material.BuildContext context) =>
      switch (CoveDesignSystemScope.of(context)) {
        CoveInterfaceStyle.fluent => CoveWindowsFluentTheme(
          child: fluent.Button(onPressed: onPressed, child: _content()),
        ),
        CoveInterfaceStyle.cupertino => CupertinoButton(
          padding: const material.EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 6,
          ),
          minimumSize: material.Size.zero,
          color: CupertinoColors.systemGrey5.resolveFrom(context),
          onPressed: onPressed,
          child: _content(),
        ),
        CoveInterfaceStyle.material3 => coveTvControl(
          context,
          onActivate: onPressed,
          borderRadius: BorderRadius.circular(20),
          child: material.ActionChip(
            avatar: icon,
            label: material.Text(label),
            onPressed: onPressed,
          ),
        ),
      };
}

/// Form-aware compact selection control with platform-native presentation.
class CoveChoiceFormField<T> extends material.StatelessWidget {
  const CoveChoiceFormField({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.label,
    this.enabled = true,
    this.validator,
  }) : assert(items.length >= 2);

  final T value;
  final List<CoveChoiceItem<T>> items;
  final ValueChanged<T>? onChanged;
  final String? label;
  final bool enabled;
  final FormFieldValidator<T>? validator;

  @override
  material.Widget build(material.BuildContext context) {
    final style = CoveDesignSystemScope.of(context);
    if (style == CoveInterfaceStyle.material3) {
      final field = material.DropdownButtonFormField<T>(
        initialValue: value,
        decoration: material.InputDecoration(labelText: label),
        items: [
          for (final item in items)
            material.DropdownMenuItem(
              value: item.value,
              child: material.Text(item.label),
            ),
        ],
        onChanged: !enabled || onChanged == null
            ? null
            : (next) {
                if (next == null && !items.any((item) => item.value == null)) {
                  return;
                }
                onChanged!(next as T);
              },
        validator: validator,
      );
      return material.Shortcuts(
        shortcuts: coveActivationShortcuts,
        child: field,
      );
    }
    return material.FormField<T>(
      initialValue: value,
      validator: validator,
      builder: (field) {
        final selected = items.firstWhere((item) => item.value == field.value);
        if (style == CoveInterfaceStyle.fluent) {
          return material.Column(
            crossAxisAlignment: material.CrossAxisAlignment.start,
            children: [
              if (label != null) ...[
                material.Text(
                  label!,
                  style: material.Theme.of(context).textTheme.labelLarge,
                ),
                const material.SizedBox(height: 6),
              ],
              CoveWindowsFluentTheme(
                child: fluent.ComboBox<T>(
                  value: selected.value,
                  isExpanded: true,
                  onChanged: !enabled || onChanged == null
                      ? null
                      : (next) {
                          if (next == null &&
                              !items.any((item) => item.value == null)) {
                            return;
                          }
                          field.didChange(next);
                          onChanged!(next as T);
                        },
                  items: [
                    for (final item in items)
                      fluent.ComboBoxItem<T>(
                        value: item.value,
                        child: material.Text(item.label),
                      ),
                  ],
                ),
              ),
              if (field.errorText != null) ...[
                const material.SizedBox(height: 4),
                material.Text(
                  field.errorText!,
                  style: material.TextStyle(
                    color: material.Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
            ],
          );
        }
        material.Widget choiceButton(VoidCallback? onPressed) =>
            CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: onPressed,
              child: material.Row(
                mainAxisAlignment: material.MainAxisAlignment.spaceBetween,
                children: [
                  material.Text(label ?? ''),
                  material.Text(selected.label),
                ],
              ),
            );

        if (CoveCupertinoLayout.usesAndroidStyle(context)) {
          final canChange = enabled && onChanged != null;
          Future<void> showChoices(BuildContext anchorContext) async {
            if (!canChange) return;
            final index = await showCoveCupertinoAnchoredMenu<int>(
              context,
              anchorContext: anchorContext,
              barrierLabel: label ?? '关闭选项',
              items: [
                for (var i = 0; i < items.length; i++)
                  CoveCupertinoAnchoredMenuItem<int>(
                    value: i,
                    label: items[i].label,
                    selected: items[i].value == field.value,
                  ),
              ],
            );
            if (index == null || !field.mounted) return;
            final next = items[index].value;
            field.didChange(next);
            onChanged!(next);
          }

          return CoveCupertinoMenuAnchor(
            enabled: canChange,
            onPointerOpen: showChoices,
            builder: (anchorContext) => choiceButton(
              canChange ? () => showChoices(anchorContext) : null,
            ),
          );
        }

        return material.Builder(
          builder: (anchorContext) => choiceButton(
            !enabled || onChanged == null
                ? null
                : () async {
                    final next = items.length <= 4
                        ? await showCoveCupertinoAnchoredMenu<T>(
                            context,
                            anchorContext: anchorContext,
                            barrierLabel: label ?? '关闭选项',
                            items: [
                              for (final item in items)
                                CoveCupertinoAnchoredMenuItem<T>(
                                  value: item.value,
                                  label: item.label,
                                  selected: item.value == field.value,
                                ),
                            ],
                          )
                        : await showCupertinoModalPopup<T>(
                            context: context,
                            builder: (sheetContext) => CupertinoActionSheet(
                              title: label == null
                                  ? null
                                  : material.Text(label!),
                              actions: [
                                for (final item in items)
                                  CupertinoActionSheetAction(
                                    isDefaultAction:
                                        item.value == selected.value,
                                    onPressed: () =>
                                        Navigator.of(sheetContext)
                                            .pop(item.value),
                                    child: material.Text(item.label),
                                  ),
                              ],
                              cancelButton: CupertinoActionSheetAction(
                                onPressed: () =>
                                    Navigator.of(sheetContext).pop(),
                                child: const material.Text('取消'),
                              ),
                            ),
                          );
                    if (next == null || !field.mounted) return;
                    field.didChange(next);
                    onChanged!(next);
                  },
          ),
        );
      },
    );
  }
}

/// A platform-native binary setting control.
class CoveSwitch extends material.StatelessWidget {
  const CoveSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;

  @override
  material.Widget build(material.BuildContext context) =>
      switch (CoveDesignSystemScope.of(context)) {
        CoveInterfaceStyle.fluent => CoveWindowsFluentTheme(
          child: fluent.ToggleSwitch(
            checked: value,
            onChanged: onChanged,
            semanticLabel: label,
          ),
        ),
        CoveInterfaceStyle.cupertino =>
          CoveCupertinoLayout.usesAndroidStyle(context)
              ? CoveCupertinoSwitch(value: value, onChanged: onChanged, label: label)
              : CupertinoSwitch(
                  value: value,
                  activeTrackColor: CoveCupertinoColors.controlAccent(context),
                  onChanged: onChanged,
                ),
        CoveInterfaceStyle.material3 => material.Switch(
          value: value,
          onChanged: onChanged,
        ),
      };
}

/// A shared content surface. Platform shells keep ownership of page layout,
/// while feature-level panels can use this without selecting a widget kit.
class CoveCard extends material.StatelessWidget {
  const CoveCard({super.key, required this.child, this.padding});

  final material.Widget child;
  final material.EdgeInsetsGeometry? padding;

  @override
  material.Widget build(material.BuildContext context) {
    final content = material.Padding(
      padding: padding ?? const material.EdgeInsets.all(CoveDesign.space16),
      child: child,
    );
    return switch (CoveDesignSystemScope.of(context)) {
      CoveInterfaceStyle.fluent => CoveWindowsFluentTheme(
        child: ClipRSuperellipse(
          borderRadius: CoveWindowsFluentTokens.sectionBorderRadius,
          child: fluent.Card(child: content),
        ),
      ),
      CoveInterfaceStyle.cupertino => material.DecoratedBox(
        decoration: BoxDecoration(
          color: CupertinoColors.secondarySystemGroupedBackground.resolveFrom(
            context,
          ),
          borderRadius: CoveDesign.contentSurfaceBorderRadius,
        ),
        child: content,
      ),
      CoveInterfaceStyle.material3 => material.Card(
        clipBehavior: material.Clip.antiAlias,
        child: content,
      ),
    };
  }
}

/// Platform-aware page frame. Feature pages use this for their outer chrome;
/// complex navigation shells remain owned by the platform-specific app shell.
class CovePageScaffold extends material.StatelessWidget {
  const CovePageScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.floatingAction,
    this.onPrimaryAction,
    this.primaryActionIcon = material.Icons.add,
    this.primaryActionTooltip,
  });

  final String title;
  final material.Widget body;
  final List<material.Widget>? actions;
  final material.Widget? floatingAction;
  final VoidCallback? onPrimaryAction;
  final material.IconData primaryActionIcon;
  final String? primaryActionTooltip;

  @override
  material.Widget build(material.BuildContext context) {
    final style = CoveDesignSystemScope.of(context);
    if (style == CoveInterfaceStyle.fluent) {
      final fluentActions = [
        ...?actions,
        if (onPrimaryAction != null)
          CoveIconButton(
            tooltip: primaryActionTooltip,
            icon: material.Icon(primaryActionIcon),
            onPressed: onPrimaryAction,
          ),
      ];
      return CoveWindowsFluentTheme(
        child: material.Builder(
          builder: (context) => fluent.ScaffoldPage(
            header: fluent.PageHeader(
              leading: material.Navigator.canPop(context)
                  ? material.Padding(
                      padding: material.EdgeInsetsDirectional.only(
                        start: fluent.PageHeader.horizontalPadding(context),
                        end: 8,
                      ),
                      child: fluent.Tooltip(
                        message: material.MaterialLocalizations.of(context)
                            .backButtonTooltip,
                        child: material.SizedBox.square(
                          dimension: 40,
                          child: fluent.IconButton(
                            onPressed: () =>
                                material.Navigator.maybePop(context),
                            icon: const material.Icon(
                              material.Icons.arrow_back_rounded,
                            ),
                          ),
                        ),
                      ),
                    )
                  : null,
              title: material.Text(
                title,
                maxLines: 1,
                overflow: material.TextOverflow.ellipsis,
                style: fluent.FluentTheme.of(context).typography.titleLarge,
              ),
              commandBar: fluentActions.isEmpty
                  ? null
                  : material.Row(
                      mainAxisSize: material.MainAxisSize.min,
                      children: fluentActions,
                    ),
            ),
            content: body,
          ),
        ),
      );
    }
    if (style == CoveInterfaceStyle.cupertino) {
      final useAndroidStyle = CoveCupertinoLayout.usesAndroidStyle(context);
      Widget circleButton({
        required IconData icon,
        required String label,
        required VoidCallback? onPressed,
      }) => Semantics(
        button: true,
        label: label,
        child: ExcludeSemantics(
          child: SizedBox.square(
            dimension: 36,
            child: CoveCupertinoFloatingSurface(
              shape: BoxShape.circle,
              child: CupertinoButton(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                onPressed: onPressed,
                child: Icon(
                  icon,
                  size: 18,
                  color: CoveCupertinoColors.controlAccent(context),
                ),
              ),
            ),
          ),
        ),
      );
      final cupertinoAction = onPrimaryAction == null
          ? null
          : useAndroidStyle
          ? circleButton(
              icon: primaryActionIcon,
              label: primaryActionTooltip ?? title,
              onPressed: onPrimaryAction,
            )
          : CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: onPrimaryAction,
              child: material.Icon(primaryActionIcon),
            );
      final pageBg = CoveCupertinoColors.background(context);
      final canPop = material.Navigator.canPop(context);
      return CupertinoPageScaffold(
        backgroundColor: pageBg,
        navigationBar: CupertinoNavigationBar(
          backgroundColor: useAndroidStyle ? pageBg : null,
          border: useAndroidStyle ? null : const Border(),
          automaticallyImplyLeading: !useAndroidStyle,
          leading: useAndroidStyle && canPop
              ? circleButton(
                  icon: CupertinoIcons.back,
                  label: material.MaterialLocalizations.of(
                    context,
                  ).backButtonTooltip,
                  onPressed: () => material.Navigator.maybePop(context),
                )
              : null,
          middle: material.Text(
            title,
            maxLines: 1,
            overflow: material.TextOverflow.ellipsis,
            style: useAndroidStyle
                ? CoveCupertinoTypography.navigationTitle(context)
                : null,
          ),
          trailing:
              cupertinoAction ??
              (actions == null || actions!.isEmpty ? null : actions!.last),
        ),
        child: body,
      );
    }
    return material.Scaffold(
      appBar: material.AppBar(title: material.Text(title), actions: actions),
      body: body,
      floatingActionButton:
          floatingAction ??
          (onPrimaryAction == null
              ? null
              : material.FloatingActionButton(
                  tooltip: primaryActionTooltip,
                  onPressed: onPrimaryAction,
                  child: material.Icon(primaryActionIcon),
                )),
    );
  }
}

class CoveDialogAction {
  const CoveDialogAction({
    required this.label,
    required this.onPressed,
    this.tone = CoveButtonTone.text,
  });

  final String label;
  final VoidCallback? onPressed;
  final CoveButtonTone tone;
}

/// A simple confirmation/form dialog that chooses native dialog controls.
class CoveDialog extends material.StatelessWidget {
  const CoveDialog({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
    this.constraints,
  });

  final material.Widget title;
  final material.Widget content;
  final List<CoveDialogAction> actions;
  final material.BoxConstraints? constraints;

  @override
  material.Widget build(material.BuildContext context) =>
      switch (CoveDesignSystemScope.of(context)) {
        CoveInterfaceStyle.fluent => material.Padding(
          padding: const material.EdgeInsets.all(CoveDesign.space24),
          child: CoveWindowsFluentTheme(
            child: fluent.ContentDialog(
              title: title,
              content: content,
              constraints: constraints ?? CoveDesign.compactDialogConstraints,
              actions: [
                for (final action in actions)
                  action.tone == CoveButtonTone.filled
                      ? fluent.FilledButton(
                          onPressed: action.onPressed,
                          child: material.Text(action.label),
                        )
                      : fluent.Button(
                          onPressed: action.onPressed,
                          child: material.Text(action.label),
                        ),
              ],
            ),
          ),
        ),
        CoveInterfaceStyle.cupertino when CoveCupertinoLayout.usesAndroidStyle(context) =>
          CoveCupertinoAlert(
            title: title,
            content: content,
            constraints: constraints,
            actions: [
              for (final action in actions)
                CoveCupertinoAlertAction(
                  primary: action.tone == CoveButtonTone.filled,
                  destructive: action.tone == CoveButtonTone.destructive,
                  onPressed: action.onPressed,
                  child: material.Text(action.label),
                ),
            ],
          ),
        CoveInterfaceStyle.cupertino => CupertinoAlertDialog(
          title: title,
          content: content,
          actions: [
            for (final action in actions)
              CupertinoDialogAction(
                isDestructiveAction: action.tone == CoveButtonTone.destructive,
                isDefaultAction: action.tone == CoveButtonTone.filled,
                onPressed: action.onPressed,
                child: material.Text(action.label),
              ),
          ],
        ),
        CoveInterfaceStyle.material3 => material.AlertDialog(
          title: title,
          content: content,
          constraints: constraints,
          actions: [
            for (final action in actions)
              CoveButton(
                onPressed: action.onPressed,
                tone: action.tone,
                child: material.Text(action.label),
              ),
          ],
        ),
      };
}
