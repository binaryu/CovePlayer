import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';

const _linuxStorageFileName = 'cove_private_storage.json';
const _linuxStorageSchemaVersion = 1;

/// Uses the host Secret Service (`libsecret`) when available and transparently
/// falls back to a mode-0600 private JSON file in the app data directory when
/// no unlocked keyring / D-Bus session exists (common in minimal WMs & headless
/// environments).
class CoveLinuxResilientStorage extends FlutterSecureStoragePlatform {
  CoveLinuxResilientStorage({
    required this.primary,
    required Future<Directory> dataDirectory,
    bool forceFallback = false,
  }) : _fallback = _LinuxPrivateFileStorage(dataDirectory),
       _useFallback = forceFallback;

  final FlutterSecureStoragePlatform primary;
  final _LinuxPrivateFileStorage _fallback;
  bool _useFallback;

  bool get usingFallback => _useFallback;

  Future<T> _run<T>(
    Future<T> Function() primaryOp,
    Future<T> Function() fallbackOp,
  ) async {
    if (_useFallback) return fallbackOp();
    try {
      return await primaryOp();
    } on PlatformException {
      _useFallback = true;
      return fallbackOp();
    } on MissingPluginException {
      _useFallback = true;
      return fallbackOp();
    }
  }

  @override
  Future<bool> containsKey({
    required String key,
    required Map<String, String> options,
  }) => _run(
    () => primary.containsKey(key: key, options: options),
    () => _fallback.containsKey(key),
  );

  @override
  Future<void> delete({
    required String key,
    required Map<String, String> options,
  }) => _run(
    () => primary.delete(key: key, options: options),
    () => _fallback.delete(key),
  );

  @override
  Future<void> deleteAll({required Map<String, String> options}) => _run(
    () => primary.deleteAll(options: options),
    _fallback.deleteAll,
  );

  @override
  Future<String?> read({
    required String key,
    required Map<String, String> options,
  }) => _run(
    () => primary.read(key: key, options: options),
    () => _fallback.read(key),
  );

  @override
  Future<Map<String, String>> readAll({required Map<String, String> options}) =>
      _run(
        () => primary.readAll(options: options),
        _fallback.readAll,
      );

  @override
  Future<void> write({
    required String key,
    required String value,
    required Map<String, String> options,
  }) => _run(
    () => primary.write(key: key, value: value, options: options),
    () => _fallback.write(key, value),
  );
}

class _LinuxPrivateFileStorage {
  _LinuxPrivateFileStorage(Future<Directory> dataDirectory)
    : _file = dataDirectory.then(
        (directory) => File(
          '${directory.path}${Platform.pathSeparator}$_linuxStorageFileName',
        ),
      );

  final Future<File> _file;
  final _lock = _StorageLock();

  Future<bool> containsKey(String key) =>
      _lock.run(() async => (await _load()).containsKey(key));

  Future<void> delete(String key) => _lock.run(() async {
    final values = await _load();
    if (values.remove(key) == null) return;
    await _save(values);
  });

  Future<void> deleteAll() => _lock.run(() async {
    final file = await _file;
    if (await file.exists()) await file.delete();
  });

  Future<String?> read(String key) =>
      _lock.run(() async => (await _load())[key]);

  Future<Map<String, String>> readAll() => _lock.run(_load);

  Future<void> write(String key, String value) => _lock.run(() async {
    final values = await _load();
    values[key] = value;
    await _save(values);
  });

  Future<Map<String, String>> _load() async {
    final file = await _file;
    if (!await file.exists()) return {};
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map ||
          decoded['schemaVersion'] != _linuxStorageSchemaVersion) {
        return {};
      }
      final values = decoded['values'];
      if (values is! Map) return {};
      return {
        for (final entry in values.entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
      };
    } on FormatException {
      return {};
    }
  }

  Future<void> _save(Map<String, String> values) async {
    final file = await _file;
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(
      jsonEncode({
        'schemaVersion': _linuxStorageSchemaVersion,
        'values': values,
      }),
      flush: true,
    );
    await _restrictPermissions(temporary.path);
    await temporary.rename(file.path);
    await _restrictPermissions(file.path);
  }

  Future<void> _restrictPermissions(String path) async {
    try {
      await Process.run('chmod', ['600', path]);
    } on Object {
      // Best effort on platforms/filesystems without POSIX chmod.
    }
  }
}

class _StorageLock {
  Future<void> _tail = Future<void>.value();

  Future<T> run<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    final previous = _tail;
    _tail = completer.future.then((_) {}, onError: (Object _) {});
    previous.whenComplete(() async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }
}
