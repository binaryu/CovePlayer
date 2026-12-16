import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart'
    show ReorderableDragStartListener, ReorderableListView;

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_modal.dart';
import '../../core/storage/app_preferences.dart';
import '../../ui/cove_cupertino_switch.dart';
import '../servers/server.dart';
import '../servers/session_controller.dart';
import '../library/tmdb_api.dart';
import '../library/media_item.dart';
import '../library/media_server_repository.dart';
import 'cupertino_home_components.dart';
import 'forward_widget_pages.dart';
import 'cupertino_home_component_preview.dart';
import 'cupertino_home_content_controller.dart';
import 'cupertino_home_page_management.dart';
import 'cupertino_library_controller.dart';

class CupertinoHomePageEditor extends StatefulWidget {
  const CupertinoHomePageEditor({
    super.key,
    required this.initialPage,
    required this.data,
    required this.preferences,
    required this.servers,
    required this.tmdbToken,
    required this.onSave,
    this.sourceServer,
    this.initializeSourceLibraries = false,
    this.onDelete,
  });

  final CupertinoHomePageConfiguration initialPage;
  final CupertinoLibraryController data;
  final AppPreferences preferences;
  final List<Server> servers;
  final String tmdbToken;
  final Server? sourceServer;
  final bool initializeSourceLibraries;
  final Future<void> Function(CupertinoHomePageConfiguration) onSave;
  final Future<void> Function()? onDelete;

  @override
  State<CupertinoHomePageEditor> createState() =>
      _CupertinoHomePageEditorState();
}

class _CupertinoHomePageEditorState extends State<CupertinoHomePageEditor> {
  late final _name = TextEditingController(text: widget.initialPage.name);
  late var _icon = widget.initialPage.icon;
  late String? _iconArtwork = widget.initialPage.iconArtwork;
  late String? _iconImage = widget.initialPage.iconImage;
  late var _carouselEnabled = widget.initialPage.carouselEnabled;
  late var _carouselSource = widget.initialPage.carouselSource;
  late final _components = List<CupertinoHomeComponentConfiguration>.of(
    widget.initialPage.components,
  );
  var _saving = false;
  var _confirmingExit = false;
  var _expandedLibraries = false;
  late final CupertinoHomeContentController _content;
  late final CupertinoHomePageConfiguration _initialDraft;
  late final List<CupertinoHomeComponentConfiguration> _initialComponents;
  final _componentMenuKeys = <String, GlobalKey>{};

  bool get _identityLocked => widget.sourceServer != null;

  CupertinoHomePageConfiguration get _draftPage => widget.initialPage.copyWith(
    name: _identityLocked
        ? widget.sourceServer!.displayName
        : _name.text.trim().isEmpty
        ? widget.initialPage.name
        : _name.text.trim(),
    icon: _identityLocked ? CupertinoHomePageIcon.rectangleStack : _icon,
    iconArtwork: _iconArtwork,
    clearIconArtwork: _iconArtwork == null,
    iconImage: _iconImage,
    clearIconImage: _iconImage == null,
    carouselEnabled: _carouselEnabled,
    carouselSource: _carouselSource,
    components: _components,
  );

  bool get _hasChanges {
    final current = _draftPage.copyWith(
      name: _identityLocked
          ? widget.sourceServer!.displayName
          : _name.text.trim(),
    );
    final initial = _initialDraft.copyWith(components: _initialComponents);
    return jsonEncode(current.toJson()) != jsonEncode(initial.toJson());
  }

  CupertinoHomePageConfiguration get _previewPage {
    final page = _draftPage;
    if (!widget.initializeSourceLibraries ||
        page.components.any(
          (component) =>
              component.dataSource.provider ==
                  CupertinoHomeDataProvider.server &&
              component.dataSource.serverSource ==
                  CupertinoHomeComponentSource.libraries &&
              component.dataSource.filterId == null,
        )) {
      return page;
    }
    return page.copyWith(
      components: [
        ...page.components,
        CupertinoHomeComponentConfiguration(
          id: '__library_discovery__',
          source: CupertinoHomeComponentSource.libraries,
          view: CupertinoHomeComponentView.libraries,
          dataSource: CupertinoHomeDataSourceConfiguration.server(
            CupertinoHomeComponentSource.libraries,
            serverId: widget.sourceServer?.id,
          ),
        ),
      ],
    );
  }

  @override
  void initState() {
    super.initState();
    _initialDraft = _draftPage;
    _initialComponents = List.of(_components);
    _content = CupertinoHomeContentController(
      session: widget.data.session,
      tmdbToken: widget.tmdbToken,
      preferences: widget.preferences,
      page: _previewPage,
      defaultServerId: widget.sourceServer?.id,
    );
    _content.addListener(_expandLibraryComponents);
  }

