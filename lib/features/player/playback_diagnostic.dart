/// A deliberately small, shareable failure snapshot.
///
/// Player errors may originate in a native backend and can therefore contain
/// a stream URL or an authorization header. Keep those values out of the
/// snapshot so an explicitly copied diagnostic is still safe to share.
class PlaybackDiagnostic {
  static const maximumMessageLength = 320;

  static const _knownTranscodingReasons = <String>{
    'containernotsupported',
    'containerbitratenotsupported',
    'containerbitrateexceedslimit',
    'containerbitratelimitexceeded',
    'videocodecnotsupported',
    'videocodecprofileunsupported',
    'videoprofilenotsupported',
    'videolevelnotsupported',
    'videobitdepthnotsupported',
    'videoframeratenotsupported',
    'videorangenotsupported',
    'videobitratenotsupported',
    'videobitrateexceedslimit',
    'refframesnotsupported',
    'anamorphicvideonotsupported',
    'interlacedvideonotsupported',
    'resolutionnotsupported',
    'bitratelimitexceeded',
    'audiocodecnotsupported',
    'audioprofilenotsupported',
    'audiochannelsnotsupported',
    'audiobitratenotsupported',
    'subtitlecodecnotsupported',
  };

  static Set<String> safeTranscodingReasons(Iterable<String> reasons) => reasons
      .map((reason) {
        final normalized = reason.toLowerCase().replaceAll(
          RegExp(r'[_\-\s]'),
          '',
        );
        return _knownTranscodingReasons.contains(normalized)
            ? normalized
            : 'other';
      })
      .toSet();

  const PlaybackDiagnostic._({
    required this.engine,
    required this.playMethod,
    required this.message,
    required this.occurredAt,
    this.category,
    this.failureStage,
  });

  factory PlaybackDiagnostic.capture({
    required String engine,
    required String playMethod,
    required String message,
    String? category,
    String? failureStage,
    DateTime? occurredAt,
    Iterable<String> sensitiveValues = const [],
  }) {
    final normalizedCategory = category?.trim();
    final normalizedFailureStage = failureStage?.trim();
    return PlaybackDiagnostic._(
      engine: redact(engine, sensitiveValues: sensitiveValues),
      playMethod: redact(playMethod, sensitiveValues: sensitiveValues),
      message: redact(message, sensitiveValues: sensitiveValues),
      category: normalizedCategory == null || normalizedCategory.isEmpty
          ? null
          : redact(normalizedCategory, sensitiveValues: sensitiveValues),
      failureStage:
          normalizedFailureStage == null || normalizedFailureStage.isEmpty
          ? null
          : redact(normalizedFailureStage, sensitiveValues: sensitiveValues),
      occurredAt: occurredAt ?? DateTime.now().toUtc(),
    );
  }

  final String engine;
  final String playMethod;
  final String message;
  final String? category;
  final String? failureStage;
  final DateTime occurredAt;

  /// Stable plain text intended for an explicit user-initiated copy action.
  /// It intentionally excludes the media URL, request headers, session IDs,
  /// media IDs, title, and server address.
  String toPlainText() => [
    'CovePlayer playback diagnostics',
    'Occurred at: ${occurredAt.toUtc().toIso8601String()}',
    'Engine: $engine',
    'Play method: $playMethod',
    if (category != null) 'Category: $category',
    if (failureStage != null) 'Failure stage: $failureStage',
    'Message: $message',
  ].join('\n');

  static String redact(
    String raw, {
    Iterable<String> sensitiveValues = const [],
  }) {
    var result = raw.trim();
    if (result.isEmpty) return 'Unknown playback error';

    // Find all ranges in the original text: replacing a hostname first can
    // expose a URL suffix, while replacing a URL first can expose part of a
    // longer sensitive value that contains it.
    final ranges = <(int, int)>[];
    final urlPattern = RegExp(
      r'''[a-z][a-z0-9+.-]*://[^\s'"<>]+''',
      caseSensitive: false,
    );
    for (final match in urlPattern.allMatches(result)) {
      ranges.add((match.start, match.end));
    }
    for (final literal in _redactionLiterals(sensitiveValues)) {
      var start = result.indexOf(literal);
      while (start != -1) {
        ranges.add((start, start + literal.length));
        start = result.indexOf(literal, start + 1);
      }
    }
    if (ranges.isNotEmpty) {
      ranges.sort((left, right) => left.$1.compareTo(right.$1));
      final output = StringBuffer();
      var cursor = 0;
      var start = ranges.first.$1;
      var end = ranges.first.$2;
      for (final range in ranges.skip(1)) {
        if (range.$1 <= end) {
          if (range.$2 > end) end = range.$2;
        } else {
          output
            ..write(result.substring(cursor, start))
            ..write('<redacted>');
          cursor = end;
          start = range.$1;
          end = range.$2;
        }
      }
      output
        ..write(result.substring(cursor, start))
        ..write('<redacted>')
        ..write(result.substring(end));
      result = output.toString();
    }

    // Cookie values are credentials even if they do not use an API-token
    // field name. Keep the complete header value out of copied diagnostics.
    result = result.replaceAllMapped(
      RegExp(
        r'''(?:["'])?\b(cookie|set-cookie)(?:["'])?\s*[:=]\s*[^\r\n]+''',
        caseSensitive: false,
      ),
      (match) => '${match.group(1)}=<redacted>',
    );

    // Errors occasionally quote a header or a query-like key without the URL.
    result = result.replaceAllMapped(
      RegExp(
        r'''(?:["'])?\b(api[_-]?key|access[_-]?token|token|authorization|proxy[_-]?authorization|x[_-]?api[_-]?key|x-emby-token)(?:["'])?\s*[:=]\s*(?:(?:bearer|basic)\s+)?(?:["'])?[^\s,'"]+''',
        caseSensitive: false,
      ),
      (match) => '${match.group(1)}=<redacted>',
    );
    result = result.replaceAllMapped(
      RegExp(r'\b(bearer|basic)\s+[A-Za-z0-9._~+/=-]+', caseSensitive: false),
      (match) => '${match.group(1)} <redacted>',
    );
    return result.length <= maximumMessageLength
        ? result
        : '${result.substring(0, maximumMessageLength - 3)}...';
  }

  static List<String> _redactionLiterals(Iterable<String> sensitiveValues) {
    final literals = <String>{};
    for (final rawValue in sensitiveValues) {
      final value = rawValue.trim();
      if (value.isEmpty) continue;
      literals.add(value);

      final uri = Uri.tryParse(value);
      if (uri == null || !uri.hasAuthority || uri.host.isEmpty) continue;
      literals.add(uri.authority);
      literals.add(uri.host);
      if (uri.host.contains(':')) {
        literals.add('[${uri.host}]');
      }
      if (uri.hasPort) {
        literals.add('${uri.host}:${uri.port}');
      }
    }
    final sorted = literals.toList()
      ..sort((left, right) => right.length.compareTo(left.length));
    return sorted;
  }
}
