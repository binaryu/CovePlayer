class CrashReport {
  static const schemaVersion = 1;

  CrashReport({
    required this.id,
    required this.occurredAt,
    required this.source,
    required this.fatal,
    required this.exceptionType,
    required this.message,
    required this.stackTrace,
    required this.appVersion,
    required this.platform,
    required this.platformVersion,
    required this.deviceModel,
    this.engine,
    this.playMethod,
    this.breadcrumbs = const [],
  });

  final String id;
  final DateTime occurredAt;
  final CrashReportSource source;
  final bool fatal;
  final String exceptionType;
  final String message;
  final String stackTrace;
  final String appVersion;
  final String platform;
  final String platformVersion;
  final String deviceModel;
  final String? engine;
  final String? playMethod;
  final List<CrashBreadcrumb> breadcrumbs;

  Map<String, Object?> toJson() => {
    'schemaVersion': schemaVersion,
    'id': id,
    'occurredAt': occurredAt.toUtc().toIso8601String(),
    'source': source.name,
    'fatal': fatal,
    'exceptionType': exceptionType,
    'message': message,
    'stackTrace': stackTrace,
    'appVersion': appVersion,
    'platform': platform,
    'platformVersion': platformVersion,
    'deviceModel': deviceModel,
    if (engine != null) 'engine': engine,
    if (playMethod != null) 'playMethod': playMethod,
    'breadcrumbs': breadcrumbs.map((value) => value.toJson()).toList(),
  };

  factory CrashReport.fromJson(Map<String, dynamic> json) {
    if (json['schemaVersion'] != schemaVersion) throw const FormatException();
    final id = json['id'];
    final occurredAt = DateTime.tryParse(json['occurredAt'] as String? ?? '');
    final source = CrashReportSource.parse(json['source']);
    final breadcrumbsJson = json['breadcrumbs'];
    if (id is! String ||
        !RegExp(r'^[0-9A-Za-z_-]{1,96}$').hasMatch(id) ||
        occurredAt == null ||
        source == null ||
        json['fatal'] is! bool ||
        breadcrumbsJson is! List ||
        breadcrumbsJson.length > 24) {
      throw const FormatException();
    }

    String requiredText(String key, int maximumLength) {
      final value = json[key];
      if (value is! String || value.length > maximumLength) {
        throw const FormatException();
      }
      return value;
    }

    String? optionalText(String key, int maximumLength) {
      final value = json[key];
      if (value == null) return null;
      if (value is! String || value.length > maximumLength) {
        throw const FormatException();
      }
      return value;
    }

    return CrashReport(
      id: id,
      occurredAt: occurredAt.toUtc(),
      source: source,
      fatal: json['fatal'] as bool,
      exceptionType: CrashSanitizer.technicalValue(
        requiredText('exceptionType', 120),
        fallback: 'UnknownError',
      ),
      message: CrashSanitizer.redact(
        requiredText('message', CrashSanitizer.maximumMessageLength),
      ),
      stackTrace: CrashSanitizer.redact(
        requiredText('stackTrace', CrashSanitizer.maximumStackLength),
        maximumLength: CrashSanitizer.maximumStackLength,
        emptyFallback: '',
      ),
      appVersion: CrashSanitizer.technicalValue(
        requiredText('appVersion', 64),
        fallback: 'Unknown',
        maximumLength: 64,
      ),
      platform: CrashSanitizer.technicalValue(
        requiredText('platform', 32),
        fallback: 'Unknown',
        maximumLength: 32,
      ),
      platformVersion: CrashSanitizer.technicalValue(
        requiredText('platformVersion', 160),
        fallback: 'Unknown',
        maximumLength: 160,
      ),
      deviceModel: CrashSanitizer.technicalValue(
        requiredText('deviceModel', 120),
        fallback: 'Unknown',
        maximumLength: 120,
      ),
      engine: _safeOptionalTechnicalValue(optionalText('engine', 32)),
      playMethod: _safeOptionalTechnicalValue(optionalText('playMethod', 32)),
      breadcrumbs: breadcrumbsJson
          .map((value) => CrashBreadcrumb.fromJson(value))
          .toList(growable: false),
    );
  }

  static String? _safeOptionalTechnicalValue(String? value) {
    if (value == null) return null;
    return CrashSanitizer.technicalValue(value, fallback: 'Unknown');
  }

  String toPlainText() => [
    'CovePlayer crash report',
    'Report ID: $id',
    'Occurred at: ${occurredAt.toUtc().toIso8601String()}',
    'App version: $appVersion',
    'Platform: $platform $platformVersion',
    'Device: $deviceModel',
    'Source: ${source.name}',
    'Fatal: $fatal',
    'Exception: $exceptionType',
    if (engine != null) 'Engine: $engine',
    if (playMethod != null) 'Play method: $playMethod',
    'Message: $message',
    'Recent stages:',
    if (breadcrumbs.isEmpty)
      'none'
    else
      ...breadcrumbs.map((value) => value.toPlainText()),
    'Stack trace:',
    if (stackTrace.isEmpty) 'Unavailable' else stackTrace,
    'Privacy: server addresses, media details, URLs, headers, tokens, passwords, cookies, and user paths are excluded.',
  ].join('\n');
}

