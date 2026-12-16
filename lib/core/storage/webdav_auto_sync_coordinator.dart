import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'app_preferences.dart';
import 'cove_secure_storage.dart';
import 'webdav_backup_service.dart';
import 'webdav_sync_service.dart';

enum WebDavAutoSyncStatus {
  disabled,
  ready,
  pending,
  syncing,
  requiresInitialChoice,
  conflicts,
  configurationRequired,
  failed,
}

class WebDavAutoSyncCoordinator extends ChangeNotifier {
  WebDavAutoSyncCoordinator({
    required this._preferences,
    FlutterSecureStorage? storage,
    WebDavBackupService? backupService,
    WebDavSyncService? syncService,
    DateTime Function()? now,
  }) : _storage = storage ?? coveSecureStorage,
       _backupService = backupService ?? WebDavBackupService(),
       _syncService = syncService ?? WebDavSyncService(),
       _now = now ?? DateTime.now {
    _lastObservedProjection = _projection();
    _preferences.addListener(_handlePreferencesChanged);
  }

  static const _enabledKey = 'webdav_auto_sync_enabled';
  static const _lastSuccessKey = 'webdav_auto_sync_last_success_at';
  static const _preferenceDebounce = Duration(seconds: 30);
  static const _resumeInterval = Duration(minutes: 15);
  static const _foregroundInterval = Duration(minutes: 30);
  static const _retryDelays = <Duration>[
    Duration(minutes: 1),
    Duration(minutes: 5),
    Duration(minutes: 30),
    Duration(hours: 2),
    Duration(hours: 6),
  ];

  final AppPreferences _preferences;
  final FlutterSecureStorage _storage;
  final WebDavBackupService _backupService;
  final WebDavSyncService _syncService;
  final DateTime Function() _now;

  Timer? _debounceTimer;
  Timer? _foregroundTimer;
  Timer? _retryTimer;
  Future<WebDavSyncResult>? _activeSync;
  late String _lastObservedProjection;
  var _restored = false;
  var _enabled = false;
  var _foreground = true;
  var _pending = false;
  var _retryIndex = 0;
  var _status = WebDavAutoSyncStatus.disabled;
  DateTime? _lastSuccessAt;
  var _disposed = false;

  bool get enabled => _enabled;
  bool get isSyncing => _activeSync != null;
  WebDavAutoSyncStatus get status => _status;
  DateTime? get lastSuccessAt => _lastSuccessAt;

  Future<void> restore() async {
    late final List<String?> values;
    try {
      values = await Future.wait([
        _storage.read(key: _enabledKey),
        _storage.read(key: _lastSuccessKey),
      ]);
    } on Object {
      _restored = true;
      _status = WebDavAutoSyncStatus.failed;
      _notify();
      return;
    }
    _enabled = values[0] == 'true';
    _lastSuccessAt = DateTime.tryParse(values[1] ?? '')?.toLocal();
    _restored = true;
    _status = _enabled
        ? WebDavAutoSyncStatus.ready
        : WebDavAutoSyncStatus.disabled;
    _restartForegroundTimer();
    _notify();
    if (_enabled) unawaited(_runAutomaticSync());
  }

  Future<void> setEnabled(bool value) async {
    if (_enabled == value) return;
    await _storage.write(key: _enabledKey, value: value.toString());
    _enabled = value;
    _cancelScheduledSyncs();
    _retryIndex = 0;
    _pending = false;
    _status = value
        ? WebDavAutoSyncStatus.ready
        : WebDavAutoSyncStatus.disabled;
    _restartForegroundTimer();
    _notify();
  }

  Future<WebDavSyncResult> synchronize(
    WebDavConfiguration configuration, {
    WebDavSyncInitialChoice? initialChoice,
    Map<String, WebDavSyncConflictChoice>? conflictChoices,
  }) async {
    final active = _activeSync;
    if (active != null) {
      try {
        await active;
      } on Object {
        // An explicit request may retry after the previous run failed.
      }
    }
    return _executeSync(
      configuration,
      initialChoice: initialChoice,
      conflictChoices: conflictChoices,
    );
  }

  void onAppResumed() {
    _foreground = true;
    _restartForegroundTimer();
    if (!_enabled || !_restored || _activeSync != null) return;
    final lastSuccess = _lastSuccessAt;
    if (_pending ||
        lastSuccess == null ||
        _now().difference(lastSuccess) >= _resumeInterval) {
      unawaited(_runAutomaticSync());
    }
  }

  void onAppPaused() {
    _foreground = false;
    _foregroundTimer?.cancel();
    _foregroundTimer = null;
    if (_enabled && _pending && _activeSync == null) {
      unawaited(_runAutomaticSync());
    }
  }

