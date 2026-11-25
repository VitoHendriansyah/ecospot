import 'report.dart';
import 'status_log.dart';
import 'routing_log.dart';
import 'report_progress.dart';

enum ReportPhotoType { sebelum, sesudah }

class ReportPhotoInfo {
  const ReportPhotoInfo({
    required this.id,
    required this.url,
    required this.type,
  });
  final String id;
  final String url;
  final ReportPhotoType type;
  factory ReportPhotoInfo.fromJson(Map<String, dynamic> json) =>
      ReportPhotoInfo(
        id: json['id'] as String,
        url: json['url'] as String,
        type: ReportPhotoType.values.byName(json['tipe'] as String),
      );
}

class ReportDetail {
  ReportDetail({
    required this.report,
    required List<ReportPhotoInfo> photos,
    required List<StatusLog> logs,
    this.routingLogs = const [],
  }) : photos = List.unmodifiable(photos),
       logs = List<StatusLog>.unmodifiable(
         <StatusLog>[...logs]..sort(StatusLog.compare),
       );
  final Report report;
  final List<ReportPhotoInfo> photos;
  final List<StatusLog> logs;
  final List<RoutingLog> routingLogs;
  ReportProgress get progress =>
      ReportProgress(logs: logs, routingLogs: routingLogs);
}
