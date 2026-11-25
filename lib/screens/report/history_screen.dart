import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:provider/provider.dart';

import '../../providers/report_history_provider.dart';
import '../../models/report_progress.dart';
import '../../providers/draft_provider.dart';
import '../../widgets/draft_list.dart';
import '../../widgets/report_card.dart';
import 'detail_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, this.tileProviderFactory});
  final TileProvider Function()? tileProviderFactory;
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen>
    with WidgetsBindingObserver {
  ReportHistoryProvider? _history;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _history = context.read<ReportHistoryProvider?>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_history?.refresh());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_history?.refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final history = context.watch<ReportHistoryProvider?>();
    final drafts = context.watch<DraftProvider?>();
    if (history == null) {
      return const Center(child: Text('Riwayat belum dapat dimuat.'));
    }
    if (history.isLoading && !history.initialized && drafts == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Laporan saya',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Muat ulang riwayat',
                onPressed: history.isLoading ? null : history.refresh,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
        if (history.isLoading) const LinearProgressIndicator(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              await Future.wait([
                history.refresh(),
                if (drafts != null) drafts.reload(),
              ]);
              if (drafts != null) unawaited(drafts.resume());
            },
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(12),
              itemCount: history.reports.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  if (history.error != null) {
                    return Column(
                      children: [
                        const DraftList(),
                        Text(history.error!),
                        TextButton(
                          onPressed: history.isLoading ? null : history.refresh,
                          child: const Text('Coba lagi'),
                        ),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const DraftList(),
                      history.reports.isEmpty && !history.isLoading
                          ? const Padding(
                              padding: EdgeInsets.all(32),
                              child: Text(
                                'Belum ada laporan yang Anda kirim.',
                                textAlign: TextAlign.center,
                              ),
                            )
                          : const SizedBox.shrink(),
                    ],
                  );
                }
                final report = history.reports[index - 1];
                return ReportCard(
                  key: ValueKey(report.id),
                  report: report,
                  progress:
                      history.progressById[report.id] ??
                      ReportProgress(logs: const []),
                  onTap: () async {
                    await openReportDetail(
                      context,
                      report.id,
                      tileProviderFactory: widget.tileProviderFactory,
                    );
                    if (mounted) await history.refresh();
                  },
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
