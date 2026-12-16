import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/cache/media_snapshot_store.dart';
import '../servers/server.dart';

class MediaSwrController<T> extends ChangeNotifier {
  MediaSwrController(
    this._server,
    this._resourceKey,
    this._fetch,
    this._encode,
    this._decode, {
    MediaSnapshotStore? store,
    this._abortableFetch,
  }) : assert(_resourceKey.isNotEmpty),
       _store = store ?? MediaSnapshotStore();

  final Server _server;
  final String _resourceKey;
  final Future<T> Function() _fetch;
  final Future<T> Function(Future<void> abortTrigger)? _abortableFetch;
  final Map<String, dynamic> Function(T value) _encode;
  final T Function(Map<String, dynamic> value) _decode;
  final MediaSnapshotStore _store;

  T? _data;
  Object? _error;
  Object? _refreshError;
  bool _isLoading = true;
  bool _isRefreshing = false;
  String? _fingerprint;
  bool _isDisposed = false;
  int _refreshGeneration = 0;
  Future<void>? _loadFuture;
  Future<void>? _refreshFuture;
  Completer<void>? _refreshAbort;

  T? get data => _data;
  Object? get error => _error;
  Object? get refreshError => _refreshError;
  bool get isLoading => _isLoading;
  bool get isRefreshing => _isRefreshing;
  bool get hasData => _data != null;

  Future<void> load() {
    if (_isDisposed) return Future.value();
    final inFlight = _loadFuture;
    if (inFlight != null) return inFlight;

    late final Future<void> load;
    load = _load().whenComplete(() {
      if (identical(_loadFuture, load)) _loadFuture = null;
    });
    _loadFuture = load;
    return load;
  }

  Future<void> _load() async {
    final refreshGeneration = _refreshGeneration;
    try {
      final cached = await _store.read(_server, _resourceKey);
      if (!_isDisposed && !hasData && cached != null) {
        _apply(_decode(cached), fingerprint: snapshotFingerprint(cached));
      }
    } catch (_) {
      // A stale or unreadable snapshot must not prevent a network refresh.
    }
    if (_isDisposed) return;

    // A refresh that began while the disk read was pending has already
    // revalidated this resource. Join it instead of issuing another request.
    if (_refreshGeneration != refreshGeneration) {
      final inFlight = _refreshFuture;
      if (inFlight != null) await inFlight;
      return;
    }
    await refresh();
  }

  Future<void> refresh() {
    if (_isDisposed) return Future.value();
    final inFlight = _refreshFuture;
    if (inFlight != null) return inFlight;

    final generation = ++_refreshGeneration;
    late final Future<void> refresh;
    refresh = _refresh(generation).whenComplete(() {
      if (identical(_refreshFuture, refresh)) _refreshFuture = null;
    });
    _refreshFuture = refresh;
    return refresh;
  }

  /// Applies a local server-state change without replacing the surrounding
  /// page. Invalidating the snapshot prevents an outdated card from flashing
  /// back in on the next cold start before the server is refreshed.
  Future<void> update(T Function(T current) transform) async {
    final current = _data;
    if (_isDisposed || current == null) return;
    _refreshGeneration++;
    _abortRefresh();
    _refreshFuture = null;
    _isRefreshing = false;
    final value = transform(current);
    _apply(value, fingerprint: snapshotFingerprint(_encode(value)));
    try {
      await _store.remove(_server, _resourceKey);
    } catch (_) {
      // A stale disk cache must not undo a confirmed server-side mutation.
    }
  }

  Future<void> _refresh(int generation) async {
    if (_isDisposed) return;
    _isRefreshing = true;
    if (!hasData) {
      _isLoading = true;
      _notifyListeners();
    }
    var changed = false;
    final abort = Completer<void>();
    _refreshAbort = abort;
    try {
      final fresh = await (_abortableFetch?.call(abort.future) ?? _fetch());
      if (_isDisposed || generation != _refreshGeneration) return;
      final payload = _encode(fresh);
      final fingerprint = snapshotFingerprint(payload);
      if (fingerprint != _fingerprint) {
        _apply(fresh, fingerprint: fingerprint, notify: false);
        changed = true;
        try {
          await _store.write(_server, _resourceKey, payload);
        } catch (_) {
          // Keep fresh in-memory data when persistent storage is unavailable.
        }
      }
      if (_isDisposed || generation != _refreshGeneration) return;
      if (_error != null || _refreshError != null) changed = true;
      _error = null;
      _refreshError = null;
    } catch (error) {
      if (_isDisposed || generation != _refreshGeneration) return;
      if (!hasData) {
        _error = error;
        changed = true;
      } else {
        _refreshError = error;
        changed = true;
      }
    } finally {
      if (identical(_refreshAbort, abort)) _refreshAbort = null;
      if (!_isDisposed && generation == _refreshGeneration) {
        _isLoading = false;
        _isRefreshing = false;
        if (changed) _notifyListeners();
      }
    }
  }

  void _apply(T value, {required String fingerprint, bool notify = true}) {
    _data = value;
    _fingerprint = fingerprint;
    _error = null;
    _refreshError = null;
    _isLoading = false;
    if (notify) _notifyListeners();
  }

  void _notifyListeners() {
    if (!_isDisposed) notifyListeners();
  }

  void _abortRefresh() {
    final abort = _refreshAbort;
    _refreshAbort = null;
    if (abort != null && !abort.isCompleted) abort.complete();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _refreshGeneration++;
    _abortRefresh();
    _isLoading = false;
    _isRefreshing = false;
    super.dispose();
  }
}

String snapshotFingerprint(Map<String, dynamic> payload) => jsonEncode(payload);
