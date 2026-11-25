import 'report.dart';
import 'report_detail.dart';

class AdminReport {
  const AdminReport({required this.report, this.photo, this.officerName});
  final Report report;
  final ReportPhotoInfo? photo;
  final String? officerName;

  factory AdminReport.fromJson(Map<String, dynamic> json) {
    final photos = (json['photos'] as List? ?? [])
        .map(
          (row) =>
              ReportPhotoInfo.fromJson(Map<String, dynamic>.from(row as Map)),
        )
        .where((photo) => photo.type == ReportPhotoType.sebelum);
    return AdminReport(
      report: Report.fromJson(json),
      photo: photos.firstOrNull,
      officerName: (json['officer'] as Map?)?['nama'] as String?,
    );
  }
}
