import 'dart:convert';
import 'dart:io';

const _warnFileLines = 800;
const _maxFileLines = 1200;
const _warnClassLines = 500;
const _maxClassLines = 800;
const _warnMethodLines = 80;
const _maxMethodLines = 120;
const _baselinePath = 'tool/architecture_baseline.json';

void main(List<String> args) {
  final unknown = args
      .where((argument) => argument != '--all' && argument != '--changed')
      .toList(growable: false);
  if (unknown.isNotEmpty) {
    stderr.writeln(
      'Unknown arguments: ${unknown.join(', ')}. Use --changed or --all.',
    );
    exitCode = 64;
    return;
  }

  final checkAll = args.contains('--all');
  final context = _GitContext.create(checkAll: checkAll);
  if (context.files.isEmpty) {
    stdout.writeln('Architecture check: no changed Dart files under lib/.');
    return;
  }

  final baseline = _loadBaseline();
  final errors = <String>[];
  final warnings = <String>[];
  for (final path in context.files) {
    final file = File(path);
    if (!file.existsSync()) continue;
    final source = file.readAsStringSync();
    final lines = file.readAsLinesSync();
    final baselineEntry = baseline[path];
    _checkFileSize(path, lines.length, baselineEntry, errors, warnings);
    if (baselineEntry == null) {
      _checkStructure(path, source, errors, warnings);
    }
    _checkLayerImports(path, source, errors);
    _checkPageBoundaryImports(path, context.addedLines(path), errors);
  }

  for (final warning in warnings) {
    stdout.writeln('WARNING: $warning');
  }
  if (errors.isNotEmpty) {
    stderr.writeln('Architecture check failed:');
    for (final error in errors) {
      stderr.writeln('ERROR: $error');
    }
    exitCode = 1;
    return;
  }
  stdout.writeln(
    'Architecture check passed for ${context.files.length} Dart file(s).',
  );
}

Map<String, _BaselineEntry> _loadBaseline() {
  final file = File(_baselinePath);
  if (!file.existsSync()) {
    throw StateError('Missing $_baselinePath');
  }
  final decoded = jsonDecode(file.readAsStringSync());
  if (decoded is! Map || decoded['files'] is! Map) {
    throw FormatException('Invalid $_baselinePath');
  }
  final result = <String, _BaselineEntry>{};
  for (final entry in (decoded['files'] as Map).entries) {
    final path = entry.key;
    final value = entry.value;
    if (path is! String || value is! Map) {
      throw FormatException('Invalid baseline entry in $_baselinePath');
    }
    final maxLines = value['maxLines'];
    final reason = value['reason'];
    if (maxLines is! int || maxLines <= 0 || reason is! String) {
      throw FormatException('Invalid baseline entry for $path');
    }
    result[path] = _BaselineEntry(maxLines: maxLines, reason: reason);
  }
  return result;
}

void _checkFileSize(
  String path,
  int lines,
  _BaselineEntry? baseline,
  List<String> errors,
  List<String> warnings,
) {
  if (baseline != null) {
    if (lines > baseline.maxLines) {
      errors.add(
        '$path grew from its architecture baseline of ${baseline.maxLines} '
        'lines to $lines. ${baseline.reason}',
      );
    }
    return;
  }
  if (lines > _maxFileLines) {
    errors.add(
      '$path has $lines lines; split the responsibilities before merging '
      '(limit $_maxFileLines).',
    );
  } else if (lines > _warnFileLines) {
    warnings.add(
      '$path has $lines lines; consider splitting responsibilities '
      '(warning threshold $_warnFileLines).',
    );
  }
}

void _checkStructure(
  String path,
  String source,
  List<String> errors,
  List<String> warnings,
) {
  final structure = _DartStructure.parse(source);
  for (final classSpan in structure.classes) {
    final lines = classSpan.endLine - classSpan.startLine + 1;
    if (lines > _maxClassLines) {
      errors.add(
        '$path:${classSpan.startLine} class ${classSpan.name} has $lines '
        'lines; extract a focused collaborator (limit $_maxClassLines).',
      );
    } else if (lines > _warnClassLines) {
      warnings.add(
        '$path:${classSpan.startLine} class ${classSpan.name} has $lines '
        'lines; review its responsibilities (warning threshold '
        '$_warnClassLines).',
      );
    }
  }
  for (final method in structure.methods) {
    final lines = method.endLine - method.startLine + 1;
    final renderMethod = _isRenderMethod(method.name);
    if (lines > _maxMethodLines) {
      final message =
          '$path:${method.startLine} method ${method.name} has $lines lines; '
          'review the rendering composition and extract focused widgets '
          '(limit $_maxMethodLines).';
      if (renderMethod) {
        warnings.add(message);
      } else {
        errors.add(
          '$path:${method.startLine} method ${method.name} has $lines lines; '
          'extract the I/O or state transition (limit $_maxMethodLines).',
        );
      }
    } else if (lines > _warnMethodLines) {
      warnings.add(
        '$path:${method.startLine} method ${method.name} has $lines lines; '
        'review its responsibilities (warning threshold $_warnMethodLines).',
      );
    }
  }
}

