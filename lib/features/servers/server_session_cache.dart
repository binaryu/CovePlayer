import 'server.dart';

/// Process-local state shared by repositories that belong to the same app
/// session. The selected server route remains persisted by [Server], while
/// this cache avoids probing the host root again from every short-lived page
/// repository.
class ServerSessionCache {
  ServerSessionCache();

  static final shared = ServerSessionCache();

  final Map<String, _ServerSessionState> _states = {};

  String? apiBaseFor(Server server) {
    if (server.kind != ServerKind.emby || !_isRootUrl(server.url)) return null;
    return _states[_key(server)]?.apiBaseUrl;
  }

  int revisionFor(Server server) => _states[_key(server)]?.revision ?? 0;

  void rememberApiBase(Server server, String apiBaseUrl) {
    if (server.kind != ServerKind.emby || !_isRootUrl(server.url)) return;
    final state = _states.putIfAbsent(
      serverKey(server),
      _ServerSessionState.new,
    );
    state.apiBaseUrl = apiBaseUrl;
  }

  /// Clears a route after a previously verified base starts returning a route
  /// compatibility failure. The next request may probe root and `/emby` again.
  void invalidateApiBase(Server server) {
    final state = _states[_key(server)];
    if (state == null) return;
    state.apiBaseUrl = null;
    state.revision++;
  }

  /// Invalidates all cached capabilities when credentials or a selected route
  /// changes. The revision is included in repository cache keys.
  void invalidateSession(Server server) {
    final state = _states.putIfAbsent(
      serverKey(server),
      _ServerSessionState.new,
    );
    state.apiBaseUrl = null;
    state.revision++;
  }

  /// Invalidates policy/capability values while retaining a verified API base.
  void invalidateDownloadPolicy(Server server) {
    final state = _states.putIfAbsent(
      serverKey(server),
      _ServerSessionState.new,
    );
    state.revision++;
  }

  /// Exposed for isolated tests and app shutdown; production callers normally
  /// invalidate one server session instead.
  void clear() => _states.clear();

  String serverKey(Server server) =>
      '${server.id}\u0000${server.originUrl}\u0000${server.userId}';

  String _key(Server server) => serverKey(server);

  bool _isRootUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null && (uri.path.isEmpty || uri.path == '/');
  }
}

class _ServerSessionState {
  String? apiBaseUrl;
  int revision = 0;
}
