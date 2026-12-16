import 'dart:convert';
import 'dart:io';

import '../storage/app_data_directory.dart';
import 'crash_report.dart';
import 'crash_report_store.dart';

CrashReportStore createCrashReportStore() => FileCrashReportStore();

class FileCrashReportStore implements CrashReportStore {
  FileCrashReportStore({
    Future<Directory> Function()? directoryProvider,
    this.maximumReports = 8,
  }) : _directoryProvider = directoryProvider ?? _defaultDirectory;

  static const maximumFileBytes = 256 * 1024;

  final Future<Directory> Function() _directoryProvider;
  final int maximumReports;
  late Directory _directory;
  var _initialized = false;

  static Future<Directory> _defaultDirectory() async {
    final support = await AppDataDirectory.shared.applicationSupportDirectory();
    return Directory('${support.path}${Platform.pathSeparator}crash_reports');
  }

  @override
  Future<void> initialize() async {
    _directory = await _directoryProvider();
    _directory.createSync(recursive: true);
    _initialized = true;
    _trim();
  }

  @override
  List<CrashReport> readAll() {
    if (!_initialized || !_directory.existsSync()) return const [];
    final reports = <CrashReport>[];
    for (final entity in _directory.listSync(followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        if (entity.lengthSync() > maximumFileBytes) continue;
        final value = jsonDecode(entity.readAsStringSync());
        if (value is! Map) continue;
        reports.add(CrashReport.fromJson(Map<String, dynamic>.from(value)));
      } on Object {
        // A partial or future-schema file must not block the diagnostics page.
      }
    }
    reports.sort((left, right) => right.occurredAt.compareTo(left.occurredAt));
    return List.unmodifiable(reports.take(maximumReports));
  }

  @override
  void write(CrashReport report) {
    if (!_initialized) return;
    try {
      _directory.createSync(recursive: true);
      final target = File(
        '${_directory.path}${Platform.pathSeparator}report-${report.id}.json',
      );
      final temporary = File('${target.path}.tmp');
      temporary.writeAsStringSync(jsonEncode(report.toJson()), flush: true);
      if (target.existsSync()) target.deleteSync();
      temporary.renameSync(target.path);
      _trim();
    } on Object {
      // Crash recording is best-effort and must never cause another crash.
    }
  }

  @override
  void clear() {
    if (!_initialized || !_directory.existsSync()) return;
    for (final entity in _directory.listSync(followLinks: false)) {
      if (entity is File &&
          (entity.path.endsWith('.json') || entity.path.endsWith('.tmp'))) {
        try {
          entity.deleteSync();
        } on Object {
          // Another process shutdown hook may still be finishing a write.
        }
      }
    }
  }

  void _trim() {
    if (!_initialized || !_directory.existsSync()) return;
    final files = _directory
        .listSync(followLinks: false)
        .whereType<File>()
        .where((file) => file.path.endsWith('.json'))
        .toList();
    files.sort((left, right) {
      final leftTime = _fileOccurredAt(left) ?? left.lastModifiedSync();
      final rightTime = _fileOccurredAt(right) ?? right.lastModifiedSync();
      final byTime = rightTime.compareTo(leftTime);
      return byTime == 0 ? right.path.compareTo(left.path) : byTime;
    });
    for (final file in files.skip(maximumReports)) {
      try {
        file.deleteSync();
      } on Object {
        // Retention cleanup is best-effort.
      }
    }
  }

  DateTime? _fileOccurredAt(File file) {
    try {
      if (file.lengthSync() > maximumFileBytes) return null;
      final value = jsonDecode(file.readAsStringSync());
      if (value is! Map) return null;
      return CrashReport.fromJson(Map<String, dynamic>.from(value)).occurredAt;
    } on Object {
      return null;
    }
  }
}
