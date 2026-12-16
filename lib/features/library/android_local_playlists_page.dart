import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_motion.dart';
import '../../app/router.dart';
import '../../core/storage/app_preferences.dart';
import 'android_local_playback_source.dart';
import 'local_media_player_page.dart';
import 'local_media_state_store.dart';

Map<String, dynamic> androidPlaylists(Map<String, dynamic> library) =>
    Map<String, dynamic>.from(library['playlists'] as Map? ?? {});

Future<String?> promptLocalMediaText(
  BuildContext context, {
  required String title,
  required String placeholder,
  required bool Function(String) valid,
  String? initial,
  TextInputType? keyboardType,
}) async {
  final controller = TextEditingController(text: initial);
  try {
    return await showCoveDialog<String>(
      context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => CoveDialog(
          title: Text(title),
          content: CoveTextField(
            controller: controller,
            placeholder: placeholder,
            autofocus: true,
            keyboardType: keyboardType,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              if (valid(controller.text.trim())) {
                Navigator.of(dialogContext).pop(controller.text.trim());
              }
            },
          ),
          actions: [
            CoveDialogAction(
              label: context.l10n.text('取消'),
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
            CoveDialogAction(
              label: context.l10n.text('确定'),
              onPressed: valid(controller.text.trim())
                  ? () =>
                        Navigator.of(dialogContext).pop(controller.text.trim())
                  : null,
              tone: CoveButtonTone.filled,
            ),
          ],
        ),
      ),
    );
  } finally {
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
  }
}

class AndroidLocalPlaylistsPage extends StatefulWidget {
  const AndroidLocalPlaylistsPage({
    super.key,
    required this.store,
    required this.preferences,
    this.videosToAdd = const [],
  });

  final LocalMediaStateStore store;
  final AppPreferences preferences;
  final List<Map<String, Object?>> videosToAdd;

  @override
  State<AndroidLocalPlaylistsPage> createState() =>
      _AndroidLocalPlaylistsPageState();
}

