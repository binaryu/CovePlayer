import 'dart:io';
import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../app/cove_interactive.dart';
import '../../app/cove_navigation.dart';
import '../../app/cove_cupertino_design.dart';
import '../../ui/apple_navigation_dock.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../core/storage/app_preferences.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_motion.dart';
import '../../app/cove_modal.dart';
import '../../app/platform_interactions.dart';
import '../../app/router.dart';
import 'android_document_tree_source.dart';
import 'android_local_playback_source.dart';
import 'android_local_playlists_page.dart';
import 'local_media_player_page.dart';
import 'local_media_source.dart';
import 'local_media_state_store.dart';
import 'media_source.dart';
import '../home/media_rail.dart';

part 'local_media_android_view.dart';

/// Opens the platform folder picker and returns the opaque root identifier
/// used by the local media source.
///
/// Android returns a document-tree URI while desktop platforms return an
/// absolute filesystem path. The caller owns persistence and source creation.
Future<String?> pickLocalMediaRoot(BuildContext context) async {
  if (kIsWeb) return null;
  if (Platform.isAndroid) return AndroidDocumentTreeSource.pickTree();
  final path = await getDirectoryPath(
    confirmButtonText: context.l10n.text('选择文件夹'),
  );
  final normalized = path?.trim();
  return normalized == null || normalized.isEmpty ? null : normalized;
}

class LocalMediaPage extends StatefulWidget {
  const LocalMediaPage({
    super.key,
    required this.preferences,
    this.initialRoot,
    this.stateStore,
  });

  final AppPreferences preferences;
  final Directory? initialRoot;
  final LocalMediaStateStore? stateStore;

  @override
  State<LocalMediaPage> createState() => _LocalMediaPageState();
}

class _LocalMediaPageState extends State<LocalMediaPage> {
  static const _pageSize = 60;

  MediaSource? _source;
  MediaResourceRef? _parent;
  MediaBrowseScope _scope = MediaBrowseScope.children;
  String _query = '';
  late Future<MediaBrowsePage>? _page;
  final List<MediaResource> _items = [];
  var _total = 0;
  var _loadingMore = false;
  var _browseGeneration = 0;
  final _searchController = TextEditingController();
  StreamSubscription<FileSystemEvent>? _rootChanges;
  Timer? _refreshTimer;
  var _watchGeneration = 0;
  late final LocalMediaStateStore _stateStore;
  String? _restoreFailure;
  var _restoringRoot = true;
  var _searching = false;
  var _partialVideoAccess = false;
  final _folderTitles = <MediaResourceRef, String>{};
  final _selection = <MediaResourceRef>{};
  bool get _isAndroid => !kIsWeb && Platform.isAndroid;

  @override
  void initState() {
    super.initState();
    _stateStore = widget.stateStore ?? LocalMediaStateStore();
    _page = null;
    final root = widget.initialRoot;
    if (root != null) {
      _restoringRoot = false;
      _setRoot(root);
    } else {
      unawaited(
        _restoreLastRoot().whenComplete(() {
          if (mounted) setState(() => _restoringRoot = false);
        }),
      );
    }
  }

