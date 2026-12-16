import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_interactive.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_motion.dart';
import '../../app/platform_interactions.dart';
import '../../app/router.dart';
import '../../core/storage/app_preferences.dart';
import 'local_media_player_page.dart';
import 'media_source.dart';
import 'remote_media_connection.dart';
import 'smb_media_source.dart';
import 'webdav_media_source.dart';
import '../home/media_rail.dart';

typedef RemoteMediaSourceBuilder = MediaSource Function(
  RemoteMediaConnection connection,
);

class RemoteMediaPage extends StatefulWidget {
  const RemoteMediaPage({
    super.key,
    required this.preferences,
    this.connectionStore,
    this.sourceBuilder,
    this.initialAddProtocol,
    this.onInitialAddHandled,
  });

  final AppPreferences preferences;
  final RemoteMediaConnectionStore? connectionStore;
  final RemoteMediaSourceBuilder? sourceBuilder;
  final RemoteMediaProtocol? initialAddProtocol;
  final ValueChanged<RemoteMediaProtocol>? onInitialAddHandled;

  @override
  State<RemoteMediaPage> createState() => _RemoteMediaPageState();
}

class _RemoteMediaPageState extends State<RemoteMediaPage> {
  late final RemoteMediaConnectionStore _store;
  var _connections = const <RemoteMediaConnection>[];
  var _loading = true;

  @override
  void initState() {
    super.initState();
    _store = widget.connectionStore ?? RemoteMediaConnectionStore();
    unawaited(_load());
    _scheduleInitialAdd(widget.initialAddProtocol);
  }

