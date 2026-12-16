import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../core/storage/session_store.dart';
import 'server.dart';
import 'server_session_cache.dart';
import 'batch_server_import.dart';
import 'server_authenticator.dart';
import 'server_setup_models.dart';

class SessionController extends ChangeNotifier {
  SessionController(this._store, this._authenticator);

  final SessionStore _store;
  final ServerAuthenticator _authenticator;

  bool _isLoading = true;
  bool _hasRestoreFailure = false;
  String? _error;
  List<Server> _servers = const [];
  Server? _activeServer;
  final Map<String, bool> _serverReachability = {};
  final Set<String> _expiredSessions = {};
  final Map<String, _SessionBackgroundAbort> _backgroundAborts = {};
  bool _isDisposed = false;

  bool get isLoading => _isLoading;
  bool get hasRestoreFailure => _hasRestoreFailure;
  String? get error => _error;
  List<Server> get servers => _servers;
  Server? get activeServer => _activeServer;

  /// A value is available only after the current app session has checked the
  /// saved credentials. Before then, callers may keep displaying their cache.
  bool? serverReachability(Server server) => _serverReachability[server.id];

  bool loginExpired(Server server) => _expiredSessions.contains(server.id);

  void reportLibraryAccess(Server server, {required bool authorized}) {
    final current = _servers.where((item) => item.id == server.id).firstOrNull;
    if (current == null ||
        _serverSessionFingerprint(current) != _serverSessionFingerprint(server)) {
      return;
    }
    final changed = authorized
        ? _expiredSessions.remove(server.id)
        : _expiredSessions.add(server.id);
    if (!changed && _serverReachability[server.id] == authorized) return;
    _serverReachability[server.id] = authorized;
    notifyListeners();
  }

  /// Kept for command handlers and tests that only need a negative result.
  bool isServerReachable(Server server) =>
      _serverReachability[server.id] != false;

