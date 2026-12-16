class ServerSessionFileSnapshot {
  const ServerSessionFileSnapshot({
    required this.encodedServers,
    required this.activeServerId,
  });

  final String? encodedServers;
  final String? activeServerId;
}

ServerSessionFileStore? createServerSessionFileStore() => null;

class ServerSessionFileStore {
  Future<ServerSessionFileSnapshot> read() =>
      throw UnsupportedError('Server session files are unavailable.');

  Future<void> writeServers(String encodedServers) =>
      throw UnsupportedError('Server session files are unavailable.');

  Future<void> writeActiveServerId(String id) =>
      throw UnsupportedError('Server session files are unavailable.');
}
