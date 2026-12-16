import 'dart:ui' as ui;

import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'cove_fluent.dart';
import 'cove_localizations.dart';

class CoveWindowsCommandAction {
  const CoveWindowsCommandAction({
    required this.id,
    required this.label,
    required this.icon,
    required this.onSelected,
    this.subtitle,
    this.shortcut,
  });

  final String id;
  final String label;
  final String? subtitle;
  final IconData icon;
  final String? shortcut;
  final VoidCallback onSelected;
}

Future<void> showCoveWindowsCommandPalette(
  BuildContext context, {
  required List<CoveWindowsCommandAction> commands,
  ValueChanged<String>? onSearch,
  String? searchPlaceholder,
}) => fluent.showDialog<void>(
  context: context,
  barrierDismissible: true,
  builder: (dialogContext) => CoveWindowsFluentTheme(
    child: _CoveWindowsCommandPaletteDialog(
      commands: commands,
      onSearch: onSearch,
      searchPlaceholder: searchPlaceholder,
    ),
  ),
);

class _CoveWindowsCommandPaletteDialog extends StatefulWidget {
  const _CoveWindowsCommandPaletteDialog({
    required this.commands,
    this.onSearch,
    this.searchPlaceholder,
  });

  final List<CoveWindowsCommandAction> commands;
  final ValueChanged<String>? onSearch;
  final String? searchPlaceholder;

  @override
  State<_CoveWindowsCommandPaletteDialog> createState() =>
      _CoveWindowsCommandPaletteDialogState();
}