  Future<void> restore() async {
    _abortAllBackgroundRequests();
    _isLoading = true;
    _hasRestoreFailure = false;
    _error = null;
    notifyListeners();
    try {
      final restored = await _store.readSession();
      _expiredSessions.clear();
      _serverReachability.clear();
      _servers = restored.servers;
      final activeId = restored.activeServerId;
      _activeServer = _servers
          .where((server) => server.id == activeId)
          .firstOrNull;
      _activeServer ??= _servers.firstOrNull;
    } catch (_) {
      _hasRestoreFailure = true;
      _error = '无法读取服务器数据';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
    if (_hasRestoreFailure) return;
    final activeServer = _activeServer;
    try {
      if (activeServer != null) {
        await _store.writeActiveServerId(activeServer.id);
      }
      await _refreshServerNames();
      unawaited(_refreshServerReachability());
    } catch (_) {
      _error = '无法刷新已保存的会话';
      notifyListeners();
    }
  }

  Future<Server> login({
    required ServerKind kind,
    required String serverUrl,
    required String username,
    required String password,
  }) async {
    _error = null;
    notifyListeners();
    try {
      final server = await _authenticator.login(
        kind: kind,
        serverUrl: serverUrl,
        username: username,
        password: password,
      );
      _abortBackgroundRequestsFor(server.id);
      ServerSessionCache.shared.invalidateSession(server);
      _servers = [..._servers.where((item) => item.id != server.id), server];
      _expiredSessions.remove(server.id);
      _serverReachability[server.id] = true;
      _activeServer = server;
      await _store.writeServers(_servers);
      await _store.writeActiveServerId(server.id);
      await _rememberPassword(server, password);
      return server;
    } on ServerAuthenticationException catch (error) {
      _error = error.message;
      rethrow;
    } catch (_) {
      _error = '网络异常，无法连接服务器';
      rethrow;
    } finally {
      notifyListeners();
    }
  }

  /// Verifies an endpoint and credentials without changing the saved server
  /// list, active server, or device-local password store.
  Future<Server> testConnection({
    required ServerKind kind,
    required String serverUrl,
    required String username,
    required String password,
    Server? existing,
  }) async {
    final authenticated = await _authenticator.login(
      kind: kind,
      serverUrl: serverUrl,
      username: username,
      password: password,
    );
    if (existing == null ||
        existing.kind != kind ||
        _normalizeRouteUrl(serverUrl) != _normalizeRouteUrl(existing.originUrl) ||
        existing.originUrl == existing.url ||
        existing.userId != authenticated.userId) {
      return authenticated;
    }
    final routed = authenticated.copyWith(
      url: existing.url,
      routeName: existing.routeName,
    );
    return _authenticator.refresh(routed);
  }

  Future<List<BatchServerImportResult>> importBatch(
    List<BatchServerDraft> drafts,
  ) async {
    final results = <BatchServerImportResult>[];
    _error = null;
    notifyListeners();
    for (final draft in drafts) {
      try {
        final server = await _authenticator.login(
          kind: draft.kind,
          serverUrl: draft.url,
          username: draft.username,
          password: draft.password,
        );
        ServerSessionCache.shared.invalidateSession(server);
        _servers = [..._servers.where((item) => item.id != server.id), server];
        _expiredSessions.remove(server.id);
        _serverReachability[server.id] = true;
        _activeServer ??= server;
        await _rememberPassword(server, draft.password);
        results.add(BatchServerImportResult(draft: draft));
      } on ServerAuthenticationException catch (error) {
        results.add(
          BatchServerImportResult(draft: draft, error: error.message),
        );
      } on Object {
        results.add(
          BatchServerImportResult(draft: draft, error: '网络异常，无法连接服务器'),
        );
      }
    }
    await _store.writeServers(_servers);
    if (_activeServer != null) {
      await _store.writeActiveServerId(_activeServer!.id);
    }
    notifyListeners();
    return results;
  }

  Future<List<ServerSetupResult>> importTransferredSessions(
    List<Server> servers,
  ) async {
    final results = <ServerSetupResult>[];
    _error = null;
    notifyListeners();
    for (var index = 0; index < servers.length; index++) {
      final incoming = servers[index];
      try {
        final verified = await _authenticator.refresh(incoming);
        ServerSessionCache.shared.invalidateSession(verified);
        _servers = [
          ..._servers.where((item) => item.id != verified.id),
          verified,
        ];
        _expiredSessions.remove(verified.id);
        _serverReachability[verified.id] = true;
        _activeServer ??= verified;
        results.add(
          ServerSetupResult(
            line: index + 1,
            url: verified.url,
            username: verified.userName,
            kind: verified.kind,
          ),
        );
      } on ServerAuthenticationException catch (error) {
        results.add(
          ServerSetupResult(
            line: index + 1,
            url: incoming.url,
            username: incoming.userName,
            kind: incoming.kind,
            error: error.message,
          ),
        );
      } on Object {
        results.add(
          ServerSetupResult(
            line: index + 1,
            url: incoming.url,
            username: incoming.userName,
            kind: incoming.kind,
            error: '网络异常，无法验证已登录会话',
          ),
        );
      }
    }
    await _store.writeServers(_servers);
    if (_activeServer != null) {
      await _store.writeActiveServerId(_activeServer!.id);
    }
    notifyListeners();
    return results;
  }

  Future<void> restoreServers(
    List<Server> servers, {
    String? activeServerId,
  }) async {
    _expiredSessions.clear();
    _serverReachability.clear();
    _servers = servers;
    _activeServer = servers
        .where((server) => server.id == activeServerId)
        .firstOrNull;
    _activeServer ??= servers.firstOrNull;
    await _store.writeServers(_servers);
    if (_activeServer != null) {
      await _store.writeActiveServerId(_activeServer!.id);
    }
    notifyListeners();
  }

  Future<void> reorderServers({
    required String sourceId,
    required String targetId,
  }) async {
    if (sourceId == targetId) return;
    final sourceIndex = _servers.indexWhere((server) => server.id == sourceId);
    final targetIndex = _servers.indexWhere((server) => server.id == targetId);
    if (sourceIndex < 0 || targetIndex < 0) return;

    final reordered = List<Server>.of(_servers);
    final source = reordered.removeAt(sourceIndex);
    reordered.insert(targetIndex, source);
    _servers = List<Server>.unmodifiable(reordered);
    await _store.writeServers(_servers);
    notifyListeners();
  }

  Future<void> setServerOrder(List<String> serverIds) async {
    if (serverIds.length != _servers.length) return;
    final serversById = {for (final server in _servers) server.id: server};
    if (serversById.length != serverIds.length ||
        serverIds.any((id) => !serversById.containsKey(id))) {
      return;
    }
    final reordered = [for (final id in serverIds) serversById[id]!];
    if (listEquals(reordered, _servers)) return;
    await _store.writeServers(reordered);
    _servers = List<Server>.unmodifiable(reordered);
    notifyListeners();
  }

  Future<void> select(Server server) async {
    _activeServer = server;
    _error = null;
    await _store.writeActiveServerId(server.id);
    notifyListeners();
  }

  Future<void> _refreshServerNames() async {
    final restoredServers = _servers;
    var changed = false;
    late final List<Server> refreshed;
    try {
      refreshed = await Future.wait(
        restoredServers.map((server) async {
          var updated = server;
          final emyaBase = await _authenticator.discoverEmyaBasePath(
            server,
            abortTrigger: _backgroundAbortFor(server),
          );
          if (emyaBase != null) {
            updated = server.copyWith(url: emyaBase);
            changed = true;
          }
          if (updated.serverName?.trim().isNotEmpty == true) {
            return updated;
          }
          final name = await _authenticator.serverName(
            updated,
            abortTrigger: _backgroundAbortFor(updated),
          );
          if (name?.trim().isEmpty ?? true) {
            return updated;
          }
          changed = true;
          return updated.copyWith(serverName: name);
        }),
      );
    } on http.RequestAbortedException {
      return;
    }
    if (!changed) return;
    if (!_hasSameServerSessions(_servers, restoredServers)) return;
    _servers = refreshed;
    _activeServer = _servers
        .where((server) => server.id == _activeServer?.id)
        .firstOrNull;
    await _store.writeServers(_servers);
    notifyListeners();
  }

  Future<void> _refreshServerReachability() async {
    final savedServers = List<Server>.of(_servers);
    final results = await Future.wait(
      savedServers.map((server) async {
        try {
          await _authenticator.refresh(
            server,
            abortTrigger: _backgroundAbortFor(server),
          );
          return (id: server.id, reachable: true, expired: false);
        } on http.RequestAbortedException {
          return null;
        } on ServerAuthenticationException catch (error) {
          return (id: server.id, reachable: false, expired: error.statusCode == 401);
        } on Object {
          return (id: server.id, reachable: false, expired: false);
        }
      }),
    );
    if (_isDisposed || !_hasSameServerSessions(_servers, savedServers)) return;
    for (final result in results.nonNulls) {
      if (_serverReachability.containsKey(result.id)) continue;
      _serverReachability[result.id] = result.reachable;
      if (result.expired) _expiredSessions.add(result.id);
    }
    if (!_isDisposed) notifyListeners();
  }

  bool _hasSameServerSessions(List<Server> left, List<Server> right) {
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      final current = left[index];
      final expected = right[index];
      if (current.id != expected.id ||
          current.url != expected.url ||
          current.originUrl != expected.originUrl ||
          current.userId != expected.userId ||
          current.token != expected.token ||
          current.deviceId != expected.deviceId) {
        return false;
      }
    }
    return true;
  }