bool _isRenderMethod(String name) =>
    name == 'build' || name == 'paint' || name.startsWith('_build');

void _checkLayerImports(String path, String source, List<String> errors) {
  final layer = path.startsWith('lib/core/')
      ? 'core'
      : path.startsWith('lib/player/')
      ? 'player'
      : null;
  if (layer == null) return;

  final featureImport = RegExp(
    r'''^\s*(?:import|export)\s+['"][^'"]*features/''',
  );
  for (final line in source.split('\n')) {
    if (featureImport.hasMatch(line)) {
      errors.add(
        '$path cannot import or export feature code from the $layer layer; '
        'move shared contracts to lib/core/domain/.',
      );
    }
  }
}

void _checkPageBoundaryImports(
  String path,
  Iterable<String> addedLines,
  List<String> errors,
) {
  if (!path.startsWith('lib/features/') || !path.endsWith('_page.dart')) {
    return;
  }
  final rules = <({RegExp pattern, String message})>[
    (
      pattern: RegExp(r'''^\s*import\s+['"]package:http/http\.dart['"]'''),
      message:
          'page code must use a repository/controller instead of http.Client',
    ),
    (
      pattern: RegExp(r'''^\s*import\s+['"].*flutter_secure_storage'''),
      message: 'page code must not own secure-storage access',
    ),
    (
      pattern: RegExp(r'''^\s*import\s+['"].*cove_secure_storage\.dart['"]'''),
      message: 'page code must not own secure-storage access',
    ),
    (
      pattern: RegExp(
        r'''\b(?:MethodChannel|EventChannel|BasicMessageChannel)\s*\(''',
      ),
      message: 'page code must route native channels through a boundary object',
    ),
  ];
  for (final line in addedLines) {
    for (final rule in rules) {
      if (rule.pattern.hasMatch(line)) {
        errors.add('$path adds a forbidden boundary: ${rule.message}');
      }
    }
  }
}

class _BaselineEntry {
  const _BaselineEntry({required this.maxLines, required this.reason});

  final int maxLines;
  final String reason;
}

class _GitContext {
  _GitContext({required this.files, required this.base});

  final List<String> files;
  final String? base;

  static _GitContext create({required bool checkAll}) {
    final isCi = Platform.environment['CI']?.toLowerCase() == 'true';
    final base = isCi ? _resolveCiBase() : null;
    final files = checkAll || (isCi && base == null)
        ? _allDartFiles()
        : _changedDartFiles(base);
    return _GitContext(files: files, base: base);
  }

  Iterable<String> addedLines(String path) {
    if (!_isTracked(path)) {
      return File(path).readAsLinesSync();
    }
    final revision = base == null ? 'HEAD' : '$base...HEAD';
    final result = _runGit([
      'diff',
      '--no-color',
      '--unified=0',
      revision,
      '--',
      path,
    ]);
    if (result.exitCode != 0) return const <String>[];
    return _splitLines(result.stdout)
        .where((line) => line.startsWith('+') && !line.startsWith('+++'))
        .map((line) => line.substring(1));
  }

  bool _isTracked(String path) =>
      _runGit(['ls-files', '--error-unmatch', '--', path]).exitCode == 0;
}

List<String> _allDartFiles() {
  final fromGit = _runGit([
    'ls-files',
    '--cached',
    '--others',
    '--exclude-standard',
    '--',
    'lib',
  ]);
  if (fromGit.exitCode == 0) {
    return _normalizePaths(_splitLines(fromGit.stdout));
  }
  return Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .map((file) => file.path.replaceAll('\\', '/'))
      .where((path) => path.endsWith('.dart'))
      .toList()
    ..sort();
}

List<String> _changedDartFiles(String? base) {
  final paths = <String>{};
  if (base != null) {
    paths.addAll(
      _splitLines(
        _runGit([
          'diff',
          '--name-only',
          '--diff-filter=ACMR',
          '$base...HEAD',
          '--',
          'lib',
        ]).stdout,
      ),
    );
  } else {
    paths.addAll(
      _splitLines(
        _runGit([
          'diff',
          '--name-only',
          '--diff-filter=ACMR',
          'HEAD',
          '--',
          'lib',
        ]).stdout,
      ),
    );
    paths.addAll(
      _splitLines(
        _runGit([
          'diff',
          '--cached',
          '--name-only',
          '--diff-filter=ACMR',
          '--',
          'lib',
        ]).stdout,
      ),
    );
  }
  paths.addAll(
    _splitLines(
      _runGit([
        'ls-files',
        '--others',
        '--exclude-standard',
        '--',
        'lib',
      ]).stdout,
    ),
  );
  return _normalizePaths(paths);
}

