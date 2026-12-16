import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_fluent.dart';
import '../../app/cove_interactive.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/platform_interactions.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import 'server.dart';
import 'server_icon_add_pack_sheet.dart';
import 'server_icon_catalog.dart';
import 'server_icon_cache.dart';

class ServerIconPage extends StatefulWidget {
  const ServerIconPage({
    super.key,
    required this.server,
    this.catalog,
    this.cupertinoSheet = false,
  });

  final Server server;
  final ServerIconCatalog? catalog;
  final bool cupertinoSheet;

  @override
  State<ServerIconPage> createState() => _ServerIconPageState();
}

class _ServerIconPageState extends State<ServerIconPage> {
  late final ServerIconCatalog _catalog;
  late final bool _ownsCatalog;
  final _searchController = TextEditingController();
  List<ServerIconPack> _packs = const [];
  var _loading = true;
  var _selectedTab = 0;
  var _didSelectInitialPack = false;
  String? _selectedIcon;

  static const _recommendedPacks = <({String name, String url})>[
    (
      name: '离歌 Emby 专用',
      url: 'https://raw.githubusercontent.com/lige47/QuanX-icon-rule/refs/heads/main/lige-emby-icon.json',
    ),
    (
      name: 'Emby 图标库 (圆)',
      url: 'https://raw.githubusercontent.com/baiitang/Sakura/main/Fileball/Yuan/tubiao.json',
    ),
    (
      name: 'Emby Icons',
      url: 'https://raw.githubusercontent.com/black2c7/Emby-icons/refs/heads/main/TheRaw.json',
    ),
    (
      name: 'HD-Icons',
      url: 'https://raw.githubusercontent.com/xushier/HD-Icons/refs/heads/main/icons.json',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _catalog = widget.catalog ?? ServerIconCatalog();
    _ownsCatalog = widget.catalog == null;
    _selectedIcon = widget.server.icon;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    if (_ownsCatalog) {
      _catalog.dispose();
    }
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool showLoading = true}) async {
    if (showLoading) setState(() => _loading = true);
    final packs = await _catalog.load(
      ensureBuiltIn:
          CoveDesignSystemScope.of(context) != CoveInterfaceStyle.cupertino,
    );
    if (!mounted) return;
    setState(() {
      _packs = packs;
      _loading = false;
      _selectedTab = _selectedTab.clamp(0, packs.length).toInt();
      if (!_didSelectInitialPack &&
          CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino &&
          packs.isNotEmpty) {
        _selectedTab = 1;
      }
      _didSelectInitialPack = true;
    });
  }