  Future<void> updateStreamUrlPrefix(Server server, String value) async {
    final prefix = value.trim().replaceAll(RegExp(r'^/+|/+$'), '');
    final updated = server.copyWith(streamUrlPrefix: prefix);
    _servers = [
      for (final item in _servers) item.id == server.id ? updated : item,
    ];
    if (_activeServer?.id == server.id) _activeServer = updated;
    await _store.writeServers(_servers);
    notifyListeners();
  }

  /// Applies a verified route change while preserving the server identity.
  Future<Server> updateServerRoute(
    Server server, {
    required String url,
    required String routeName,
    String? originUrl,
  }) async {
    final current = _currentServer(server);
    final updated = current.copyWith(
      url: _normalizeRouteUrl(url),
      originUrl: originUrl == null ? null : _normalizeRouteUrl(originUrl),
      routeName: routeName.trim().isEmpty ? '主线路' : routeName.trim(),
      verifiedRouteUrls: _normalizedRouteUrls([
        ...current.verifiedRouteUrls,
        current.url,
        url,
        ?originUrl,
      ]),
    );
    ServerSessionCache.shared.invalidateSession(updated);
    if (current.url != updated.url) {
      _expiredSessions.remove(current.id);
      _serverReachability.remove(current.id);
    }
    await _replaceServer(updated);
    return updated;
  }

