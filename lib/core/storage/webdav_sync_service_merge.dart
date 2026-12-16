part of 'webdav_sync_service.dart';

extension _WebDavMerge on WebDavSyncService {
  _MergeResult _mergeStates(
    Map<String, dynamic> base,
    Map<String, dynamic> local,
    Map<String, dynamic> remote, {
    required Map<String, WebDavSyncConflictChoice>? conflictChoices,
  }) {
    final keys = AppPreferences.syncPreferenceKeys.toList()..sort();
    final result = <String, dynamic>{};
    final conflicts = <String>{};
    for (final key in keys) {
      final baseValue = base[key];
      final localValue = local[key];
      final remoteValue = remote[key];
      if (_jsonEquals(localValue, baseValue)) {
        result[key] = remoteValue;
      } else if (_jsonEquals(remoteValue, baseValue) ||
          _jsonEquals(localValue, remoteValue)) {
        result[key] = localValue;
      } else {
        conflicts.add(key);
        result[key] = conflictChoices?[key] == WebDavSyncConflictChoice.cloud
            ? remoteValue
            : localValue;
      }
    }
    return _MergeResult(state: result, conflicts: conflicts);
  }
}
