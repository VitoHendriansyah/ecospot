import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/profile.dart';
import '../../models/report.dart';
import '../../providers/admin_provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/admin_service.dart';

class AssignmentPage extends StatelessWidget {
  const AssignmentPage({
    super.key,
    required this.report,
    required this.viewerId,
    required this.admin,
    required this.service,
  });
  final Report report;
  final String viewerId;
  final AdminProvider admin;
  final AdminService service;
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (auth.status != AuthStatus.ready ||
        auth.profile?.id != viewerId ||
        auth.profile?.role != UserRole.admin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Penugasan petugas')),
        body: const Center(
          child: Text('Sesi berubah. Masuk ulang sebagai admin.'),
        ),
      );
    }
    return ChangeNotifierProvider.value(
      value: admin,
      child: ChangeNotifierProvider(
        key: ValueKey('$viewerId:${report.id}'),
        create: (_) => OfficerAssignmentProvider(
          service,
          report.assignedTo,
          report: report,
        )..load(),
        child: AssignScreen(report: report, viewerId: viewerId),
      ),
    );
  }
}

class AssignScreen extends StatelessWidget {
  const AssignScreen({super.key, required this.report, required this.viewerId});
  final Report report;
  final String viewerId;
  @override
  Widget build(BuildContext context) {
    final state = context.watch<OfficerAssignmentProvider>();
    final admin = context.watch<AdminProvider>();
    final disabled = admin.isBusy || state.isLoading;
    return PopScope(
      canPop: !admin.isActing,
      child: Scaffold(
        appBar: AppBar(title: const Text('Penugasan petugas')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                report.wasteLabel,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              const Text(
                'Pilih petugas untuk laporan Diverifikasi. Penugasan tidak mengubah status laporan.',
              ),
              const SizedBox(height: 24),
              if (state.isLoading) const LinearProgressIndicator(),
              if (state.error != null) ...[
                Text(state.error!),
                TextButton(
                  onPressed: disabled ? null : state.load,
                  child: const Text('Coba muat petugas lagi'),
                ),
              ],
              if (!state.isLoading &&
                  state.error == null &&
                  state.officers.isEmpty)
                const Text(
                  'Belum ada akun Petugas. Siapkan akun Petugas terlebih dahulu.',
                ),
              if (state.officers.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: state.selectedId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Petugas'),
                  items: [
                    for (final officer in state.officers)
                      DropdownMenuItem(
                        value: officer.id,
                        child: Text(
                          officer.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: disabled || state.error != null
                      ? null
                      : state.select,
                ),
              if (state.selectedId != null &&
                  state.selectedId == report.assignedTo)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'Petugas ini sudah ditugaskan pada laporan tersebut.',
                  ),
                ),
              if (admin.error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(admin.error!),
                ),
              if (admin.isActing)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    children: [
                      LinearProgressIndicator(),
                      Text('Menyimpan penugasan…'),
                    ],
                  ),
                ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed:
                    disabled ||
                        state.error != null ||
                        state.selected == null ||
                        state.selectedId == report.assignedTo
                    ? null
                    : () async {
                        final selected = state.selected!;
                        final updated = await admin.assign(report, selected);
                        if (context.mounted &&
                            updated != null &&
                            context.read<AuthProvider>().profile?.id ==
                                viewerId) {
                          Navigator.pop(context, true);
                        }
                      },
                child: const Text('Simpan penugasan'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