  /// Persists the compatible Emya API base after a request has verified it.
  ///
  /// Older sessions can retain the host root while this Emby-compatible
  /// deployment exposes its API below `/emby`. Restrict this upgrade to a
  /// root Emby session and an actual `/emby` result so manually selected
  /// routes are never replaced speculatively.
  Future<Server> resolveEmyaBasePath(Server server, String resolvedUrl) async {
    final current = _currentServer(server);
    final resolved = _normalizeRouteUrl(resolvedUrl);
    if (current.kind != ServerKind.emby ||
        !_isRootRoute(current.url) ||
        !_isEmbyRoute(resolved)) {
      return current;
    }
    ServerSessionCache.shared.rememberApiBase(current, resolved);
    final updated = current.copyWith(
      url: resolved,
      verifiedRouteUrls: _normalizedRouteUrls([
        ...current.verifiedRouteUrls,
        resolved,
      ]),
    );
    await _replaceServer(updated);
    return updated;
  }

  /// Keeps media-library layout preferences with the server session so they
  /// remain isolated by server and are included in an opted-in session backup.
  Future<Server> updateLibraryConfiguration(
    Server server, {
    required Iterable<String> libraryOrder,
    required Iterable<String> hiddenLibraryIds,
  }) async {
    final updated = _currentServer(server).copyWith(
      libraryOrder: _normalizedLibraryIds(libraryOrder),
      hiddenLibraryIds: _normalizedLibraryIds(hiddenLibraryIds),
    );
    await _replaceServer(updated);
    return updated;
  }

  Future<Server> updateRoutePreferences(
    Server server, {
    required Iterable<String> routeOrder,
    required Iterable<ServerRoutePreference> manualRoutes,
    required Iterable<String> verifiedRouteUrls,
    required Iterable<String> hiddenRouteUrls,
  }) async {
    final normalizedManualRoutes = <ServerRoutePreference>[];
    final manualUrls = <String>{};
    for (final route in manualRoutes) {
      final url = _normalizeRouteUrl(route.url);
      if (route.name.trim().isNotEmpty && manualUrls.add(url)) {
        normalizedManualRoutes.add(
          ServerRoutePreference(name: route.name.trim(), url: url),
        );
      }
    }
    final updated = _currentServer(server).copyWith(
      routeOrder: _normalizedRouteUrls(routeOrder),
      manualRoutes: normalizedManualRoutes,
      verifiedRouteUrls: _normalizedRouteUrls(verifiedRouteUrls),
      hiddenRouteUrls: _normalizedRouteUrls(hiddenRouteUrls),
    );
    await _replaceServer(updated);
    return updated;
  }

  Future<void> updateMetadata(
    Server server, {
    required String note,
    required String routeName,
  }) async {
    final updated = _currentServer(server).copyWith(
      note: note.trim(),
      routeName: routeName.trim().isEmpty ? '主线路' : routeName.trim(),
    );
    await _replaceServer(updated);
  }

