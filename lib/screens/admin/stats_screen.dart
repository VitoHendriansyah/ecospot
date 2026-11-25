import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/report.dart';
import '../../models/report_submission.dart';
import '../../providers/admin_overview_provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/region_recap_service.dart';
import 'region_recap_screen.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(context.read<AdminOverviewProvider>().refreshStats());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AdminOverviewProvider>();
    final summary = state.summary;
    final recap = context.read<RegionRecapService?>();
    return RefreshIndicator(
      onRefresh: state.refreshStats,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Statistik laporan',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Muat ulang statistik',
                onPressed: state.isBusy ? null : state.refreshStats,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          if (state.isBusy) const LinearProgressIndicator(),
          if (state.error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                state.error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const Text(
            'Laporan dalam cakupan akun, termasuk Ditolak. Tarik ke bawah untuk memperbarui.',
          ),
          if (recap != null) ...[
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: () {
                final profile = context.read<AuthProvider?>()?.profile;
                Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => RegionRecapScreen(
                      service: recap,
                      viewerId: profile?.id,
                      viewerScopeId: profile?.wilayahId,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.bar_chart_outlined),
              label: const Text('Rekap wilayah dan waktu respons'),
            ),
          ],
          if (summary != null) ...[
            Card(
              child: ListTile(
                title: const Text('Total laporan'),
                trailing: Text('${summary.total}'),
              ),
            ),
            Card(
              child: ListTile(
                title: const Text('Total selesai'),
                trailing: Text('${summary.statusCount(ReportStatus.selesai)}'),
              ),
            ),
            const SizedBox(height: 12),
            const Text('Jumlah per status'),
            for (final status in ReportStatus.values)
              ListTile(
                title: Text(status.label),
                trailing: Text('${summary.statusCount(status)}'),
              ),
            const Divider(),
            const Text('Jumlah per jenis sampah'),
            for (final type in WasteType.values)
              ListTile(
                title: Text(type.label),
                trailing: Text('${summary.typeCount(type)}'),
              ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: state.isBusy ? null : state.export,
            icon: const Icon(Icons.share_outlined),
            label: const Text('Ekspor CSV'),
          ),
          const Text(
            'Mengambil data terbaru sebelum membuka pilihan aplikasi berbagi.',
          ),
        ],
      ),
    );
  }
}
