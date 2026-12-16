import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/storage/cove_secure_storage.dart';

class WindowsExternalMpvConfig {
  WindowsExternalMpvConfig({
    required String executablePath,
    Iterable<String> arguments = const [],
  }) : executablePath = _normalizeExecutablePath(executablePath),
       arguments = normalizeArguments(arguments);

  static const empty = WindowsExternalMpvConfig._('', <String>[]);

  const WindowsExternalMpvConfig._(this.executablePath, this.arguments);

  static const reservedOptionNames = <String>{
    'force-window',
    'idle',
    'input-ipc-server',
    'keep-open',
    'pause',
    'start',
    'sub-file',
    'sub-files',
    'title',
    'user-agent',
    'tls-verify',
    'http-header-fields',
  };

  final String executablePath;
  final List<String> arguments;

  bool get isConfigured => executablePath.isNotEmpty;

  static List<String> normalizeArguments(Iterable<String> values) {
    final result = <String>[];
    for (final raw in values) {
      final value = raw.trim();
      if (value.isEmpty) continue;
      if (result.length >= 128) {
        throw const FormatException('mpv 自定义参数不能超过 128 项');
      }
      if (value.length > 2048 ||
          value.contains('\u0000') ||
          value.contains('\n') ||
          value.contains('\r')) {
        throw const FormatException('mpv 参数包含无效字符或长度超过限制');
      }
      final match = RegExp(
        r'^--([A-Za-z0-9][A-Za-z0-9_-]*)(?:=.*)?$',
      ).firstMatch(value);
      if (match == null) {
        throw FormatException('mpv 参数必须使用单独一行的 --名称=值 格式：$value');
      }
      final optionName = match.group(1)!.toLowerCase().replaceAll('_', '-');
      if (reservedOptionNames.contains(optionName)) {
        throw FormatException('参数 --$optionName 由 CovePlayer 管理，不能覆盖');
      }
      result.add(value);
    }
    return List<String>.unmodifiable(result);
  }

  static String _normalizeExecutablePath(String value) {
    final normalized = value.trim();
    if (normalized.length > 32767 ||
        normalized.contains('\u0000') ||
        normalized.contains('\n') ||
        normalized.contains('\r')) {
      throw const FormatException('mpv 可执行文件路径无效');
    }
    return normalized;
  }
}

/// Stores machine-local mpv integration settings outside AppPreferences.
///
/// These keys are deliberately absent from local backups and WebDAV sync.
class WindowsExternalMpvConfigStore extends ChangeNotifier {
  WindowsExternalMpvConfigStore({FlutterSecureStorage? storage})
    : _storage = storage ?? coveSecureStorage;

  static final shared = WindowsExternalMpvConfigStore();

  static const _executablePathKey = 'windows_external_mpv_executable_path';
  static const _argumentsKey = 'windows_external_mpv_arguments';

  final FlutterSecureStorage _storage;
  WindowsExternalMpvConfig _config = WindowsExternalMpvConfig.empty;
  Future<void>? _restoreFuture;

  WindowsExternalMpvConfig get config => _config;
  bool get isConfigured => _config.isConfigured;

  Future<void> restore() => _restoreFuture ??= _restore();

  Future<void> _restore() async {
    final values = await Future.wait([
      _storage.read(key: _executablePathKey),
      _storage.read(key: _argumentsKey),
    ]);
    var arguments = const <String>[];
    try {
      final decoded = jsonDecode(values[1] ?? '[]');
      if (decoded is List<dynamic> &&
          decoded.every((value) => value is String)) {
        arguments = WindowsExternalMpvConfig.normalizeArguments(
          decoded.cast<String>(),
        );
      }
    } on Object {
      arguments = const <String>[];
    }
    try {
      _config = WindowsExternalMpvConfig(
        executablePath: values[0] ?? '',
        arguments: arguments,
      );
    } on FormatException {
      _config = WindowsExternalMpvConfig.empty;
    }
    notifyListeners();
  }

  Future<void> setExecutablePath(String value) async {
    await restore();
    final next = WindowsExternalMpvConfig(
      executablePath: value,
      arguments: _config.arguments,
    );
    if (next.executablePath == _config.executablePath) return;
    _config = next;
    notifyListeners();
    if (next.executablePath.isEmpty) {
      await _storage.delete(key: _executablePathKey);
    } else {
      await _storage.write(key: _executablePathKey, value: next.executablePath);
    }
  }

  Future<void> setArguments(Iterable<String> values) async {
    await restore();
    final next = WindowsExternalMpvConfig(
      executablePath: _config.executablePath,
      arguments: values,
    );
    if (listEquals(next.arguments, _config.arguments)) return;
    _config = next;
    notifyListeners();
    await _storage.write(key: _argumentsKey, value: jsonEncode(next.arguments));
  }
}