  Future<void> updateServerName(Server server, String value) async {
    await _replaceServer(
      _currentServer(server).copyWith(serverName: value.trim()),
    );
  }

  /// Returns the device-local password saved for this server, when available.
  /// It is never included in session exports or WebDAV backups.
  Future<String?> savedPassword(Server server) async {
    try {
      return await _store.readServerPassword(server.id);
    } on Object {
      return null;
    }
  }

  Future<Server> updateCredentials(
    Server server, {
    required ServerKind kind,
    required String serverUrl,
    required String username,
    required String password,
  }) async {
    final authenticated = await testConnection(
      existing: server,
      kind: kind,
      serverUrl: serverUrl,
      username: username,
      password: password,
    );
    _abortBackgroundRequestsFor(server.id);
    ServerSessionCache.shared.invalidateDownloadPolicy(server);
    final updated = authenticated.copyWith(
      serverName: server.serverName,
      icon: server.icon,
      note: server.note,
      routeName: authenticated.url == server.url
          ? server.routeName
          : authenticated.routeName,
      streamUrlPrefix: server.streamUrlPrefix,
      routeOrder: server.routeOrder,
      manualRoutes: server.manualRoutes,
      verifiedRouteUrls: server.verifiedRouteUrls,
      hiddenRouteUrls: server.hiddenRouteUrls,
      isPrivate: server.isPrivate,
      includeInAggregation: server.includeInAggregation,
      libraryOrder: server.libraryOrder,
      hiddenLibraryIds: server.hiddenLibraryIds,
      lastOpenedAt: server.lastOpenedAt,
    );
    ServerSessionCache.shared.invalidateSession(updated);
    _expiredSessions.removeAll([server.id, updated.id]);
    _servers = [
      for (final item in _servers)
        if (item.id == server.id)
          updated
        else if (item.id != updated.id)
          item,
    ];
    _serverReachability
      ..remove(server.id)
      ..[updated.id] = true;
    if (_activeServer?.id == server.id || _activeServer == null) {
      _activeServer = updated;
      await _store.writeActiveServerId(updated.id);
    }
    await _store.writeServers(_servers);
    if (updated.id != server.id) await _forgetPassword(server);
    await _rememberPassword(updated, password);
    notifyListeners();
    return updated;
  }

  Future<void> setPrivate(Server server, bool value) async {
    await _replaceServer(_currentServer(server).copyWith(isPrivate: value));
  }

  Future<void> setIncludeInAggregation(Server server, bool value) async {
    await _replaceServer(
      _currentServer(server).copyWith(includeInAggregation: value),
    );
  }

  Future<void> updateIcon(Server server, String? icon) async {
    await _replaceServer(_currentServer(server).copyWith(icon: icon));
  }