  Future<void> _addPack() async {
    final controller = TextEditingController();
    final source =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino
        ? await _showCupertinoAddPack(controller)
        : await showCoveDialog<String>(
            context,
            builder: (context) => CoveDialog(
              title: Text(context.l10n.text('添加图标包')),
              content: CoveTextField(
                controller: controller,
                keyboardType: TextInputType.url,
                autocorrect: false,
                label: context.l10n.text('图标包地址'),
                placeholder: 'https://example.com/icons.json',
              ),
              actions: [
                CoveDialogAction(
                  label: context.l10n.text('取消'),
                  onPressed: () => Navigator.pop(context),
                ),
                CoveDialogAction(
                  label: context.l10n.text('添加'),
                  tone: CoveButtonTone.filled,
                  onPressed: () => Navigator.pop(context, controller.text),
                ),
              ],
            ),
          );
    controller.dispose();
    if (source == null || source.trim().isEmpty) return;
    if (mounted) setState(() => _loading = true);
    try {
      final added = await _catalog.add(source);
      await _load(showLoading: false);
      if (!mounted) return;
      final index = _packs.indexWhere(
        (pack) => pack.sourceUrl == added.sourceUrl,
      );
      if (index >= 0) {
        setState(() {
          _selectedTab = index + 1;
          _searchController.clear();
        });
      }
      showCoveFeedback(
        context,
        context.l10n.format('已添加「{name}」（{count} 个图标）', {
          'name': added.name,
          'count': '${added.icons.length}',
        }),
        severity: CoveFeedbackSeverity.success,
        duration: const Duration(seconds: 3),
      );
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showCoveFeedback(
        context,
        error.message,
        severity: CoveFeedbackSeverity.error,
      );
    } on Object {
      if (!mounted) return;
      setState(() => _loading = false);
      showCoveFeedback(
        context,
        context.l10n.text('无法加载图标包'),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  Future<String?> _showCupertinoAddPack(TextEditingController controller) =>
      showCupertinoModalPopup<String>(
        context: context,
        builder: (sheetContext) => CupertinoServerIconAddPackSheet(
          controller: controller,
          recommendations: _recommendedPacks,
        ),
      );

  Future<void> _removePack(ServerIconPack pack) async {
    await _catalog.remove(pack.sourceUrl);
    await _load(showLoading: false);
  }

  Future<void> _refreshPack(ServerIconPack pack) async {
    try {
      await _catalog.refresh(pack.sourceUrl);
      await _load(showLoading: false);
      if (!mounted) return;
      showCoveFeedback(
        context,
        context.l10n.text('图标包已刷新'),
        severity: CoveFeedbackSeverity.success,
        duration: const Duration(seconds: 2),
      );
    } on FormatException catch (error) {
      if (!mounted) return;
      showCoveFeedback(
        context,
        context.l10n.text(error.message),
        severity: CoveFeedbackSeverity.error,
      );
    } on Object {
      if (!mounted) return;
      showCoveFeedback(
        context,
        context.l10n.text('无法加载图标包'),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  void _selectIcon(String icon) {
    if (isWindowsDesktop) {
      setState(() => _selectedIcon = icon);
    } else {
      Navigator.pop(context, icon);
    }
  }

  Future<void> _showCupertinoPackPicker() async {
    final selected = await showCupertinoModalPopup<int>(
      context: context,
      builder: (sheetContext) =>
          _CupertinoPackPicker(packs: _packs, selected: _selectedTab),
    );
    if (selected == null || !mounted) return;
    setState(() {
      _selectedTab = selected;
      _searchController.clear();
    });
  }

  Future<void> _showCupertinoPackActions(
    ServerIconPack pack,
    BuildContext anchorContext,
  ) async {
    final action = await showCoveCupertinoAnchoredMenu<_CupertinoPackAction>(
      context,
      anchorContext: anchorContext,
      barrierLabel: context.l10n.text('关闭图标包操作'),
      items: [
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoPackAction.refresh,
          icon: CupertinoIcons.refresh,
          label: context.l10n.text('刷新'),
        ),
        CoveCupertinoAnchoredMenuItem(
          value: _CupertinoPackAction.remove,
          icon: CupertinoIcons.trash,
          label: context.l10n.text('删除'),
          destructive: true,
        ),
      ],
    );
    if (!mounted) return;
    switch (action) {
      case _CupertinoPackAction.refresh:
        await _refreshPack(pack);
        return;
      case _CupertinoPackAction.remove:
        final confirmed = await showCoveConfirmationDialog(
          context,
          title: context.l10n.text('删除图标包'),
          message: context.l10n.text('确定要删除此图标包吗？'),
          confirmLabel: context.l10n.text('删除'),
          destructive: true,
        );
        if (confirmed && mounted) await _removePack(pack);
        return;
      case null:
        return;
    }
  }

  Widget _buildCupertinoPage(List<ServerIconEntry> localIcons) {
    final selectedPack = _selectedTab == 0 ? null : _packs[_selectedTab - 1];
    final background = CoveCupertinoColors.background(context);
    final titleStyle = CoveCupertinoTypography.navigationTitle(context);
    return CupertinoPageScaffold(
      backgroundColor: background,
      child: DefaultTextStyle(
        style: CupertinoTheme.of(context).textTheme.textStyle
            .copyWith(decoration: TextDecoration.none),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: SizedBox(
                  height: CoveCupertinoTokens.controlSize,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Text(context.l10n.text('更换图标'), style: titleStyle),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: _CupertinoCircleButton(
                          icon: CupertinoIcons.back,
                          label: context.l10n.text('返回'),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_packs.isNotEmpty) ...[
                              _CupertinoCircleButton(
                                icon: CupertinoIcons.arrow_2_squarepath,
                                label: context.l10n.text('切换图标包'),
                                onPressed: _showCupertinoPackPicker,
                              ),
                              const SizedBox(width: 8),
                            ],
                            _CupertinoCircleButton(
                              icon: CupertinoIcons.add,
                              label: context.l10n.text('添加图标包'),
                              onPressed: _addPack,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_loading)
                const Expanded(
                  child: Center(child: CupertinoActivityIndicator()),
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: CupertinoSearchTextField(
                    controller: _searchController,
                    placeholder: context.l10n.text('搜索图标'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                if (selectedPack == null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        context.l10n.text('默认图标'),
                        style: CoveCupertinoTypography.sectionTitle(context),
                      ),
                    ),
                  )
                else
                  _CupertinoPackHeader(
                    pack: selectedPack,
                    onMenuPressed: (anchor) =>
                        _showCupertinoPackActions(selectedPack, anchor),
                  ),
                Expanded(
                  child: _CupertinoIconGrid(
                    icons: selectedPack?.icons ?? localIcons,
                    selectedIcon: widget.server.icon,
                    query: _searchController.text,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCupertinoSheet(List<ServerIconEntry> localIcons) {
    final selectedPack = _selectedTab == 0 ? null : _packs[_selectedTab - 1];
    final height = (MediaQuery.sizeOf(context).height * .78)
        .clamp(500.0, 760.0)
        .toDouble();
    return DefaultTextStyle(
      style: CupertinoTheme.of(context).textTheme.textStyle
          .copyWith(decoration: TextDecoration.none),
      child: SizedBox(
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _CupertinoIconSheetHeader(
              server: widget.server,
              canSwitch: _packs.isNotEmpty,
              onSwitch: _showCupertinoPackPicker,
              onAdd: _addPack,
              onClose: () => Navigator.pop(context),
            ),
            if (_loading)
              const Expanded(child: Center(child: CupertinoActivityIndicator()))
            else ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: _CupertinoIconSearchField(
                  controller: _searchController,
                  placeholder: context.l10n.text('搜索图标'),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              if (selectedPack == null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                  child: Text(
                    context.l10n.text('默认图标'),
                    style: CoveCupertinoTypography.sectionTitle(context),
                  ),
                )
              else
                _CupertinoPackHeader(
                  pack: selectedPack,
                  onMenuPressed: (anchor) =>
                      _showCupertinoPackActions(selectedPack, anchor),
                ),
              Expanded(
                child: _CupertinoIconGrid(
                  icons: selectedPack?.icons ?? localIcons,
                  selectedIcon: widget.server.icon,
                  query: _searchController.text,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final localIcons = <ServerIconEntry>[
      const ServerIconEntry(
        name: 'Emby',
        url: 'asset:assets/images/servers/emby.png',
      ),
      const ServerIconEntry(
        name: 'Jellyfin',
        url: 'asset:assets/images/servers/jellyfin.png',
      ),
    ];
    final optionsButton = CoveMenuButton(
      actions: [
        if (!isWindowsDesktop)
          CoveMenuAction(
            onPressed: _addPack,
            icon: Icons.add_link_rounded,
            label: context.l10n.text('添加图标包'),
          ),
        CoveMenuAction(
          onPressed: () => _selectIcon(
            widget.server.kind == ServerKind.emby
                ? localIcons.first.url
                : localIcons.last.url,
          ),
          icon: Icons.restart_alt_rounded,
          label: context.l10n.text('恢复默认图标'),
        ),
      ],
      builder: (context, onPressed, isOpen) => CoveIconButton(
        onPressed: onPressed,
        icon: const Icon(Icons.more_vert),
        tooltip: context.l10n.text('更多选项'),
      ),
    );
    Widget content(Widget tabs) => Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: CoveTextField(
            controller: _searchController,
            placeholder: context.l10n.text('搜索图标'),
            prefix: const Icon(Icons.search_rounded),
            onChanged: (_) => setState(() {}),
          ),
        ),
        Expanded(child: tabs),
      ],
    );
    final selectedPack = _selectedTab == 0 ? null : _packs[_selectedTab - 1];
    if (isWindowsDesktop) {
      final height = (MediaQuery.sizeOf(context).height - 190)
          .clamp(340.0, 560.0)
          .toDouble();
      final selectedBody = _selectedTab == 0
          ? _IconGrid(
              icons: localIcons,
              selectedIcon: _selectedIcon,
              query: _searchController.text,
              onSelected: _selectIcon,
            )
          : _IconPackView(
              pack: selectedPack!,
              selectedIcon: _selectedIcon,
              query: _searchController.text,
              onSelected: _selectIcon,
            );
      return CoveDialog(
        constraints: const BoxConstraints(maxWidth: 780, maxHeight: 720),
        title: Text(context.l10n.text('选择服务器图标')),
        content: SizedBox(
          width: 720,
          height: height,
          child: CoveWindowsFluentTheme(
            child: _loading
                ? const Center(child: fluent.ProgressRing())
                : Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: fluent.ComboBox<int>(
                              value: _selectedTab,
                              isExpanded: true,
                              items: [
                                fluent.ComboBoxItem(
                                  value: 0,
                                  child: Text(context.l10n.text('默认图标')),
                                ),
                                for (
                                  var index = 0;
                                  index < _packs.length;
                                  index++
                                )
                                  fluent.ComboBoxItem(
                                    value: index + 1,
                                    child: Text(
                                      _packs[index].name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (index) {
                                if (index != null) {
                                  setState(() => _selectedTab = index);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          CoveButton(
                            tone: CoveButtonTone.outlined,
                            onPressed: _addPack,
                            icon: const Icon(Icons.add_link_rounded, size: 18),
                            child: Text(context.l10n.text('添加图标源')),
                          ),
                          if (selectedPack != null) ...[
                            const SizedBox(width: 4),
                            _IconPackMenu(
                              onRefresh: () => _refreshPack(selectedPack),
                              onRemove:
                                  ServerIconCatalog.isBuiltIn(selectedPack)
                                  ? null
                                  : () => _removePack(selectedPack),
                            ),
                          ],
                          const SizedBox(width: 4),
                          optionsButton,
                        ],
                      ),
                      const SizedBox(height: 10),
                      CoveTextField(
                        controller: _searchController,
                        placeholder: context.l10n.text('搜索图标'),
                        prefix: const Icon(Icons.search_rounded, size: 18),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 8),
                      Expanded(child: selectedBody),
                    ],
                  ),
          ),
        ),
        actions: [
          CoveDialogAction(
            label: context.l10n.text('取消'),
            onPressed: () => Navigator.pop(context),
          ),
          CoveDialogAction(
            label: context.l10n.text('确认'),
            tone: CoveButtonTone.filled,
            onPressed: _selectedIcon == null
                ? null
                : () => Navigator.pop(context, _selectedIcon),
          ),
        ],
      );
    }
    if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
      if (widget.cupertinoSheet) return _buildCupertinoSheet(localIcons);
      return _buildCupertinoPage(localIcons);
    }
    return DefaultTabController(
      length: 1 + _packs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.l10n.text('修改图标')),
          actions: [optionsButton],
          bottom: TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: context.l10n.text('默认图标')),
              for (final pack in _packs)
                Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(pack.name, overflow: TextOverflow.ellipsis),
                      ),
                      _IconPackMenu(
                        onRefresh: () => _refreshPack(pack),
                        onRemove: ServerIconCatalog.isBuiltIn(pack)
                            ? null
                            : () => _removePack(pack),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        body: content(
          _loading
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                  children: [
                    _IconGrid(
                      icons: localIcons,
                      selectedIcon: widget.server.icon,
                      query: _searchController.text,
                    ),
                    for (final pack in _packs)
                      _IconPackView(
                        pack: pack,
                        selectedIcon: widget.server.icon,
                        query: _searchController.text,
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

enum _CupertinoPackAction { refresh, remove }

class _CupertinoIconSheetHeader extends StatelessWidget {
  const _CupertinoIconSheetHeader({
    required this.server,
    required this.canSwitch,
    required this.onSwitch,
    required this.onAdd,
    required this.onClose,
  });

  final Server server;
  final bool canSwitch;
  final VoidCallback onSwitch;
  final VoidCallback onAdd;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final icon = server.icon?.trim();
    final fallback = server.kind == ServerKind.emby
        ? 'asset:assets/images/servers/emby.png'
        : 'asset:assets/images/servers/jellyfin.png';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 42,
            child: ClipOval(child: _IconImage(url: icon ?? fallback)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  server.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CoveCupertinoTypography.sectionTitle(context),
                ),
                const SizedBox(height: 2),
                Text(
                  server.routeName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CoveCupertinoTypography.status(context),
                ),
              ],
            ),
          ),
          if (canSwitch) ...[
            _CupertinoCircleButton(
              icon: CupertinoIcons.arrow_2_squarepath,
              label: context.l10n.text('切换图标包'),
              onPressed: onSwitch,
            ),
            const SizedBox(width: 8),
          ],
          _CupertinoCircleButton(
            icon: CupertinoIcons.add,
            label: context.l10n.text('添加图标包'),
            onPressed: onAdd,
          ),
          const SizedBox(width: 8),
          _CupertinoCircleButton(
            icon: CupertinoIcons.xmark,
            label: context.l10n.text('关闭'),
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

class _CupertinoIconSearchField extends StatelessWidget {
  const _CupertinoIconSearchField({
    required this.controller,
    required this.placeholder,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String placeholder;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => CupertinoSearchTextField(
    controller: controller,
    placeholder: placeholder,
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
    onChanged: onChanged,
    backgroundColor: CupertinoColors.tertiarySystemFill.resolveFrom(context),
  );
}

class _CupertinoCircleButton extends StatelessWidget {
  const _CupertinoCircleButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: CupertinoButton(
      minimumSize: const Size.square(CoveCupertinoTokens.controlSize),
      padding: EdgeInsets.zero,
      onPressed: onPressed,
      child: Icon(
        icon,
        size: CoveCupertinoTokens.controlIconSize,
        color: CoveCupertinoColors.controlAccent(context),
      ),
    ),
  );
}

class _CupertinoPackPicker extends StatelessWidget {
  const _CupertinoPackPicker({required this.packs, required this.selected});

  final List<ServerIconPack> packs;
  final int selected;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
    child: CoveCupertinoModalSurface(
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .55,
          ),
          child: ListView.builder(
            shrinkWrap: true,
            padding: const EdgeInsets.all(10),
            itemCount: packs.length + 1,
            itemBuilder: (context, index) => CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              onPressed: () => Navigator.pop(context, index),
              child: Container(
                height: 54,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: index == selected
                      ? CupertinoColors.tertiarySystemGroupedBackground
                            .resolveFrom(context)
                      : null,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        index == 0
                            ? context.l10n.text('默认图标')
                            : packs[index - 1].name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CoveCupertinoTypography.body(context),
                      ),
                    ),
                    if (index == selected)
                      const Icon(CupertinoIcons.check_mark, size: 21),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _CupertinoPackHeader extends StatelessWidget {
  const _CupertinoPackHeader({required this.pack, required this.onMenuPressed});

  final ServerIconPack pack;
  final ValueChanged<BuildContext> onMenuPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                pack.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveCupertinoTypography.sectionTitle(context),
              ),
              if (pack.description.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  pack.description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: CoveCupertinoTypography.status(context),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 10),
        CoveCupertinoMenuAnchor(
          enabled: CoveCupertinoLayout.usesAndroidStyle(context),
          onPointerOpen: onMenuPressed,
          builder: (anchorContext) => _CupertinoCircleButton(
            icon: CupertinoIcons.ellipsis,
            label: context.l10n.text('图标包操作'),
            onPressed: () => onMenuPressed(anchorContext),
          ),
        ),
      ],
    ),
  );
}

class _CupertinoIconGrid extends StatelessWidget {
  const _CupertinoIconGrid({
    required this.icons,
    required this.selectedIcon,
    required this.query,
  });

  final List<ServerIconEntry> icons;
  final String? selectedIcon;
  final String query;

  @override
  Widget build(BuildContext context) {
    final normalizedQuery = query.trim().toLowerCase();
    final visible = icons
        .where((icon) => icon.name.toLowerCase().contains(normalizedQuery))
        .toList(growable: false);
    if (visible.isEmpty) {
      return Center(
        child: Text(
          context.l10n.text('没有匹配的图标'),
          style: CoveCupertinoTypography.status(context),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = (constraints.maxWidth / 82).floor().clamp(3, 8);
        return GridView.builder(
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            14,
            6,
            14,
            20 + MediaQuery.paddingOf(context).bottom,
          ),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 8,
            mainAxisSpacing: 12,
            mainAxisExtent: 56 + MediaQuery.textScalerOf(context).scale(18),
          ),
          itemCount: visible.length,
          itemBuilder: (context, index) {
            final icon = visible[index];
            final selected = icon.url == selectedIcon;
            return CupertinoButton(
              minimumSize: Size.zero,
              padding: EdgeInsets.zero,
              onPressed: () => Navigator.pop(context, icon.url),
              child: Column(
                children: [
                  Expanded(
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: CupertinoColors.systemBackground
                                    .resolveFrom(context),
                                border: Border.all(
                                  color: selected
                                      ? CoveCupertinoColors.selectionAccent(context)
                                      : CupertinoColors.separator.resolveFrom(
                                          context,
                                        ),
                                  width: selected ? 2 : .5,
                                ),
                              ),
                              child: ClipOval(
                                child: Padding(
                                  padding: const EdgeInsets.all(2),
                                  child: _IconImage(url: icon.url),
                                ),
                              ),
                            ),
                          ),
                          if (selected)
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Icon(
                                CupertinoIcons.check_mark_circled_solid,
                                color: CoveCupertinoColors.selectionAccent(context),
                                size: 22,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    icon.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: CoveCupertinoTypography.metadata(context),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _IconPackView extends StatelessWidget {
  const _IconPackView({
    required this.pack,
    required this.selectedIcon,
    required this.query,
    this.onSelected,
  });

  final ServerIconPack pack;
  final String? selectedIcon;
  final String query;
  final ValueChanged<String>? onSelected;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (pack.description.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Text(pack.description),
        ),
      Expanded(
        child: _IconGrid(
          icons: pack.icons,
          selectedIcon: selectedIcon,
          query: query,
          onSelected: onSelected,
        ),
      ),
    ],
  );
}

class _IconPackMenu extends StatelessWidget {
  const _IconPackMenu({required this.onRefresh, this.onRemove});

  final VoidCallback onRefresh;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => CoveMenuButton(
    actions: [
      CoveMenuAction(
        onPressed: onRefresh,
        icon: Icons.refresh_rounded,
        label: context.l10n.text('刷新图标包'),
      ),
      if (onRemove != null)
        CoveMenuAction(
          onPressed: onRemove,
          icon: Icons.delete_outline_rounded,
          label: context.l10n.text('删除'),
          destructive: true,
        ),
    ],
    builder: (context, onPressed, isOpen) => CoveIconButton(
      onPressed: onPressed,
      icon: const Icon(Icons.more_vert_rounded),
      tooltip: context.l10n.text('更多选项'),
    ),
  );
}

class _IconGrid extends StatelessWidget {
  const _IconGrid({
    required this.icons,
    required this.selectedIcon,
    required this.query,
    this.onSelected,
  });

  final List<ServerIconEntry> icons;
  final String? selectedIcon;
  final String query;
  final ValueChanged<String>? onSelected;

  @override
  Widget build(BuildContext context) {
    final normalizedQuery = query.trim().toLowerCase();
    final visible = icons
        .where((icon) => icon.name.toLowerCase().contains(normalizedQuery))
        .toList(growable: false);
    if (visible.isEmpty) {
      return Center(child: Text(context.l10n.text('没有匹配的图标')));
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = isWindowsDesktop
            ? (constraints.maxWidth / 116).floor().clamp(4, 6)
            : 3;
        return GridView.builder(
          padding: EdgeInsets.fromLTRB(
            isWindowsDesktop ? 0 : 20,
            8,
            isWindowsDesktop ? 0 : 20,
            20,
          ),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: isWindowsDesktop ? .9 : .82,
          ),
          itemCount: visible.length,
          itemBuilder: (context, index) {
            final icon = visible[index];
            return _IconGridTile(
              icon: icon,
              selected: icon.url == selectedIcon,
              onPressed: () => onSelected == null
                  ? Navigator.pop(context, icon.url)
                  : onSelected!(icon.url),
            );
          },
        );
      },
    );
  }
}

class _IconGridTile extends StatelessWidget {
  const _IconGridTile({
    required this.icon,
    required this.selected,
    required this.onPressed,
  });

  final ServerIconEntry icon;
  final bool selected;
  final VoidCallback onPressed;

  Widget _content() => Stack(
    children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Expanded(child: _IconImage(url: icon.url)),
            const SizedBox(height: 8),
            Text(icon.name, maxLines: 2, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
      if (selected)
        const Positioned(
          top: 6,
          right: 6,
          child: Icon(Icons.check_circle_rounded),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final style = CoveDesignSystemScope.of(context);
    if (style == CoveInterfaceStyle.fluent) {
      return CoveWindowsFluentTheme(
        child: selected
            ? fluent.FilledButton(onPressed: onPressed, child: _content())
            : fluent.Button(onPressed: onPressed, child: _content()),
      );
    }
    if (style == CoveInterfaceStyle.cupertino) {
      return CupertinoButton(
        padding: EdgeInsets.zero,
        color: selected
            ? CoveCupertinoColors.selectionAccent(context)
            : CupertinoColors.secondarySystemGroupedBackground.resolveFrom(
                context,
              ),
        onPressed: onPressed,
        child: _content(),
      );
    }
    return CoveInteractiveSurface(
      semanticLabel: icon.name,
      borderRadius: BorderRadius.circular(8),
      onTap: onPressed,
      child: Material(
        color: selected
            ? Theme.of(context).colorScheme.secondaryContainer
            : Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        child: _content(),
      ),
    );
  }
}

class _IconImage extends StatelessWidget {
  const _IconImage({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    if (url.startsWith('asset:')) {
      return Image.asset(url.substring('asset:'.length), fit: BoxFit.contain);
    }
    return CachedNetworkImage(
      imageUrl: url,
      cacheKey: ServerIconCache.keyFor(url),
      cacheManager: CoveImageCacheManager.instance,
      fit: BoxFit.contain,
      errorWidget: (_, _, _) => const Icon(Icons.broken_image_outlined),
    );
  }
}
