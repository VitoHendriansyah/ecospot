import 'package:flutter/material.dart';

import '../core/utils/report_date.dart';
import '../models/report.dart';
import '../models/report_progress.dart';
import '../models/status_log.dart';
import '../models/routing_log.dart';
import 'status_marker.dart';

class StatusTimeline extends StatelessWidget {
  const StatusTimeline({
    super.key,
    required this.logs,
    required this.canRead,
    this.routingLogs = const [],
  });
  final List<StatusLog> logs;
  final bool canRead;
  final List<RoutingLog> routingLogs;

  @override
  Widget build(BuildContext context) {
    if (!canRead) {
      return const Text(
        'Linimasa hanya tersedia bagi pelapor, petugas terkait, dan pemeriksa yang berwenang.',
      );
    }
    final progress = ReportProgress(logs: logs, routingLogs: routingLogs);
    final entries = [
      for (final log in progress.logs) _TimelineEntry(log: log),
      for (final route in progress.routingLogs) _TimelineEntry(route: route),
    ]..sort(_TimelineEntry.compare);
    // Missing stages have no date: position them in the workflow, without
    // inventing timestamps or changing the chronological order of stored events.
    for (final stage in progress.stages.reversed.where((s) => s.at == null)) {
      final before = entries.indexWhere(
        (entry) =>
            entry.status != null &&
            entry.status != ReportStatus.ditolak &&
            entry.status!.index > stage.status.index,
      );
      entries.insert(
        stage.status == ReportStatus.baru
            ? 0
            : (before < 0 ? entries.length : before),
        _TimelineEntry(pending: stage),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (logs.isEmpty && routingLogs.isEmpty) ...[
          const Text('Belum ada catatan perubahan status.'),
          const SizedBox(height: 12),
        ],
        for (var i = 0; i < entries.length; i++)
          _TimelineEvent(
            entry: entries[i],
            progress: progress,
            hasNext: i < entries.length - 1,
          ),
        if (progress.timeFor(ReportStatus.ditolak) != null)
          const Text('Alur penanganan berhenti karena laporan ditolak.'),
      ],
    );
  }
}

class _TimelineEntry {
  const _TimelineEntry({this.log, this.route, this.pending});
  final StatusLog? log;
  final RoutingLog? route;
  final ReportStageTime? pending;
  ReportStatus? get status => log?.status ?? pending?.status;
  DateTime get date => log?.createdAt ?? route!.createdAt;
  String get id => log?.id ?? route!.id;
  String get key => log != null
      ? 'status-log-${log!.id}'
      : route != null
      ? 'routing-log-${route!.id}'
      : 'status-pending-${pending!.status.name}';

  static int compare(_TimelineEntry a, _TimelineEntry b) {
    final time = a.date.compareTo(b.date);
    if (time != 0) return time;
    if (a.log != null && b.log != null) {
      return StatusLog.compare(a.log!, b.log!);
    }
    return a.id.compareTo(b.id);
  }
}

class _TimelineEvent extends StatelessWidget {
  const _TimelineEvent({
    required this.entry,
    required this.progress,
    required this.hasNext,
  });
  final _TimelineEntry entry;
  final ReportProgress progress;
  final bool hasNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final log = entry.log;
    final route = entry.route;
    final pending = entry.pending;
    final label =
        pending?.label ??
        (log != null
            ? progress.stageFor(log.status)?.label ?? log.status.label
            : route!.action == 'teruskan'
            ? 'Diteruskan ke kecamatan'
            : 'Dipindahkan ke kelurahan');
    final actor = log?.actorName ?? route?.actorName;
    final note = log?.note ?? route?.reason;
    final elapsed = log == null ? null : progress.elapsedFor(log);
    final muted = theme.colorScheme.onSurfaceVariant;
    return IntrinsicHeight(
      child: Row(
        key: ValueKey(entry.key),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                Icon(
                  pending != null ? Icons.circle_outlined : Icons.circle,
                  size: 16,
                  color: pending != null
                      ? muted
                      : log != null
                      ? reportStatusColor(log.status)
                      : theme.colorScheme.primary,
                ),
                if (hasNext)
                  Expanded(
                    child: VerticalDivider(
                      width: 2,
                      thickness: 2,
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: pending == null ? null : muted,
                    ),
                  ),
                  if (pending != null)
                    Text('menunggu', style: TextStyle(color: muted))
                  else ...[
                    if (route != null) Text('${route.from} → ${route.to}'),
                    Text(formatReportDate(entry.date)),
                    if (elapsed != null)
                      Text(
                        elapsed,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: muted,
                        ),
                      ),
                    if (actor?.trim().isNotEmpty == true) Text('Oleh $actor'),
                    if (note?.trim().isNotEmpty == true) Text(note!),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