String? _resolveCiBase() {
  final baseRef = Platform.environment['GITHUB_BASE_REF'];
  if (baseRef != null && baseRef.isNotEmpty) {
    final result = _runGit(['merge-base', 'HEAD', 'origin/$baseRef']);
    if (result.exitCode == 0 && result.stdout.trim().isNotEmpty) {
      return result.stdout.trim();
    }
  }
  final eventBefore = Platform.environment['GITHUB_EVENT_BEFORE'];
  if (eventBefore != null &&
      RegExp(r'^[0-9a-f]{40}$').hasMatch(eventBefore) &&
      eventBefore != '0' * 40 &&
      _runGit(['cat-file', '-e', '$eventBefore^{commit}']).exitCode == 0) {
    return eventBefore;
  }
  final parent = _runGit(['rev-parse', 'HEAD^']);
  return parent.exitCode == 0 && parent.stdout.trim().isNotEmpty
      ? parent.stdout.trim()
      : null;
}

List<String> _normalizePaths(Iterable<String> values) =>
    values
        .map((value) => value.trim().replaceAll('\\', '/'))
        .where((value) => value.startsWith('lib/') && value.endsWith('.dart'))
        .toSet()
        .toList()
      ..sort();

ProcessResult _runGit(List<String> arguments) {
  try {
    return Process.runSync('git', arguments, runInShell: false);
  } on Object {
    return ProcessResult(0, 1, '', 'git is unavailable');
  }
}

List<String> _splitLines(Object output) => output
    .toString()
    .split('\n')
    .map((line) => line.trim())
    .where((line) => line.isNotEmpty)
    .toList(growable: false);

class _DartStructure {
  _DartStructure({required this.classes, required this.methods});

  final List<_ClassSpan> classes;
  final List<_MethodSpan> methods;

  static _DartStructure parse(String source) {
    final masked = _maskNonCode(source);
    final lineStarts = _lineStarts(source);
    final braces = _braceSpans(masked);
    final classes = <_ClassSpan>[];
    final methods = <_MethodSpan>[];
    final classPattern = RegExp(
      r'\b(?:[A-Za-z_]\w*\s+)*class\s+([A-Za-z_]\w*)',
    );
    for (final match in classPattern.allMatches(masked)) {
      final body = braces.firstWhereOrNull(
        (brace) => brace.open >= match.end && brace.close != null,
      );
      if (body == null) continue;
      final classSpan = _ClassSpan(
        name: match.group(1)!,
        startLine: _lineNumber(lineStarts, match.start),
        endLine: _lineNumber(lineStarts, body.close!),
        open: body.open,
        close: body.close!,
        depth: body.depth,
      );
      classes.add(classSpan);
      final classHeaderBoundary = body.open;
      for (final child in braces) {
        if (child.open <= body.open ||
            child.open >= body.close! ||
            child.close == null ||
            child.depth != body.depth + 1) {
          continue;
        }
        final headerStart = _previousBoundary(
          masked,
          child.open,
          minimum: classHeaderBoundary,
        );
        final firstCode = _firstCodeOffset(masked, headerStart + 1, child.open);
        if (firstCode == null) continue;
        final header = masked
            .substring(firstCode, child.open)
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        final methodName = _methodName(header);
        if (methodName == null) continue;
        methods.add(
          _MethodSpan(
            name: methodName,
            startLine: _lineNumber(lineStarts, firstCode),
            endLine: _lineNumber(lineStarts, child.close!),
          ),
        );
      }
    }
    return _DartStructure(classes: classes, methods: methods);
  }
}

class _BraceSpan {
  _BraceSpan({required this.open, required this.depth});

  final int open;
  final int depth;
  int? close;
}

class _ClassSpan {
  const _ClassSpan({
    required this.name,
    required this.startLine,
    required this.endLine,
    required this.open,
    required this.close,
    required this.depth,
  });

  final String name;
  final int startLine;
  final int endLine;
  final int open;
  final int close;
  final int depth;
}

class _MethodSpan {
  const _MethodSpan({
    required this.name,
    required this.startLine,
    required this.endLine,
  });

  final String name;
  final int startLine;
  final int endLine;
}

