import 'report.dart';

class StatusLog {
  const StatusLog({
    required this.id,
    required this.reportId,
    required this.status,
    required this.createdAt,
    this.actorId,
    this.actorName,
    this.note,
  });
  final String id;
  final String reportId;
  final ReportStatus status;
  final DateTime createdAt;
  final String? actorId;
  final String? actorName;
  final String? note;

  factory StatusLog.fromJson(Map<String, dynamic> json) => StatusLog(
    id: json['id'] as String,
    reportId: json['report_id'] as String,
    status: ReportStatus.values.byName(json['status'] as String),
    createdAt: DateTime.parse(json['created_at'] as String),
    actorId: json['diubah_oleh'] as String?,
    actorName: (json['actor'] as Map?)?['nama'] as String?,
    note: json['catatan'] as String?,
  );

  static int compare(StatusLog a, StatusLog b) {
    final time = a.createdAt.compareTo(b.createdAt);
    if (time != 0) return time;
    // SQL Editor fixtures can run all transitions in one transaction (same now()).
    final status = a.status.index.compareTo(b.status.index);
    return status != 0 ? status : a.id.compareTo(b.id);
  }
}