enum CrashReportSource {
  flutterFramework,
  platformDispatcher,
  zone,
  androidUncaught,
  androidExitReason,
  windowsExitReason;

  static CrashReportSource? parse(Object? value) {
    if (value is! String) return null;
    for (final source in values) {
      if (source.name == value) return source;
    }
    return null;
  }
}

enum CrashBreadcrumbKind {
  appStarted,
  appReady,
  playerOpened,
  playerReady,
  playerBuffering,
  playerRetrying,
  playerClosed,
  settingsOpened,
}

class CrashBreadcrumb {
  const CrashBreadcrumb({required this.kind, required this.occurredAt});

  final CrashBreadcrumbKind kind;
  final DateTime occurredAt;

  Map<String, Object> toJson() => {
    'kind': kind.name,
    'occurredAt': occurredAt.toUtc().toIso8601String(),
  };

  factory CrashBreadcrumb.fromJson(Object? value) {
    if (value is! Map) throw const FormatException();
    final kindName = value['kind'];
    final occurredAt = DateTime.tryParse(value['occurredAt'] as String? ?? '');
    CrashBreadcrumbKind? kind;
    for (final candidate in CrashBreadcrumbKind.values) {
      if (candidate.name == kindName) kind = candidate;
    }
    if (kind == null || occurredAt == null) throw const FormatException();
    return CrashBreadcrumb(kind: kind, occurredAt: occurredAt.toUtc());
  }

  String toPlainText() =>
      '${occurredAt.toUtc().toIso8601String()} ${kind.name}';
}

class CrashSanitizer {
  static const maximumMessageLength = 1024;
  static const maximumStackLength = 16000;

  static String redact(
    String raw, {
    int maximumLength = maximumMessageLength,
    Iterable<String> sensitiveValues = const [],
    String emptyFallback = 'Unavailable',
  }) {
    var value = raw.replaceAll('\u0000', '').trim();
    if (value.isEmpty) return emptyFallback;

    final literals =
        sensitiveValues
            .map((item) => item.trim())
            .where((item) => item.length >= 3)
            .toSet()
            .toList()
          ..sort((left, right) => right.length.compareTo(left.length));
    for (final literal in literals) {
      value = value.replaceAll(literal, '<redacted>');
    }

    value = value.replaceAllMapped(
      RegExp(
        r'''(?:["'])?\b(cookie|set-cookie|authorization|proxy-authorization|x-emby-token)(?:["'])?\s*[:=]\s*(?:"[^"]*"|'[^']*'|[^\s,;]+)''',
        caseSensitive: false,
      ),
      (match) => '${match.group(1)}=<redacted>',
    );
    value = value.replaceAllMapped(
      RegExp(r'''[a-z][a-z0-9+.-]*://[^\s'"<>]+''', caseSensitive: false),
      (_) => '<url>',
    );
    value = value.replaceAllMapped(
      RegExp(
        r'''\b(api[_-]?key|access[_-]?token|token|password|passwd|authorization|x[_-]?api[_-]?key|x-emby-token)\b\s*[:=]\s*(?:(?:bearer|basic)\s+)?(?:["'])?[^\s,'";]+''',
        caseSensitive: false,
      ),
      (match) => '${match.group(1)}=<redacted>',
    );
    value = value.replaceAllMapped(
      RegExp(r'\b(bearer|basic)\s+[A-Za-z0-9._~+/=-]+', caseSensitive: false),
      (match) => '${match.group(1)} <redacted>',
    );
    value = value.replaceAll(
      RegExp(
        r'''[A-Za-z]:\\(?:Users|Documents and Settings)\\[^\s]+''',
        caseSensitive: false,
      ),
      '<path>',
    );
    value = value.replaceAll(
      RegExp(r'/(?:Users|home)/[^\s]+', caseSensitive: false),
      '<path>',
    );
    value = value.replaceAll(
      RegExp(
        r'/(?:data|storage|sdcard|mnt|var|tmp)/[^\s)\]}>,]+',
        caseSensitive: false,
      ),
      '<path>',
    );
    value = value.replaceAll(RegExp(r'\b(?:\d{1,3}\.){3}\d{1,3}\b'), '<ip>');
    value = value.replaceAll(
      RegExp(r'\b(?:[A-Za-z0-9-]+\.)+[A-Za-z]{2,63}\b'),
      '<host>',
    );
    value = value.replaceAll(
      RegExp(r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b'),
      '<email>',
    );
    value = value.replaceAllMapped(
      RegExp(r'''(["'])[^\r\n"']{2,}\1'''),
      (_) => '<quoted>',
    );
    value = value.replaceAll(
      RegExp(r'\b[0-9a-f]{24,}\b', caseSensitive: false),
      '<id>',
    );
    value = value.replaceAll(RegExp(r'\b[A-Za-z0-9_-]{40,}\b'), '<opaque>');
    return value.length <= maximumLength
        ? value
        : '${value.substring(0, maximumLength - 3)}...';
  }

  static String technicalValue(
    String? raw, {
    required String fallback,
    int maximumLength = 120,
  }) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty ||
        value.length > maximumLength ||
        !RegExp(r'^[0-9A-Za-z ._+()/-]+$').hasMatch(value)) {
      return fallback;
    }
    return value;
  }
}
