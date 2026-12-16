part of 'cove_modal.dart';

class CoveChoiceOption<T> {
  const CoveChoiceOption({
    required this.value,
    required this.label,
    this.description,
    this.icon,
    this.swatch,
  });

  final T value;
  final String label;
  final String? description;
  final IconData? icon;
  final Color? swatch;
}

Future<T?> showCoveChoiceDialog<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  required T? value,
  required List<CoveChoiceOption<T>> choices,
  CoveChoicePresentation presentation = CoveChoicePresentation.dialog,
}) {
  if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
    return showCoveAdaptiveSheet<T>(
      context,
      builder: (sheetContext) => Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: title,
        child: _CoveCupertinoChoiceContent<T>(
          title: title,
          subtitle: subtitle,
          value: value,
          choices: choices,
        ),
      ),
    );
  }
  if (presentation == CoveChoicePresentation.adaptiveSheet) {
    return showCoveAdaptiveSheet<T>(
      context,
      builder: (context) => Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: title,
        child: _CoveChoiceContent<T>(
          title: title,
          subtitle: subtitle,
          value: value,
          choices: choices,
          showDragHandle: MediaQuery.sizeOf(context).width < 720,
        ),
      ),
    );
  }
  return showCoveDialog<T>(
    context,
    builder: (context) => _CoveChoiceDialog<T>(
      title: title,
      subtitle: subtitle,
      value: value,
      choices: choices,
    ),
  );
}

Future<T?> showCoveChoiceSheet<T>(
  BuildContext context, {
  required String title,
  required T value,
  required Map<T, String> choices,
}) => showCoveChoiceDialog<T>(
  context,
  title: title,
  value: value,
  presentation: CoveChoicePresentation.adaptiveSheet,
  choices: [
    for (final entry in choices.entries)
      CoveChoiceOption(value: entry.key, label: entry.value),
  ],
);

class _CoveChoiceDialog<T> extends StatelessWidget {
  const _CoveChoiceDialog({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.choices,
  });

  final String title;
  final String? subtitle;
  final T? value;
  final List<CoveChoiceOption<T>> choices;

  @override
  Widget build(BuildContext context) => _CoveCompactDialogSurface(
    semanticLabel: title,
    child: _CoveChoiceContent<T>(
      title: title,
      subtitle: subtitle,
      value: value,
      choices: choices,
      compact: true,
    ),
  );
}

