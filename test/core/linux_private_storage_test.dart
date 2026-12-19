import 'dart:io';

import 'package:cove_player/core/storage/linux_private_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';

class _UnavailableSecretService extends FlutterSecureStoragePlatform {
  Never _fail() => throw PlatformException(
    code: 'libsecret_unavailable',
    message: 'Secret Service not reachable',
  );

  @override
  Future<bool> containsKey({
    required String key,
    required Map<String, String> options,
  }) async => _fail();

  @override
  Future<void> delete({
    required String key,
    required Map<String, String> options,
  }) async => _fail();

  @override
  Future<void> deleteAll({required Map<String, String> options}) async =>
      _fail();

  @override
  Future<String?> read({
    required String key,
    required Map<String, String> options,
  }) async => _fail();

  @override
  Future<Map<String, String>> readAll({
    required Map<String, String> options,
  }) async => _fail();

  @override
  Future<void> write({
    required String key,
    required String value,
    required Map<String, String> options,
  }) async => _fail();
}

void main() {
  test('CoveLinuxResilientStorage falls back and persists across reloads', () async {
    final tempDir = await Directory.systemTemp.createTemp('cove_linux_store_');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    final storage = CoveLinuxResilientStorage(
      primary: _UnavailableSecretService(),
      dataDirectory: Future.value(tempDir),
    );
    expect(storage.usingFallback, isFalse);

    await storage.write(key: 'token', value: 'secret-1', options: const {});
    expect(storage.usingFallback, isTrue);
    expect(await storage.containsKey(key: 'token', options: const {}), isTrue);
    expect(await storage.read(key: 'token', options: const {}), 'secret-1');
    expect(await storage.readAll(options: const {}), {'token': 'secret-1'});

    final reloaded = CoveLinuxResilientStorage(
      primary: _UnavailableSecretService(),
      dataDirectory: Future.value(tempDir),
      forceFallback: true,
    );
    expect(await reloaded.read(key: 'token', options: const {}), 'secret-1');

    await reloaded.delete(key: 'token', options: const {});
    expect(await reloaded.containsKey(key: 'token', options: const {}), isFalse);

    await reloaded.write(key: 'k1', value: 'v1', options: const {});
    await reloaded.deleteAll(options: const {});
    expect(await reloaded.readAll(options: const {}), isEmpty);
  });
}