  @override
  void dispose() {
    _rootChanges?.cancel();
    _refreshTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _setRoot(Directory root) {
    _rootChanges?.cancel();
    _refreshTimer?.cancel();
    final generation = ++_watchGeneration;
    _restoreFailure = null;
    _source = LocalMediaSource(
      root: root,
      sourceId: 'local-session',
      name: _directoryName(root),
      stateStore: _stateStore,
    );
    _parent = null;
    _watchRoot(root, generation);
    _reload();
    unawaited(_stateStore.writeLastRoot(root.path));
  }

  void _setTree(String treeUri) {
    _rootChanges?.cancel();
    _refreshTimer?.cancel();
    ++_watchGeneration;
    _restoreFailure = null;
    _source = AndroidDocumentTreeSource(
      treeUri: treeUri,
      sourceId: 'local-session',
      name: 'Local media',
      stateStore: _stateStore,
    );
    _parent = null;
    _folderTitles.clear();
    _selection.clear();
    _reload();
    unawaited(_stateStore.writeLastRoot(treeUri));
  }

  Future<void> _restoreLastRoot() async {
    final generation = _watchGeneration;
    final path = await _stateStore.readLastRoot();
    if (!mounted || generation != _watchGeneration || path == null) return;
    if (kIsWeb) {
      setState(() => _restoreFailure = 'Web 端不支持恢复设备本地媒体文件夹');
      return;
    }
    if (_isAndroid && path == AndroidDocumentTreeSource.mediaStoreRoot) {
      await _setVideoIndex();
      return;
    }
    if (path.startsWith('content://')) {
      if (await AndroidDocumentTreeSource.canRead(path)) {
        _setTree(path);
      } else {
        setState(() => _restoreFailure = '本地媒体文件夹权限已失效，请重新选择');
      }
      return;
    }
    final root = Directory(path);
    if (await FileSystemEntity.type(path, followLinks: true) ==
        FileSystemEntityType.directory) {
      _setRoot(root);
    } else {
      setState(() => _restoreFailure = '上次使用的本地媒体文件夹已不可用，请重新选择');
    }
  }

  void _watchRoot(Directory root, int generation) {
    try {
      _rootChanges = root
          .watch(recursive: true)
          .listen(
            (_) {
              if (generation != _watchGeneration) return;
              _refreshAfterFilesystemChange(generation);
            },
            onError: (_, _) {
              // Some platforms expose the picker path but do not provide a
              // filesystem watch. Manual refresh remains available there.
            },
          );
    } on Object {
      // A failed watch must not make an already selected directory unusable.
    }
  }

  void _refreshAfterFilesystemChange(int generation) {
    _refreshTimer?.cancel();
    _refreshTimer = Timer(const Duration(milliseconds: 350), () {
      if (!mounted || generation != _watchGeneration) return;
      _reload();
    });
  }

  Future<void> _pickRoot() async {
    if (kIsWeb) {
      if (mounted) {
        setState(() => _restoreFailure = 'Web 端不支持选择设备本地媒体文件夹');
      }
      return;
    }
    final root = await pickLocalMediaRoot(context);
    if (root == null || !mounted) return;
    if (root.startsWith('content://')) {
      _setTree(root);
    } else {
      _setRoot(Directory(root));
    }
  }

  Future<void> _runAndroidAction(Future<void> Function() action) async {
    try {
      await action();
    } on Object {
      if (!mounted) return;
      showCoveFeedback(
        context,
        context.l10n.text('无法完成本地媒体操作'),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  Future<void> _setVideoIndex({
    AndroidVideoView? view,
    bool requestAccess = false,
  }) async {
    final generation = ++_watchGeneration;
    final access = await androidMediaChannel.invokeMethod<String>(
      requestAccess ? 'requestVideoAccess' : 'videoAccess',
    );
    if (!mounted || generation != _watchGeneration) return;
    if (access == 'denied') {
      if (_source == null) {
        setState(() => _restoreFailure = '未授权读取系统视频库');
      }
      if (requestAccess) {
        showCoveFeedback(
          context,
          context.l10n.text('未授权读取系统视频库'),
          severity: CoveFeedbackSeverity.error,
        );
      }
      return;
    }
    if (requestAccess && access == 'partial') {
      showCoveFeedback(context, context.l10n.text('仅显示已授权的视频'));
    }
    if (view != null) {
      await _stateStore.updateAndroidLibrary(
        (library) => library['view'] = view.name,
      );
    }
    final library = await _stateStore.readAndroidLibrary();
    if (!mounted || generation != _watchGeneration) return;
    _rootChanges?.cancel();
    _refreshTimer?.cancel();
    _source = AndroidDocumentTreeSource(
      treeUri: AndroidDocumentTreeSource.mediaStoreRoot,
      sourceId: 'android-videos',
      name: 'Local media',
      stateStore: _stateStore,
      mediaStoreView:
          AndroidVideoView.values
              .where((value) => value.name == library['view'])
              .firstOrNull ??
          AndroidVideoView.videos,
      excludedFolders: (library['excludedFolders'] as List? ?? [])
          .whereType<String>()
          .toSet(),
    );
    _parent = null;
    _folderTitles.clear();
    _selection.clear();
    _partialVideoAccess = access == 'partial';
    _restoreFailure = null;
    _reload();
    await _stateStore.writeLastRoot(AndroidDocumentTreeSource.mediaStoreRoot);
  }

  Future<void> _excludeFolder(String folder, String title) async {
    final confirmed = await showCoveConfirmationDialog(
      context,
      title: context.l10n.text('从系统视频库排除文件夹'),
      message: title,
      confirmLabel: context.l10n.text('排除文件夹'),
    );
    if (confirmed != true || !mounted) return;
    await _stateStore.updateAndroidLibrary((library) {
      final folders = (library['excludedFolders'] as List? ?? [])
          .whereType<String>()
          .toSet();
      library['excludedFolders'] = (folders..add(folder)).toList();
    });
    if (mounted) await _setVideoIndex();
  }

  Future<void> _restoreExcludedFolder() async {
    final library = await _stateStore.readAndroidLibrary();
    final folders = (library['excludedFolders'] as List? ?? [])
        .whereType<String>()
        .toList();
    if (!mounted) return;
    final folder = await showCoveChoiceDialog<String>(
      context,
      title: context.l10n.text('恢复已排除的文件夹'),
      subtitle: folders.isEmpty ? context.l10n.text('暂无已排除的文件夹') : null,
      value: null,
      presentation: CoveChoicePresentation.adaptiveSheet,
      choices: [
        for (final folder in folders)
          CoveChoiceOption(
            value: folder,
            label: folder,
            icon: Icons.folder_outlined,
          ),
      ],
    );
    if (folder == null || !mounted) return;
    await _stateStore.updateAndroidLibrary((library) {
      library['excludedFolders'] = (library['excludedFolders'] as List? ?? [])
          .where((value) => value != folder)
          .toList();
    });
    if (mounted) await _setVideoIndex();
  }

  Future<void> _openAndroidFiles() async {
    final items = await androidMediaChannel.invokeListMethod<dynamic>(
      'pickVideos',
    );
    if (!mounted || items == null || items.isEmpty) return;
    final source = AndroidLocalPlaybackSource(
      items.whereType<Map>().toList(),
      stateStore: _stateStore,
    );
    await _pushPlayer(source, source.initial, explicitQueue: true);
  }

  Future<void> _openAndroidLink() async {
    final value = await promptLocalMediaText(
      context,
      title: context.l10n.text('播放链接'),
      placeholder: 'https://',
      keyboardType: TextInputType.url,
      valid: (value) {
        final uri = Uri.tryParse(value);
        return uri != null &&
            (uri.scheme == 'http' || uri.scheme == 'https') &&
            uri.host.isNotEmpty;
      },
    );
    if (value == null || !mounted) return;
    final source = AndroidLocalPlaybackSource([
      {'uri': value},
    ], stateStore: _stateStore);
    await _pushPlayer(source, source.initial);
  }

  Future<bool?> _showPlaylists([List<MediaResource> resources = const []]) {
    return Navigator.of(context, rootNavigator: true).push(
      CoveRoute<bool>(
        preference: widget.preferences.motionPreference,
        pageTransition: widget.preferences.pageTransition,
        builder: (_) => AndroidLocalPlaylistsPage(
          store: _stateStore,
          preferences: widget.preferences,
          videosToAdd: [
            for (final resource in resources)
              {'uri': resource.ref.resourceId, 'title': resource.title},
          ],
        ),
      ),
    );
  }

  void _setSearching(bool value) {
    setState(() => _searching = value);
    if (value) return;
    _searchController.clear();
    _setQuery('');
  }

  void _toggleSelection(MediaResource item) {
    FocusScope.of(context).unfocus();
    setState(() {
      if (!_selection.remove(item.ref)) _selection.add(item.ref);
    });
  }

  void _clearSelection() => setState(_selection.clear);

  List<MediaResource> get _selectedVideos =>
      _items.where((item) => _selection.contains(item.ref)).toList();

  Future<void> _playSelection() async {
    final videos = _selectedVideos;
    if (videos.isEmpty) return;
    final source = AndroidLocalPlaybackSource([
      for (final video in videos)
        {'uri': video.ref.resourceId, 'title': video.title},
    ], stateStore: _stateStore);
    _clearSelection();
    await _pushPlayer(source, source.initial, explicitQueue: true);
  }

  Future<void> _addSelectionToPlaylist() async {
    final videos = _selectedVideos;
    if (videos.isEmpty) return;
    if (await _showPlaylists(videos) == true && mounted) _clearSelection();
  }

  void _goUpAndroid(AndroidDocumentTreeSource? source) {
    if (_selection.isNotEmpty) {
      _clearSelection();
    } else if (_searching) {
      _setSearching(false);
    } else if (_parent case final current?) {
      final parent = source?.parentOf(current.resourceId);
      _parent = parent == null
          ? null
          : MediaResourceRef(sourceId: current.sourceId, resourceId: parent);
      _reload();
    }
  }

  Widget _androidActions(
    AndroidDocumentTreeSource? source, {
    Color? iconColor,
  }) {
    final l10n = context.l10n;
    return CoveMenuButton(
      builder: (_, open, _) => CoveIconButton(
        tooltip: l10n.text('本地媒体操作'),
        icon: Icon(
          Icons.more_vert_rounded,
          color: iconColor,
          semanticLabel: l10n.text('本地媒体操作'),
        ),
        onPressed: open,
      ),
      actions: [
        CoveMenuAction(
          label: l10n.text('打开视频文件'),
          icon: Icons.file_open_outlined,
          onPressed: () => _runAndroidAction(_openAndroidFiles),
        ),
        CoveMenuAction(
          label: l10n.text('播放链接'),
          icon: Icons.link_rounded,
          onPressed: () => _runAndroidAction(_openAndroidLink),
        ),
        CoveMenuAction(
          label: l10n.text('授权文件夹'),
          icon: Icons.folder_open_rounded,
          onPressed: () => _runAndroidAction(_pickRoot),
        ),
        if (source != null)
          CoveMenuAction(
            label: l10n.text('刷新'),
            icon: Icons.refresh_rounded,
            onPressed: () {
              source.invalidateVideoIndex();
              _reload();
            },
          ),
        if (source?.mediaStoreView != null && _partialVideoAccess)
          CoveMenuAction(
            label: l10n.text('管理视频访问权限'),
            icon: Icons.video_settings_outlined,
            onPressed: () =>
                _runAndroidAction(() => _setVideoIndex(requestAccess: true)),
          ),
        if (source?.mediaStoreView != null)
          CoveMenuAction(
            label: l10n.text('恢复已排除的文件夹'),
            icon: Icons.folder_copy_outlined,
            onPressed: () => _runAndroidAction(_restoreExcludedFolder),
          ),
      ],
    );
  }

  void _reload() {
    final source = _source;
    final generation = ++_browseGeneration;
    _loadingMore = false;
    if (source == null) {
      _items.clear();
      _total = 0;
      _loadingMore = false;
      if (mounted) {
        setState(() => _page = null);
      } else {
        _page = null;
      }
      return;
    }
    final page = source
        .browse(
          MediaBrowseRequest(
            parent: _scope == MediaBrowseScope.children ? _parent : null,
            scope: _scope,
            query: _query,
            limit: _pageSize,
          ),
        )
        .then((result) {
          if (generation != _browseGeneration) return result;
          _items
            ..clear()
            ..addAll(result.items);
          _total = result.total;
          return result;
        });
    if (!mounted) {
      _page = page;
      return;
    }
    setState(() {
      _page = page;
    });
  }

  Future<void> _loadMore(MediaSource source) async {
    if (_loadingMore || _items.length >= _total) return;
    final generation = _browseGeneration;
    setState(() => _loadingMore = true);
    try {
      final page = await source.browse(
        MediaBrowseRequest(
          parent: _scope == MediaBrowseScope.children ? _parent : null,
          scope: _scope,
          query: _query,
          offset: _items.length,
          limit: _pageSize,
        ),
      );
      if (!mounted || generation != _browseGeneration) return;
      setState(() {
        _items.addAll(page.items);
        _total = page.total;
      });
    } finally {
      if (mounted && generation == _browseGeneration) {
        setState(() => _loadingMore = false);
      }
    }
  }

  void _setQuery(String value) {
    final query = value.trim();
    if (_query == query) return;
    _query = query;
    _selection.clear();
    _reload();
  }

  void _setScope(MediaBrowseScope scope) {
    if (_scope == scope) return;
    setState(() {
      _scope = scope;
      _parent = null;
      _selection.clear();
    });
    _reload();
  }

  Future<void> _toggleFavorite(MediaResource resource) async {
    final source = _source;
    if (source == null || resource.isContainer) return;
    await source.setFavorite(
      resource.ref,
      isFavorite: !resource.userState.isFavorite,
    );
    if (mounted) _reload();
  }

  Future<void> _togglePlayed(MediaResource resource) async {
    final source = _source;
    if (source == null || resource.isContainer) return;
    if (source is! MediaPlayedStateSource) return;
    final playedSource = source as MediaPlayedStateSource;
    final isPlayed = !resource.userState.isPlayed;
    try {
      await playedSource.setPlayed(resource.ref, isPlayed: isPlayed);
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

  void _openResource(MediaResource resource) {
    final source = _source;
    if (source == null) return;
    if (resource.isContainer) {
      setState(() {
        _parent = resource.ref;
        _folderTitles[resource.ref] = resource.title;
        _searching = false;
        _query = '';
        _searchController.clear();
      });
      _reload();
      return;
    }
    unawaited(_pushPlayer(source, resource));
  }

  Future<void> _pushPlayer(
    MediaSource source,
    MediaResource resource, {
    bool explicitQueue = false,
  }) async {
    await Navigator.of(context, rootNavigator: true).push(
      CovePlayerRoute<void>(
        settings: const RouteSettings(name: AppRoutes.player),
        preference: CoveMotionScope.preferenceOf(context),
        builder: (_) => LocalMediaPlayerPage(
          source: source,
          resource: resource,
          preferences: widget.preferences,
          explicitQueue: explicitQueue,
        ),
      ),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final source = _source;
    if (_isAndroid) return _buildAndroidBrowser(context, source);
    final sourceName = source?.descriptor.name;
    final title = sourceName == null || sourceName == 'Local media'
        ? context.l10n.text('本地媒体')
        : sourceName;
    final actions = [
      if (!isWindowsDesktop)
        CoveIconButton(
          tooltip: context.l10n.text('选择文件夹'),
          onPressed: _pickRoot,
          icon: const Icon(Icons.folder_open_rounded),
        ),
      if (source != null)
        CoveIconButton(
          tooltip: context.l10n.text('刷新'),
          onPressed: _reload,
          icon: const Icon(Icons.refresh_rounded),
        ),
    ];
    final body = source == null
        ? _LocalMediaEmpty(onPick: _pickRoot, message: _restoreFailure)
        : Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: CoveTextField(
                  controller: _searchController,
                  onChanged: _setQuery,
                  textInputAction: TextInputAction.search,
                  placeholder: context.l10n.text('搜索本地媒体'),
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
              _buildScopePicker(),
              Expanded(child: _buildResults(source)),
            ],
          );
    final interfaceStyle = CoveDesignSystemScope.of(context);
    if (interfaceStyle == CoveInterfaceStyle.fluent ||
        interfaceStyle == CoveInterfaceStyle.cupertino) {
      return CovePageScaffold(title: title, actions: actions, body: body);
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        leading: _parent == null
            ? null
            : IconButton(
                tooltip: context.l10n.text('返回上级'),
                onPressed: () {
                  final parent = _parent?.resourceId;
                  if (parent == null) return;
                  setState(() {
                    _parent = parent.contains('/')
                        ? MediaResourceRef(
                            sourceId: source!.descriptor.id,
                            resourceId: parent.substring(
                              0,
                              parent.lastIndexOf('/'),
                            ),
                          )
                        : null;
                  });
                  _reload();
                },
                icon: const Icon(Icons.arrow_back_rounded),
              ),
        actions: actions,
      ),
      body: body,
    );
  }

  Widget _buildScopePicker() {
    const scopes = [
      MediaBrowseScope.children,
      MediaBrowseScope.favorites,
      MediaBrowseScope.history,
      MediaBrowseScope.continueWatching,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: CoveSegmentedControl<MediaBrowseScope>(
          value: _scope,
          items: [
            for (final scope in scopes)
              CoveSegmentedItem(
                value: scope,
                icon: Icon(_scopeIcon(scope)),
                label: _scopeLabel(context, scope),
              ),
          ],
          onChanged: _setScope,
        ),
      ),
    );
  }

  Widget _buildResults(MediaSource source) => FutureBuilder<MediaBrowsePage>(
    future: _page,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        if (_isAndroid) {
          return const Center(child: CircularProgressIndicator());
        }
        return MediaContentState(
          icon: Icons.folder_open_outlined,
          message: context.l10n.text('正在读取本地媒体'),
          loading: true,
        );
      }
      if (snapshot.hasError) {
        return MediaContentState(
          icon: Icons.folder_off_outlined,
          message: context.l10n.text(_isAndroid ? '无法读取本地视频' : '无法读取本地媒体文件夹'),
          onRetry: _reload,
        );
      }
      final items = _items;
      if (items.isEmpty) {
        return MediaContentState(
          icon: _isAndroid && _query.isNotEmpty
              ? Icons.search_off_rounded
              : Icons.folder_open_outlined,
          message: context.l10n.text(
            _isAndroid
                ? _query.isNotEmpty
                      ? '没有匹配的视频或文件夹'
                      : switch (_scope) {
                          MediaBrowseScope.favorites => '还没有收藏的视频',
                          MediaBrowseScope.history => '还没有播放记录',
                          MediaBrowseScope.continueWatching => '没有待续播的视频',
                          _ => '此处没有视频',
                        }
                : '没有找到媒体文件',
          ),
          onRetry: _isAndroid ? null : _reload,
        );
      }
      final list = _isAndroid
          ? _buildAndroidGallery(source)
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              itemCount: items.length + (items.length < _total ? 1 : 0),
              separatorBuilder: (_, _) => SizedBox(height: 8),
              itemBuilder: (context, index) {
                if (index == items.length) {
                  return Center(
                    child: CoveButton(
                      onPressed: _loadingMore ? null : () => _loadMore(source),
                      child: _loadingMore
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(context.l10n.text('加载更多')),
                    ),
                  );
                }
                final item = items[index];
                return _LocalMediaTile(
                  source: source,
                  resource: item,
                  onTap: () => _openResource(item),
                  onToggleFavorite: () => _toggleFavorite(item),
                  onTogglePlayed: source is MediaPlayedStateSource
                      ? () => _togglePlayed(item)
                      : null,
                );
              },
            );
      return isWindowsDesktop
          ? list
          : RefreshIndicator(
              onRefresh: () async {
                if (_selection.isNotEmpty) _clearSelection();
                if (source is AndroidDocumentTreeSource) {
                  source.invalidateVideoIndex();
                }
                _reload();
                await _page;
              },
              child: list,
            );
    },
  );
}

class _LocalMediaEmpty extends StatelessWidget {
  const _LocalMediaEmpty({required this.onPick, this.message});

