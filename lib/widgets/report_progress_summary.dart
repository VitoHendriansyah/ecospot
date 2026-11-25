import 'package:flutter/material.dart';

import '../core/utils/report_date.dart';
import '../models/report.dart';
import '../models/report_progress.dart';

class ReportProgressSummary extends StatelessWidget {
  const ReportProgressSummary({
    super.key,
    required this.progress,
    this.includeRouting = true,
    this.canRead = true,
  });
  final ReportProgress progress;
  final bool includeRouting;
  final bool canRead;

  @override
  Widget build(BuildContext context) {
    if (!canRead) {
      return const Text('Rincian waktu mengikuti hak akses linimasa laporan.');
    }
    final theme = Theme.of(context);
    final rejectedAt = progress.timeFor(ReportStatus.ditolak);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Waktu laporan', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        for (final stage in progress.stages)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${stage.label}: ${stage.at == null ? 'menunggu' : formatReportDate(stage.at!)}',
                ),
                if (stage.elapsed != null)
                  Text(
                    stage.elapsed!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        if (rejectedAt != null)
          Text(
            'Ditolak: ${formatReportDate(rejectedAt)}. Alur penanganan berhenti.',
          ),
        if (includeRouting && progress.routingLogs.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Perpindahan wilayah', style: theme.textTheme.titleSmall),
          for (final event in progress.routingLogs)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${event.action == 'teruskan' ? 'Diteruskan' : 'Dipindahkan'}: ${formatReportDate(event.createdAt)}',
                  ),
                  Text(
                    '${event.from} → ${event.to}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}
