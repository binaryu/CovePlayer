enum NetworkDiagnosticStatus { running, succeeded, failed, unsupported }

enum NetworkDiagnosticStage {
  network,
  resolution,
  connection,
  authentication,
  media,
}

class NetworkDiagnosticResult {
  const NetworkDiagnosticResult({
    required this.stage,
    required this.status,
    required this.message,
    this.elapsed,
  });

  final NetworkDiagnosticStage stage;
  final NetworkDiagnosticStatus status;
  final String message;
  final Duration? elapsed;
}