  @override
  void didUpdateWidget(covariant RemoteMediaPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialAddProtocol != widget.initialAddProtocol) {
      _scheduleInitialAdd(widget.initialAddProtocol);
    }
  }

  void _scheduleInitialAdd(RemoteMediaProtocol? protocol) {
    if (protocol == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.initialAddProtocol != protocol) return;
      widget.onInitialAddHandled?.call(protocol);
      unawaited(_edit(protocol: protocol));
    });
  }

  Future<void> _load() async {
    final connections = await _store.read();
    if (!mounted) return;
    setState(() {
      _connections = connections;
      _loading = false;
    });
  }

  Future<void> _chooseProtocol() async {
    final protocol = await showCoveAdaptiveSheet<RemoteMediaProtocol>(
      context,
      barrierLabel: context.l10n.text('关闭远程媒体类型选择'),
      builder: (context) => CoveModalSheetContent(
        title: context.l10n.text('添加远程媒体'),
        subtitle: context.l10n.text('凭据仅保存在此设备的应用私有存储中'),
        showDragHandle: MediaQuery.sizeOf(context).width < 720,
        content: Column(
          children: [
            CoveInteractiveSurface(
              autofocus: true,
              onTap: () =>
                  Navigator.of(context).pop(RemoteMediaProtocol.webDav),
              semanticLabel: 'WebDAV',
              child: ListTile(
                leading: const Icon(Icons.cloud_outlined),
                title: const Text('WebDAV'),
                subtitle: Text(context.l10n.text('连接 HTTP 或 HTTPS WebDAV 目录')),
              ),
            ),
            if (!kIsWeb)
              CoveInteractiveSurface(
                onTap: () => Navigator.of(context).pop(RemoteMediaProtocol.smb),
                semanticLabel: 'SMB',
                child: ListTile(
                  leading: const Icon(Icons.storage_outlined),
                  title: const Text('SMB'),
                  subtitle: Text(context.l10n.text('连接标准 445 端口的 SMB 共享')),
                ),
              ),
          ],
        ),
      ),
    );
    if (protocol != null && mounted) await _edit(protocol: protocol);
  }

  Future<void> _edit({
    RemoteMediaProtocol? protocol,
    RemoteMediaConnection? connection,
  }) async {
    final selectedProtocol = connection?.protocol ?? protocol!;
    final value = await showRemoteConnectionEditor(
      context,
      protocol: selectedProtocol,
      preferences: widget.preferences,
      initialValue: connection,
    );
    if (value == null || !mounted) return;
    try {
      await _store.upsert(value);
      await _load();
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text(connection == null ? '远程媒体已添加' : '远程媒体已更新'),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('无法保存远程媒体连接'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _remove(RemoteMediaConnection connection) async {
    final confirmed = await showCoveConfirmationDialog(
      context,
      title: context.l10n.text('删除远程媒体'),
      message: context.l10n.format('确定删除 {name}？本地收藏和观看记录不会自动合并到其他连接。', {
        'name': connection.name,
      }),
      confirmLabel: context.l10n.text('删除'),
      icon: Icons.delete_outline_rounded,
    );
    if (!confirmed || !mounted) return;
    await _store.remove(connection.id);
    await _load();
  }

  Future<void> _showConnectionActions(RemoteMediaConnection connection) async {
    final action = await showCoveAdaptiveSheet<_RemoteConnectionAction>(
      context,
      barrierLabel: context.l10n.text('关闭远程媒体操作'),
      builder: (context) => CoveModalSheetContent(
        title: connection.name,
        subtitle: _connectionLabel(connection),
        showDragHandle: MediaQuery.sizeOf(context).width < 720,
        content: Column(
          children: [
            CoveInteractiveSurface(
              autofocus: true,
              onTap: () =>
                  Navigator.of(context).pop(_RemoteConnectionAction.edit),
              semanticLabel: context.l10n.text('编辑'),
              child: ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: Text(context.l10n.text('编辑')),
              ),
            ),
            CoveInteractiveSurface(
              onTap: () =>
                  Navigator.of(context).pop(_RemoteConnectionAction.delete),
              semanticLabel: context.l10n.text('删除'),
              child: ListTile(
                leading: const Icon(Icons.delete_outline_rounded),
                title: Text(context.l10n.text('删除')),
              ),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case _RemoteConnectionAction.edit:
        await _edit(connection: connection);
      case _RemoteConnectionAction.delete:
        await _remove(connection);
    }
  }

  Future<void> _open(RemoteMediaConnection connection) async {
    MediaSource? source;
    try {
      source = widget.sourceBuilder?.call(connection) ?? _sourceFor(connection);
      await Navigator.of(context).push(
        CoveRoute<void>(
          preference: widget.preferences.motionPreference,
          pageTransition: widget.preferences.pageTransition,
          builder: (_) => _RemoteMediaBrowserPage(
            source: source!,
            preferences: widget.preferences,
          ),
        ),
      );
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('无法打开远程媒体连接'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (source case final DisposableMediaSource disposable) {
        disposable.dispose();
      }
      if (mounted) await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = _loading
        ? MediaContentState(
            icon: Icons.cloud_outlined,
            message: context.l10n.text('正在读取远程媒体连接'),
            loading: true,
          )
        : _connections.isEmpty
        ? _RemoteMediaEmpty(onAdd: _chooseProtocol)
        : ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            itemCount: _connections.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final connection = _connections[index];
              return CoveInteractiveSurface(
                onTap: () => _open(connection),
                onLongPress: () =>
                    unawaited(_showConnectionActions(connection)),
                onSecondaryTap: supportsDesktopPointerInteractions
                    ? () => unawaited(_showConnectionActions(connection))
                    : null,
                semanticLabel:
                    '${connection.name}, ${_connectionLabel(connection)}',
                child: CoveCard(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    leading: Icon(
                      connection.protocol != RemoteMediaProtocol.smb
                          ? Icons.cloud_outlined
                          : Icons.storage_outlined,
                    ),
                    title: Text(
                      connection.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      _connectionLabel(connection),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: CoveMenuButton(
                      cupertinoPressToOpen: true,
                      minimumWidth: 176,
                      actions: [
                        CoveMenuAction(
                          icon: Icons.edit_outlined,
                          label: context.l10n.text('编辑'),
                          onPressed: () =>
                              unawaited(_edit(connection: connection)),
                        ),
                        CoveMenuAction(
                          icon: Icons.delete_outline_rounded,
                          label: context.l10n.text('删除'),
                          destructive: true,
                          onPressed: () => unawaited(_remove(connection)),
                        ),
                      ],
                      builder: (context, onPressed, isOpen) => CoveIconButton(
                        onPressed: () => onPressed(),
                        icon: const Icon(Icons.more_vert_rounded),
                        tooltip: context.l10n.text('更多操作'),
                      ),
                    ),
                  ),
                ),
              );
            },
          );
    return CovePageScaffold(
      title: context.l10n.text('远程媒体'),
      body: body,
      onPrimaryAction: isWindowsDesktop ? null : _chooseProtocol,
      primaryActionIcon: Icons.add_rounded,
      primaryActionTooltip: context.l10n.text('添加远程媒体'),
    );
  }
}

enum _RemoteConnectionAction { edit, delete }

String _connectionLabel(RemoteMediaConnection connection) =>
    switch (connection.protocol) {
      RemoteMediaProtocol.webDav => connection.webDavRoot.toString(),
      RemoteMediaProtocol.smb =>
        '//${connection.endpoint}${connection.normalizedSmbRoot}',
      _ => throw UnsupportedError(connection.protocol.name),
    };

class _RemoteMediaEmpty extends StatelessWidget {
  const _RemoteMediaEmpty({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.cloud_outlined,
            size: 56,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 16),
          Text(
            context.l10n.text('还没有远程媒体连接'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            context.l10n.text('远程连接凭据保存在此设备'),
            textAlign: TextAlign.center,
          ),
          if (!isWindowsDesktop) ...[
            const SizedBox(height: 20),
            CoveButton(
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded),
              child: Text(context.l10n.text('添加远程媒体')),
            ),
          ],
        ],
      ),
    ),
  );
}

class _RemoteConnectionDialog extends StatefulWidget {
  const _RemoteConnectionDialog({required this.protocol, this.initialValue});

  final RemoteMediaProtocol protocol;
  final RemoteMediaConnection? initialValue;

  @override
  State<_RemoteConnectionDialog> createState() =>
      _RemoteConnectionDialogState();
}

class _RemoteConnectionDialogState extends State<_RemoteConnectionDialog> {
  late final TextEditingController _name;
  late final TextEditingController _endpoint;
  late final TextEditingController _username;
  late final TextEditingController _password;
  late final TextEditingController _domain;
  late final TextEditingController _root;
  var _showPassword = false;
  String? _error;

  bool get _isWebDav => widget.protocol == RemoteMediaProtocol.webDav;
  bool get _isSmb => widget.protocol == RemoteMediaProtocol.smb;

  @override
  void initState() {
    super.initState();
    final value = widget.initialValue;
    _name = TextEditingController(text: value?.name ?? '');
    _endpoint = TextEditingController(text: value?.endpoint ?? '');
    _username = TextEditingController(text: value?.username ?? '');
    _password = TextEditingController(text: value?.password ?? '');
    _domain = TextEditingController(text: value?.domain ?? '');
    _root = TextEditingController(text: value?.rootPath ?? '/');
  }

  @override
  void dispose() {
    _name.dispose();
    _endpoint.dispose();
    _username.dispose();
    _password.dispose();
    _domain.dispose();
    _root.dispose();
    super.dispose();
  }

  void _save() {
    late RemoteMediaConnection connection;
    try {
      connection = RemoteMediaConnection(
        id: widget.initialValue?.id,
        protocol: widget.protocol,
        name: _name.text,
        endpoint: _endpoint.text,
        username: _username.text.trim(),
        password: _password.text,
        domain: _isSmb ? _domain.text.trim() : '',
        port: 445,
        rootPath: _isWebDav ? '/' : _root.text,
      );
      if (_isSmb) connection.normalizedSmbRoot;
    } on Object {
      setState(
        () => _error = context.l10n.text(
          _isWebDav
              ? '请输入有效的 HTTP(S) WebDAV 根地址和名称'
              : '请输入有效的 SMB 主机、共享根目录和名称',
        ),
      );
      return;
    }
    if (mounted) Navigator.of(context).pop(connection);
  }

  @override
  Widget build(BuildContext context) => CoveDialog(
    title: Text(
      context.l10n.text(
        '${widget.initialValue == null ? '添加' : '编辑'} '
        '${_isWebDav ? 'WebDAV' : 'SMB'}',
      ),
    ),
    constraints: const BoxConstraints(maxWidth: 520),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 520),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CoveTextField(
              controller: _name,
              label: context.l10n.text('名称'),
              placeholder: context.l10n.text('家庭媒体库'),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            CoveTextField(
              controller: _endpoint,
              label: context.l10n.text(_isWebDav ? 'WebDAV 根地址' : 'SMB 主机'),
              placeholder: _isWebDav ? 'https://dav.example.com/media/' : 'nas.local',
              keyboardType: _isSmb ? TextInputType.text : TextInputType.url,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.next,
            ),
            if (!_isWebDav) ...[
              const SizedBox(height: 12),
              CoveTextField(
                controller: _root,
                label: context.l10n.text('共享根目录'),
                placeholder: '/media',
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.next,
              ),
            ],
            if (_isSmb) ...[
              const SizedBox(height: 12),
              CoveTextField(
                controller: _domain,
                label: context.l10n.text('域（可选）'),
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.next,
              ),
            ],
            const SizedBox(height: 12),
            CoveTextField(
              controller: _username,
              label: context.l10n.text('用户名（可选）'),
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            CoveTextField(
              controller: _password,
              label: context.l10n.text('密码（可选）'),
              obscureText: !_showPassword,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              suffix: IconButton(
                tooltip: context.l10n.text(_showPassword ? '隐藏密码' : '显示密码'),
                onPressed: () => setState(() => _showPassword = !_showPassword),
                icon: Icon(
                  _showPassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
            ),
            if (_isSmb) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  context.l10n.text('SMB 当前固定使用标准端口 445'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      CoveDialogAction(
        label: context.l10n.text('取消'),
        onPressed: () => Navigator.of(context).pop(),
      ),
      CoveDialogAction(
        label: context.l10n.text('保存'),
        onPressed: _save,
        tone: CoveButtonTone.filled,
      ),
    ],
  );
}

class _RemoteMediaBrowserPage extends StatefulWidget {
  const _RemoteMediaBrowserPage({
    required this.source,
    required this.preferences,
  });

  final MediaSource source;
  final AppPreferences preferences;

  @override
  State<_RemoteMediaBrowserPage> createState() =>
      _RemoteMediaBrowserPageState();
}

class _RemoteMediaBrowserPageState extends State<_RemoteMediaBrowserPage> {
  static const _pageSize = 60;

  final _searchController = TextEditingController();
  final List<MediaResource> _directoryPath = [];
  final List<MediaResource> _items = [];
  MediaBrowseScope _scope = MediaBrowseScope.children;
  String _query = '';
  late Future<MediaBrowsePage> _page;
  var _total = 0;
  var _loadingMore = false;
  var _generation = 0;

  @override
  void initState() {
    super.initState();
    _page = _request(++_generation);
  }

  @override
  void dispose() {
    _generation++;
    _loadingMore = false;
    _cancelPendingSourceRequests();
    _searchController.dispose();
    super.dispose();
  }

  void _cancelPendingSourceRequests() {
    final source = widget.source;
    if (source case final CancellableMediaSource cancellable) {
      cancellable.cancelPendingRequests();
    }
  }

  Future<MediaBrowsePage> _request(
    int generation, {
    int offset = 0,
    bool refresh = false,
  }) {
    final request = widget.source
        .browse(
          MediaBrowseRequest(
            parent: _scope == MediaBrowseScope.children
                ? _directoryPath.lastOrNull?.ref
                : null,
            scope: _scope,
            query: _query,
            offset: offset,
            limit: _pageSize,
            refresh: refresh,
          ),
        )
        .then((page) {
          if (generation != _generation) return page;
          if (offset == 0) {
            _items
              ..clear()
              ..addAll(page.items);
          } else {
            _items.addAll(page.items);
          }
          _total = page.total;
          return page;
        });
    request.ignore();
    return request;
  }

  void _reload({bool refresh = false}) {
    if (!mounted) return;
    final generation = ++_generation;
    _cancelPendingSourceRequests();
    setState(() {
      _loadingMore = false;
      _page = _request(generation, refresh: refresh);
    });
  }

  Future<void> _refresh() async {
    _reload(refresh: true);
    // FutureBuilder 负责显示本次请求的错误，下拉指示器等待同一个请求结束。
    await _page.then<void>((_) {}, onError: (Object _, StackTrace _) {});
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _items.length >= _total) return;
    final generation = _generation;
    setState(() => _loadingMore = true);
    try {
      await _request(generation, offset: _items.length);
      if (mounted && generation == _generation) setState(() {});
    } on Object catch (error) {
      if (mounted && generation == _generation) {
        showCoveFeedback(
          context,
          error is MediaSourceException
              ? error.message
              : context.l10n.text('无法加载更多远程媒体'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loadingMore = false);
      }
    }
  }

  void _setQuery(String value) {
    final query = value.trim();
    if (query == _query) return;
    _query = query;
    _reload();
  }

  void _setScope(MediaBrowseScope scope) {
    if (scope == _scope) return;
    setState(() {
      _scope = scope;
      _directoryPath.clear();
    });
    _reload();
  }

  void _open(MediaResource resource) {
    if (resource.isContainer) {
      setState(() {
        _scope = MediaBrowseScope.children;
        _directoryPath.add(resource);
        _query = '';
        _searchController.clear();
      });
      _reload();
      return;
    }
    Navigator.of(context, rootNavigator: true).push(
      CovePlayerRoute<void>(
        settings: const RouteSettings(name: AppRoutes.player),
        preference: CoveMotionScope.preferenceOf(context),
        builder: (_) => LocalMediaPlayerPage(
          source: widget.source,
          resource: resource,
          preferences: widget.preferences,
          failureMessage: '无法播放远程媒体',
        ),
      ),
    );
  }

  void _goToDirectory(int depth) {
    if (depth >= _directoryPath.length) return;
    setState(() {
      _directoryPath.removeRange(depth, _directoryPath.length);
      _query = '';
      _searchController.clear();
    });
    _reload();
  }

  Future<void> _toggleFavorite(MediaResource resource) async {
    await widget.source.setFavorite(
      resource.ref,
      isFavorite: !resource.userState.isFavorite,
    );
    if (mounted) _reload();
  }

  Future<void> _togglePlayed(MediaResource resource) async {
    if (widget.source is! MediaPlayedStateSource || resource.isContainer) {
      return;
    }
    final source = widget.source as MediaPlayedStateSource;
    final isPlayed = !resource.userState.isPlayed;
    try {
      await source.setPlayed(resource.ref, isPlayed: isPlayed);
      if (!mounted) return;
      showCoveFeedback(
        context,
        context.l10n.text(isPlayed ? '已标记为已看' : '已标记为未看'),
        severity: CoveFeedbackSeverity.success,
      );
      _reload();
    } on MediaSourceException catch (error) {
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
        context.l10n.text('无法更新观看状态'),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) => CovePageScaffold(
    title: widget.source.descriptor.name,
    actions: [
      CoveIconButton(
        tooltip: context.l10n.text('刷新'),
        onPressed: _refresh,
        icon: const Icon(Icons.refresh_rounded),
      ),
    ],
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: CoveTextField(
            controller: _searchController,
            onChanged: _setQuery,
            textInputAction: TextInputAction.search,
            placeholder: context.l10n.text('搜索远程媒体'),
            prefix: const Icon(Icons.search_rounded),
            suffix: _query.isEmpty
                ? null
                : CoveIconButton(
                    tooltip: context.l10n.text('清除'),
                    onPressed: () {
                      _searchController.clear();
                      _setQuery('');
                    },
                    icon: const Icon(Icons.clear_rounded),
                  ),
          ),
        ),
        _RemoteScopePicker(value: _scope, onChanged: _setScope),
        if (_scope == MediaBrowseScope.children && _directoryPath.isNotEmpty)
          _directoryBreadcrumbs(context),
        Expanded(child: _results()),
      ],
    ),
  );

  Widget _directoryBreadcrumbs(BuildContext context) {
    final labels = [
      context.l10n.text('根目录'),
      for (final folder in _directoryPath) folder.title,
    ];
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: SingleChildScrollView(
          key: ValueKey(_directoryPath.last.ref),
          scrollDirection: Axis.horizontal,
          reverse: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var depth = 0; depth < labels.length; depth++) ...[
                if (depth > 0)
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: theme.colorScheme.outline,
                  ),
                Tooltip(
                  message: labels[depth],
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 200),
                    child: depth < _directoryPath.length
                        ? CoveButton(
                            tone: CoveButtonTone.text,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            onPressed: () => _goToDirectory(depth),
                            child: Text(
                              labels[depth],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          )
                        : Text(
                            labels[depth],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge,
                          ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _results() {
    final content = FutureBuilder<MediaBrowsePage>(
      future: _page,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return MediaContentState(
            icon: Icons.cloud_outlined,
            message: context.l10n.text('正在读取远程媒体'),
            loading: true,
          );
        }
        if (snapshot.hasError) {
          return MediaContentState(
            icon: Icons.cloud_off_outlined,
            message: snapshot.error is MediaSourceException
                ? (snapshot.error as MediaSourceException).message
                : context.l10n.text('无法读取远程媒体，请检查地址、凭据和网络'),
            onRetry: _refresh,
          );
        }
        if (_items.isEmpty) {
          return MediaContentState(
            icon: Icons.folder_open_outlined,
            message: context.l10n.text('没有找到媒体文件'),
            onRetry: _refresh,
          );
        }
        return ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          itemCount: _items.length + (_items.length < _total ? 1 : 0),
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            if (index == _items.length) {
              return Center(
                child: CoveButton(
                  onPressed: _loadingMore ? null : _loadMore,
                  child: _loadingMore
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(context.l10n.text('加载更多')),
                ),
              );
            }
            final resource = _items[index];
            return _RemoteMediaTile(
              source: widget.source,
              resource: resource,
              onTap: () => _open(resource),
              onToggleFavorite: () => _toggleFavorite(resource),
              onTogglePlayed: widget.source is MediaPlayedStateSource
                  ? () => _togglePlayed(resource)
                  : null,
            );
          },
        );
      },
    );
    return isWindowsDesktop
        ? content
        : RefreshIndicator(onRefresh: _refresh, child: content);
  }
}

class _RemoteScopePicker extends StatelessWidget {
  const _RemoteScopePicker({required this.value, required this.onChanged});

  final MediaBrowseScope value;
  final ValueChanged<MediaBrowseScope> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: CoveSegmentedControl<MediaBrowseScope>(
        value: value,
        items: [
          for (final scope in MediaBrowseScope.values)
            CoveSegmentedItem(
              value: scope,
              icon: Icon(_remoteScopeIcon(scope)),
              label: context.l10n.text(_remoteScopeLabel(scope)),
            ),
        ],
        onChanged: onChanged,
      ),
    ),
  );
}

