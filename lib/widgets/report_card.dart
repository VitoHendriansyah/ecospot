import 'package:flutter/material.dart';

import '../core/utils/report_date.dart';
import '../models/report.dart';
import '../models/report_progress.dart';
import 'report_progress_summary.dart';
import 'status_chip.dart';

class ReportCard extends StatelessWidget {
  const ReportCard({
    super.key,
    required this.report,
    required this.onTap,
    this.progress,
  });
  final Report report;
  final VoidCallback onTap;
  final ReportProgress? progress;
  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              report.wasteLabel,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            StatusChip(status: report.status),
            Text('Volume ${report.volumeLabel.toLowerCase()}'),
            if (progress == null && report.createdAt != null)
              Text(formatReportDate(report.createdAt!)),
            if (report.address?.isNotEmpty == true)
              Text(
                report.address!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            if (report.description?.isNotEmpty == true)
              Text(
                report.description!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            if (progress != null) ...[
              const SizedBox(height: 12),
              ReportProgressSummary(progress: progress!),
            ],
            const SizedBox(height: 8),
            const Row(
              children: [
                Expanded(child: Text('Lihat detail')),
                Icon(Icons.chevron_right),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
