import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'app_data_directory.dart';

class ServerSessionFileSnapshot {
  const ServerSessionFileSnapshot({
    required this.encodedServers,
    required this.activeServerId,
  });

  const ServerSessionFileSnapshot.empty()
    : encodedServers = null,
      activeServerId = null;

  final String? encodedServers;
  final String? activeServerId;
}

ServerSessionFileStore? createServerSessionFileStore() =>
    Platform.isAndroid ? ServerSessionFileStore() : null;

/// Stores Android server sessions in the app-private, non-backed-up data area.
class ServerSessionFileStore {
  ServerSessionFileStore({AppDataDirectory? dataDirectory})
    : _dataDirectory = dataDirectory ?? AppDataDirectory.shared;

  static const _schemaVersion = 2;
  static const _fileName = 'server_sessions_v2.json';

  final AppDataDirectory _dataDirectory;
  final _lock = _AsyncLock();

  Future<ServerSessionFileSnapshot> read() => _lock.run(_read);

  Future<void> writeServers(String encodedServers) => _lock.run(() async {
    final current = await _read();
    await _write(
      ServerSessionFileSnapshot(
        encodedServers: encodedServers,
        activeServerId: current.activeServerId,
      ),
    );
  });

  Future<void> writeActiveServerId(String id) => _lock.run(() async {
    final current = await _read();
    await _write(
      ServerSessionFileSnapshot(
        encodedServers: current.encodedServers,
        activeServerId: id,
      ),
    );
  });

  Future<ServerSessionFileSnapshot> _read() async {
    final file = await _file();
    if (!await file.exists()) return const ServerSessionFileSnapshot.empty();
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map || decoded['schemaVersion'] != _schemaVersion) {
      throw const FormatException('Unsupported server session document.');
    }
    final encodedServers = decoded['servers'];
    final activeServerId = decoded['activeServerId'];
    if (encodedServers != null && encodedServers is! String) {
      throw const FormatException('Invalid server session list.');
    }
    if (activeServerId != null && activeServerId is! String) {
      throw const FormatException('Invalid active server ID.');
    }
    return ServerSessionFileSnapshot(
      encodedServers: encodedServers as String?,
      activeServerId: activeServerId as String?,
    );
  }

  Future<void> _write(ServerSessionFileSnapshot snapshot) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(
      jsonEncode({
        'schemaVersion': _schemaVersion,
        'servers': snapshot.encodedServers,
        'activeServerId': snapshot.activeServerId,
      }),
      flush: true,
    );
    await temporary.rename(file.path);
  }

  Future<File> _file() async {
    final directory = await _dataDirectory.applicationSupportDirectory();
    return File('${directory.path}${Platform.pathSeparator}$_fileName');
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
