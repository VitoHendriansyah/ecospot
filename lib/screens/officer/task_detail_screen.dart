import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:provider/provider.dart';

import '../../models/profile.dart';
import '../../models/report.dart';
import '../../providers/auth_provider.dart';
import '../../providers/officer_provider.dart';
import '../../providers/report_detail_provider.dart';
import '../../services/image_service.dart';
import '../../services/report_read_service.dart';
import '../report/detail_screen.dart';

class TaskDetailPage extends StatelessWidget {
  const TaskDetailPage({
    super.key,
    required this.reportId,
    required this.officerId,
    required this.tasks,
    required this.service,
    required this.images,
    this.tileProviderFactory,
  });
  final String reportId;
  final String officerId;
  final OfficerProvider tasks;
  final ReportReadService service;
  final ImageService images;
  final TileProvider Function()? tileProviderFactory;
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (auth.status != AuthStatus.ready ||
        auth.profile?.id != officerId ||
        auth.profile?.role != UserRole.petugas) {
      return Scaffold(
        appBar: AppBar(title: const Text('Detail tugas')),
        body: const Center(
          child: Text('Sesi berubah. Masuk ulang sebagai petugas.'),
        ),
      );
    }
    return MultiProvider(
      providers: [
        Provider<ReportReadService>.value(value: service),
        ChangeNotifierProvider.value(value: tasks),
        ChangeNotifierProvider(
          create: (_) => ReportDetailProvider(service, reportId)..load(),
        ),
        ChangeNotifierProvider(create: (_) => TaskEvidenceProvider(images)),
      ],
      child: _TaskDetail(
        reportId: reportId,
        officerId: officerId,
        tileProviderFactory: tileProviderFactory,
      ),
    );
  }
}

class _TaskDetail extends StatelessWidget {
  const _TaskDetail({
    required this.reportId,
    required this.officerId,
    this.tileProviderFactory,
  });
  final String reportId;
  final String officerId;
  final TileProvider Function()? tileProviderFactory;
  @override
  Widget build(BuildContext context) {
    final tasks = context.watch<OfficerProvider>();
    final evidence = context.watch<TaskEvidenceProvider>();
    final detail = context.watch<ReportDetailProvider>();
    final report = detail.detail?.report;
    final busy = tasks.isBusy || evidence.locked || detail.isLoading;
    final assigned =
        report != null &&
        report.assignedTo == officerId &&
        tasks.find(reportId) != null;
    Future<void> afterAction(Report? updated) async {
      if (!context.mounted) return;
      if (updated != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              updated.status == ReportStatus.selesai
                  ? 'Tugas selesai. Foto bukti tersimpan.'
                  : 'Tugas mulai ditangani.',
            ),
          ),
        );
      }
      // A failed send must retain the loaded detail and the evidence form so
      // it can be retried offline/after reconnecting. The service checks access
      // and current status again on every submission.
      if (updated != null) await detail.load();
    }

    return PopScope(
      canPop: !tasks.isActing && !evidence.locked,
      child: Scaffold(
        body: ReportDetailScreen(
          viewerId: officerId,
          viewerRole: UserRole.petugas,
          tileProviderFactory: tileProviderFactory,
          liveReady: () => !tasks.isBusy && !evidence.locked,
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .45,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (tasks.error != null || evidence.error != null)
                    _TaskErrorNotice(
                      messages: [
                        if (tasks.error != null) tasks.error!,
                        if (evidence.error != null) evidence.error!,
                      ],
                    ),
                  if (!assigned && !detail.isLoading)
                    const Text(
                      'Laporan tidak lagi tersedia sebagai tugas Anda. Kembali dan muat ulang.',
                    ),
                  if (assigned && report.status == ReportStatus.diverifikasi)
                    FilledButton(
                      onPressed: busy
                          ? null
                          : () async {
                              final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (context) => AlertDialog(
                                  title: const Text('Mulai tangani laporan?'),
                                  content: const Text(
                                    'Status laporan akan menjadi Diproses.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(context, false),
                                      child: const Text('Batal'),
                                    ),
                                    FilledButton(
                                      onPressed: () =>
                                          Navigator.pop(context, true),
                                      child: const Text('Ya, mulai'),
                                    ),
                                  ],
                                ),
                              );
                              if (!context.mounted ||
                                  confirmed != true ||
                                  context.read<AuthProvider>().profile?.id !=
                                      officerId) {
                                return;
                              }
                              await afterAction(await tasks.start(reportId));
                            },
                      child: const Text('Mulai Tangani'),
                    ),
                  if (assigned && report.status == ReportStatus.diproses) ...[
                    const Text('Foto bukti setelah penanganan wajib diunggah.'),
                    if (evidence.photo != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Image.memory(
                          evidence.photo!.bytes,
                          height: 100,
                          fit: BoxFit.contain,
                        ),
                      ),
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: busy || !evidence.canReplace
                              ? null
                              : () => evidence.pick(PhotoSource.camera),
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: const Text('Kamera'),
                        ),
                        OutlinedButton.icon(
                          onPressed: busy || !evidence.canReplace
                              ? null
                              : () => evidence.pick(PhotoSource.gallery),
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('Galeri'),
                        ),
                      ],
                    ),
                    if (!evidence.canReplace && !evidence.locked)
                      const Text(
                        'Percobaan ulang memakai foto bukti yang sama.',
                      ),
                    FilledButton(
                      onPressed: busy
                          ? null
                          : () async {
                              final updated = await evidence.submit(
                                tasks,
                                reportId,
                              );
                              await afterAction(updated);
                            },
                      child: const Text('Selesaikan'),
                    ),
                  ],
                  if (assigned && report.status == ReportStatus.selesai)
                    const Text(
                      'Tugas selesai. Foto sebelum dan sesudah tersedia pada detail.',
                    ),
                  if (tasks.isActing || evidence.locked) ...[
                    const LinearProgressIndicator(),
                    Text(
                      evidence.isSending
                          ? evidence.progress
                          : evidence.isPicking
                          ? 'Menyiapkan foto…'
                          : 'Memperbarui status…',
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TaskErrorNotice extends StatelessWidget {
  const _TaskErrorNotice({required this.messages});
  final List<String> messages;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.errorContainer,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.error),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline, color: colors.onErrorContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Perhatian',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: colors.onErrorContainer,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (final message in messages)
                    Text(
                      message,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onErrorContainer,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
