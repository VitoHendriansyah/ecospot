import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:provider/provider.dart';

import '../../core/utils/report_date.dart';
import '../../models/admin_report.dart';
import '../../models/profile.dart';
import '../../models/report.dart';
import '../../providers/admin_provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/admin_service.dart';
import '../../widgets/report_photo_view.dart';
import '../../widgets/rejection_dialog.dart';
import '../../widgets/status_chip.dart';
import '../report/detail_screen.dart';
import 'assign_screen.dart';
import 'stats_screen.dart';
import 'users_screen.dart';
import '../../services/admin_overview_service.dart';
import '../../services/report_export_service.dart';
import '../../providers/admin_overview_provider.dart';
import '../../services/realtime_service.dart';
import '../../widgets/realtime_refresh.dart';
import '../../widgets/routing_action_dialog.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key, this.tileProviderFactory});
  final TileProvider Function()? tileProviderFactory;
  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen>
    with WidgetsBindingObserver {
  AdminProvider? _admin;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _admin = context.read<AdminProvider?>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          context.read<AuthProvider>().profile?.role == UserRole.admin) {
        unawaited(_admin?.refresh());
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        context.read<AuthProvider>().profile?.role == UserRole.admin) {
      unawaited(_admin?.refresh());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _showSuccess(AdminProvider admin) {
    if (mounted && admin.message != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(admin.message!)));
    }
  }

  Future<void> _verify(Report report) async {
    final viewer = context.read<AuthProvider>().profile!.id;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Verifikasi laporan?'),
        content: const Text(
          'Laporan akan berstatus Diverifikasi dan dapat ditugaskan kepada petugas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ya, verifikasi'),
          ),
        ],
      ),
    );
    if (!mounted ||
        confirmed != true ||
        context.read<AuthProvider>().profile?.id != viewer ||
        context.read<AuthProvider>().profile?.role != UserRole.admin) {
      return;
    }
    if (await _admin!.verify(report) != null) _showSuccess(_admin!);
  }

  Future<void> _reject(Report report) async {
    _admin!.clearFeedback();
    final viewer = context.read<AuthProvider>().profile!.id;
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ChangeNotifierProvider.value(
        value: _admin!,
        child: RejectionDialog(report: report, viewerId: viewer),
      ),
    );
    if (mounted && accepted == true) _showSuccess(_admin!);
  }

  Future<void> _assign(Report report) async {
    _admin!.clearFeedback();
    final viewer = context.read<AuthProvider>().profile!.id;
    final service = context.read<AdminService>();
    final accepted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AssignmentPage(
          report: report,
          viewerId: viewer,
          admin: _admin!,
          service: service,
        ),
      ),
    );
    if (mounted && accepted == true) _showSuccess(_admin!);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (auth.status != AuthStatus.ready ||
        auth.profile?.role != UserRole.admin) {
      return const Center(
        child: Text('Halaman ini hanya tersedia untuk admin.'),
      );
    }
    final admin = context.watch<AdminProvider?>();
    if (admin == null) {
      return const Center(child: Text('Layanan admin belum tersedia.'));
    }
    return RealtimeRefresh(
      request: const LiveRequest.reports(),
      viewerId: auth.profile!.id,
      refresh: admin.refresh,
      canRefresh: () => !admin.isBusy,
      child: _tabs(context, admin),
    );
  }

  Widget _tabs(BuildContext context, AdminProvider admin) {
    return DefaultTabController(
      length: 6,
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: [
                    Tab(text: 'Baru'),
                    Tab(text: 'Penugasan'),
                    Tab(text: 'Ditolak'),
                    Tab(text: 'Diteruskan'),
                    Tab(text: 'Statistik'),
                    Tab(text: 'Pengguna'),
                  ],
                ),
              ),
              Builder(
                builder: (context) {
                  final tabs = DefaultTabController.of(context);
                  return AnimatedBuilder(
                    animation: tabs,
                    builder: (context, _) => tabs.index < 4
                        ? IconButton(
                            tooltip: 'Muat ulang antrean',
                            onPressed: admin.isBusy ? null : admin.refresh,
                            icon: const Icon(Icons.refresh),
                          )
                        : const SizedBox.shrink(),
                  );
                },
              ),
            ],
          ),
          Builder(
            builder: (context) {
              final tabs = DefaultTabController.of(context);
              return AnimatedBuilder(
                animation: tabs,
                builder: (context, _) => tabs.index >= 4
                    ? const SizedBox.shrink()
                    : Column(
                        children: [
                          if (admin.isBusy) const LinearProgressIndicator(),
                          if (admin.error != null)
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(
                                admin.error!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                        ],
                      ),
              );
            },
          ),
          Expanded(
            child: TabBarView(
              children: [
                _list(admin, ReportStatus.baru),
                _list(admin, ReportStatus.diverifikasi),
                _list(admin, ReportStatus.ditolak),
                _list(admin, ReportStatus.baru, forwarded: true),
                const StatsScreen(),
                _advanced(const UsersScreen()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _advanced(Widget screen) {
    final service = context.read<AdminOverviewService?>();
    if (service == null) {
      return const Center(child: Text('Layanan admin belum tersedia.'));
    }
    return ChangeNotifierProvider(
      create: (_) => AdminOverviewProvider(
        service,
        context.read<AuthProvider>().profile!.id,
        context.read<CsvShareService?>() ?? ReportExportService(),
      ),
      child: screen,
    );
  }

  Widget _list(
    AdminProvider admin,
    ReportStatus status, {
    bool forwarded = false,
  }) {
    final items = admin.reports
        .where(
          (item) =>
              item.report.status == status &&
              (status != ReportStatus.baru ||
                  ((item.report.wilayahLevel == 'kecamatan' &&
                          item.report.routingVersion > 0) ==
                      forwarded)),
        )
        .toList();
    if (status == ReportStatus.ditolak) {
      items.sort((a, b) {
        final time = (b.report.createdAt ?? DateTime(1970)).compareTo(
          a.report.createdAt ?? DateTime(1970),
        );
        return time != 0 ? time : b.report.id.compareTo(a.report.id);
      });
    }
    return RefreshIndicator(
      onRefresh: admin.refresh,
      child: ListView.builder(
        key: PageStorageKey(status.name),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        itemCount: items.isEmpty ? 1 : items.length,
        itemBuilder: (context, index) => items.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  admin.isLoading
                      ? 'Memuat laporan…'
                      : forwarded
                      ? 'Belum ada laporan yang diteruskan ke kecamatan.'
                      : status == ReportStatus.baru
                      ? 'Belum ada laporan Baru dalam antrean.'
                      : status == ReportStatus.ditolak
                      ? 'Belum ada laporan Ditolak.'
                      : 'Belum ada laporan Diverifikasi untuk ditugaskan.',
                  textAlign: TextAlign.center,
                ),
              )
            : _card(admin, items[index]),
      ),
    );
  }

  Future<void> _openDetail(AdminProvider admin, Report report) async {
    await openReportDetail(
      context,
      report.id,
      tileProviderFactory: widget.tileProviderFactory,
    );
    if (mounted) await admin.refresh();
  }

  Widget _card(AdminProvider admin, AdminReport item) {
    final report = item.report;
    return Card(
      key: ValueKey('admin-report-${report.id}'),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: report.status == ReportStatus.ditolak && !admin.isBusy
            ? () => _openDetail(admin, report)
            : null,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                report.wasteLabel,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: StatusChip(status: report.status),
              ),
              if (report.createdAt != null)
                Text(formatReportDate(report.createdAt!)),
              const SizedBox(height: 8),
              if (item.photo != null)
                ReportPhotoView(
                  photo: item.photo!,
                  label: 'Foto laporan ${report.wasteLabel}',
                )
              else
                const Text('Belum ada foto laporan.'),
              Text(
                'Lokasi: ${report.address?.isNotEmpty == true ? report.address : '${report.position.latitude.toStringAsFixed(6)}, ${report.position.longitude.toStringAsFixed(6)}'}',
              ),
              Text('Volume: ${report.volumeLabel}'),
              Text(
                report.description?.trim().isNotEmpty == true
                    ? report.description!
                    : 'Tidak ada deskripsi.',
              ),
              TextButton(
                onPressed: admin.isBusy
                    ? null
                    : () => _openDetail(admin, report),
                child: const Text('Lihat detail dan linimasa'),
              ),
              if (report.status == ReportStatus.baru)
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: admin.isBusy ? null : () => _verify(report),
                      icon: const Icon(Icons.check),
                      label: const Text('Verifikasi'),
                    ),
                    if (report.wilayahLevel == 'kecamatan' &&
                        report.routingVersion > 0)
                      OutlinedButton.icon(
                        onPressed: admin.isBusy
                            ? null
                            : () async {
                                final done = await showDialog<bool>(
                                  context: context,
                                  barrierDismissible: false,
                                  builder: (_) => RoutingActionDialog(
                                    report: report,
                                    move: true,
                                  ),
                                );
                                if (mounted && done == true) {
                                  await admin.refresh();
                                }
                              },
                        icon: const Icon(Icons.move_down_outlined),
                        label: const Text('Pindahkan ke kelurahan'),
                      ),
                    OutlinedButton.icon(
                      onPressed: admin.isBusy ? null : () => _reject(report),
                      icon: const Icon(Icons.close),
                      label: const Text('Tolak'),
                    ),
                  ],
                )
              else if (report.status == ReportStatus.diverifikasi) ...[
                Text(
                  report.assignedTo == null
                      ? 'Belum ditugaskan'
                      : 'Ditugaskan: ${item.officerName ?? 'Petugas terpilih'}',
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: admin.isBusy ? null : () => _assign(report),
                  icon: const Icon(Icons.person_add_alt_1),
                  label: const Text('Atur petugas'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
