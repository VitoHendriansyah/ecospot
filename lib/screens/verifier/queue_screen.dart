import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/admin_report.dart';
import '../../models/profile.dart';
import '../../models/report.dart';
import '../../providers/auth_provider.dart';
import '../../services/admin_service.dart';
import '../../services/scoped_workflow_service.dart';
import '../../services/realtime_service.dart';
import '../../widgets/realtime_refresh.dart';
import '../../widgets/routing_action_dialog.dart';
import '../../widgets/review_decision_dialog.dart';
import '../report/detail_screen.dart';

class VerifierQueueScreen extends StatefulWidget {
  const VerifierQueueScreen({super.key});
  @override
  State<VerifierQueueScreen> createState() => _VerifierQueueScreenState();
}

class _VerifierQueueScreenState extends State<VerifierQueueScreen> {
  List<AdminReport> _reports = [];
  bool _busy = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load());
    });
  }

  Future<void> _load() async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
      _reports = [];
    });
    try {
      final rows = await context
          .read<ScopedWorkflowService>()
          .loadReviewQueue();
      if (mounted) setState(() => _reports = rows);
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is AdminFailure
              ? e.message
              : 'Antrean belum dapat dimuat.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _review(Report report, bool reject) async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => ReviewDecisionDialog(reject: reject),
    );
    if (!mounted || note == null) return;
    String? problem;
    setState(() => _busy = true);
    try {
      await context.read<ScopedWorkflowService>().reviewReport(
        report,
        reject: reject,
        reason: reject ? note : null,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              reject ? 'Laporan ditolak.' : 'Laporan diverifikasi.',
            ),
          ),
        );
      }
    } catch (e) {
      problem = e is AdminFailure
          ? e.message
          : 'Tindakan belum selesai. Muat ulang laporan.';
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        await _load();
        if (mounted && problem != null) setState(() => _error = problem);
      }
    }
  }

  Future<void> _forward(Report report) async {
    final done = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => RoutingActionDialog(report: report, move: false),
    );
    if (mounted && done == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<AuthProvider>().profile;
    if (profile?.role != UserRole.verifikator) {
      return const Center(child: Text('Akses verifikator tidak tersedia.'));
    }
    if (profile?.wilayahLevel != 'kelurahan') {
      return const Center(
        child: Text('Cakupan kelurahan belum ditetapkan. Hubungi admin.'),
      );
    }
    return RealtimeRefresh(
      request: const LiveRequest.reports(),
      viewerId: profile!.id,
      refresh: _load,
      canRefresh: () => !_busy,
      child: Column(
        children: [
          ListTile(
            title: Text('Kelurahan ${profile.wilayahName ?? ''}'),
            trailing: IconButton(
              tooltip: 'Muat ulang antrean',
              onPressed: _busy ? null : _load,
              icon: const Icon(Icons.refresh),
            ),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  if (_reports.isEmpty && !_busy)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Belum ada laporan Baru dalam kelurahan Anda.',
                      ),
                    ),
                  for (final item in _reports)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.report.wasteLabel,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(item.report.kelurahan ?? 'Belum ditentukan'),
                            Text(
                              item.report.description ?? 'Tidak ada deskripsi.',
                            ),
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () async {
                                      await openReportDetail(
                                        context,
                                        item.report.id,
                                      );
                                      if (mounted) await _load();
                                    },
                              child: const Text('Lihat detail dan linimasa'),
                            ),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                FilledButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _review(item.report, false),
                                  child: const Text('Verifikasi'),
                                ),
                                OutlinedButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _review(item.report, true),
                                  child: const Text('Tolak'),
                                ),
                                OutlinedButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _forward(item.report),
                                  child: const Text(
                                    'Teruskan: bukan wilayah saya',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
