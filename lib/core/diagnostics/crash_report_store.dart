import 'crash_report.dart';
import 'crash_report_store_stub.dart'
    if (dart.library.io) 'crash_report_store_io.dart'
    as platform;

abstract interface class CrashReportStore {
  Future<void> initialize();

  List<CrashReport> readAll();

  void write(CrashReport report);

  void clear();
}

CrashReportStore createCrashReportStore() => platform.createCrashReportStore();

class MemoryCrashReportStore implements CrashReportStore {
  MemoryCrashReportStore({this.maximumReports = 8});

  final int maximumReports;
  final List<CrashReport> _reports = [];

  @override
  Future<void> initialize() async {}

  @override
  List<CrashReport> readAll() => List.unmodifiable(_reports);

  @override
  void write(CrashReport report) {
    _reports.removeWhere((value) => value.id == report.id);
    _reports.add(report);
    _reports.sort((left, right) => right.occurredAt.compareTo(left.occurredAt));
    if (_reports.length > maximumReports) {
      _reports.removeRange(maximumReports, _reports.length);
    }
  }

  @override
  void clear() => _reports.clear();
}
