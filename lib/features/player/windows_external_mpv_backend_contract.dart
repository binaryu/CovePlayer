import '../../core/network/cove_user_agent.dart';
import 'windows_external_mpv_config.dart';

class WindowsExternalMpvLaunchSpec {
  const WindowsExternalMpvLaunchSpec({
    required this.config,
    required this.source,
    required this.title,
    required this.startPosition,
    required this.ignoreInvalidCertificates,
    this.mediaHeaders = const {},
    this.assContents,
  });

  final WindowsExternalMpvConfig config;
  final Uri source;
  final String title;
  final Duration startPosition;
  final bool ignoreInvalidCertificates;
  final Map<String, String> mediaHeaders;
  final String? assContents;
}

abstract interface class WindowsExternalMpvManagedProcess {
  int get pid;
  Stream<Map<String, Object?>> get events;
  Future<int> get exitCode;

  Future<void> send(Map<String, Object?> message);

  /// Disconnects CovePlayer from mpv without terminating the child process.
  Future<void> disconnect();
}

abstract interface class WindowsExternalMpvBackend {
  Future<void> cleanupStaleSessions();

  Future<WindowsExternalMpvManagedProcess> launch(
    WindowsExternalMpvLaunchSpec spec,
  );
}

class WindowsExternalMpvBackendException implements Exception {
  const WindowsExternalMpvBackendException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract final class WindowsExternalMpvArguments {
  static List<String> build({
    required WindowsExternalMpvLaunchSpec spec,
    required String pipePath,
    String? assPath,
  }) {
    final title = spec.title
        .replaceAll('\u0000', '')
        .replaceAll(RegExp(r'[\r\n]+'), ' ')
        .trim();
    final seconds = spec.startPosition.inMilliseconds <= 0
        ? '0'
        : (spec.startPosition.inMilliseconds / 1000).toStringAsFixed(3);
    final httpHeaderFields = _httpHeaderFields(spec.mediaHeaders);
    return List<String>.unmodifiable([
      ...spec.config.arguments,
      '--user-agent=$covePlayerUserAgent',
      if (httpHeaderFields.isNotEmpty) '--http-header-fields=$httpHeaderFields',
      if (spec.ignoreInvalidCertificates) '--tls-verify=no',
      '--force-window=yes',
      '--idle=no',
      '--keep-open=no',
      '--input-ipc-server=$pipePath',
      '--pause=yes',
      '--start=$seconds',
      if (title.isNotEmpty)
        '--title=${title.length > 256 ? title.substring(0, 256) : title}',
      if (assPath != null && assPath.isNotEmpty) '--sub-file=$assPath',
      '--',
      spec.source.toString(),
    ]);
  }

  static String _httpHeaderFields(Map<String, String> headers) => headers.entries
      .where(
        (entry) =>
            entry.key.trim().isNotEmpty &&
            entry.key.toLowerCase() != 'user-agent' &&
            !entry.key.contains(RegExp(r'[\r\n:]')) &&
            !entry.value.contains(RegExp(r'[\r\n]')),
      )
      .map((entry) => '${entry.key.trim()}: ${entry.value.trim()}')
      .join(',');
}
