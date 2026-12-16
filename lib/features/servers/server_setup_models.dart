import 'server.dart';

enum ServerSetupStatus { idle, waiting, importing, completed, expired, failed }

class ServerSetupResult {
  const ServerSetupResult({
    required this.line,
    required this.url,
    required this.username,
    required this.kind,
    this.error,
  });

  final int line;
  final String url;
  final String username;
  final ServerKind kind;
  final String? error;

  bool get isSuccess => error == null;

  Map<String, Object?> toJson() => {
    'line': line,
    'url': url,
    'username': username,
    'kind': kind.name,
    'ok': isSuccess,
    if (error != null) 'error': error,
  };
}