class _AndroidLocalPlaylistsPageState extends State<AndroidLocalPlaylistsPage> {
  late Future<Map<String, dynamic>> _playlists;
  String? _selected;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _playlists = _read();
  }

  Future<Map<String, dynamic>> _read() async =>
      androidPlaylists(await widget.store.readAndroidLibrary());

  Future<bool> _save(void Function(Map<String, dynamic>) update) async {
    if (_saving) return false;
    setState(() => _saving = true);
    try {
      await widget.store.updateAndroidLibrary((library) {
        final playlists = androidPlaylists(library);
        update(playlists);
        library['playlists'] = playlists;
      });
      return true;
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('无法保存本地播放列表'),
          severity: CoveFeedbackSeverity.error,
        );
      }
      return false;
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _playlists = _read();
        });
      }
    }
  }

  Future<void> _editName(Map<String, dynamic> lists, [String? oldName]) async {
    final name = await promptLocalMediaText(
      context,
      title: context.l10n.text(oldName == null ? '新建播放列表' : '重命名播放列表'),
      placeholder: context.l10n.text('列表名称'),
      initial: oldName,
      valid: (value) => value.isNotEmpty && !lists.containsKey(value),
    );
    if (name == null || !mounted) return;
    final videos = widget.videosToAdd;
    final saved = await _save((lists) {
      if (lists.containsKey(name)) throw StateError('Duplicate playlist name');
      lists[name] = oldName == null
          ? [...videos]
          : lists.remove(oldName) ?? <Object>[];
    });
    if (!mounted || !saved) return;
    if (videos.isNotEmpty) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _selected = name);
    }
  }

  Future<void> _addVideos(String name) async {
    try {
      final videos = await androidMediaChannel.invokeListMethod<dynamic>(
        'pickVideos',
      );
      if (!mounted || videos == null || videos.isEmpty) return;
      await _save((lists) => lists[name] = [...lists[name] as List, ...videos]);
    } on PlatformException {
      if (!mounted) return;
      showCoveFeedback(
        context,
        context.l10n.text('无法打开所选视频'),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  void _play(List<Map> items, int index) {
    final source = AndroidLocalPlaybackSource(
      List.of(items),
      startIndex: index,
      stateStore: widget.store,
    );
    Navigator.of(context, rootNavigator: true).push(
      CovePlayerRoute<void>(
        settings: const RouteSettings(name: AppRoutes.player),
        preference: widget.preferences.motionPreference,
        builder: (_) => LocalMediaPlayerPage(
          source: source,
          resource: source.initial,
          preferences: widget.preferences,
          explicitQueue: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: _playlists,
    builder: (context, snapshot) {
      final lists = snapshot.data;
      final name = _selected;
      final items = name == null || lists == null
          ? null
          : (lists[name] as List?)?.whereType<Map>().toList();
      final selecting = widget.videosToAdd.isNotEmpty;
      return CovePageScaffold(
        title: name ?? context.l10n.text(selecting ? '添加到播放列表' : '本地播放列表'),
        actions: [
          if (lists != null && items == null)
            CoveIconButton(
              tooltip: context.l10n.text('新建播放列表'),
              icon: const Icon(Icons.playlist_add_rounded),
              onPressed: _saving ? null : () => _editName(lists),
            ),
          if (items != null) ...[
            CoveIconButton(
              tooltip: context.l10n.text('添加视频'),
              icon: const Icon(Icons.playlist_add_rounded),
              onPressed: _saving ? null : () => _addVideos(name!),
            ),
            CoveIconButton(
              tooltip: context.l10n.text('重命名播放列表'),
              icon: const Icon(Icons.edit_outlined),
              onPressed: _saving ? null : () => _editName(lists!, name),
            ),
          ],
        ],
        body: lists == null
            ? Center(
                child: snapshot.hasError
                    ? Text(context.l10n.text('无法读取本地播放列表'))
                    : const CircularProgressIndicator(),
              )
            : items == null
            ? lists.isEmpty
                  ? Center(child: Text(context.l10n.text('暂无本地播放列表')))
                  : ListView(
                      children: [
                        for (final entry in lists.entries)
                          ListTile(
                            leading: const Icon(Icons.playlist_play_rounded),
                            title: Text(entry.key),
                            trailing: selecting
                                ? null
                                : IconButton(
                                    tooltip: context.l10n.text('删除播放列表'),
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                    ),
                                    onPressed: _saving
                                        ? null
                                        : () async {
                                            final confirmed =
                                                await showCoveConfirmationDialog(
                                                  context,
                                                  title: context.l10n.text(
                                                    '删除播放列表',
                                                  ),
                                                  message: entry.key,
                                                  confirmLabel: context.l10n
                                                      .text('删除'),
                                                  destructive: true,
                                                );
                                            if (confirmed == true && mounted) {
                                              await _save(
                                                (lists) =>
                                                    lists.remove(entry.key),
                                              );
                                            }
                                          },
                                  ),
                            onTap: _saving
                                ? null
                                : () async {
                                    if (!selecting) {
                                      setState(() => _selected = entry.key);
                                    } else if (await _save((lists) {
                                          lists[entry.key] = [
                                            ...lists[entry.key] as List,
                                            ...widget.videosToAdd,
                                          ];
                                        }) &&
                                        context.mounted) {
                                      Navigator.of(context).pop(true);
                                    }
                                  },
                          ),
                      ],
                    )
            : Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.arrow_back_rounded),
                    title: Text(context.l10n.text('本地播放列表')),
                    onTap: () => setState(() => _selected = null),
                  ),
                  if (items.isEmpty)
                    Expanded(
                      child: Center(child: Text(context.l10n.text('列表中暂无视频'))),
                    )
                  else
                    Expanded(
                      child: ReorderableListView.builder(
                        buildDefaultDragHandles: false,
                        itemCount: items.length,
                        onReorderItem: (from, to) {
                          if (_saving) return;
                          final reordered = List<Map>.of(items);
                          reordered.insert(to, reordered.removeAt(from));
                          _save((lists) => lists[name!] = reordered);
                        },
                        itemBuilder: (context, index) => ListTile(
                          key: ValueKey(index),
                          leading: _saving
                              ? const Icon(Icons.drag_handle)
                              : ReorderableDragStartListener(
                                  index: index,
                                  child: const Icon(Icons.drag_handle),
                                ),
                          title: Text(
                            (items[index]['title'] ??
                                    items[index]['name'] ??
                                    Uri.parse(items[index]['uri'] as String)
                                        .pathSegments
                                        .lastOrNull ??
                                    '视频')
                                as String,
                          ),
                          onTap: () => _play(items, index),
                          trailing: IconButton(
                            tooltip: context.l10n.text('从列表移除'),
                            icon: const Icon(Icons.remove_circle_outline),
                            onPressed: _saving
                                ? null
                                : () {
                                    final remaining = List<Map>.of(items)
                                      ..removeAt(index);
                                    _save((lists) => lists[name!] = remaining);
                                  },
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      );
    },
  );
}
