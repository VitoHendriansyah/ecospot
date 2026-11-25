import 'package:flutter/material.dart';

import '../models/report.dart';
import 'status_marker.dart';

class RecapBarData {
  const RecapBarData(this.label, this.total, this.counts);
  final String label;
  final int total;
  final Map<ReportStatus, int> counts;
}

/// A horizontal stacked bar stays readable on a phone and exposes the same
/// numeric data to accessibility services without relying on color alone.
class RegionRecapBars extends StatelessWidget {
  const RegionRecapBars({super.key, required this.rows});
  final List<RecapBarData> rows;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty || rows.every((row) => row.total == 0)) {
      return const Text('Belum ada data');
    }
    final max = rows.fold<int>(
      0,
      (value, row) => row.total > value ? row.total : value,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 6,
          children: [
            for (final status in ReportStatus.values)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.circle,
                    size: 10,
                    color: reportStatusColor(status),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    status.label,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 12),
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Semantics(
              label:
                  '${row.label}: ${row.total} laporan. ${[for (final status in ReportStatus.values) '${status.label} ${row.counts[status] ?? 0}'].join(', ')}',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${row.label} · ${row.total == 0 ? 'Belum ada data' : '${row.total} laporan'}',
                  ),
                  if (row.total > 0) ...[
                    const SizedBox(height: 4),
                    ExcludeSemantics(
                      child: Tooltip(
                        message: [
                          for (final status in ReportStatus.values)
                            '${status.label}: ${row.counts[status] ?? 0}',
                        ].join('\n'),
                        child: LayoutBuilder(
                          builder: (context, constraints) => Align(
                            alignment: Alignment.centerLeft,
                            child: SizedBox(
                              width: constraints.maxWidth * row.total / max,
                              height: 24,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: Row(
                                  children: [
                                    for (final status in ReportStatus.values)
                                      if ((row.counts[status] ?? 0) > 0)
                                        Expanded(
                                          flex: row.counts[status]!,
                                          child: ColoredBox(
                                            color: reportStatusColor(status),
                                          ),
                                        ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (row.total > 0)
                    Text(
                      [
                        for (final status in ReportStatus.values)
                          '${status.label} ${row.counts[status] ?? 0}',
                      ].join(' · '),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