List<_BraceSpan> _braceSpans(String source) {
  final result = <_BraceSpan>[];
  final stack = <_BraceSpan>[];
  for (var index = 0; index < source.length; index++) {
    final char = source.codeUnitAt(index);
    if (char == 123) {
      final brace = _BraceSpan(open: index, depth: stack.length);
      result.add(brace);
      stack.add(brace);
    } else if (char == 125 && stack.isNotEmpty) {
      stack.removeLast().close = index;
    }
  }
  return result;
}

String? _methodName(String header) {
  if (header.isEmpty) return null;
  final normalized = header.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (RegExp(r'\b(?:if|for|while|switch|catch)\s*\(').hasMatch(normalized)) {
    return null;
  }
  final openParen = normalized.lastIndexOf('(');
  final closeParen = normalized.lastIndexOf(')');
  final isGetter = RegExp(r'\bget\s+[A-Za-z_]\w*\s*$').hasMatch(normalized);
  if ((!isGetter && (openParen < 0 || closeParen < openParen)) ||
      normalized.contains('=>')) {
    return null;
  }
  if (isGetter) {
    return normalized.split(' ').last;
  }
  final beforeParen = normalized.substring(0, openParen).trim();
  if (beforeParen.endsWith('=') || beforeParen.endsWith(':')) return null;
  final nameMatch = RegExp(
    r'([A-Za-z_]\w*|operator\s+[^\s]+)\s*$',
  ).firstMatch(beforeParen);
  return nameMatch?.group(1)?.replaceAll(RegExp(r'\s+'), ' ');
}

int _previousBoundary(String source, int offset, {required int minimum}) {
  var boundary = minimum;
  for (var index = offset - 1; index >= minimum; index--) {
    final char = source.codeUnitAt(index);
    if (char == 59 || char == 123 || char == 125) {
      boundary = index;
      break;
    }
  }
  return boundary;
}

int? _firstCodeOffset(String source, int start, int end) {
  for (var index = start; index < end; index++) {
    if (!isWhitespace(source.codeUnitAt(index))) return index;
  }
  return null;
}

bool isWhitespace(int char) =>
    char == 9 || char == 10 || char == 13 || char == 32;

List<int> _lineStarts(String source) {
  final result = <int>[0];
  for (var index = 0; index < source.length; index++) {
    if (source.codeUnitAt(index) == 10) result.add(index + 1);
  }
  return result;
}

int _lineNumber(List<int> starts, int offset) {
  var low = 0;
  var high = starts.length;
  while (low + 1 < high) {
    final middle = (low + high) ~/ 2;
    if (starts[middle] <= offset) {
      low = middle;
    } else {
      high = middle;
    }
  }
  return low + 1;
}

String _maskNonCode(String source) {
  final output = source.codeUnits.toList();
  void blank(int index) {
    final char = output[index];
    if (char != 10 && char != 13) output[index] = 32;
  }

  var state = _MaskState.code;
  var quote = 0;
  var triple = false;
  for (var index = 0; index < source.length; index++) {
    final char = source.codeUnitAt(index);
    final next = index + 1 < source.length
        ? source.codeUnitAt(index + 1)
        : null;
    switch (state) {
      case _MaskState.code:
        if (char == 47 && next == 47) {
          blank(index);
          blank(++index);
          state = _MaskState.lineComment;
        } else if (char == 47 && next == 42) {
          blank(index);
          blank(++index);
          state = _MaskState.blockComment;
        } else if (char == 39 || char == 34) {
          quote = char;
          triple =
              index + 2 < source.length &&
              source.codeUnitAt(index + 1) == char &&
              source.codeUnitAt(index + 2) == char;
          blank(index);
          if (triple) {
            blank(++index);
            blank(++index);
            state = _MaskState.tripleString;
          } else {
            state = _MaskState.string;
          }
        }
      case _MaskState.lineComment:
        blank(index);
        if (char == 10 || char == 13) state = _MaskState.code;
      case _MaskState.blockComment:
        blank(index);
        if (char == 42 && next == 47) {
          blank(++index);
          state = _MaskState.code;
        }
      case _MaskState.string:
        blank(index);
        if (char == 92 && next != null) {
          blank(++index);
        } else if (char == quote) {
          state = _MaskState.code;
        }
      case _MaskState.tripleString:
        blank(index);
        if (char == quote &&
            index + 2 < source.length &&
            source.codeUnitAt(index + 1) == quote &&
            source.codeUnitAt(index + 2) == quote) {
          blank(++index);
          blank(++index);
          state = _MaskState.code;
        }
    }
  }
  return String.fromCharCodes(output);
}

enum _MaskState { code, lineComment, blockComment, string, tripleString }

extension<T> on Iterable<T> {
  T? firstWhereOrNull(bool Function(T value) test) {
    for (final value in this) {
      if (test(value)) return value;
    }
    return null;
  }
}