class _CoveCompactDialogHeader extends StatelessWidget {
  const _CoveCompactDialogHeader({required this.title, required this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}

class _CoveChoiceContent<T> extends StatelessWidget {
  const _CoveChoiceContent({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.choices,
    this.showDragHandle = false,
    this.compact = false,
  });

  final String title;
  final String? subtitle;
  final T? value;
  final List<CoveChoiceOption<T>> choices;
  final bool showDragHandle;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.fluent) {
      return _CoveFluentChoiceContent<T>(
        title: title,
        subtitle: subtitle,
        value: value,
        choices: choices,
        showDragHandle: showDragHandle,
        compact: compact,
      );
    }
    if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
      return _CoveCupertinoChoiceContent<T>(
        title: title,
        subtitle: subtitle,
        value: value,
        choices: choices,
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (compact)
          _CoveCompactDialogHeader(title: title, subtitle: subtitle)
        else
          CoveModalHeader(
            title: title,
            subtitle: subtitle,
            showDragHandle: showDragHandle,
          ),
        if (!compact)
          Divider(
            height: 1,
            color: scheme.outlineVariant.withValues(alpha: .7),
          ),
        Flexible(
          child: RadioGroup<T>(
            groupValue: value,
            onChanged: (selection) {
              if (selection != null) Navigator.of(context).pop(selection);
            },
            child: ListView.separated(
              shrinkWrap: true,
              padding: EdgeInsets.symmetric(vertical: compact ? 8 : 8),
              itemCount: choices.length,
              separatorBuilder: (_, _) => Divider(
                height: 1,
                indent: compact ? 56 : 72,
                endIndent: compact ? 20 : 20,
                color: scheme.outlineVariant.withValues(alpha: .45),
              ),
              itemBuilder: (context, index) {
                final option = choices[index];
                final selected = option.value == value;
                final foreground = scheme.onSurface;
                final autofocus = selected || (value == null && index == 0);
                void select() => Navigator.of(context).pop(option.value);
                return Semantics(
                  button: true,
                  selected: selected,
                  inMutuallyExclusiveGroup: true,
                  label: option.label,
                  onTap: select,
                  child: coveTvControl(
                    context,
                    onActivate: select,
                    autofocus: autofocus,
                    borderRadius: BorderRadius.circular(12),
                    child: ExcludeSemantics(
                      child: Ink(
                        color: Colors.transparent,
                        child: InkWell(
                          autofocus: autofocus,
                          onTap: select,
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              compact ? 20 : 20,
                              compact ? 8 : 10,
                              compact ? 16 : 20,
                              compact ? 8 : 10,
                            ),
                            child: Row(
                              children: [
                                Radio<T>(
                                  value: option.value,
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                if (option.swatch != null) ...[
                                  Container(
                                    width: 20,
                                    height: 20,
                                    decoration: BoxDecoration(
                                      color: option.swatch,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: scheme.outline.withValues(
                                          alpha: .4,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                ] else if (option.icon != null) ...[
                                  Icon(
                                    option.icon,
                                    size: 20,
                                    color: foreground,
                                  ),
                                  const SizedBox(width: 10),
                                ],
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        option.label,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyLarge
                                            ?.copyWith(color: foreground),
                                      ),
                                      if (option.description != null) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          option.description!,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: scheme.onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _CoveCupertinoChoiceContent<T> extends StatefulWidget {
  const _CoveCupertinoChoiceContent({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.choices,
  });

  final String title;
  final String? subtitle;
  final T? value;
  final List<CoveChoiceOption<T>> choices;

  @override
  State<_CoveCupertinoChoiceContent<T>> createState() =>
      _CoveCupertinoChoiceContentState<T>();
}

class _CoveCupertinoChoiceContentState<T>
    extends State<_CoveCupertinoChoiceContent<T>> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController(keepScrollOffset: false);
  var _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = CoveCupertinoColors.selectionAccent(context);
    final useAndroidStyle = CoveCupertinoLayout.usesAndroidStyle(context);
    final searchable = useAndroidStyle && widget.choices.length >= 10;
    final query = _query.trim().toLowerCase();
    final choices = query.isEmpty
        ? widget.choices
        : widget.choices.where((option) {
            return option.label.toLowerCase().contains(query) ||
                (option.description?.toLowerCase().contains(query) ?? false);
          }).toList();
    final selectedIndex = query.isEmpty
        ? choices.indexWhere((option) => option.value == widget.value)
        : -1;

    Widget buildOption(CoveChoiceOption<T> option, int index) {
      final selected = option.value == widget.value;
      return Semantics(
        selected: selected,
        inMutuallyExclusiveGroup: true,
        child: CupertinoButton(
          autofocus: selected || (widget.value == null && index == 0),
          minimumSize: const Size.fromHeight(58),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          alignment: Alignment.centerLeft,
          onPressed: () => Navigator.of(context).pop(option.value),
          child: Row(
            children: [
              if (!useAndroidStyle) ...[
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: accent, width: 2),
                  ),
                  alignment: Alignment.center,
                  child: selected
                      ? Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: accent,
                            shape: BoxShape.circle,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 18),
              ],
              if (option.swatch != null) ...[
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: option.swatch,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: CupertinoColors.separator.resolveFrom(context),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ] else if (useAndroidStyle && option.icon != null) ...[
                Icon(
                  option.icon,
                  size: 20,
                  color: CoveCupertinoColors.secondaryText(context),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      option.label,
                      style: useAndroidStyle
                          ? CoveCupertinoTypography.settingsTitle(context)
                          : CoveTextStyle.body.of(context).copyWith(
                              color: CoveCupertinoColors.primaryText(context),
                            ),
                    ),
                    if (useAndroidStyle && option.description != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        option.description!,
                        style: CoveCupertinoTypography.settingsDescription(
                          context,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (useAndroidStyle && selected) ...[
                const SizedBox(width: 12),
                Icon(CupertinoIcons.check_mark, size: 20, color: accent),
              ],
            ],
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (CoveCupertinoLayout.usesAndroidPhoneLayout(context))
          CoveModalHeader(title: widget.title, subtitle: widget.subtitle)
        else if (useAndroidStyle)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.title,
                  style: CoveCupertinoTypography.navigationTitle(context),
                ),
                if (widget.subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    widget.subtitle!,
                    style: CoveCupertinoTypography.settingsDescription(
                      context,
                    ),
                  ),
                ],
              ],
            ),
          ),
        if (searchable)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: CupertinoSearchTextField(
              controller: _searchController,
              placeholder: context.l10n.text('搜索'),
              onChanged: (value) {
                if (_scrollController.hasClients) _scrollController.jumpTo(0);
                setState(() => _query = value);
              },
            ),
          ),
        Flexible(
          child: choices.isEmpty && searchable
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      context.l10n.text('没有匹配结果'),
                      style: CoveCupertinoTypography.settingsDescription(
                        context,
                      ),
                    ),
                  ),
                )
              : searchable
              ? CustomScrollView(
                  controller: _scrollController,
                  center: const ValueKey('choice-center'),
                  anchor: selectedIndex <= 0
                      ? 0
                      : (selectedIndex / (choices.length - 1)).clamp(0, .8),
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      sliver: SliverList.builder(
                        itemCount: selectedIndex > 0 ? selectedIndex : 0,
                        itemBuilder: (context, index) {
                          final choiceIndex = selectedIndex - index - 1;
                          return buildOption(choices[choiceIndex], choiceIndex);
                        },
                      ),
                    ),
                    SliverPadding(
                      key: const ValueKey('choice-center'),
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                      sliver: SliverList.builder(
                        itemCount:
                            choices.length -
                            (selectedIndex > 0 ? selectedIndex : 0),
                        itemBuilder: (context, index) {
                          final choiceIndex =
                              index + (selectedIndex > 0 ? selectedIndex : 0);
                          return buildOption(choices[choiceIndex], choiceIndex);
                        },
                      ),
                    ),
                  ],
                )
              : ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                  itemCount: choices.length,
                  itemBuilder: (context, index) =>
                      buildOption(choices[index], index),
                ),
        ),
      ],
    );
  }
}

class _CoveFluentChoiceContent<T> extends StatelessWidget {
  const _CoveFluentChoiceContent({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.choices,
    required this.showDragHandle,
    required this.compact,
  });

  final String title;
  final String? subtitle;
  final T? value;
  final List<CoveChoiceOption<T>> choices;
  final bool showDragHandle;
  final bool compact;

  @override
  Widget build(BuildContext context) => CoveWindowsFluentTheme(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (compact)
          _CoveCompactDialogHeader(title: title, subtitle: subtitle)
        else
          CoveModalHeader(
            title: title,
            subtitle: subtitle,
            showDragHandle: showDragHandle,
          ),
        Flexible(
          child: RadioGroup<T>(
            groupValue: value,
            onChanged: (selection) {
              if (selection != null) Navigator.of(context).pop(selection);
            },
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              children: [
                for (final option in choices)
                  fluent.RadioButton<T>(
                    value: option.value,
                    semanticLabel: option.label,
                    content: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        children: [
                          if (option.swatch != null) ...[
                            Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(
                                color: option.swatch,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                          ] else if (option.icon != null) ...[
                            Icon(option.icon, size: 18),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(option.label),
                                if (option.description != null) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    option.description!,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
