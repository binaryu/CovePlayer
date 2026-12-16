import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_localizations.dart';
import '../library/media_item.dart';
import '../library/media_server_repository.dart';
import '../home/cupertino_home_components.dart';
import '../home/media_rail.dart';
import 'server.dart';
import 'session_controller.dart';

class ServerLibraryConfigurationPage extends StatefulWidget {
  const ServerLibraryConfigurationPage({
    super.key,
    required this.server,
    required this.sessionController,
    this.repository,
  });

  final Server server;
  final SessionController sessionController;
  final MediaServerRepository? repository;

  @override
  State<ServerLibraryConfigurationPage> createState() =>
      _ServerLibraryConfigurationPageState();
}

class _ServerLibraryConfigurationPageState
    extends State<ServerLibraryConfigurationPage> {
  late final MediaServerRepository _repository;
  late final bool _ownsRepository;
  late Server _server;
  List<MediaItem>? _libraries;
  var _loading = true;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? MediaServerRepository();
    _ownsRepository = widget.repository == null;
    _server = widget.server;
    _load();
  }

  @override
  void dispose() {
    if (_ownsRepository) _repository.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
    });
    try {
      final libraries = await _repository.libraries(_server);
      if (!mounted) return;
      setState(() {
        _libraries = _server.arrangeLibraries(libraries, (item) => item.id);
        _loading = false;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _loading = false;
      });
    }
  }

  Future<void> _persist() async {
    final libraries = _libraries;
    if (libraries == null) return;
    final updated = await widget.sessionController.updateLibraryConfiguration(
      _server,
      libraryOrder: libraries.map((item) => item.id),
      hiddenLibraryIds: _server.hiddenLibraryIds,
    );
    if (mounted) setState(() => _server = updated);
  }

  Future<void> _toggleVisibility(MediaItem library) async {
    final hidden = _server.hiddenLibraryIds.toSet();
    if (!hidden.add(library.id)) hidden.remove(library.id);
    final updated = await widget.sessionController.updateLibraryConfiguration(
      _server,
      libraryOrder: (_libraries ?? const <MediaItem>[]).map((item) => item.id),
      hiddenLibraryIds: hidden,
    );
    if (mounted) setState(() => _server = updated);
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    final libraries = _libraries;
    if (libraries == null) return;
    setState(() {
      final library = libraries.removeAt(oldIndex);
      libraries.insert(newIndex, library);
    });
    await _persist();
  }

  Widget _cupertinoPage(BuildContext context) {
    final libraries = _libraries;
    return CupertinoPageScaffold(
      backgroundColor: CoveCupertinoColors.background(context),
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: CoveCupertinoTokens.pageHorizontalInset,
                ),
                child: SizedBox(
                  height: CoveCupertinoTokens.navigationBarHeight +
                      CoveCupertinoTokens.pageTopInset,
                  child: Row(
                    children: [
                      CoveCupertinoGlassIconButton(
                        icon: CupertinoIcons.back,
                        label: context.l10n.text('返回'),
                        onPressed: () => Navigator.maybePop(context),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          context.l10n.text('媒体库'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CoveCupertinoTypography.navigationTitle(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CupertinoActivityIndicator())
                    : libraries == null
                    ? Center(
                        child: CoveCupertinoStatus(
                          message: '无法加载媒体库',
                          onRetry: _load,
                        ),
                      )
                    : libraries.isEmpty
                    ? const Center(
                        child: CoveCupertinoStatus(message: '当前服务器没有媒体库'),
                      )
                    : ReorderableListView.builder(
                        physics: const BouncingScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(
                          CoveCupertinoTokens.pageHorizontalInset,
                          16,
                          CoveCupertinoTokens.pageHorizontalInset,
                          24 + MediaQuery.viewPaddingOf(context).bottom,
                        ),
                        itemCount: libraries.length,
                        buildDefaultDragHandles: false,
                        onReorderItem: _reorder,
                        itemBuilder: (context, index) {
                          final library = libraries[index];
                          final visible = !_server.hiddenLibraryIds.contains(
                            library.id,
                          );
                          final visibilityLabel = context.l10n.text(
                            visible ? '隐藏媒体库' : '显示媒体库',
                          );
                          return Padding(
                            key: ValueKey(library.id),
                            padding: const EdgeInsets.only(bottom: 8),
                            child: CoveCupertinoGroupedSurface(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
                                child: Row(
                                  children: [
                                    Icon(
                                      visible
                                          ? CupertinoIcons.eye
                                          : CupertinoIcons.eye_slash,
                                      size: 20,
                                      color: CupertinoColors.secondaryLabel
                                          .resolveFrom(context),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        library.title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: CoveCupertinoTypography.body(
                                          context,
                                        ),
                                      ),
                                    ),
                                    Semantics(
                                      button: true,
                                      label: visibilityLabel,
                                      child: CupertinoButton(
                                        minimumSize: const Size.square(44),
                                        padding: EdgeInsets.zero,
                                        onPressed: () =>
                                            _toggleVisibility(library),
                                        child: Icon(
                                          visible
                                              ? CupertinoIcons.eye
                                              : CupertinoIcons.eye_slash,
                                          size: 20,
                                          color: CupertinoColors.secondaryLabel
                                              .resolveFrom(context),
                                        ),
                                      ),
                                    ),
                                    ReorderableDragStartListener(
                                      index: index,
                                      child: Semantics(
                                        label: context.l10n.text('拖动排序'),
                                        child: SizedBox.square(
                                          dimension: 48,
                                          child: Icon(
                                            CupertinoIcons.line_horizontal_3,
                                            size: 20,
                                            color: CupertinoColors.tertiaryLabel
                                                .resolveFrom(context),
                                          ),
                                        ),
                                      ),
                                    ),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
      return _cupertinoPage(context);
    }
    return _defaultPage(context);
  }

  Widget _defaultPage(BuildContext context) => CovePageScaffold(
    title: context.l10n.text('媒体库'),
    body: Material(
      type: MaterialType.transparency,
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _libraries == null
          ? MediaContentState(
              icon: Icons.cloud_off_outlined,
              message: context.l10n.text('无法加载媒体库'),
              onRetry: _load,
            )
          : ReorderableListView.builder(
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: _libraries!.length,
              buildDefaultDragHandles: false,
              onReorderItem: _reorder,
              itemBuilder: (context, index) {
                final library = _libraries![index];
                final visible = !_server.hiddenLibraryIds.contains(library.id);
                return Column(
                  key: ValueKey(library.id),
                  children: [
                    ListTile(
                      minTileHeight: 66,
                      leading: Icon(
                        visible
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      title: Text(library.title),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CoveIconButton(
                            onPressed: () => _toggleVisibility(library),
                            icon: Icon(
                              visible
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            tooltip: context.l10n.text(
                              visible ? '隐藏媒体库' : '显示媒体库',
                            ),
                          ),
                          ReorderableDragStartListener(
                            index: index,
                            child: const Padding(
                              padding: EdgeInsets.all(12),
                              child: Icon(Icons.drag_handle_rounded),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, indent: 72),
                  ],
                );
              },
            ),
    ),
  );
}