class _CoveWindowsCommandPaletteDialogState
    extends State<_CoveWindowsCommandPaletteDialog> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode(debugLabel: 'Windows command palette input');
  var _selectedIndex = 0;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  List<CoveWindowsCommandAction> _filteredEntries(BuildContext context) {
    final query = _controller.text.trim();
    final lower = query.toLowerCase();
    final l10n = CoveLocalizations.maybeOf(context);
    final entries = <CoveWindowsCommandAction>[
      if (query.isNotEmpty && widget.onSearch != null)
        CoveWindowsCommandAction(
          id: 'search-media-query',
          label: '${l10n?.text('搜索媒体') ?? '搜索媒体'}：「$query」',
          subtitle: l10n?.text('按 Enter 提交全局搜索') ?? '按 Enter 提交全局搜索',
          icon: Icons.search_rounded,
          shortcut: 'Enter',
          onSelected: () => widget.onSearch!(query),
        ),
      for (final command in widget.commands)
        if (lower.isEmpty ||
            command.label.toLowerCase().contains(lower) ||
            (command.subtitle?.toLowerCase().contains(lower) ?? false))
          command,
    ];
    return entries;
  }

  void _execute(CoveWindowsCommandAction action) {
    Navigator.of(context).pop();
    action.onSelected();
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final l10n = CoveLocalizations.maybeOf(context);
    final entries = _filteredEntries(context);
    final selected = entries.isEmpty
        ? 0
        : _selectedIndex.clamp(0, entries.length - 1);

    return Center(
      child: Material(
        color: Colors.transparent,
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): () =>
                Navigator.of(context).pop(),
            const SingleActivator(LogicalKeyboardKey.arrowDown): () {
              if (entries.isNotEmpty) {
                setState(
                  () => _selectedIndex = (selected + 1) % entries.length,
                );
              }
            },
            const SingleActivator(LogicalKeyboardKey.arrowUp): () {
              if (entries.isNotEmpty) {
                setState(
                  () => _selectedIndex =
                      (selected - 1 + entries.length) % entries.length,
                );
              }
            },
            const SingleActivator(LogicalKeyboardKey.enter): () {
              if (entries.isNotEmpty) _execute(entries[selected]);
            },
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: Container(
                key: const ValueKey('windows-command-palette'),
                width: 560,
                constraints: const BoxConstraints(maxHeight: 460),
                decoration: BoxDecoration(
                  color: CoveWindowsFluentTokens.glassSurface(brightness),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: CoveWindowsFluentTokens.glassBorder(brightness),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.56 : 0.18),
                      blurRadius: 36,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
                      child: Row(
                        children: [
                          Icon(
                            Icons.search_rounded,
                            size: 18,
                            color: isDark ? Colors.white70 : Colors.black54,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              key: const ValueKey(
                                'windows-command-palette-input',
                              ),
                              controller: _controller,
                              focusNode: _focusNode,
                              autofocus: true,
                              onChanged: (_) =>
                                  setState(() => _selectedIndex = 0),
                              onSubmitted: (_) {
                                final currentEntries = _filteredEntries(
                                  context,
                                );
                                if (currentEntries.isNotEmpty) {
                                  _execute(
                                    currentEntries[_selectedIndex.clamp(
                                      0,
                                      currentEntries.length - 1,
                                    )],
                                  );
                                }
                              },
                              style: TextStyle(
                                fontSize: 14,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF1A1A1A),
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                border: InputBorder.none,
                                hintText:
                                    widget.searchPlaceholder ??
                                    l10n?.text('输入命令、切换服务器或搜索影视...') ??
                                    '输入命令、切换服务器或搜索影视...',
                                hintStyle: TextStyle(
                                  fontSize: 13.5,
                                  color: isDark
                                      ? Colors.white38
                                      : Colors.black38,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: CoveWindowsFluentTokens.keycapSurface(
                                brightness,
                              ),
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(
                                color: CoveWindowsFluentTokens.keycapBorder(
                                  brightness,
                                ),
                              ),
                            ),
                            child: Text(
                              'ESC',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: CoveWindowsFluentTokens.subtleBorder(brightness),
                    ),
                    Flexible(
                      child: entries.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 28),
                              child: Text(
                                l10n?.text('没有匹配的命令或操作') ?? '没有匹配的命令或操作',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: isDark
                                      ? Colors.white54
                                      : Colors.black54,
                                ),
                              ),
                            )
                          : ListView.builder(
                              shrinkWrap: true,
                              padding: const EdgeInsets.all(8),
                              itemCount: entries.length,
                              itemBuilder: (context, index) {
                                final item = entries[index];
                                final isSelected = index == selected;
                                return Material(
                                  key: ValueKey('windows-command-${item.id}'),
                                  color: isSelected
                                      ? CoveWindowsFluentTokens
                                            .selectedPillSurface(brightness)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onHover: (hovered) {
                                      if (hovered && _selectedIndex != index) {
                                        setState(() => _selectedIndex = index);
                                      }
                                    },
                                    onTap: () => _execute(item),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 9,
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            item.icon,
                                            size: 17,
                                            color: isDark
                                                ? Colors.white70
                                                : Colors.black54,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  item.label,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: isSelected
                                                        ? FontWeight.w600
                                                        : FontWeight.w500,
                                                    color: isDark
                                                        ? Colors.white
                                                        : const Color(
                                                            0xFF1A1A1A,
                                                          ),
                                                  ),
                                                ),
                                                if (item.subtitle != null &&
                                                    item.subtitle!.isNotEmpty)
                                                  Text(
                                                    item.subtitle!,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      color: isDark
                                                          ? Colors.white54
                                                          : Colors.black54,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          if (item.shortcut != null) ...[
                                            const SizedBox(width: 8),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: CoveWindowsFluentTokens
                                                    .keycapSurface(brightness),
                                                borderRadius:
                                                    BorderRadius.circular(5),
                                                border: Border.all(
                                                  color: CoveWindowsFluentTokens
                                                      .keycapBorder(brightness),
                                                ),
                                              ),
                                              child: Text(
                                                item.shortcut!,
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: isDark
                                                      ? Colors.white60
                                                      : Colors.black54,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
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
  }
}
