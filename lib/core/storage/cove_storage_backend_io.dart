import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:win32/win32.dart';

import 'app_data_directory.dart';
import 'linux_private_storage.dart';

const _secureStorageFileName = 'flutter_secure_storage.dat';
const _androidStorageFileName = 'cove_private_storage.json';
const _androidStorageSchemaVersion = 1;

void installCoveStorageBackend() {
  final appDataDirectory = AppDataDirectory.shared;
  if (Platform.isAndroid) {
    FlutterSecureStoragePlatform.instance = CoveAndroidPrivateStorage(
      appDataDirectory.applicationSupportDirectory(),
    );
    return;
  }
  if (Platform.isLinux) {
    if (appDataDirectory.portableRequested) {
      final dataDirectory =
          appDataDirectory.portableRoot!.applicationSupportDirectory;
      dataDirectory.createSync(recursive: true);
      FlutterSecureStoragePlatform.instance = CoveLinuxResilientStorage(
        primary: FlutterSecureStoragePlatform.instance,
        dataDirectory: Future.value(dataDirectory),
        forceFallback: true,
      );
      return;
    }
    FlutterSecureStoragePlatform.instance = CoveLinuxResilientStorage(
      primary: FlutterSecureStoragePlatform.instance,
      dataDirectory: appDataDirectory.applicationSupportDirectory(),
    );
    return;
  }
  if (!Platform.isWindows || !appDataDirectory.portableRequested) return;

  final dataDirectory =
      appDataDirectory.portableRoot!.applicationSupportDirectory;
  dataDirectory.createSync(recursive: true);
  FlutterSecureStoragePlatform.instance = CovePortableSecureStorage(
    dataDirectory,
  );
}

/// Stores Android values in the app-private, non-backed-up data directory.
class CoveAndroidPrivateStorage extends FlutterSecureStoragePlatform {
  CoveAndroidPrivateStorage(Future<Directory> dataDirectory)
    : _file = dataDirectory.then(
        (directory) => File(
          '${directory.path}${Platform.pathSeparator}$_androidStorageFileName',
        ),
      );

  final Future<File> _file;
  final _lock = _AsyncLock();

  @override
  Future<bool> containsKey({
    required String key,
    required Map<String, String> options,
  }) => _lock.run(() async => (await _load()).containsKey(key));

  @override
  Future<void> delete({
    required String key,
    required Map<String, String> options,
  }) => _lock.run(() async {
    final values = await _load();
    if (values.remove(key) == null) return;
    await _save(values);
  });

  @override
  Future<void> deleteAll({required Map<String, String> options}) =>
      _lock.run(() async {
        final file = await _file;
        if (await file.exists()) await file.delete();
      });

  @override
  Future<String?> read({
    required String key,
    required Map<String, String> options,
  }) => _lock.run(() async => (await _load())[key]);

  @override
  Future<Map<String, String>> readAll({required Map<String, String> options}) =>
      _lock.run(_load);

  @override
  Future<void> write({
    required String key,
    required String value,
    required Map<String, String> options,
  }) => _lock.run(() async {
    final values = await _load();
    values[key] = value;
    await _save(values);
  });

  Future<Map<String, String>> _load() async {
    final file = await _file;
    if (!await file.exists()) return {};
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map ||
        decoded['schemaVersion'] != _androidStorageSchemaVersion) {
      throw const FormatException('Unsupported private storage document.');
    }
    final values = decoded['values'];
    if (values is! Map) {
      throw const FormatException('Invalid private storage values.');
    }
    return {
      for (final entry in values.entries)
        if (entry.key is String && entry.value is String)
          entry.key as String: entry.value as String,
    };
  }

  Future<void> _save(Map<String, String> values) async {
    final file = await _file;
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(
      jsonEncode({
        'schemaVersion': _androidStorageSchemaVersion,
        'values': values,
      }),
      flush: true,
    );
    await temporary.rename(file.path);
  }
}

/// Stores the same string map as flutter_secure_storage, but beside the
/// executable so a portable package cannot see the installed app's storage.
class CovePortableSecureStorage extends FlutterSecureStoragePlatform {
  CovePortableSecureStorage(Directory dataDirectory)
    : _file = File(
        '${dataDirectory.path}${Platform.pathSeparator}$_secureStorageFileName',
      );

  final File _file;
  final _lock = _AsyncLock();

  @override
  Future<bool> containsKey({
    required String key,
    required Map<String, String> options,
  }) => _lock.run(() async => (await _load()).containsKey(key));

  @override
  Future<void> delete({
    required String key,
    required Map<String, String> options,
  }) => _lock.run(() async {
    final values = await _load();
    if (!values.containsKey(key)) return;
    values.remove(key);
    await _save(values);
  });

