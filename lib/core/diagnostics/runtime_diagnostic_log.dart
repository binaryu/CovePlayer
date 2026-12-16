import 'dart:async';

import 'package:flutter/foundation.dart';

import 'crash_report.dart';

enum RuntimeDiagnosticLevel { info, warning, error }

enum RuntimeDiagnosticCategory { app, network, playback, library, platform }

class RuntimeDiagnosticEvent {
  const RuntimeDiagnosticEvent({
    required this.occurredAt,
    required this.level,
    required this.category,
    required this.event,
    required this.fields,
  });

  final DateTime occurredAt;
  final RuntimeDiagnosticLevel level;
  final RuntimeDiagnosticCategory category;
  final String event;
  final Map<String, String> fields;

  String toPlainText() {
    final details = fields.entries
        .map((entry) => '${entry.key}=${entry.value}')
        .join(' ');
    final suffix = details.isEmpty ? '' : ' $details';
    return '${occurredAt.toUtc().toIso8601String()} '
        '${level.name.toUpperCase()} [${category.name}] $event$suffix';
  }
}

/// Bounded, explicitly exportable application diagnostics.
///
/// Error and warning events are always retained. Successful network details
/// are marked verbose and are retained only while the user has enabled the
/// temporary enhanced logging mode. No event is written to disk automatically.
class RuntimeDiagnosticLog extends ChangeNotifier {
  RuntimeDiagnosticLog({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static final instance = RuntimeDiagnosticLog();

  static const maximumEvents = 256;
  static const enhancedDuration = Duration(minutes: 15);

  final DateTime Function() _clock;
  final List<RuntimeDiagnosticEvent> _events = [];
  Timer? _enhancedTimer;
  DateTime? _enhancedUntil;

  List<RuntimeDiagnosticEvent> get events => List.unmodifiable(_events);

  bool get enhancedLogging {
    final until = _enhancedUntil;
    if (until == null) return false;
    if (!_clock().isBefore(until)) {
      _enhancedUntil = null;
      _enhancedTimer?.cancel();
      _enhancedTimer = null;
      return false;
    }
    return true;
  }

  DateTime? get enhancedUntil => enhancedLogging ? _enhancedUntil : null;

  void enableEnhancedLogging({Duration duration = enhancedDuration}) {
    final safeDuration = duration <= Duration.zero
        ? enhancedDuration
        : duration;
    _enhancedUntil = _clock().add(safeDuration);
    _enhancedTimer?.cancel();
    _enhancedTimer = Timer(safeDuration, () {
      _enhancedUntil = null;
      _enhancedTimer = null;
      notifyListeners();
    });
    notifyListeners();
  }

  void disableEnhancedLogging() {
    _enhancedUntil = null;
    _enhancedTimer?.cancel();
    _enhancedTimer = null;
    notifyListeners();
  }

  void record({
    required RuntimeDiagnosticLevel level,
    required RuntimeDiagnosticCategory category,
    required String event,
    Map<String, Object?> fields = const {},
    bool verbose = false,
  }) {
    if (verbose && !enhancedLogging) return;
    final safeEvent = CrashSanitizer.technicalValue(
      event,
      fallback: 'event',
      maximumLength: 64,
    );
    final safeFields = <String, String>{};
    for (final entry in fields.entries) {
      final key = entry.key.trim();
      if (!RegExp(r'^[a-z][a-z0-9_]{0,31}$').hasMatch(key)) continue;
      final value = entry.value;
      if (value == null) continue;
      final safeValue = CrashSanitizer.redact(
        '$value',
        maximumLength: 240,
        emptyFallback: '',
      );
      if (safeValue.isNotEmpty) safeFields[key] = safeValue;
    }
    final item = RuntimeDiagnosticEvent(
      occurredAt: _clock().toUtc(),
      level: level,
      category: category,
      event: safeEvent,
      fields: Map.unmodifiable(safeFields),
    );
    if (kDebugMode) debugPrint('[CovePlayer] ${item.toPlainText()}');
    if (_events.isNotEmpty && _sameEvent(_events.last, item)) return;
    _events.add(item);
    if (_events.length > maximumEvents) {
      final infoIndex = _events.indexWhere(
        (value) => value.level == RuntimeDiagnosticLevel.info,
      );
      _events.removeAt(infoIndex >= 0 ? infoIndex : 0);
    }
    notifyListeners();
  }

  void recordNetwork({
    required String method,
    required String operation,
    int? statusCode,
    Duration? duration,
    Object? error,
  }) {
    final failed =
        error != null ||
        (statusCode != null && (statusCode < 200 || statusCode >= 300));
    record(
      level: failed
          ? RuntimeDiagnosticLevel.warning
          : RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.network,
      event: failed ? 'request_failed' : 'request_succeeded',
      verbose: !failed,
      fields: {
        'method': method.toUpperCase(),
        'operation': operation,
        'status': ?statusCode,
        'elapsed_ms': ?duration?.inMilliseconds,
        'error': ?error,
      },
    );
  }

  void clear() {
    _events.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _enhancedTimer?.cancel();
    _enhancedTimer = null;
    super.dispose();
  }

  String exportPlainText({String title = 'CovePlayer runtime diagnostics'}) {
    final lines = <String>[
      title,
      'Enhanced logging: ${enhancedLogging ? 'enabled' : 'disabled'}',
      'Events: ${_events.length}',
      'Privacy: server addresses, media URLs, headers, tokens, passwords, '
          'cookies, media titles, and response bodies are excluded.',
      'Events:',
      if (_events.isEmpty)
        'none'
      else
        ..._events.map((event) => event.toPlainText()),
    ];
    return lines.join('\n');
  }

  bool _sameEvent(RuntimeDiagnosticEvent left, RuntimeDiagnosticEvent right) =>
      left.level == right.level &&
      left.category == right.category &&
      left.event == right.event &&
      mapEquals(left.fields, right.fields);
}