class _RemoteMediaTile extends StatelessWidget {
  const _RemoteMediaTile({
    required this.source,
    required this.resource,
    required this.onTap,
    required this.onToggleFavorite,
    required this.onTogglePlayed,
  });

  final MediaSource source;
  final MediaResource resource;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;
  final VoidCallback? onTogglePlayed;

  @override
  Widget build(BuildContext context) {
    final type = context.l10n.text(
      resource.isContainer
          ? '文件夹'
          : resource.kind == MediaResourceKind.audio
          ? '音频'
          : '视频',
    );
    return CoveInteractiveSurface(
      onTap: onTap,
      semanticLabel: '${resource.title}, $type',
      child: CoveCard(
        padding: EdgeInsets.zero,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 4,
          ),
          leading: SizedBox.square(
            dimension: 56,
            child: resource.isContainer
                ? const Icon(Icons.folder_rounded, size: 36)
                : FutureBuilder<MediaImage?>(
                    future: source.imageFor(
                      resource.ref,
                      kind: MediaImageKind.primary,
                    ),
                    builder: (context, snapshot) {
                      final image = snapshot.data;
                      if (image == null) {
                        return const Icon(Icons.movie_outlined, size: 32);
                      }
                      return ClipRSuperellipse(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(
                          image.uri.toString(),
                          headers: image.headers.isEmpty ? null : image.headers,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              const Icon(Icons.movie_outlined, size: 32),
                        ),
                      );
                    },
                  ),
          ),
          title: Text(
            resource.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(type, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: resource.isContainer
              ? const Icon(Icons.chevron_right_rounded)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onTogglePlayed != null)
                      IconButton(
                        tooltip: context.l10n.text(
                          resource.userState.isPlayed ? '标记为未看' : '标记为已看',
                        ),
                        onPressed: onTogglePlayed,
                        icon: Icon(
                          resource.userState.isPlayed
                              ? Icons.visibility_off_outlined
                              : Icons.check_circle_outline_rounded,
                        ),
                      ),
                    IconButton(
                      tooltip: context.l10n.text(
                        resource.userState.isFavorite ? '取消收藏' : '收藏',
                      ),
                      onPressed: onToggleFavorite,
                      icon: Icon(
                        resource.userState.isFavorite
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

IconData _remoteScopeIcon(MediaBrowseScope scope) => switch (scope) {
  MediaBrowseScope.children => Icons.folder_outlined,
  MediaBrowseScope.favorites => Icons.star_outline_rounded,
  MediaBrowseScope.history => Icons.history_rounded,
  MediaBrowseScope.continueWatching => Icons.play_circle_outline_rounded,
};

String _remoteScopeLabel(MediaBrowseScope scope) => switch (scope) {
  MediaBrowseScope.children => '目录',
  MediaBrowseScope.favorites => '收藏',
  MediaBrowseScope.history => '历史',
  MediaBrowseScope.continueWatching => '继续观看',
};

MediaSource _sourceFor(RemoteMediaConnection connection) =>
    switch (connection.protocol) {
      RemoteMediaProtocol.webDav => WebDavMediaSource(connection: connection),
      RemoteMediaProtocol.smb => SmbMediaSource(connection: connection),
      _ => throw UnsupportedError(connection.protocol.name),
    };

Future<void> openRemoteMediaConnection(
  BuildContext context, {
  required RemoteMediaConnection connection,
  required AppPreferences preferences,
}) async {
  MediaSource? source;
  try {
    source = _sourceFor(connection);
    await Navigator.of(context).push(
      CoveRoute<void>(
        preference: preferences.motionPreference,
        pageTransition: preferences.pageTransition,
        builder: (_) => _RemoteMediaBrowserPage(
          source: source!,
          preferences: preferences,
        ),
      ),
    );
  } on Object {
    if (context.mounted) {
      showCoveFeedback(
        context,
        context.l10n.text('无法打开远程媒体连接'),
        severity: CoveFeedbackSeverity.error,
      );
    }
  } finally {
    if (source case final DisposableMediaSource disposable) {
      disposable.dispose();
    }
  }
}

Future<RemoteMediaConnection?> showRemoteConnectionEditor(
  BuildContext context, {
  required RemoteMediaProtocol protocol,
  required AppPreferences preferences,
  RemoteMediaConnection? initialValue,
}) {
  if (!protocol.supported) throw UnsupportedError(protocol.name);
  if (!isWindowsDesktop &&
      CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
    return Navigator.of(context).push<RemoteMediaConnection>(
      CoveRoute<RemoteMediaConnection>(
        preference: preferences.motionPreference,
        pageTransition: preferences.pageTransition,
        builder: (_) => _CupertinoRemoteConnectionPage(
          protocol: protocol,
          initialValue: initialValue,
        ),
      ),
    );
  }
  return showCoveDialog<RemoteMediaConnection>(
    context,
    builder: (_) =>
        _RemoteConnectionDialog(protocol: protocol, initialValue: initialValue),
  );
}

class _CupertinoRemoteConnectionPage extends StatefulWidget {
  const _CupertinoRemoteConnectionPage({
    required this.protocol,
    this.initialValue,
  });

  final RemoteMediaProtocol protocol;
  final RemoteMediaConnection? initialValue;

  @override
  State<_CupertinoRemoteConnectionPage> createState() =>
      _CupertinoRemoteConnectionPageState();
}

class _CupertinoRemoteConnectionPageState
    extends State<_CupertinoRemoteConnectionPage> {
  late final TextEditingController _name;
  late final TextEditingController _endpoint;
  late final TextEditingController _username;
  late final TextEditingController _password;
  late final TextEditingController _domain;
  late final TextEditingController _root;
  var _showPassword = false;

  bool get _isWebDav => widget.protocol == RemoteMediaProtocol.webDav;
  bool get _isSmb => widget.protocol == RemoteMediaProtocol.smb;

  String get _protocolTitle => switch (widget.protocol) {
    RemoteMediaProtocol.webDav => 'WebDAV',
    RemoteMediaProtocol.smb => 'SMB',
    _ => throw UnsupportedError(widget.protocol.name),
  };

  Color get _protocolTint => switch (widget.protocol) {
    RemoteMediaProtocol.webDav => CupertinoColors.systemGreen,
    RemoteMediaProtocol.smb => CupertinoColors.systemPink,
    _ => throw UnsupportedError(widget.protocol.name),
  };

  IconData get _protocolIcon => switch (widget.protocol) {
    RemoteMediaProtocol.webDav => CupertinoIcons.globe,
    RemoteMediaProtocol.smb => CupertinoIcons.desktopcomputer,
    _ => throw UnsupportedError(widget.protocol.name),
  };

  @override
  void initState() {
    super.initState();
    final value = widget.initialValue;
    _name = TextEditingController(text: value?.name ?? '');
    _endpoint = TextEditingController(text: value?.endpoint ?? '');
    _username = TextEditingController(text: value?.username ?? '');
    _password = TextEditingController(text: value?.password ?? '');
    _domain = TextEditingController(text: value?.domain ?? '');
    _root = TextEditingController(text: value?.rootPath ?? '/');
  }

  @override
  void dispose() {
    _name.dispose();
    _endpoint.dispose();
    _username.dispose();
    _password.dispose();
    _domain.dispose();
    _root.dispose();
    super.dispose();
  }

  void _save() {
    late RemoteMediaConnection connection;
    try {
      connection = RemoteMediaConnection(
        id: widget.initialValue?.id,
        protocol: widget.protocol,
        name: _name.text,
        endpoint: _endpoint.text,
        username: _username.text.trim(),
        password: _password.text,
        domain: _isSmb ? _domain.text.trim() : '',
        port: 445,
        rootPath: _isWebDav ? '/' : _root.text,
      );
      if (_isSmb) connection.normalizedSmbRoot;
    } on Object {
      showCoveFeedback(
        context,
        context.l10n.text(
          _isWebDav
              ? '请输入有效的 HTTP(S) WebDAV 根地址和名称'
              : '请输入有效的 SMB 主机、共享根目录和名称',
        ),
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    if (mounted) Navigator.of(context).pop(connection);
  }

  Widget _textRow({
    required String label,
    required TextEditingController controller,
    String? placeholder,
    TextInputType? keyboardType,
    bool obscureText = false,
    TextInputAction textInputAction = TextInputAction.next,
    Widget? suffix,
    ValueChanged<String>? onSubmitted,
  }) => CoveCupertinoInsetFieldRow(
    label: label,
    child: CupertinoTextField(
      controller: controller,
      placeholder: placeholder,
      keyboardType: keyboardType,
      obscureText: obscureText,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: null,
      style: CoveCupertinoTypography.settingsTitle(context),
      placeholderStyle: CoveCupertinoTypography.settingsTitle(context).copyWith(
        color: CupertinoColors.placeholderText.resolveFrom(context),
      ),
      suffix: suffix,
    ),
  );

  Widget _divider(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 16),
    child: Container(
      height: .5,
      color: CupertinoColors.separator.resolveFrom(context),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final title = '${widget.initialValue == null ? '添加' : '编辑'} $_protocolTitle';
    final tint = CupertinoDynamicColor.resolve(_protocolTint, context);
    final accent = CupertinoColors.systemBlue.resolveFrom(context);
    return CupertinoPageScaffold(
      backgroundColor: CoveCupertinoColors.background(context),
      child: DefaultTextStyle(
        style: CupertinoTheme.of(context).textTheme.textStyle
            .copyWith(decoration: TextDecoration.none),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  CoveCupertinoTokens.pageHorizontalInset,
                  CoveCupertinoTokens.pageTopInset,
                  CoveCupertinoTokens.pageHorizontalInset,
                  8,
                ),
                child: SizedBox(
                  height: CoveCupertinoTokens.controlSize,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Text(
                        text.text(title),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CoveCupertinoTypography.navigationTitle(context),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: CupertinoButton(
                          minimumSize: const Size.square(
                            CoveCupertinoTokens.controlSize,
                          ),
                          padding: EdgeInsets.zero,
                          onPressed: () => Navigator.of(context).pop(),
                          child: const CoveCupertinoFloatingSurface(
                            shape: BoxShape.circle,
                            child: SizedBox.square(
                              dimension: CoveCupertinoTokens.controlSize,
                              child: Center(
                                child: Icon(
                                  CupertinoIcons.back,
                                  size: CoveCupertinoTokens.controlIconSize,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: CupertinoButton(
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          color: CupertinoColors.secondarySystemGroupedBackground
                              .resolveFrom(context),
                          borderRadius: BorderRadius.circular(999),
                          onPressed: _save,
                          child: Text(
                            text.text('保存'),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: accent,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    CoveCupertinoTokens.pageHorizontalInset,
                    10,
                    CoveCupertinoTokens.pageHorizontalInset,
                    MediaQuery.viewInsetsOf(context).bottom +
                        MediaQuery.paddingOf(context).bottom +
                        28,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Column(
                          children: [
                            Container(
                              width: 54,
                              height: 54,
                              decoration: BoxDecoration(
                                color: tint.withValues(alpha: .14),
                                borderRadius: BorderRadius.circular(15),
                              ),
                              child: Icon(_protocolIcon, color: tint, size: 28),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _protocolTitle,
                              style: CoveCupertinoTypography.sectionTitle(
                                context,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      CoveCupertinoGroupedSurface(
                        child: Column(
                          children: [
                            _textRow(
                              label: text.text('名称'),
                              controller: _name,
                              placeholder: text.text('家庭媒体库'),
                            ),
                            _divider(context),
                            _textRow(
                              label: text.text(_isWebDav ? '根地址' : '主机'),
                              controller: _endpoint,
                              placeholder: _isWebDav
                                  ? 'https://dav.example.com/media/'
                                  : 'nas.local',
                              keyboardType: _isSmb
                                  ? TextInputType.text
                                  : TextInputType.url,
                            ),
                            if (!_isWebDav) ...[
                              _divider(context),
                              _textRow(
                                label: text.text(
                                  '共享目录',
                                ),
                                controller: _root,
                                placeholder: '/media',
                              ),
                            ],
                            if (_isSmb) ...[
                              _divider(context),
                              _textRow(
                                label: text.text('域'),
                                controller: _domain,
                                placeholder: text.text('可选'),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      CoveCupertinoGroupedSurface(
                        child: Column(
                          children: [
                            _textRow(
                              label: text.text('用户名'),
                              controller: _username,
                              placeholder: text.text('可选'),
                            ),
                            _divider(context),
                            _textRow(
                              label: text.text('密码'),
                              controller: _password,
                              placeholder: text.text('可选'),
                              obscureText: !_showPassword,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _save(),
                              suffix: CupertinoButton(
                                minimumSize: const Size.square(32),
                                padding: EdgeInsets.zero,
                                onPressed: () => setState(
                                  () => _showPassword = !_showPassword,
                                ),
                                child: Icon(
                                  _showPassword
                                      ? CupertinoIcons.eye_slash
                                      : CupertinoIcons.eye,
                                  size: 19,
                                  color: CupertinoColors.secondaryLabel
                                      .resolveFrom(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_isSmb) ...[
                        const SizedBox(height: 10),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Text(
                            text.text('SMB 当前固定使用标准端口 445'),
                            style: CoveCupertinoTypography.metadata(context),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