  @override
  Future<void> deleteAll({required Map<String, String> options}) =>
      _lock.run(() async {
        if (await _file.exists()) await _file.delete();
      });

  @override
  Future<String?> read({
    required String key,
    required Map<String, String> options,
  }) => _lock.run(() async => (await _load())[key]);

  @override
  Future<Map<String, String>> readAll({required Map<String, String> options}) =>
      _lock.run(_load);

  @override
  Future<void> write({
    required String key,
    required String value,
    required Map<String, String> options,
  }) => _lock.run(() async {
    final values = await _load();
    values[key] = value;
    await _save(values);
  });

  Future<Map<String, String>> _load() async {
    if (!await _file.exists()) return {};

    final encrypted = await _file.readAsBytes();
    try {
      final plainText = _unprotect(encrypted);
      final decoded = jsonDecode(plainText);
      if (decoded is! Map) {
        throw const FormatException('Secure storage JSON is not an object.');
      }
      return {
        for (final entry in decoded.entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
      };
    } on FormatException {
      await _deleteCorruptFile();
      rethrow;
    } on WindowsException {
      await _deleteCorruptFile();
      rethrow;
    }
  }

  Future<void> _save(Map<String, String> values) async {
    final plainText = Uint8List.fromList(utf8.encode(jsonEncode(values)));
    final encrypted = _protect(plainText);
    await _file.parent.create(recursive: true);

    final temporary = File('${_file.path}.tmp');
    await temporary.writeAsBytes(encrypted, flush: true);
    if (await _file.exists()) await _file.delete();
    await temporary.rename(_file.path);
  }

  Future<void> _deleteCorruptFile() async {
    try {
      if (await _file.exists()) await _file.delete();
    } on FileSystemException {
      // Preserve the decryption or parsing error if cleanup cannot finish.
    }
  }
}

class _AsyncLock {
  Future<void> _last = Future<void>.value();

  Future<T> run<T>(Future<T> Function() operation) {
    final next = _last.then((_) => operation());
    _last = next.then<void>((_) {}, onError: (_) {});
    return next;
  }
}

Uint8List _protect(Uint8List plainText) => using((arena) {
  final input = arena<Uint8>(plainText.length);
  input.asTypedList(plainText.length).setAll(0, plainText);
  final inputBlob = arena.allocate<CRYPT_INTEGER_BLOB>(
    sizeOf<CRYPT_INTEGER_BLOB>(),
  );
  inputBlob.ref
    ..cbData = plainText.length
    ..pbData = input;
  final outputBlob = arena.allocate<CRYPT_INTEGER_BLOB>(
    sizeOf<CRYPT_INTEGER_BLOB>(),
  );
  final result = CryptProtectData(inputBlob, null, null, null, 0, outputBlob);
  if (!result.value) {
    throw WindowsException(
      result.error.toHRESULT(),
      message: 'CryptProtectData failed',
    );
  }
  if (outputBlob.ref.pbData.address == 0) {
    throw WindowsException(
      ERROR_OUTOFMEMORY.toHRESULT(),
      message: 'CryptProtectData returned no data',
    );
  }
  try {
    return Uint8List.fromList(
      outputBlob.ref.pbData.asTypedList(outputBlob.ref.cbData),
    );
  } finally {
    LocalFree(HLOCAL(outputBlob.ref.pbData.cast()));
  }
});

String _unprotect(Uint8List encrypted) => using((arena) {
  final input = arena<Uint8>(encrypted.length);
  input.asTypedList(encrypted.length).setAll(0, encrypted);
  final inputBlob = arena.allocate<CRYPT_INTEGER_BLOB>(
    sizeOf<CRYPT_INTEGER_BLOB>(),
  );
  inputBlob.ref
    ..cbData = encrypted.length
    ..pbData = input;
  final outputBlob = arena.allocate<CRYPT_INTEGER_BLOB>(
    sizeOf<CRYPT_INTEGER_BLOB>(),
  );
  final result = CryptUnprotectData(inputBlob, null, null, null, 0, outputBlob);
  if (!result.value) {
    throw WindowsException(
      result.error.toHRESULT(),
      message: 'CryptUnprotectData failed',
    );
  }
  if (outputBlob.ref.pbData.address == 0) {
    throw WindowsException(
      ERROR_OUTOFMEMORY.toHRESULT(),
      message: 'CryptUnprotectData returned no data',
    );
  }
  try {
    return utf8.decode(
      outputBlob.ref.pbData.asTypedList(outputBlob.ref.cbData),
    );
  } finally {
    LocalFree(HLOCAL(outputBlob.ref.pbData.cast()));
  }
});