  final VoidCallback onPick;
  final String? message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.folder_open_rounded,
            size: 56,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 16),
          Text(
            context.l10n.text(message ?? '选择一个本地媒体文件夹'),
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            context.l10n.text('目录授权仅保存在此设备，不会上传到服务器'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (!isWindowsDesktop) ...[
            const SizedBox(height: 20),
            CoveButton(
              onPressed: onPick,
              icon: const Icon(Icons.folder_open_rounded),
              child: Text(context.l10n.text('选择文件夹')),
            ),
          ],
        ],
      ),
    ),
  );
}

class _LocalMediaTile extends StatelessWidget {
  const _LocalMediaTile({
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
    final type = resource.isContainer
        ? context.l10n.text('文件夹')
        : resource.kind == MediaResourceKind.audio
        ? context.l10n.text('音频')
        : context.l10n.text('视频');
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
                      final uri = snapshot.data?.uri;
                      if (uri == null || uri.scheme != 'file') {
                        return const Icon(Icons.movie_outlined, size: 32);
                      }
                      return ClipRSuperellipse(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(
                          File.fromUri(uri),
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

IconData _scopeIcon(MediaBrowseScope scope) => switch (scope) {
  MediaBrowseScope.children => Icons.folder_outlined,
  MediaBrowseScope.favorites => Icons.star_outline_rounded,
  MediaBrowseScope.history => Icons.history_rounded,
  MediaBrowseScope.continueWatching => Icons.play_circle_outline_rounded,
};

String _scopeLabel(BuildContext context, MediaBrowseScope scope) =>
    context.l10n.text(switch (scope) {
      MediaBrowseScope.children => '目录',
      MediaBrowseScope.favorites => '收藏',
      MediaBrowseScope.history => '历史',
      MediaBrowseScope.continueWatching => '继续观看',
    });

String _directoryName(Directory directory) {
  final path = directory.absolute.path.replaceAll(RegExp(r'[\\/]+$'), '');
  final separator = path.lastIndexOf(RegExp(r'[\\/]'));
  return separator < 0 ? path : path.substring(separator + 1);
}
