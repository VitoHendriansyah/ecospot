import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:provider/provider.dart';

import '../../models/profile.dart';
import '../../models/report.dart';
import '../../models/report_detail.dart';
import '../../providers/auth_provider.dart';
import '../../providers/report_detail_provider.dart';
import '../../services/report_read_service.dart';
import '../../services/report_interaction_service.dart';
import '../../providers/report_interaction_provider.dart';
import '../../providers/report_provider.dart';
import '../../widgets/report_interactions.dart';
import '../../widgets/report_mini_map.dart';
import '../../widgets/report_photo_view.dart';
import '../../widgets/status_chip.dart';
import '../../widgets/status_timeline.dart';
import '../../widgets/realtime_refresh.dart';
import '../../widgets/report_wilayah.dart';
import '../../services/realtime_service.dart';

Future<void> openReportDetail(
  BuildContext context,
  String reportId, {
  TileProvider Function()? tileProviderFactory,
}) async {
  final auth = context.read<AuthProvider>();
  final profile = auth.profile;
  final service = context.read<ReportReadService?>();
  if (auth.status != AuthStatus.ready || profile == null || service == null) {
    return;
  }
  await Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => ReportDetailPage(
        reportId: reportId,
        viewerId: profile.id,
        viewerRole: profile.role,
        service: service,
        tileProviderFactory: tileProviderFactory,
      ),
    ),
  );
  if (context.mounted) await context.read<ReportProvider?>()?.refresh();
}

/// A pushed route outlives the home tabs. Dispose its data when the account changes.
class ReportDetailPage extends StatelessWidget {
  const ReportDetailPage({
    super.key,
    required this.reportId,
    required this.viewerId,
    required this.viewerRole,
    required this.service,
    this.tileProviderFactory,
  });
  final String reportId;
  final String viewerId;
  final UserRole viewerRole;
  final ReportReadService service;
  final TileProvider Function()? tileProviderFactory;
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (auth.status != AuthStatus.ready ||
        auth.profile?.id != viewerId ||
        auth.profile?.role != viewerRole) {
      return Scaffold(
        appBar: AppBar(title: const Text('Detail laporan')),
        body: const Center(
          child: Text(
            'Sesi berubah. Kembali dan masuk ulang untuk melihat laporan.',
          ),
        ),
      );
    }
    return Provider<ReportReadService>.value(
      value: service,
      child: ChangeNotifierProvider(
        key: ValueKey('$viewerId:${viewerRole.name}:$reportId'),
        create: (_) => ReportDetailProvider(service, reportId)..load(),
        child: ReportDetailScreen(
          viewerId: viewerId,
          viewerRole: viewerRole,
          tileProviderFactory: tileProviderFactory,
        ),
      ),
    );
  }
}

class ReportDetailScreen extends StatelessWidget {
  const ReportDetailScreen({
    super.key,
    required this.viewerId,
    required this.viewerRole,
    this.tileProviderFactory,
    this.liveReady,
  });
  final String viewerId;
  final UserRole viewerRole;
  final TileProvider Function()? tileProviderFactory;
  final bool Function()? liveReady;

  @override
  Widget build(BuildContext context) {
    final service = context.read<ReportInteractionService?>();
    final reportId = context.read<ReportDetailProvider>().reportId;
    final content = _ReportDetailContent(
      viewerId: viewerId,
      viewerRole: viewerRole,
      tileProviderFactory: tileProviderFactory,
      liveReady: liveReady,
    );
    if (service == null) return content;
    return ChangeNotifierProvider(
      key: ValueKey('interactions:$viewerId:$reportId'),
      create: (_) =>
          ReportInteractionProvider(service, reportId, viewerId)..load(),
      child: content,
    );
  }
}

class _ReportDetailContent extends StatelessWidget {
  const _ReportDetailContent({
    required this.viewerId,
    required this.viewerRole,
    this.tileProviderFactory,
    this.liveReady,
  });
  final String viewerId;
  final UserRole viewerRole;
  final TileProvider Function()? tileProviderFactory;
  final bool Function()? liveReady;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ReportDetailProvider>();
    final interactions = context.watch<ReportInteractionProvider?>();
    final detail = state.detail;
    Future<void> refresh() async {
      if (interactions?.isBusy == true) return;
      await Future.wait([
        state.load(),
        if (interactions != null) interactions.load(),
      ]);
    }