  Future<void> changePassword(
    Server server, {
    required String currentPassword,
    required String newPassword,
  }) async {
    await _authenticator.changePassword(
      server,
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
    await _rememberPassword(_currentServer(server), newPassword);
  }

  Future<Server> refresh(Server server) async {
    try {
      final current = _currentServer(server);
      ServerSessionCache.shared.invalidateDownloadPolicy(current);
      final updated = await _authenticator.refresh(
        current,
        abortTrigger: _backgroundAbortFor(current),
      );
      ServerSessionCache.shared.invalidateSession(updated);
      _expiredSessions.remove(server.id);
      _serverReachability
        ..remove(server.id)
        ..[updated.id] = true;
      await _replaceServer(updated);
      return updated;
    } on http.RequestAbortedException {
      rethrow;
    } on Object catch (error) {
      if (error is ServerAuthenticationException && error.statusCode == 401) {
        _expiredSessions.add(server.id);
      }
      _serverReachability[server.id] = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> remove(Server server) async {
    _abortBackgroundRequestsFor(server.id);
    _serverReachability.remove(server.id);
    _expiredSessions.remove(server.id);
    _servers = _servers.where((item) => item.id != server.id).toList();
    if (_activeServer?.id == server.id) {
      _activeServer = _servers.firstOrNull;
      if (_activeServer != null) {
        await _store.writeActiveServerId(_activeServer!.id);
      }
    }
    await _store.writeServers(_servers);
    await _forgetPassword(server);
    notifyListeners();
  }

  Future<void> markOpened(Server server) async {
    await _replaceServer(
      _currentServer(server).copyWith(lastOpenedAt: DateTime.now()),
    );
  }

  Server _currentServer(Server fallback) =>
      _servers.where((server) => server.id == fallback.id).firstOrNull ??
      fallback;

  String _normalizeRouteUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.query.isNotEmpty ||
        uri.fragment.isNotEmpty ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw ArgumentError.value(value, 'url', 'Invalid server route URL.');
    }
    final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
    return Uri(
      scheme: uri.scheme.toLowerCase(),
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: path,
    ).toString();
  }

  bool _isRootRoute(String value) {
    final uri = Uri.tryParse(value);
    return uri != null && (uri.path.isEmpty || uri.path == '/');
  }

  bool _isEmbyRoute(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.pathSegments.length == 1 &&
        uri.pathSegments.single.toLowerCase() == 'emby';
  }

  List<String> _normalizedLibraryIds(Iterable<String> ids) {
    final seen = <String>{};
    return List<String>.unmodifiable([
      for (final id in ids)
        if (id.trim().isNotEmpty && seen.add(id)) id,
    ]);
  }

  List<String> _normalizedRouteUrls(Iterable<String> urls) {
    final seen = <String>{};
    return List<String>.unmodifiable([
      for (final url in urls)
        if (url.trim().isNotEmpty && seen.add(_normalizeRouteUrl(url)))
          _normalizeRouteUrl(url),
    ]);
  }

  Future<void> _replaceServer(Server updated) async {
    final previous = _servers
        .where((server) => server.id == updated.id)
        .firstOrNull;
    if (previous != null &&
        _serverSessionFingerprint(previous) !=
            _serverSessionFingerprint(updated)) {
      _abortBackgroundRequestsFor(updated.id);
    }
    _servers = [
      for (final item in _servers) item.id == updated.id ? updated : item,
    ];
    if (_activeServer?.id == updated.id) _activeServer = updated;
    await _store.writeServers(_servers);
    notifyListeners();
  }

  Future<void> _backgroundAbortFor(Server server) {
    final fingerprint = _serverSessionFingerprint(server);
    final current = _backgroundAborts[server.id];
    if (current?.fingerprint == fingerprint) return current!.trigger.future;
    if (current != null && !current.trigger.isCompleted) {
      current.trigger.complete();
    }
    final next = _SessionBackgroundAbort(fingerprint);
    _backgroundAborts[server.id] = next;
    return next.trigger.future;
  }

  void _abortBackgroundRequestsFor(String serverId) {
    final current = _backgroundAborts.remove(serverId);
    if (current != null && !current.trigger.isCompleted) {
      current.trigger.complete();
    }
  }

  void _abortAllBackgroundRequests() {
    for (final current in _backgroundAborts.values) {
      if (!current.trigger.isCompleted) current.trigger.complete();
    }
    _backgroundAborts.clear();
  }

  String _serverSessionFingerprint(Server server) => [
    server.id,
    server.url,
    server.originUrl,
    server.userId,
    server.token,
    server.deviceId,
  ].join('\u0000');

  Future<void> _rememberPassword(Server server, String password) async {
    try {
      await _store.writeServerPassword(server.id, password);
    } on Object {
      // Local password autofill is optional and must not fail a valid login.
    }
  }

  Future<void> _forgetPassword(Server server) async {
    try {
      await _store.deleteServerPassword(server.id);
    } on Object {
      // Removing a server remains valid if local autofill cleanup is delayed.
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _abortAllBackgroundRequests();
    _authenticator.dispose();
    super.dispose();
  }
}

class _SessionBackgroundAbort {
  _SessionBackgroundAbort(this.fingerprint);

  final String fingerprint;
  final Completer<void> trigger = Completer<void>();
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