  @override
  void dispose() {
    _content.removeListener(_expandLibraryComponents);
    _content.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _confirmExit() async {
    if (_confirmingExit || _saving) return;
    _confirmingExit = true;
    try {
      final action = await showCoveDialog<_EditorExitAction>(
        context,
        builder: (dialogContext) => CoveCupertinoAlert(
          title: const Text('保存修改？'),
          content: const Text('离开前可以保存或放弃当前修改。'),
          actions: [
            CoveCupertinoAlertAction(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('继续编辑'),
            ),
            CoveCupertinoAlertAction(
              destructive: true,
              onPressed: () =>
                  Navigator.pop(dialogContext, _EditorExitAction.discard),
              child: const Text('放弃修改'),
            ),
            CoveCupertinoAlertAction(
              primary: true,
              onPressed: () =>
                  Navigator.pop(dialogContext, _EditorExitAction.save),
              child: const Text('保存'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      switch (action) {
        case _EditorExitAction.save:
          await _save();
        case _EditorExitAction.discard:
          Navigator.pop(context);
        case null:
          break;
      }
    } finally {
      _confirmingExit = false;
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _identityLocked
        ? widget.sourceServer!.displayName
        : _name.text.trim();
    if (name.isEmpty) {
      showCoveFeedback(
        context,
        '请输入页面名称',
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      await widget.onSave(
        widget.initialPage.copyWith(
          name: name,
          icon: _identityLocked ? CupertinoHomePageIcon.rectangleStack : _icon,
          iconArtwork: _iconArtwork,
          clearIconArtwork: _iconArtwork == null,
          iconImage: _iconImage,
          clearIconImage: _iconImage == null,
          carouselEnabled: _carouselEnabled,
          carouselSource: _carouselSource,
          components: _components,
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          '页面保存失败，请重试',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final onDelete = widget.onDelete;
    if (onDelete == null || _saving) return;
    setState(() => _saving = true);
    try {
      final deleted = await showCoveConfirmationDialog(
        context,
        title: '删除“${widget.initialPage.name}”？',
        message: '页面配置会被移除，媒体内容不会受到影响。',
        confirmLabel: '删除',
        destructive: true,
        onConfirm: onDelete,
        failureMessage: '页面删除失败，请重试',
      );
      if (deleted && mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _selectIcon() async {
    final selected = await showCoveAdaptiveSheet<_PageIconSelection>(
      context,
      builder: (_) => _CupertinoHomePageIconPicker(
        icon: _icon,
        artwork: _iconArtwork,
        image: _iconImage,
      ),
      snapBuilder: (_, controller) => _CupertinoHomePageIconPicker(
        icon: _icon,
        artwork: _iconArtwork,
        image: _iconImage,
        scrollController: controller,
      ),
    );
    if (mounted && selected != null) {
      setState(() {
        _icon = selected.icon;
        _iconArtwork = selected.artwork;
        _iconImage = selected.image;
      });
    }
  }

  Future<void> _editCarouselSource() async {
    final result =
        await showCoveAdaptiveSheet<CupertinoHomeDataSourceConfiguration>(
          context,
          builder: (_) => _CupertinoCarouselSourceSheet(
            initial: _carouselSource,
            tmdbToken: widget.tmdbToken,
            preferences: widget.preferences,
            servers: widget.servers,
            data: widget.data,
            lockedServerId: widget.sourceServer?.id,
          ),
        );
    if (mounted && result != null) {
      setState(() => _carouselSource = result);
      _syncPreview();
    }
  }

  Future<void> _addComponent() async {
    if (_components.length >= 24) return;
    final source = CupertinoHomeDataSourceConfiguration.server(
      CupertinoHomeComponentSource.latest,
      serverId: widget.sourceServer?.id ?? widget.servers.firstOrNull?.id,
    );
    final component = CupertinoHomeComponentConfiguration(
      id: 'component_${DateTime.now().microsecondsSinceEpoch}',
      source: source.serverSource,
      view: CupertinoHomeComponentConfiguration.defaultView(source),
      dataSource: source,
      showRating: false,
    );
    final result = await _openComponentEditor(component, isNew: true);
    if (mounted && result != null) {
      setState(() => _components.add(result));
      _syncPreview();
    }
  }

  Future<CupertinoHomeComponentConfiguration?> _openComponentEditor(
    CupertinoHomeComponentConfiguration component, {
    bool isNew = false,
  }) => showCoveAdaptiveSheet<CupertinoHomeComponentConfiguration>(
    context,
    barrierDismissible: false,
    builder: (_) => _CupertinoHomeComponentEditor(
      initial: component,
      preferences: widget.preferences,
      servers: widget.servers,
      lockedServerId: widget.sourceServer?.id,
      session: widget.data.session,
      tmdbToken: widget.tmdbToken,
      isNew: isNew,
    ),
  );

  Future<void> _editComponent(int index) async {
    final result = await _openComponentEditor(_components[index]);
    if (!mounted || result == null) return;
    setState(() => _components[index] = result);
    _syncPreview();
  }

  Future<void> _showComponentActions(int index) async {
    final component = _components[index];
    final anchorContext = _componentMenuKeys[component.id]?.currentContext;
    if (anchorContext == null) return;
    final action = await showCoveCupertinoAnchoredMenu<_ComponentCardAction>(
      context,
      anchorContext: anchorContext,
      barrierLabel: '关闭组件选项',
      items: [
        const CoveCupertinoAnchoredMenuItem(
          value: _ComponentCardAction.edit,
          icon: CupertinoIcons.pencil,
          label: '编辑',
        ),
        CoveCupertinoAnchoredMenuItem(
          value: _ComponentCardAction.toggleHidden,
          icon: component.hidden
              ? CupertinoIcons.eye
              : CupertinoIcons.eye_slash,
          label: component.hidden ? '显示' : '隐藏',
        ),
        const CoveCupertinoAnchoredMenuItem(
          value: _ComponentCardAction.delete,
          icon: CupertinoIcons.trash,
          label: '删除',
          destructive: true,
          separatorBefore: true,
        ),
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case _ComponentCardAction.edit:
        await _editComponent(index);
      case _ComponentCardAction.toggleHidden:
        setState(() {
          _components[index] = component.copyWith(hidden: !component.hidden);
        });
        _syncPreview();
      case _ComponentCardAction.delete:
        final confirmed = await _confirmComponentDeletion();
        if (!mounted || !confirmed) return;
        setState(() => _components.removeAt(index));
        _syncPreview();
    }
  }

  Future<bool> _confirmComponentDeletion() => showCoveConfirmationDialog(
    context,
    title: '删除这个组件？',
    message: '组件配置会从当前页面移除。',
    confirmLabel: '删除',
    destructive: true,
  );

  void _syncPreview() => _content.update(
    page: _previewPage,
    defaultServerId: widget.sourceServer?.id,
  );

  void _expandLibraryComponents() {
    if (!widget.initializeSourceLibraries || _expandedLibraries || !mounted) {
      return;
    }
    final discovery = _previewPage.components
        .where(
          (component) =>
              component.dataSource.provider ==
                  CupertinoHomeDataProvider.server &&
              component.dataSource.serverSource ==
                  CupertinoHomeComponentSource.libraries &&
              component.dataSource.filterId == null,
        )
        .firstOrNull;
    if (discovery == null) return;
    final snapshot = _content.snapshots[discovery.id];
    if (snapshot == null || snapshot.isWaiting || snapshot.error != null) {
      return;
    }
    _expandedLibraries = true;
    final configuredIds = _components
        .map((component) => component.dataSource.filterId)
        .whereType<String>()
        .toSet();
    final availableSlots = 24 - _components.length;
    if (availableSlots <= 0) return;
    final additions = snapshot.mediaItems
        .where((library) => !configuredIds.contains(library.id))
        .take(availableSlots)
        .map(
          (library) => CupertinoHomeComponentConfiguration(
            id: _libraryComponentId(library.id),
            source: CupertinoHomeComponentSource.latest,
            view: CupertinoHomeComponentView.poster,
            title: library.name,
            showRating: false,
            dataSource: CupertinoHomeDataSourceConfiguration.server(
              CupertinoHomeComponentSource.latest,
              serverId: widget.sourceServer?.id,
              filterId: library.id,
              filterName: library.name,
            ),
          ),
        )
        .toList();
    if (additions.isEmpty) return;
    final recentIndex = _components.indexWhere(
      (component) =>
          component.dataSource.provider == CupertinoHomeDataProvider.server &&
          component.dataSource.serverSource ==
              CupertinoHomeComponentSource.latest &&
              component.dataSource.filterId == null,
    );
    final initialRecentIndex = _initialComponents.indexWhere(
      (component) =>
          component.dataSource.provider == CupertinoHomeDataProvider.server &&
          component.dataSource.serverSource ==
              CupertinoHomeComponentSource.latest &&
          component.dataSource.filterId == null,
    );
    setState(() {
      _initialComponents.insertAll(
        initialRecentIndex < 0
            ? _initialComponents.length
            : initialRecentIndex,
        additions,
      );
      _components.insertAll(
        recentIndex < 0 ? _components.length : recentIndex,
        additions,
      );
    });
    _syncPreview();
  }

  String _libraryComponentId(String libraryId) {
    final value = 'library_$libraryId';
    return value.length <= 64 ? value : value.substring(0, 64);
  }

  void _reorder(int oldIndex, int newIndex) {
    setState(
      () => _components.insert(newIndex, _components.removeAt(oldIndex)),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop:
        !_saving &&
        (!CoveCupertinoLayout.usesAndroidStyle(context) || !_hasChanges),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop &&
          !_saving &&
          CoveCupertinoLayout.usesAndroidStyle(context) &&
          _hasChanges) {
        _confirmExit();
      }
    },
    child: CupertinoPageScaffold(
      backgroundColor: CoveCupertinoColors.background(context),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _navigation(context),
            Expanded(
              child: IgnorePointer(
                ignoring: _saving,
                child: ExcludeFocus(
                  excluding: _saving,
                  child: _identityLocked
                      ? _sourceEditorContent(context)
                      : _customEditorContent(context),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _sourceEditorContent(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: AnimatedBuilder(
          animation: Listenable.merge([_content, widget.data]),
          builder: (context, _) => _componentList(
            context,
            bottomPadding: 92,
            itemBuilder: _sourceComponentCard,
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 12 + MediaQuery.viewPaddingOf(context).bottom,
        child: Center(child: _addButton(context)),
      ),
    ],
  );

  Widget _customEditorContent(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([_content, widget.data]),
    builder: (context, _) => _componentList(
      context,
      bottomPadding: 24,
      itemBuilder: _sourceComponentCard,
    ),
  );

  Widget _componentList(
    BuildContext context, {
    required double bottomPadding,
    required Widget Function(BuildContext, int) itemBuilder,
  }) => ReorderableListView.builder(
    physics: const BouncingScrollPhysics(),
    buildDefaultDragHandles: false,
    padding: EdgeInsets.fromLTRB(
      16,
      8,
      16,
      bottomPadding + MediaQuery.viewPaddingOf(context).bottom,
    ),
    header: _editorHeader(context),
    footer: _editorFooter(context),
    itemCount: _components.length,
    onReorderItem: _reorder,
    proxyDecorator: (child, _, animation) =>
        FadeTransition(opacity: animation, child: child),
    itemBuilder: (context, index) => Padding(
      key: ValueKey(_components[index].id),
      padding: const EdgeInsets.only(bottom: 12),
      child: itemBuilder(context, index),
    ),
  );

  Widget _navigation(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: CoveCupertinoTokens.pageHorizontalInset,
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Row(
        children: [
          CoveCupertinoGlassIconButton(
            icon: CupertinoIcons.back,
            label: '返回',
            onPressed: _saving ? null : () => Navigator.maybePop(context),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _identityLocked
                      ? widget.sourceServer!.displayName
                      : _name.text.trim().isEmpty
                      ? '空白页面'
                      : _name.text.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CoveCupertinoTypography.rootTitle(context),
                ),
                Text(
                  _identityLocked
                      ? '${_components.length + 1} 个组件'
                      : '${_components.length} / 24 个组件',
                  style: CoveCupertinoTypography.metadata(context),
                ),
              ],
            ),
          ),
          CoveCupertinoGlassIconButton(
            icon: CupertinoIcons.check_mark,
            label: '保存',
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    ),
  );

  Widget _editorHeader(BuildContext context) => _identityLocked
      ? _sourceEditorHeader(context)
      : _customEditorHeader(context);

  Widget _sourceEditorHeader(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _groupLabel(context, '轮播图'),
      CoveCupertinoGroupedSurface(
        child: Column(
          children: [
            _switchRow(
              context,
              title: '启用轮播图',
              value: _carouselEnabled,
              onChanged: (value) {
                setState(() => _carouselEnabled = value);
                _syncPreview();
              },
            ),
            if (_carouselEnabled) ...[
              _divider(context),
              _row(
                context,
                title: '数据源',
                onTap: _editCarouselSource,
                trailing: Text(
                  cupertinoHomeDataSourceLabel(_carouselSource),
                  style: CoveCupertinoTypography.status(context),
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 18),
      _groupLabel(context, '组件'),
      if (_components.isEmpty) _emptyComponents(context),
    ],
  );

  Widget _customEditorHeader(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _groupLabel(context, '页面外观'),
      CoveCupertinoGroupedSurface(
        child: Column(
          children: [
            _row(
              context,
              title: '图标',
              onTap: _selectIcon,
              trailing: CupertinoHomePageIconArtwork(
                icon: _icon,
                artwork: _iconArtwork,
                image: _iconImage,
                size: _iconArtwork == null && _iconImage == null ? 21 : 28,
                color: CupertinoColors.label.resolveFrom(context),
              ),
            ),
            _divider(context),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  const SizedBox(width: 72, child: Text('名称')),
                  Expanded(
                    child: CupertinoTextField.borderless(
                      controller: _name,
                      textAlign: TextAlign.end,
                      placeholder: '页面名称',
                      maxLength: 20,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
            ),
            _divider(context),
            _switchRow(
              context,
              title: '启用轮播图',
              value: _carouselEnabled,
              onChanged: (value) => setState(() => _carouselEnabled = value),
            ),
            if (_carouselEnabled) ...[
              _divider(context),
              _row(
                context,
                title: '数据源',
                onTap: _editCarouselSource,
                trailing: Text(
                  cupertinoHomeDataSourceLabel(_carouselSource),
                  style: CoveCupertinoTypography.status(context),
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 18),
      _groupLabel(context, '组件'),
      if (_components.isEmpty) _emptyComponents(context),
    ],
  );

  Widget _editorFooter(BuildContext context) => Column(
    children: [
      if (_identityLocked) ...[
        _statisticsCard(context),
        const SizedBox(height: 12),
      ],
      if (!_identityLocked)
        CupertinoButton(
          onPressed: _components.length >= 24 ? null : _addComponent,
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(CupertinoIcons.add_circled_solid),
              SizedBox(width: 7),
              Text('添加组件'),
            ],
          ),
        ),
      if (widget.onDelete != null) ...[
        const SizedBox(height: 10),
        CupertinoButton(
          onPressed: _saving ? null : _delete,
          child: const Text(
            '删除页面',
            style: TextStyle(color: CupertinoColors.systemRed),
          ),
        ),
      ],
    ],
  );

  Future<void> _manageStatistics(BuildContext anchorContext) async {
    final visible = widget.preferences.showServerStatistics;
    final next = await showCoveCupertinoAnchoredMenu<bool>(
      context,
      anchorContext: anchorContext,
      barrierLabel: '关闭资源统计菜单',
      items: [
        CoveCupertinoAnchoredMenuItem(
          value: !visible,
          label: visible ? '隐藏组件' : '显示组件',
          icon: visible ? CupertinoIcons.eye_slash : CupertinoIcons.eye,
        ),
      ],
    );
    if (next == null || next == visible) return;
    await widget.preferences.setShowServerStatistics(next);
    if (mounted) setState(() {});
  }

  Widget _statisticsCard(BuildContext context) {
    final visible = widget.preferences.showServerStatistics;
    final summary = widget.data.summary;
    final counts = summary?.data;
    return Opacity(
      opacity: visible ? 1 : .55,
      child: CoveCupertinoGroupedSurface(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  SizedBox.square(
                    dimension: 42,
                    child: Icon(
                      CupertinoIcons.chart_bar,
                      size: 20,
                      color: CupertinoColors.tertiaryLabel.resolveFrom(context),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '资源统计',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${widget.sourceServer!.displayName} · 资源统计',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CoveCupertinoTypography.metadata(context),
                        ),
                        const SizedBox(height: 5),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: CupertinoColors.systemGrey5.resolveFrom(
                              context,
                            ),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            child: Text(
                              '资源统计卡片${visible ? '' : ' · 已隐藏'}',
                              style: CoveCupertinoTypography.metadata(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  CoveCupertinoMenuAnchor(
                    enabled: CoveCupertinoLayout.usesAndroidStyle(context),
                    onPointerOpen: _manageStatistics,
                    builder: (anchorContext) => CupertinoButton(
                      minimumSize: const Size.square(42),
                      padding: EdgeInsets.zero,
                      onPressed: () => _manageStatistics(anchorContext),
                      child: Icon(
                        CupertinoIcons.ellipsis,
                        size: 22,
                        color: CupertinoColors.secondaryLabel.resolveFrom(
                          context,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              if (counts != null)
                Row(
                  children: [
                    for (final entry in [
                      ('电影', counts.movies),
                      ('剧集', counts.series),
                      ('集数', counts.episodes),
                    ])
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              entry.$1,
                              style: CoveCupertinoTypography.metadata(context),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${entry.$2}',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                )
              else if (summary?.isLoading == true)
                const SizedBox(
                  height: 54,
                  child: Center(child: CupertinoActivityIndicator()),
                )
              else
                CoveCupertinoStatus(
                  message: '暂时无法读取媒体库统计',
                  onRetry: summary?.refresh,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sourceComponentCard(BuildContext context, int index) {
    final component = _components[index];
    final snapshot = _content.snapshots[component.id];
    return Opacity(
      opacity: component.hidden ? .55 : 1,
      child: CoveCupertinoGroupedSurface(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ReorderableDragStartListener(
                    index: index,
                    child: SizedBox.square(
                      dimension: 42,
                      child: Icon(
                        CupertinoIcons.line_horizontal_3,
                        size: 20,
                        color: CupertinoColors.tertiaryLabel.resolveFrom(
                          context,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          component.title?.trim().isNotEmpty == true
                              ? component.title!
                              : cupertinoHomeDataSourceLabel(
                                  component.dataSource,
                                ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _componentSourceLabel(component),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CoveCupertinoTypography.metadata(context),
                        ),
                        const SizedBox(height: 5),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: CupertinoColors.systemGrey5.resolveFrom(
                              context,
                            ),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            child: Text(
                              '${cupertinoHomeComponentViewLabel(component.view)}'
                              '${component.hidden ? ' · 已隐藏' : ''}',
                              style: CoveCupertinoTypography.metadata(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  CoveCupertinoMenuAnchor(
                    enabled: CoveCupertinoLayout.usesAndroidStyle(context),
                    onPointerOpen: (_) => _showComponentActions(index),
                    builder: (_) => CupertinoButton(
                      key: _componentMenuKeys.putIfAbsent(
                        component.id,
                        GlobalKey.new,
                      ),
                      minimumSize: const Size.square(42),
                      padding: EdgeInsets.zero,
                      onPressed: () => _showComponentActions(index),
                      child: Icon(
                        CupertinoIcons.ellipsis,
                        size: 22,
                        color: CupertinoColors.secondaryLabel.resolveFrom(
                          context,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: CupertinoHomeComponentPreview(
                  component: component,
                  snapshot: snapshot,
                  preferences: widget.preferences,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _componentSourceLabel(CupertinoHomeComponentConfiguration component) {
    final source = component.dataSource;
    if (source.provider != CupertinoHomeDataProvider.server) {
      return cupertinoHomeDataSourceLabel(source);
    }
    final server = widget.servers
        .where(
          (entry) => entry.id == (source.serverId ?? widget.sourceServer?.id),
        )
        .firstOrNull;
    final label = cupertinoHomeDataSourceLabel(source);
    return server == null ? label : '${server.displayName} · $label';
  }

  Widget _addButton(BuildContext context) => Semantics(
    button: true,
    label: '添加组件',
    child: CupertinoButton(
      minimumSize: const Size.square(64),
      padding: EdgeInsets.zero,
      onPressed: _components.length >= 24 ? null : _addComponent,
      child: CoveCupertinoFloatingSurface(
        shape: BoxShape.circle,
        child: const SizedBox.square(
          dimension: 64,
          child: Icon(CupertinoIcons.add, size: 30),
        ),
      ),
    ),
  );

  Widget _emptyComponents(BuildContext context) => Container(
    height: 150,
    margin: const EdgeInsets.only(bottom: 10),
    decoration: BoxDecoration(
      color: CupertinoColors.secondarySystemGroupedBackground.resolveFrom(
        context,
      ),
      borderRadius: BorderRadius.circular(CoveCupertinoTokens.groupRadius),
    ),
    child: const Center(child: Text('还没有组件')),
  );
}

typedef _PageIconSelection = ({
  CupertinoHomePageIcon icon,
  String? artwork,
  String? image,
});

class _CupertinoHomePageIconPicker extends StatefulWidget {
  const _CupertinoHomePageIconPicker({
    required this.icon,
    this.artwork,
    this.image,
    this.scrollController,
  });

  final CupertinoHomePageIcon icon;
  final String? artwork;
  final String? image;
  final ScrollController? scrollController;

  @override
  State<_CupertinoHomePageIconPicker> createState() =>
      _CupertinoHomePageIconPickerState();
}

class _CupertinoHomePageIconPickerState
    extends State<_CupertinoHomePageIconPicker> {
  bool _importing = false;

  Future<void> _importImage() async {
    if (_importing) return;
    try {
      final selected = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: '图片', extensions: ['png', 'jpg', 'jpeg', 'webp']),
        ],
      );
      if (selected == null || !mounted) return;
      setState(() => _importing = true);
      final bytes = await selected.readAsBytes();
      if (bytes.length > 8 * 1024 * 1024) {
        throw const FormatException('图片不能超过 8 MB');
      }
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 160,
        allowUpscaling: false,
      );
      try {
        final frame = await codec.getNextFrame();
        try {
          final side = frame.image.width < frame.image.height
              ? frame.image.width.toDouble()
              : frame.image.height.toDouble();
          final recorder = ui.PictureRecorder();
          ui.Canvas(recorder).drawImageRect(
            frame.image,
            ui.Rect.fromLTWH(
              (frame.image.width - side) / 2,
              (frame.image.height - side) / 2,
              side,
              side,
            ),
            const ui.Rect.fromLTWH(0, 0, 80, 80),
            ui.Paint()..filterQuality = ui.FilterQuality.high,
          );
          final picture = recorder.endRecording();
          try {
            final cropped = await picture.toImage(80, 80);
            try {
              final png = await cropped.toByteData(
                format: ui.ImageByteFormat.png,
              );
              if (png == null || png.lengthInBytes > 36 * 1024) {
                throw const FormatException('图片处理失败，请选择其他图片');
              }
              if (mounted) {
                Navigator.pop<_PageIconSelection>(context, (
                  icon: widget.icon,
                  artwork: null,
                  image: base64Encode(png.buffer.asUint8List()),
                ));
              }
            } finally {
              cropped.dispose();
            }
          } finally {
            picture.dispose();
          }
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } on Object catch (error) {
      if (mounted) {
        showCoveFeedback(
          context,
          error is FormatException ? error.message : '无法读取图片，请重试',
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final artworks = [
      for (var index = 1; index <= 20; index++)
        'portrait_${index.toString().padLeft(2, '0')}',
    ];
    Widget buildArtwork(BuildContext context, int index) {
      final isUpload = index == artworks.length;
      final artwork = isUpload ? null : artworks[index];
      final selected = isUpload
          ? widget.image != null
          : widget.image == null && widget.artwork == artwork;
      return Semantics(
        label: isUpload ? '从设备选择图片' : '插画头像 ${index + 1}',
        selected: selected,
        button: true,
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          minimumSize: Size.zero,
          onPressed: _importing
              ? null
              : isUpload
              ? _importImage
              : () => Navigator.pop<_PageIconSelection>(context, (
                  icon: widget.icon,
                  artwork: artwork,
                  image: null,
                )),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: CupertinoColors.secondarySystemGroupedBackground
                  .resolveFrom(context),
              border: Border.all(
                color: selected
                    ? CoveCupertinoColors.controlAccent(context)
                    : CupertinoColors.separator.resolveFrom(context),
                width: selected ? 2.5 : .5,
              ),
            ),
            alignment: Alignment.center,
            child: isUpload
                ? widget.image == null
                      ? _importing
                            ? const CupertinoActivityIndicator()
                            : Icon(
                                CupertinoIcons.photo_on_rectangle,
                                size: 26,
                                color: CupertinoColors.secondaryLabel
                                    .resolveFrom(context),
                              )
                      : CupertinoHomePageIconArtwork(
                          icon: widget.icon,
                          image: widget.image,
                          size: 56,
                        )
                : Padding(
                    padding: const EdgeInsets.all(4),
                    child: ClipOval(
                      child: Image.asset(
                        'assets/images/page_avatars/$artwork.png',
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
          ),
        ),
      );
    }

    const gridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 4,
      mainAxisSpacing: 14,
      crossAxisSpacing: 14,
    );
    const gridPadding = EdgeInsets.fromLTRB(20, 18, 20, 28);
    if (widget.scrollController != null) {
      return CustomScrollView(
        controller: widget.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          const SliverToBoxAdapter(
            child: CoveModalHeader(title: '选择图标', showDragHandle: true),
          ),
          SliverPadding(
            padding: gridPadding,
            sliver: SliverGrid.builder(
              gridDelegate: gridDelegate,
              itemCount: artworks.length + 1,
              itemBuilder: buildArtwork,
            ),
          ),
        ],
      );
    }
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .78,
      child: Column(
        children: [
          const CoveModalHeader(title: '选择图标', showDragHandle: true),
          Expanded(
            child: GridView.builder(
              padding: gridPadding,
              gridDelegate: gridDelegate,
              itemCount: artworks.length + 1,
              itemBuilder: buildArtwork,
            ),
          ),
        ],
      ),
    );
  }
}

class _CupertinoHomeComponentEditor extends StatefulWidget {
  const _CupertinoHomeComponentEditor({
    required this.initial,
    required this.servers,
    required this.session,
    required this.tmdbToken,
    required this.preferences,
    required this.isNew,
    this.lockedServerId,
  });

  final CupertinoHomeComponentConfiguration initial;
  final List<Server> servers;
  final SessionController session;
  final String tmdbToken;
  final AppPreferences preferences;
  final bool isNew;
  final String? lockedServerId;

  @override
  State<_CupertinoHomeComponentEditor> createState() =>
      _CupertinoHomeComponentEditorState();
}

class _CupertinoHomeComponentEditorState
    extends State<_CupertinoHomeComponentEditor> {
  late final _title = TextEditingController(text: widget.initial.title);
  late final _filterId = TextEditingController(
    text: widget.initial.dataSource.filterId,
  );
  late final _filterName = TextEditingController(
    text: widget.initial.dataSource.filterName,
  );
  late final _language = TextEditingController(
    text: widget.initial.dataSource.language,
  );
  late final _page = TextEditingController(
    text: '${widget.initial.dataSource.page}',
  );
  late final _itemCount = TextEditingController(
    text: '${widget.initial.dataSource.itemCount}',
  );
  late var _source = widget.initial.dataSource;
  late var _view = widget.initial.view;
  late var _cardSize = widget.initial.cardSize;
  late var _showTitle = widget.initial.showTitle;
  late var _showYear = widget.initial.showYear;
  late var _showRating = widget.initial.showRating;
  late var _showRank = widget.initial.showRank;
  late List<String>? _libraryIds = widget.initial.libraryIds == null
      ? null
      : List<String>.of(widget.initial.libraryIds!);
  late final CupertinoHomeContentController _previewContent;
  late var _choosingView = widget.isNew;

  CupertinoHomeDataSourceConfiguration get _configuredSource =>
      _source.copyWith(
        filterId: _filterId.text.trim().isEmpty ? null : _filterId.text.trim(),
        clearFilterId: _filterId.text.trim().isEmpty,
        filterName: _filterName.text.trim().isEmpty
            ? null
            : _filterName.text.trim(),
        clearFilterName: _filterName.text.trim().isEmpty,
        language: _language.text.trim().isEmpty
            ? _source.language
            : _language.text.trim(),
        page: int.tryParse(_page.text.trim()) ?? _source.page,
        itemCount: int.tryParse(_itemCount.text.trim()) ?? _source.itemCount,
      );

  CupertinoHomeComponentConfiguration get _draft => widget.initial.copyWith(
    dataSource: _configuredSource,
    source: _source.serverSource,
    view: _view,
    title: _title.text.trim().isEmpty ? null : _title.text.trim(),
    clearTitle: _title.text.trim().isEmpty,
    hidden: false,
    showTitle: _showTitle,
    showYear: _showYear,
    showRating: _showRating,
    showRank: _showRank,
    cardSize: _cardSize,
    libraryIds: _libraryIds,
    clearLibraryIds: _libraryIds == null,
  );

  @override
  void initState() {
    super.initState();
    _previewContent = CupertinoHomeContentController(
      session: widget.session,
      tmdbToken: widget.tmdbToken,
      preferences: widget.preferences,
      page: _previewPage,
      defaultServerId: widget.lockedServerId,
    );
  }

  CupertinoHomePageConfiguration get _previewPage =>
      CupertinoHomePageConfiguration(
        id: '__component_editor__',
        name: '组件预览',
        icon: CupertinoHomePageIcon.rectangleStack,
        carouselEnabled: false,
        components: [_draft],
      );

  @override
  void dispose() {
    _previewContent.dispose();
    _title.dispose();
    _filterId.dispose();
    _filterName.dispose();
    _language.dispose();
    _page.dispose();
    _itemCount.dispose();
    super.dispose();
  }

  void _selectSource(CupertinoHomeDataSourceConfiguration result) {
    setState(() {
      if (result.provider != CupertinoHomeDataProvider.server ||
          result.serverSource != CupertinoHomeComponentSource.libraries ||
          result.serverId != _source.serverId) {
        _libraryIds = null;
      }
      _source = result;
      _filterId.text = result.filterId ?? '';
      _filterName.text = result.filterName ?? '';
      _language.text = result.language;
      _page.text = '${result.page}';
      _itemCount.text = '${result.itemCount}';
      if (!CupertinoHomeComponentConfiguration.supportsView(_source, _view)) {
        _view = CupertinoHomeComponentConfiguration.defaultView(_source);
      }
    });
    _syncPreview();
  }

  CupertinoHomeDataSourceConfiguration _sourceForView(
    CupertinoHomeComponentView view,
  ) {
    if (CupertinoHomeComponentConfiguration.supportsView(_source, view)) {
      return _source;
    }
    return CupertinoHomeDataSourceConfiguration.server(
      view == CupertinoHomeComponentView.libraries
          ? CupertinoHomeComponentSource.libraries
          : view == CupertinoHomeComponentView.statistics
          ? CupertinoHomeComponentSource.statistics
          : CupertinoHomeComponentSource.featured,
      serverId: widget.lockedServerId ?? widget.servers.firstOrNull?.id,
    );
  }

  void _syncPreview() => _previewContent.update(
    page: _previewPage,
    defaultServerId: widget.lockedServerId,
  );

  void _save() {
    final page = int.tryParse(_page.text.trim());
    if (page == null || page < 1 || page > 500) {
      showCoveFeedback(
        context,
        '页码必须在 1 到 500 之间',
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    final itemCount = int.tryParse(_itemCount.text.trim());
    if (itemCount == null || itemCount < 1 || itemCount > 40) {
      showCoveFeedback(
        context,
        '显示数量必须在 1 到 40 之间',
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    final source = _configuredSource;
    if (source.provider == CupertinoHomeDataProvider.tmdb &&
        widget.tmdbToken.trim().isEmpty) {
      showCoveFeedback(
        context,
        '当前安装包未配置 TMDB',
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    if (source.provider == CupertinoHomeDataProvider.server &&
        source.serverId == null &&
        widget.lockedServerId == null) {
      showCoveFeedback(
        context,
        '请选择媒体服务器',
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    final needsFilter =
        source.provider == CupertinoHomeDataProvider.server &&
            source.serverSource == CupertinoHomeComponentSource.library ||
        source.provider == CupertinoHomeDataProvider.tmdb &&
            const {
              CupertinoHomeTmdbQuery.genre,
              CupertinoHomeTmdbQuery.watchProvider,
              CupertinoHomeTmdbQuery.company,
            }.contains(source.tmdbQuery);
    if (needsFilter && source.filterId == null) {
      showCoveFeedback(
        context,
        '请先选择具体数据项',
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    if (source.provider == CupertinoHomeDataProvider.tmdb &&
        source.language.trim().isEmpty) {
      showCoveFeedback(
        context,
        '请输入语言代码',
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    Navigator.pop(
      context,
      widget.initial.copyWith(
        dataSource: source,
        source: source.serverSource,
        view: _view,
        title: _title.text.trim().isEmpty ? null : _title.text.trim(),
        clearTitle: _title.text.trim().isEmpty,
        hidden: widget.initial.hidden,
        showTitle: _showTitle,
        showYear: _showYear,
        showRating: _showRating,
        showRank: _showRank,
        cardSize: _cardSize,
        libraryIds: _libraryIds,
        clearLibraryIds: _libraryIds == null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: MediaQuery.sizeOf(context).height * .84,
    child: _choosingView ? _viewPicker(context) : _editor(context),
  );

  Widget _editor(BuildContext context) => Column(
    children: [
      _sheetHeader(
        context,
        title: widget.isNew ? '配置组件' : '编辑组件',
        leading: widget.isNew ? '上一步' : '取消',
        onLeading: widget.isNew
            ? () => setState(() => _choosingView = true)
            : () => Navigator.pop(context),
        trailing: widget.isNew ? '添加' : '保存',
        onTrailing: _save,
      ),
      Expanded(
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 22, 16, 28),
          children: [
            Row(
              children: [
                Expanded(child: _groupLabel(context, '预览')),
                CupertinoButton(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  minimumSize: const Size(0, 34),
                  onPressed: () => setState(() => _choosingView = true),
                  foregroundColor: CupertinoColors.label.resolveFrom(context),
                  child: const Text('更换'),
                ),
              ],
            ),
            AnimatedBuilder(
              animation: _previewContent,
              builder: (context, _) => CupertinoHomeComponentPreview(
                component: _draft,
                snapshot: _previewContent.snapshots[widget.initial.id],
                preferences: widget.preferences,
              ),
            ),
            const SizedBox(height: 22),
            _groupLabel(context, '组件标题'),
            CoveCupertinoGroupedSurface(
              child: CupertinoTextField.borderless(
                controller: _title,
                placeholder: cupertinoHomeDataSourceLabel(_source),
                maxLength: 40,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: 22),
            _groupLabel(context, '视图调整'),
            CoveCupertinoGroupedSurface(
              child: Column(
                children: [
                  if (_supportsRank)
                    _switchRow(
                      context,
                      title: '显示排序',
                      value: _showRank,
                      onChanged: (value) {
                        setState(() => _showRank = value);
                        _syncPreview();
                      },
                    ),
                  _switchRow(
                    context,
                    title: '显示标题',
                    value: _showTitle,
                    onChanged: (value) {
                      setState(() => _showTitle = value);
                      _syncPreview();
                    },
                  ),
                  if (_supportsMetadata) ...[
                    _switchRow(
                      context,
                      title: '显示年份',
                      value: _showYear,
                      onChanged: (value) {
                        setState(() => _showYear = value);
                        _syncPreview();
                      },
                    ),
                    _switchRow(
                      context,
                      title: '显示评分',
                      value: _showRating,
                      onChanged: (value) {
                        setState(() => _showRating = value);
                        _syncPreview();
                      },
                    ),
                  ],
                  if (_supportsCardSize)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
                      child: Row(
                        children: [
                          const Expanded(child: Text('卡片大小')),
                          _cardSizeSelector(context),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            _groupLabel(context, '数据源'),
            _CupertinoHomeSourcePicker(
              value: _configuredSource,
              tmdbToken: widget.tmdbToken,
              preferences: widget.preferences,
              servers: widget.servers,
              requiredView: _view,
              lockedServerId: widget.lockedServerId,
              onChanged: _selectSource,
            ),
            if (_needsSourceParameters) ...[
              const SizedBox(height: 22),
              _groupLabel(context, '参数配置'),
              AnimatedBuilder(
                animation: _previewContent,
                builder: (context, _) => _sourceParameters(context),
              ),
            ],
            if (_source.provider == CupertinoHomeDataProvider.server &&
                _source.serverSource ==
                    CupertinoHomeComponentSource.libraries) ...[
              const SizedBox(height: 22),
              _groupLabel(context, '媒体库'),
              AnimatedBuilder(
                animation: _previewContent,
                builder: (context, _) => _libraryScope(context),
              ),
            ],
          ],
        ),
      ),
    ],
  );

  Widget _cardSizeSelector(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final size in CupertinoHomeCardSize.values)
        Semantics(
          label: '卡片大小 ${cupertinoHomeCardSizeLabel(size)}',
          selected: size == _cardSize,
          button: true,
          child: CupertinoButton(
            minimumSize: const Size.square(44),
            padding: EdgeInsets.zero,
            onPressed: () {
              setState(() => _cardSize = size);
              _syncPreview();
            },
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: size == _cardSize
                    ? CupertinoColors.label.resolveFrom(context)
                    : CupertinoColors.systemGrey5.resolveFrom(context),
              ),
              child: SizedBox.square(
                dimension: 32,
                child: Center(
                  child: Text(
                    cupertinoHomeCardSizeLabel(size),
                    style: TextStyle(
                      color: size == _cardSize
                          ? CupertinoColors.systemBackground.resolveFrom(context)
                          : CupertinoColors.label.resolveFrom(context),
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );

  bool get _supportsMetadata => const {
    CupertinoHomeComponentView.landscape,
    CupertinoHomeComponentView.poster,
    CupertinoHomeComponentView.sideInfo,
    CupertinoHomeComponentView.topInfo,
    CupertinoHomeComponentView.stack,
    CupertinoHomeComponentView.posterStack,
    CupertinoHomeComponentView.playlist,
  }.contains(_view);

  bool get _supportsRank => const {
    CupertinoHomeComponentView.hero,
    CupertinoHomeComponentView.landscape,
    CupertinoHomeComponentView.poster,
    CupertinoHomeComponentView.libraries,
  }.contains(_view);

  bool get _supportsCardSize => const {
    CupertinoHomeComponentView.landscape,
    CupertinoHomeComponentView.poster,
    CupertinoHomeComponentView.libraries,
  }.contains(_view);

  bool get _needsSourceParameters =>
      _source.provider == CupertinoHomeDataProvider.tmdb;

  Widget _sourceParameters(BuildContext context) {
    return CoveCupertinoGroupedSurface(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                const Text('语言'),
                const SizedBox(width: 16),
                Expanded(
                  child: CupertinoTextField.borderless(
                    controller: _language,
                    textAlign: TextAlign.end,
                    placeholder: 'zh-CN',
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
          ),
          _divider(context),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                const Text('显示数量'),
                const SizedBox(width: 16),
                Expanded(
                  child: CupertinoTextField.borderless(
                    controller: _itemCount,
                    textAlign: TextAlign.end,
                    keyboardType: TextInputType.number,
                    placeholder: '20',
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
          ),
          _divider(context),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                const Text('页码'),
                const SizedBox(width: 16),
                Expanded(
                  child: CupertinoTextField.borderless(
                    controller: _page,
                    textAlign: TextAlign.end,
                    keyboardType: TextInputType.number,
                    placeholder: '1',
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _libraryScope(BuildContext context) {
    final snapshot = _previewContent.snapshots[widget.initial.id];
    if (snapshot == null || (snapshot.isWaiting && !snapshot.hasData)) {
      return const SizedBox(
        height: 92,
        child: Center(child: CupertinoActivityIndicator()),
      );
    }
    if (snapshot.error != null) {
      return const CoveCupertinoStatus(message: '媒体库加载失败');
    }
    final all = snapshot.mediaItems;
    final byId = {for (final library in all) library.id: library};
    final selectedIds = _libraryIds == null
        ? snapshot.server!
              .arrangeLibraries(all, (library) => library.id)
              .map((library) => library.id)
              .toList()
        : _libraryIds!.where(byId.containsKey).toList();
    final selected = selectedIds.map((id) => byId[id]!).toList();
    final selectedSet = selectedIds.toSet();
    final unselected = all
        .where((library) => !selectedSet.contains(library.id))
        .toList();
    final libraries = [...selected, ...unselected];
    if (libraries.isEmpty) {
      return const CoveCupertinoStatus(message: '当前服务器没有媒体库');
    }
    return CoveCupertinoGroupedSurface(
      child: ReorderableListView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: false,
        itemCount: libraries.length,
        onReorderItem: (oldIndex, newIndex) {
          if (oldIndex >= selected.length || newIndex > selected.length) return;
          final next = List<String>.of(selectedIds);
          next.insert(newIndex, next.removeAt(oldIndex));
          setState(() => _libraryIds = next);
          _syncPreview();
        },
        itemBuilder: (context, index) {
          final library = libraries[index];
          final selected = selectedSet.contains(library.id);
          return Column(
            key: ValueKey(library.id),
            children: [
              SizedBox(
                height: 56,
                child: Row(
                  children: [
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      onPressed: () {
                        final next = List<String>.of(selectedIds);
                        if (selected) {
                          next.remove(library.id);
                        } else {
                          next.add(library.id);
                        }
                        setState(() => _libraryIds = next);
                        _syncPreview();
                      },
                      child: Icon(
                        selected
                            ? CupertinoIcons.check_mark_circled_solid
                            : CupertinoIcons.circle,
                        color: selected
                            ? CupertinoColors.label.resolveFrom(context)
                            : CupertinoColors.tertiaryLabel.resolveFrom(
                                context,
                              ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        library.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (selected)
                      ReorderableDragStartListener(
                        index: index,
                        child: const SizedBox.square(
                          dimension: 48,
                          child: Icon(CupertinoIcons.line_horizontal_3),
                        ),
                      )
                    else
                      const SizedBox(width: 48),
                  ],
                ),
              ),
              if (index < libraries.length - 1) _divider(context),
            ],
          );
        },
      ),
    );
  }

  Widget _viewPicker(BuildContext context) {
    final views = widget.isNew
        ? CupertinoHomeComponentView.values
        : CupertinoHomeComponentView.values
              .where(
                (view) => CupertinoHomeComponentConfiguration.supportsView(
                  _source,
                  view,
                ),
              )
              .toList();
    return Column(
      children: [
        _sheetHeader(
          context,
          title: '选择视图',
          leading: '取消',
          onLeading: widget.isNew
              ? () => Navigator.pop(context)
              : () => setState(() => _choosingView = false),
        ),
        Expanded(
          child: ListView.separated(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
            itemCount: views.length,
            separatorBuilder: (_, _) => const SizedBox(height: 26),
            itemBuilder: (context, index) {
              final view = views[index];
              final selected = view == _view;
              final preview = _draft.copyWith(view: view, hidden: false);
              return CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: () {
                  final source = _sourceForView(view);
                  setState(() {
                    _view = view;
                    if (widget.isNew) {
                      _source = source;
                      _filterId.text = source.filterId ?? '';
                      _filterName.text = source.filterName ?? '';
                      _language.text = source.language;
                      _page.text = '${source.page}';
                      _itemCount.text = '${source.itemCount}';
                      _libraryIds = null;
                    }
                    _choosingView = false;
                  });
                  _syncPreview();
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            cupertinoHomeComponentViewLabel(view),
                            style: TextStyle(
                              color: CupertinoColors.label.resolveFrom(context),
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (selected)
                          Icon(
                            CupertinoIcons.check_mark_circled_solid,
                            color: CoveCupertinoColors.controlAccent(context),
                            size: 22,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _viewDescription(view),
                      style: CoveCupertinoTypography.status(context),
                    ),
                    const SizedBox(height: 12),
                    ClipRSuperellipse(
                      borderRadius: BorderRadius.circular(
                        CoveCupertinoTokens.groupRadius,
                      ),
                      child: AnimatedBuilder(
                        animation: _previewContent,
                        builder: (context, _) => CupertinoHomeComponentPreview(
                          component: preview,
                          preferences: widget.preferences,
                          snapshot: _previewContent.snapshots[widget.initial.id],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _sheetHeader(
    BuildContext context, {
    required String title,
    required String leading,
    required VoidCallback onLeading,
    String? trailing,
    VoidCallback? onTrailing,
  }) => SizedBox(
    height: 58,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Text(title, style: CoveCupertinoTypography.navigationTitle(context)),
        Align(
          alignment: Alignment.centerLeft,
          child: CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            onPressed: onLeading,
            child: Text(
              leading,
              style: TextStyle(
                color: CupertinoColors.secondaryLabel.resolveFrom(context),
              ),
            ),
          ),
        ),
        if (trailing != null)
          Align(
            alignment: Alignment.centerRight,
            child: CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              onPressed: onTrailing,
              foregroundColor: CoveCupertinoColors.controlAccent(context),
              child: Text(trailing),
            ),
          ),
      ],
    ),
  );

  String _viewDescription(CupertinoHomeComponentView view) => switch (view) {
    CupertinoHomeComponentView.hero => '大幅横向内容卡片',
    CupertinoHomeComponentView.landscape => '16:9 横向内容卡片',
    CupertinoHomeComponentView.poster => '2:3 竖向海报卡片',
    CupertinoHomeComponentView.sideInfo => '左侧图片与右侧信息',
    CupertinoHomeComponentView.topInfo => '顶部信息与横向封面',
    CupertinoHomeComponentView.stack => '紧凑纵向内容列表',
    CupertinoHomeComponentView.posterStack => '竖向海报堆叠',
    CupertinoHomeComponentView.playlist => '片单与后续推荐',
    CupertinoHomeComponentView.libraries => '横向媒体库入口卡片',
    CupertinoHomeComponentView.statistics => '媒体库资源统计',
  };
}

class _CupertinoCarouselSourceSheet extends StatefulWidget {
  const _CupertinoCarouselSourceSheet({
    required this.initial,
    required this.tmdbToken,
    required this.preferences,
    required this.servers,
    required this.data,
    this.lockedServerId,
  });

  final CupertinoHomeDataSourceConfiguration initial;
  final String tmdbToken;
  final AppPreferences preferences;
  final List<Server> servers;
  final CupertinoLibraryController data;
  final String? lockedServerId;

  @override
  State<_CupertinoCarouselSourceSheet> createState() =>
      _CupertinoCarouselSourceSheetState();
}

class _CupertinoCarouselSourceSheetState
    extends State<_CupertinoCarouselSourceSheet> {
  late var _selected = widget.initial;

  bool get _canSave {
    final needsFilter =
        _selected.provider == CupertinoHomeDataProvider.tmdb &&
        const {
          CupertinoHomeTmdbQuery.genre,
          CupertinoHomeTmdbQuery.watchProvider,
          CupertinoHomeTmdbQuery.company,
        }.contains(_selected.tmdbQuery);
    return (_selected.provider != CupertinoHomeDataProvider.tmdb ||
            widget.tmdbToken.trim().isNotEmpty) &&
        (!needsFilter || _selected.filterId != null) &&
        !(_selected.provider == CupertinoHomeDataProvider.server &&
            _selected.serverSource == CupertinoHomeComponentSource.library &&
            _selected.filterId == null);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: MediaQuery.sizeOf(context).height * .82,
    child: Column(
      children: [
        SizedBox(
          height: 58,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Text(
                '轮播图设置',
                style: CoveCupertinoTypography.navigationTitle(context),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: CupertinoButton(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    '取消',
                    style: TextStyle(
                      color: CupertinoColors.secondaryLabel.resolveFrom(
                        context,
                      ),
                    ),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: CupertinoButton(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  onPressed: _canSave
                      ? () => Navigator.pop(context, _selected)
                      : null,
                  foregroundColor: CoveCupertinoColors.controlAccent(context),
                  child: const Text('保存'),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              16,
              28,
              16,
              24 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              _groupLabel(context, '数据源'),
              _CupertinoHomeSourcePicker(
                value: _selected,
                tmdbToken: widget.tmdbToken,
                preferences: widget.preferences,
                servers: widget.servers,
                data: widget.data,
                lockedServerId: widget.lockedServerId,
                serverSources: const [
                  CupertinoHomeComponentSource.featured,
                  CupertinoHomeComponentSource.resume,
                  CupertinoHomeComponentSource.library,
                ],
                onChanged: (value) => setState(() => _selected = value),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _CupertinoHomeSourcePicker extends StatefulWidget {
  const _CupertinoHomeSourcePicker({
    required this.value,
    required this.tmdbToken,
    required this.preferences,
    required this.servers,
    required this.onChanged,
    this.data,
    this.lockedServerId,
    this.requiredView,
    this.serverSources = CupertinoHomeComponentSource.values,
  });

  final CupertinoHomeDataSourceConfiguration value;
  final String tmdbToken;
  final AppPreferences preferences;
  final List<Server> servers;
  final ValueChanged<CupertinoHomeDataSourceConfiguration> onChanged;
  final CupertinoLibraryController? data;
  final String? lockedServerId;
  final CupertinoHomeComponentView? requiredView;
  final List<CupertinoHomeComponentSource> serverSources;

  @override
  State<_CupertinoHomeSourcePicker> createState() =>
      _CupertinoHomeSourcePickerState();
}

class _CupertinoHomeSourcePickerState
    extends State<_CupertinoHomeSourcePicker> {
  CupertinoHomeDataSourceConfiguration get _selected => widget.value;
  String? get _selectedServerId => _selected.serverId ?? widget.lockedServerId;
  late var _expandedTmdb =
      widget.value.provider == CupertinoHomeDataProvider.tmdb;
  late String? _expandedServerId =
      widget.value.provider == CupertinoHomeDataProvider.server
      ? widget.value.serverId ?? widget.lockedServerId
      : null;
  final _repository = MediaServerRepository();
  final _libraryRequests = <String, Future<List<MediaItem>>>{};

  @override
  void dispose() {
    _repository.dispose();
    super.dispose();
  }

  Future<List<MediaItem>> _libraries(Server server) =>
      _libraryRequests.putIfAbsent(server.id, () {
        final cached = widget.data?.server?.id == server.id
            ? widget.data?.sections[CupertinoMediaSection.libraries]?.data
            : null;
        return cached == null
            ? _repository.libraries(server)
            : Future.value(cached);
      });

  void _selectTmdbQuery(CupertinoHomeTmdbQuery query) {
    final previous = _selected;
    final isSameQuery =
        previous.provider == CupertinoHomeDataProvider.tmdb &&
        previous.tmdbQuery == query;
    final next = CupertinoHomeDataSourceConfiguration.tmdb(
      query,
      filterId: isSameQuery ? previous.filterId : null,
      filterName: isSameQuery ? previous.filterName : null,
      language: previous.provider == CupertinoHomeDataProvider.tmdb
          ? previous.language
          : 'zh-CN',
      page: previous.provider == CupertinoHomeDataProvider.tmdb
          ? previous.page
          : 1,
      tmdbMediaType: query == CupertinoHomeTmdbQuery.company
          ? CupertinoHomeTmdbMediaType.movie
          : previous.provider == CupertinoHomeDataProvider.tmdb
          ? previous.tmdbMediaType
          : CupertinoHomeTmdbMediaType.movie,
      itemCount: previous.provider == CupertinoHomeDataProvider.tmdb
          ? previous.itemCount
          : 20,
    );
    setState(() => _expandedServerId = null);
    widget.onChanged(next);
  }

  Future<void> _selectTmdbMediaType() async {
    final result = await showCoveCupertinoPicker<CupertinoHomeTmdbMediaType>(
      context,
      title: '内容类型',
      options: const {
        CupertinoHomeTmdbMediaType.movie: '电影',
        CupertinoHomeTmdbMediaType.series: '剧集',
      },
      selected: _selected.tmdbMediaType,
    );
    if (!mounted || result == null || result == _selected.tmdbMediaType) return;
    widget.onChanged(
      _selected.copyWith(
        tmdbMediaType: result,
        clearFilterId: true,
        clearFilterName: true,
      ),
    );
  }

  Future<void> _selectTmdbFilter() async {
    final result = await Navigator.of(context).push<TmdbFilterOption>(
      CupertinoPageRoute(
        builder: (_) => _TmdbFilterPicker(
          token: widget.tmdbToken,
          preferences: widget.preferences,
          query: _selected.tmdbQuery,
          mediaType: _selected.tmdbMediaType,
          language: _selected.language,
        ),
      ),
    );
    if (!mounted || result == null) return;
    widget.onChanged(
      _selected.copyWith(filterId: result.id, filterName: result.name),
    );
  }

  Widget _tmdbCategory(
    BuildContext context,
    CupertinoHomeTmdbQuery query,
    String description,
  ) {
    final active =
        _selected.provider == CupertinoHomeDataProvider.tmdb &&
        _selected.tmdbQuery == query;
    final needsFilter = const {
      CupertinoHomeTmdbQuery.genre,
      CupertinoHomeTmdbQuery.watchProvider,
      CupertinoHomeTmdbQuery.company,
    }.contains(query);
    return Column(
      children: [
        CupertinoButton(
          minimumSize: const Size(0, 58),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          onPressed: () => _selectTmdbQuery(query),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cupertinoHomeTmdbQueryLabel(query),
                      style: CoveCupertinoTypography.body(context),
                    ),
                    Text(
                      active && _selected.filterName != null
                          ? _selected.filterName!
                          : description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CoveCupertinoTypography.metadata(context),
                    ),
                  ],
                ),
              ),
              if (active)
                Icon(
                  CupertinoIcons.check_mark_circled_solid,
                  size: 20,
                  color: CoveCupertinoColors.controlAccent(context),
                ),
            ],
          ),
        ),
        if (active && needsFilter) ...[
          if (query != CupertinoHomeTmdbQuery.company) ...[
            _divider(context),
            _row(
              context,
              title: '内容类型',
              onTap: _selectTmdbMediaType,
              trailing: Text(
                _selected.tmdbMediaType == CupertinoHomeTmdbMediaType.movie
                    ? '电影'
                    : '剧集',
              ),
            ),
          ],
          _divider(context),
          _row(
            context,
            title: query == CupertinoHomeTmdbQuery.genre
                ? '分类'
                : query == CupertinoHomeTmdbQuery.watchProvider
                ? '流媒体平台'
                : '出品公司',
            onTap: _selectTmdbFilter,
            trailing: Text(_selected.filterName ?? '请选择'),
          ),
        ],
      ],
    );
  }

  bool _supports(CupertinoHomeDataSourceConfiguration source) =>
      widget.requiredView == null ||
      CupertinoHomeComponentConfiguration.supportsView(
        source,
        widget.requiredView!,
      );

  List<CupertinoHomeComponentSource> _serverSourcesFor(Server server) => widget
      .serverSources
      .where(
        (source) => _supports(
          CupertinoHomeDataSourceConfiguration.server(
            source,
            serverId: server.id,
          ),
        ),
      )
      .toList(growable: false);

  void _selectServer(Server server) {
    final sources = _serverSourcesFor(server);
    if (sources.isEmpty) return;
    final selectingServer =
        _selected.provider != CupertinoHomeDataProvider.server ||
        _selectedServerId != server.id;
    setState(() {
      _expandedTmdb = false;
      _expandedServerId = _expandedServerId == server.id ? null : server.id;
    });
    if (selectingServer) {
      widget.onChanged(
        CupertinoHomeDataSourceConfiguration.server(
          sources.first,
          serverId: server.id,
        ),
      );
    }
  }

  void _selectCategory(Server server, CupertinoHomeComponentSource category) {
    if (_selected.provider != CupertinoHomeDataProvider.server ||
        _selectedServerId != server.id ||
        _selected.serverSource != category) {
      widget.onChanged(
        CupertinoHomeDataSourceConfiguration.server(
          category,
          serverId: server.id,
        ),
      );
    }
  }

  Widget _category(
    BuildContext context,
    Server server,
    CupertinoHomeComponentSource category,
  ) {
    final active =
        _selected.provider == CupertinoHomeDataProvider.server &&
        _selectedServerId == server.id &&
        _selected.serverSource == category;
    final label = category == CupertinoHomeComponentSource.library
        ? '媒体库'
        : cupertinoHomeComponentTitle(category);
    return CupertinoButton(
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      onPressed: () => _selectCategory(server, category),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: CupertinoColors.label.resolveFrom(context),
              ),
            ),
          ),
          if (category == CupertinoHomeComponentSource.library &&
              active &&
              _selected.filterName != null)
            Flexible(
              child: Text(
                _selected.filterName!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveCupertinoTypography.metadata(context),
              ),
            ),
          if (active)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Icon(
                CupertinoIcons.check_mark,
                size: 18,
                color: CoveCupertinoLayout.usesAndroidStyle(context)
                    ? CoveCupertinoColors.controlAccent(context)
                    : null,
              ),
            ),
        ],
      ),
    );
  }

  Widget _libraryChoices(BuildContext context, Server server) =>
      FutureBuilder<List<MediaItem>>(
        future: _libraries(server),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return CoveCupertinoStatus(
              message: '媒体库列表加载失败',
              onRetry: () => setState(() => _libraryRequests.remove(server.id)),
            );
          }
          if (!snapshot.hasData) {
            return const Padding(
              padding: EdgeInsets.all(20),
              child: CupertinoActivityIndicator(),
            );
          }
          final libraries = snapshot.data!;
          if (libraries.isEmpty) {
            return const CoveCupertinoStatus(message: '当前服务器没有媒体库');
          }
          return Column(
            children: [
              for (final library in libraries)
                CupertinoButton(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.only(left: 30, right: 16),
                  onPressed: () => widget.onChanged(
                    CupertinoHomeDataSourceConfiguration.server(
                      CupertinoHomeComponentSource.library,
                      serverId: server.id,
                      filterId: library.id,
                      filterName: library.name,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          library.name,
                          maxLines: 2,
                          style: TextStyle(
                            color: CupertinoColors.label.resolveFrom(context),
                          ),
                        ),
                      ),
                      if (_selectedServerId == server.id &&
                          _selected.filterId == library.id)
                        Icon(
                          CupertinoIcons.check_mark,
                          size: 18,
                          color: CoveCupertinoLayout.usesAndroidStyle(context)
                              ? CoveCupertinoColors.controlAccent(context)
                              : null,
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      );

  Widget _serverCard(BuildContext context, Server server) {
    final expanded = _expandedServerId == server.id;
    final active =
        _selected.provider == CupertinoHomeDataProvider.server &&
        _selectedServerId == server.id;
    return CoveCupertinoGroupedSurface(
      child: Column(
        children: [
          CupertinoButton(
            minimumSize: const Size(0, 64),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            onPressed: () => _selectServer(server),
            child: Row(
              children: [
                CupertinoServerPageIcon(server: server, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        server.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CoveCupertinoTypography.body(context),
                      ),
                      Text(
                        '${server.kind == ServerKind.emby ? 'Emby' : 'Jellyfin'} · ${server.hostName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CoveCupertinoTypography.metadata(context),
                      ),
                    ],
                  ),
                ),
                if (active)
                  Icon(
                    CupertinoIcons.check_mark_circled_solid,
                    size: 20,
                    color: CoveCupertinoColors.controlAccent(context),
                  ),
                const SizedBox(width: 10),
                _expansionIndicator(context, expanded),
              ],
            ),
          ),
          if (expanded) ...[
            for (final category in _serverSourcesFor(server)) ...[
              _divider(context),
              _category(context, server, category),
            ],
            if (active &&
                _selected.serverSource == CupertinoHomeComponentSource.library)
              _libraryChoices(context, server),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tmdbSupported = _supports(
      const CupertinoHomeDataSourceConfiguration.tmdb(
        CupertinoHomeTmdbQuery.trending,
      ),
    );
    final servers = widget.servers
        .where((server) => _serverSourcesFor(server).isNotEmpty)
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (tmdbSupported && forwardWidgetsAvailable) ...[
          CoveCupertinoGroupedSurface(
            child: CupertinoListTile(
              leading: const Icon(CupertinoIcons.square_grid_2x2),
              title: const Text('组件'),
              subtitle: _selected.provider == CupertinoHomeDataProvider.script
                  ? Text(cupertinoHomeDataSourceLabel(_selected)) : null,
              trailing: const CupertinoListTileChevron(),
              onTap: () async {
                final source = await Navigator.of(context).push<CupertinoHomeDataSourceConfiguration>(
                  CupertinoPageRoute(builder: (_) => ForwardModulePicker(initial: _selected,
                    preferences: widget.preferences, tmdbToken: widget.tmdbToken)),
                );
                if (mounted && source != null) widget.onChanged(source);
              },
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (tmdbSupported)
          CoveCupertinoGroupedSurface(
            child: Column(
              children: [
                CupertinoButton(
                  minimumSize: const Size(0, 64),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  onPressed: widget.tmdbToken.trim().isEmpty
                      ? null
                      : () => setState(() {
                          _expandedTmdb = !_expandedTmdb;
                          if (_expandedTmdb) _expandedServerId = null;
                        }),
                  child: Row(
                    children: [
                      const Icon(CupertinoIcons.film_fill, size: 28),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'TMDB',
                              style: CoveCupertinoTypography.body(context),
                            ),
                            Text(
                              widget.tmdbToken.trim().isEmpty
                                  ? '当前安装包未配置 TMDB'
                                  : '公开电影、剧集与动画',
                              style: CoveCupertinoTypography.metadata(context),
                            ),
                          ],
                        ),
                      ),
                      if (_selected.provider == CupertinoHomeDataProvider.tmdb)
                        Icon(
                          CupertinoIcons.check_mark_circled_solid,
                          size: 20,
                          color: CoveCupertinoColors.controlAccent(context),
                        ),
                      const SizedBox(width: 10),
                      _expansionIndicator(context, _expandedTmdb),
                    ],
                  ),
                ),
                if (_expandedTmdb)
                  for (final (query, description) in const [
                    (CupertinoHomeTmdbQuery.nowPlaying, '影院上映中的电影'),
                    (CupertinoHomeTmdbQuery.trending, 'TMDB 全站本周趋势'),
                    (CupertinoHomeTmdbQuery.movies, 'TMDB 热门电影'),
                    (CupertinoHomeTmdbQuery.topRated, 'TMDB 高分电影'),
                    (CupertinoHomeTmdbQuery.genre, '按电影或剧集分类筛选'),
                    (CupertinoHomeTmdbQuery.watchProvider, '按播出平台筛选'),
                    (CupertinoHomeTmdbQuery.company, '按出品公司筛选电影'),
                    (CupertinoHomeTmdbQuery.series, 'TMDB 热门剧集'),
                    (CupertinoHomeTmdbQuery.animation, 'TMDB 动画剧集'),
                  ]) ...[
                    _divider(context),
                    _tmdbCategory(context, query, description),
                  ],
              ],
            ),
          ),
        if (tmdbSupported && servers.isNotEmpty) const SizedBox(height: 22),
        if (servers.isNotEmpty) _groupLabel(context, '媒体服务器'),
        if (servers.isEmpty && !tmdbSupported)
          const CoveCupertinoStatus(message: '没有可用的数据源'),
        for (final server in servers) ...[
          _serverCard(context, server),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _TmdbFilterPicker extends StatefulWidget {
  const _TmdbFilterPicker({
    required this.token,
    required this.preferences,
    required this.query,
    required this.mediaType,
    required this.language,
  });

  final String token;
  final AppPreferences preferences;
  final CupertinoHomeTmdbQuery query;
  final CupertinoHomeTmdbMediaType mediaType;
  final String language;

  @override
  State<_TmdbFilterPicker> createState() => _TmdbFilterPickerState();
}

class _TmdbFilterPickerState extends State<_TmdbFilterPicker> {
  late final _client = TmdbClient(
    token: widget.token,
    preferences: widget.preferences,
  );
  final _search = TextEditingController();
  Future<List<TmdbFilterOption>>? _options;

  String get _kind => switch (widget.query) {
    CupertinoHomeTmdbQuery.genre => 'genre',
    CupertinoHomeTmdbQuery.watchProvider => 'watchProvider',
    CupertinoHomeTmdbQuery.company => 'company',
    _ => throw StateError('当前数据源不支持筛选'),
  };

  @override
  void initState() {
    super.initState();
    if (widget.query != CupertinoHomeTmdbQuery.company) _load();
  }

  void _load() => setState(() {
    _options = _client.filterOptions(
      kind: _kind,
      isMovie: widget.mediaType == CupertinoHomeTmdbMediaType.movie,
      language: widget.language,
      query: _search.text,
    );
  });

  @override
  void dispose() {
    _client.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    backgroundColor: CoveCupertinoColors.background(context),
    navigationBar: CupertinoNavigationBar(
      middle: Text(switch (widget.query) {
        CupertinoHomeTmdbQuery.genre => '选择分类',
        CupertinoHomeTmdbQuery.watchProvider => '选择平台',
        _ => '选择出品公司',
      }),
      leading: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
    ),
    child: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: CupertinoSearchTextField(
              controller: _search,
              placeholder: widget.query == CupertinoHomeTmdbQuery.company
                  ? '输入公司名称后搜索'
                  : '搜索名称',
              onSubmitted: (_) {
                if (widget.query == CupertinoHomeTmdbQuery.company) _load();
              },
              onChanged: (_) {
                if (widget.query != CupertinoHomeTmdbQuery.company) {
                  setState(() {});
                }
              },
            ),
          ),
          if (widget.query == CupertinoHomeTmdbQuery.company)
            CupertinoButton(onPressed: _load, child: const Text('搜索')),
          Expanded(
            child: _options == null
                ? Center(
                    child: Text(
                      widget.query == CupertinoHomeTmdbQuery.company
                          ? '输入公司名称并搜索'
                          : '正在加载筛选项',
                      style: CoveCupertinoTypography.metadata(context),
                    ),
                  )
                : FutureBuilder<List<TmdbFilterOption>>(
                    future: _options,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        final error = snapshot.error;
                        return Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                error is TmdbApiException &&
                                        error.message == 'TMDB 未配置'
                                    ? '请先配置 TMDB 访问令牌'
                                    : error is TimeoutException
                                    ? 'TMDB 请求超时，请检查网络后重试'
                                    : '筛选项加载失败',
                              ),
                              CupertinoButton(
                                onPressed: _load,
                                child: const Text('重试'),
                              ),
                            ],
                          ),
                        );
                      }
                      if (!snapshot.hasData) {
                        return const Center(
                          child: CupertinoActivityIndicator(),
                        );
                      }
                      final search = _search.text.trim().toLowerCase();
                      final options = snapshot.data!
                          .where(
                            (option) =>
                                widget.query ==
                                    CupertinoHomeTmdbQuery.company ||
                                option.name.toLowerCase().contains(search),
                          )
                          .toList(growable: false);
                      if (options.isEmpty) {
                        return const Center(child: Text('没有找到筛选项'));
                      }
                      return ListView.builder(
                        itemCount: options.length,
                        itemBuilder: (context, index) => _row(
                          context,
                          title: options[index].name,
                          onTap: () => Navigator.pop(context, options[index]),
                          trailing: const Icon(CupertinoIcons.chevron_forward),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    ),
  );
}

enum _ComponentCardAction { edit, toggleHidden, delete }

enum _EditorExitAction { save, discard }

Widget _expansionIndicator(BuildContext context, bool expanded) => Container(
  width: 32,
  height: 32,
  decoration: BoxDecoration(
    color: CupertinoColors.systemGrey5.resolveFrom(context),
    shape: BoxShape.circle,
  ),
  child: Icon(
    expanded ? CupertinoIcons.chevron_down : CupertinoIcons.chevron_right,
    size: 16,
    color: CupertinoColors.secondaryLabel.resolveFrom(context),
  ),
);

Widget _groupLabel(BuildContext context, String value) => Padding(
  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
  child: Text(
    value,
    style: TextStyle(
      color: CupertinoColors.secondaryLabel.resolveFrom(context),
      fontSize: 15,
      fontWeight: FontWeight.w600,
    ),
  ),
);

Widget _row(
  BuildContext context, {
  required String title,
  required VoidCallback onTap,
  required Widget trailing,
}) => CupertinoButton(
  minimumSize: const Size(0, 54),
  padding: const EdgeInsets.symmetric(horizontal: 16),
  onPressed: onTap,
  child: Row(
    children: [
      Text(
        title,
        style: TextStyle(color: CupertinoColors.label.resolveFrom(context)),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Align(
          alignment: Alignment.centerRight,
          child: DefaultTextStyle.merge(
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            child: trailing,
          ),
        ),
      ),
      const SizedBox(width: 8),
      Icon(
        CupertinoIcons.chevron_forward,
        size: 16,
        color: CupertinoColors.tertiaryLabel.resolveFrom(context),
      ),
    ],
  ),
);

Widget _switchRow(
  BuildContext context, {
  required String title,
  required bool value,
  required ValueChanged<bool> onChanged,
}) {
  final useAndroidStyle = CoveCupertinoLayout.usesAndroidStyle(context);
  final row = Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
    child: Row(
      children: [
        Expanded(child: Text(title)),
        if (useAndroidStyle)
          CoveCupertinoSwitch(value: value, onChanged: onChanged)
        else
          CupertinoSwitch(
            value: value,
            activeTrackColor: CupertinoColors.systemGreen.resolveFrom(context),
            onChanged: onChanged,
          ),
      ],
    ),
  );
  if (!useAndroidStyle) return row;
  return Semantics(
    label: title,
    toggled: value,
    onTap: () => onChanged(!value),
    child: ExcludeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: row,
      ),
    ),
  );
}

Widget _divider(BuildContext context) => Container(
  height: .5,
  margin: const EdgeInsets.only(left: 16),
  color: CupertinoColors.separator.resolveFrom(context),
);
