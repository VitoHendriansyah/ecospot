import '../core/utils/report_date.dart';
import 'report.dart';
import 'routing_log.dart';
import 'status_log.dart';

class ReportStageTime {
  const ReportStageTime(this.status, this.label, this.at, this.elapsed);
  final ReportStatus status;
  final String label;
  final DateTime? at;
  final String? elapsed;
}

/// Read-only presentation of stored events. Never infer events from report status,
/// created_at, verified_at, resolved_at, or the device clock.
class ReportProgress {
  ReportProgress({
    required Iterable<StatusLog> logs,
    Iterable<RoutingLog> routingLogs = const [],
  }) : logs = List<StatusLog>.unmodifiable(
         <StatusLog>[...logs]..sort(StatusLog.compare),
       ),
       routingLogs = List<RoutingLog>.unmodifiable(
         <RoutingLog>[...routingLogs]..sort((a, b) {
           final time = a.createdAt.compareTo(b.createdAt);
           return time != 0 ? time : a.id.compareTo(b.id);
         }),
       );

  final List<StatusLog> logs;
  final List<RoutingLog> routingLogs;

  DateTime? timeFor(ReportStatus status) =>
      logs.where((log) => log.status == status).firstOrNull?.createdAt;

  List<ReportStageTime> get stages {
    const definitions = [
      (ReportStatus.baru, 'Dilaporkan', 'dilaporkan'),
      (ReportStatus.diverifikasi, 'Diverifikasi', 'diverifikasi'),
      (ReportStatus.diproses, 'Mulai diproses', 'mulai diproses'),
      (ReportStatus.selesai, 'Selesai', 'selesai'),
    ];
    return [
      for (var i = 0; i < definitions.length; i++)
        ReportStageTime(
          definitions[i].$1,
          definitions[i].$2,
          timeFor(definitions[i].$1),
          i == 0
              ? null
              : _elapsed(
                  definitions[i].$2,
                  timeFor(definitions[i].$1),
                  timeFor(definitions[i - 1].$1),
                  definitions[i - 1].$3,
                ),
        ),
    ];
  }

  String? _elapsed(
    String label,
    DateTime? at,
    DateTime? previous,
    String after,
  ) {
    if (at == null) return null;
    final duration = previous == null
        ? null
        : formatReportDuration(at.difference(previous));
    return duration == null
        ? 'Durasi belum tersedia'
        : '$label $duration setelah $after';
  }

  ReportStageTime? stageFor(ReportStatus status) =>
      stages.where((stage) => stage.status == status).firstOrNull;

  String? elapsedFor(StatusLog log) {
    final sequence = stages;
    final index = sequence.indexWhere((stage) => stage.status == log.status);
    if (index <= 0) return null;
    return _elapsed(
      sequence[index].label,
      log.createdAt,
      sequence[index - 1].at,
      sequence[index - 1].label.toLowerCase(),
    );
  }
}

class ReportHistoryEntry {
  const ReportHistoryEntry({required this.report, required this.progress});
  final Report report;
  final ReportProgress progress;

  factory ReportHistoryEntry.fromJson(Map<String, dynamic> json) =>
      ReportHistoryEntry(
        report: Report.fromJson(json),
        progress: ReportProgress(
          logs: (json['status_logs'] as List? ?? const []).map(
            (row) => StatusLog.fromJson(Map<String, dynamic>.from(row as Map)),
          ),
          routingLogs: (json['report_routing_logs'] as List? ?? const []).map(
            (row) => RoutingLog.fromJson(Map<String, dynamic>.from(row as Map)),
          ),
        ),
      );
}