  void _handlePreferencesChanged() {
    final projection = _projection();
    if (projection == _lastObservedProjection) return;
    _lastObservedProjection = projection;
    if (!_restored || !_enabled || _activeSync != null) return;
    _pending = true;
    _status = WebDavAutoSyncStatus.pending;
    _retryTimer?.cancel();
    _retryTimer = null;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(
      _preferenceDebounce,
      () => unawaited(_runAutomaticSync()),
    );
    _notify();
  }

  String _projection() => jsonEncode(_preferences.toSyncJson());

  Future<void> _runAutomaticSync() async {
    if (!_enabled || !_restored || _activeSync != null) return;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    late final WebDavConfiguration configuration;
    try {
      configuration = await _backupService.readConfiguration();
    } on Object {
      _setFailure(WebDavAutoSyncStatus.failed, retry: true);
      return;
    }
    if (!configuration.isComplete) {
      _setFailure(WebDavAutoSyncStatus.configurationRequired, retry: false);
      return;
    }
    try {
      await _executeSync(configuration);
    } on Object {
      // _executeSync has already exposed the failure state and retry policy.
    }
  }

  Future<WebDavSyncResult> _executeSync(
    WebDavConfiguration configuration, {
    WebDavSyncInitialChoice? initialChoice,
    Map<String, WebDavSyncConflictChoice>? conflictChoices,
  }) async {
    _retryTimer?.cancel();
    _retryTimer = null;
    _status = WebDavAutoSyncStatus.syncing;
    _notify();
    final operation = _syncService.synchronize(
      configuration,
      preferences: _preferences,
      initialChoice: initialChoice,
      conflictChoices: conflictChoices,
    );
    _activeSync = operation;
    try {
      final result = await operation;
      _lastObservedProjection = _projection();
      switch (result.status) {
        case WebDavSyncStatus.synchronized:
        case WebDavSyncStatus.unchanged:
          await _recordSuccess();
        case WebDavSyncStatus.localChangesPreserved:
          _pending = true;
          _status = WebDavAutoSyncStatus.pending;
        case WebDavSyncStatus.requiresInitialChoice:
          _pending = true;
          _status = WebDavAutoSyncStatus.requiresInitialChoice;
        case WebDavSyncStatus.conflicts:
          _pending = true;
          _status = WebDavAutoSyncStatus.conflicts;
      }
      return result;
    } on Object catch (error) {
      final authenticationFailure = _isAuthenticationFailure(error);
      _setFailure(
        authenticationFailure
            ? WebDavAutoSyncStatus.configurationRequired
            : WebDavAutoSyncStatus.failed,
        retry: _enabled && !authenticationFailure,
      );
      rethrow;
    } finally {
      _activeSync = null;
      _notify();
      if (_enabled && _pending && (_status == WebDavAutoSyncStatus.pending)) {
        _debounceTimer?.cancel();
        _debounceTimer = Timer(
          _preferenceDebounce,
          () => unawaited(_runAutomaticSync()),
        );
      }
    }
  }

  Future<void> _recordSuccess() async {
    _pending = false;
    _retryIndex = 0;
    _lastSuccessAt = _now();
    _status = _enabled
        ? WebDavAutoSyncStatus.ready
        : WebDavAutoSyncStatus.disabled;
    await _storage.write(
      key: _lastSuccessKey,
      value: _lastSuccessAt!.toUtc().toIso8601String(),
    );
  }

  bool _isAuthenticationFailure(Object error) {
    final message = error.toString();
    return message.contains('登录信息无效') || message.contains('服务器拒绝访问');
  }

  void _setFailure(WebDavAutoSyncStatus status, {required bool retry}) {
    _pending = true;
    _status = status;
    _retryTimer?.cancel();
    _retryTimer = null;
    if (retry && _enabled) {
      final delay = _retryDelays[_retryIndex.clamp(0, _retryDelays.length - 1)];
      if (_retryIndex < _retryDelays.length - 1) _retryIndex++;
      _retryTimer = Timer(delay, () => unawaited(_runAutomaticSync()));
    }
    _notify();
  }

  void _restartForegroundTimer() {
    _foregroundTimer?.cancel();
    _foregroundTimer = null;
    if (!_foreground || !_enabled || !_restored) return;
    _foregroundTimer = Timer.periodic(_foregroundInterval, (_) {
      if (_activeSync == null) unawaited(_runAutomaticSync());
    });
  }

  void _cancelScheduledSyncs() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _preferences.removeListener(_handlePreferencesChanged);
    _cancelScheduledSyncs();
    _foregroundTimer?.cancel();
    _backupService.dispose();
    _syncService.dispose();
    super.dispose();
  }
}

class WebDavAutoSyncScope extends InheritedNotifier<WebDavAutoSyncCoordinator> {
  const WebDavAutoSyncScope({
    super.key,
    required WebDavAutoSyncCoordinator coordinator,
    required super.child,
  }) : super(notifier: coordinator);

  static WebDavAutoSyncCoordinator of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<WebDavAutoSyncScope>();
    assert(scope?.notifier != null, 'WebDavAutoSyncScope is missing.');
    return scope!.notifier!;
  }
}