    return RealtimeRefresh(
      enabled: state.detail != null || state.isLoading,
      viewerId: viewerId,
      request: LiveRequest.detail(state.reportId),
      canRefresh: () =>
          !state.isBusy &&
          interactions?.isBusy != true &&
          (liveReady?.call() ?? true),
      refresh: () async {
        await state.load(background: true);
        if (state.detail != null && interactions != null) {
          await interactions.load();
        }
      },
      child: _scaffold(context, state, interactions, detail, refresh),
    );
  }

  Widget _scaffold(
    BuildContext context,
    ReportDetailProvider state,
    ReportInteractionProvider? interactions,
    ReportDetail? detail,
    Future<void> Function() refresh,
  ) {
    final canReadTimeline =
        viewerRole == UserRole.admin ||
        viewerRole == UserRole.verifikator ||
        detail?.report.reporterId == viewerId ||
        detail?.report.assignedTo == viewerId;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detail laporan'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang detail',
            onPressed: state.isLoading || interactions?.isBusy == true
                ? null
                : refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: state.isLoading
            ? const Center(child: CircularProgressIndicator())
            : detail == null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        state.error ?? 'Detail laporan belum tersedia.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: state.load,
                        child: const Text('Coba lagi'),
                      ),
                    ],
                  ),
                ),
              )
            : RefreshIndicator(
                onRefresh: refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      detail.report.wasteLabel,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: StatusChip(status: detail.report.status),
                    ),
                    const SizedBox(height: 16),
                    if (detail.report.status == ReportStatus.ditolak) ...[
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Alasan penolakan',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                detail.report.rejectionReason
                                            ?.trim()
                                            .isNotEmpty ==
                                        true
                                    ? detail.report.rejectionReason!
                                    : 'Alasan penolakan belum tersedia.',
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    _Photos(detail: detail),
                    const SizedBox(height: 16),
                    Text(
                      'Lokasi laporan',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    ReportMiniMap(
                      key: ValueKey(detail.report.id),
                      position: detail.report.position,
                      status: detail.report.status,
                      tileProviderFactory: tileProviderFactory,
                    ),
                    if (detail.report.address?.isNotEmpty == true)
                      Text(detail.report.address!),
                    ReportWilayah(report: detail.report, onSaved: refresh),
                    if (detail.report.wilayahSource == 'manual')
                      const Text(
                        'Wilayah dipilih manual. Periksa kecocokannya dengan titik laporan.',
                      ),
                    const SizedBox(height: 16),
                    Text('Jenis sampah: ${detail.report.wasteLabel}'),
                    Text('Volume: ${detail.report.volumeLabel}'),
                    const SizedBox(height: 16),
                    Text(
                      'Deskripsi',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      detail.report.description?.trim().isNotEmpty == true
                          ? detail.report.description!
                          : 'Tidak ada deskripsi.',
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Linimasa status',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    StatusTimeline(
                      logs: detail.logs,
                      routingLogs: detail.routingLogs,
                      canRead: canReadTimeline,
                    ),
                    const SizedBox(height: 24),
                    if (interactions != null)
                      ReportInteractions(
                        initialSupportCount: detail.report.supportCount,
                      )
                    else
                      Text('Dukungan: ${detail.report.supportCount}'),
                  ],
                ),
              ),
      ),
    );
  }
}

class _Photos extends StatelessWidget {
  const _Photos({required this.detail});
  final ReportDetail detail;
  Widget _group(BuildContext context, ReportPhotoType type, String title) {
    final photos = detail.photos.where((photo) => photo.type == type).toList();
    return Column(
      key: ValueKey('photos-${type.name}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (photos.isEmpty) Text('Belum ada foto ${type.name}.'),
        for (var i = 0; i < photos.length; i++)
          ReportPhotoView(
            key: ValueKey(photos[i].id),
            photo: photos[i],
            label: '$title ${i + 1}',
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) =>
      detail.report.status == ReportStatus.selesai
      ? Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _group(context, ReportPhotoType.sebelum, 'Foto sebelum'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _group(context, ReportPhotoType.sesudah, 'Foto sesudah'),
            ),
          ],
        )
      : _group(context, ReportPhotoType.sebelum, 'Foto laporan');
}
