import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/report.dart';
import '../providers/report_provider.dart';
import '../services/report_service.dart';
import '../services/report_read_service.dart';
import '../screens/report/detail_screen.dart';
import 'status_marker.dart';

Future<void> showReportSummary(
  BuildContext context,
  Report report,
  ReportService service, {
  Future<void> Function(String)? onOpenDetail,
}) async {
  final canOpenDetail =
      onOpenDetail != null || context.read<ReportReadService?>() != null;
  final openDetail = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => ChangeNotifierProvider(
      create: (_) => ReportPreviewProvider(service, report.id)..load(),
      child: ReportSummarySheet(report: report, canOpenDetail: canOpenDetail),
    ),
  );
  if (openDetail == true && context.mounted) {
    if (onOpenDetail != null) {
      await onOpenDetail(report.id);
    } else {
      await openReportDetail(context, report.id);
    }
  }
}

class ReportSummarySheet extends StatelessWidget {
  const ReportSummarySheet({
    super.key,
    required this.report,
    this.canOpenDetail = false,
  });
  final Report report;
  final bool canOpenDetail;
  @override
  Widget build(BuildContext context) {
    final preview = context.watch<ReportPreviewProvider>();
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .65,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Ringkasan laporan',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: ColoredBox(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: preview.isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : preview.photo != null
                      ? Image.memory(
                          preview.photo!,
                          fit: BoxFit.cover,
                          semanticLabel: 'Foto laporan ${report.wasteLabel}',
                          errorBuilder: (_, _, _) => const Center(
                            child: Text('Foto belum dapat ditampilkan.'),
                          ),
                        )
                      : Center(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              preview.error ??
                                  'Belum ada foto untuk laporan ini.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              report.wasteLabel,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                Chip(
                  avatar: Icon(
                    Icons.circle,
                    size: 14,
                    color: reportStatusColor(report.status),
                  ),
                  label: Text(report.status.label),
                ),
                Chip(label: Text('Volume ${report.volumeLabel.toLowerCase()}')),
              ],
            ),
            const SizedBox(height: 8),
            Text('${report.supportCount} dukungan'),
            if (report.address?.isNotEmpty == true) ...[
              const SizedBox(height: 8),
              Text(report.address!),
            ],
            if (report.description?.isNotEmpty == true) ...[
              const SizedBox(height: 8),
              Text(report.description!),
            ],
            const SizedBox(height: 8),
            Text(
              '${report.position.latitude.toStringAsFixed(6)}, ${report.position.longitude.toStringAsFixed(6)}',
            ),
            const SizedBox(height: 16),
            if (canOpenDetail)
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Lihat detail'),
              ),
            OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Tutup'),
            ),
          ],
        ),
      ),
    );
  }
}
