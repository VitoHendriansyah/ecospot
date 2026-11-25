import 'report.dart';
import 'report_submission.dart';

class ExportReport {
  const ExportReport(
    this.report, {
    this.reporterName = '',
    this.officerName = '',
  });
  final Report report;
  final String reporterName;
  final String officerName;
  factory ExportReport.fromJson(Map<String, dynamic> row) => ExportReport(
    Report.fromJson(row),
    reporterName: (row['reporter'] as Map?)?['nama'] as String? ?? '',
    officerName: (row['officer'] as Map?)?['nama'] as String? ?? '',
  );
}

class AdminSummary {
  AdminSummary(List<ExportReport> source) : reports = List.unmodifiable(source);
  final List<ExportReport> reports;
  int get total => reports.length;
  int statusCount(ReportStatus status) =>
      reports.where((r) => r.report.status == status).length;
  int typeCount(WasteType type) =>
      reports.where((r) => r.report.wasteType == type.databaseValue).length;
}
