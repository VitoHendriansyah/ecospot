import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:provider/provider.dart';

import '../../models/profile.dart';
import '../../models/report.dart';
import '../../providers/auth_provider.dart';
import '../../providers/officer_provider.dart';
import '../../services/image_service.dart';
import '../../services/report_read_service.dart';
import '../../widgets/report_card.dart';
import 'task_detail_screen.dart';
import '../../services/realtime_service.dart';
import '../../widgets/realtime_refresh.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key, this.tileProviderFactory});
  final TileProvider Function()? tileProviderFactory;
  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> with WidgetsBindingObserver {
  OfficerProvider? _tasks;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tasks = context.read<OfficerProvider?>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_tasks?.refresh());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A camera/settings/notification-panel round trip must not lock the form
    // through a refresh of the task list hidden underneath its detail route.
    if (state == AppLifecycleState.resumed &&
        ModalRoute.of(context)?.isCurrent == true) {
      unawaited(_tasks?.refresh());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final tasks = context.watch<OfficerProvider?>();
    if (auth.status != AuthStatus.ready ||
        auth.profile?.role != UserRole.petugas ||
        tasks == null) {
      return const Center(
        child: Text('Daftar tugas hanya tersedia untuk petugas.'),
      );
    }
    return RealtimeRefresh(
      request: const LiveRequest.reports(),
      viewerId: tasks.officerId,
      refresh: tasks.refresh,
      canRefresh: () => !tasks.isBusy,
      child: _taskList(context, tasks),
    );
  }

  Widget _taskList(BuildContext context, OfficerProvider tasks) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              const Expanded(child: Text('Tugas saya')),
              IconButton(
                tooltip: 'Muat ulang tugas',
                onPressed: tasks.isBusy ? null : tasks.refresh,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final status in [
                null,
                ReportStatus.diverifikasi,
                ReportStatus.diproses,
                ReportStatus.selesai,
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(status?.label ?? 'Semua'),
                    selected: tasks.filter == status,
                    onSelected: (_) => tasks.selectFilter(status),
                  ),
                ),
            ],
          ),
        ),
        if (tasks.isLoading) const LinearProgressIndicator(),
        if (tasks.error != null)
          Padding(padding: const EdgeInsets.all(12), child: Text(tasks.error!)),
        Expanded(
          child: RefreshIndicator(
            onRefresh: tasks.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(12),
              children: [
                if (!tasks.isLoading && tasks.visible.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Text('Belum ada tugas pada status ini.'),
                  ),
                for (final report in tasks.visible)
                  ReportCard(
                    report: report,
                    onTap: () async {
                      final service = context.read<ReportReadService?>();
                      final images = context.read<ImageService?>();
                      if (service == null || images == null) return;
                      await Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => TaskDetailPage(
                            reportId: report.id,
                            officerId: tasks.officerId,
                            tasks: tasks,
                            service: service,
                            images: images,
                            tileProviderFactory: widget.tileProviderFactory,
                          ),
                        ),
                      );
                      if (mounted) await tasks.refresh();
                    },
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
