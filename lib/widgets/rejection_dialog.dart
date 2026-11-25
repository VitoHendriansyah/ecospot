import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/profile.dart';
import '../models/report.dart';
import '../providers/admin_provider.dart';
import '../providers/auth_provider.dart';

class RejectionDialog extends StatefulWidget {
  const RejectionDialog({
    super.key,
    required this.report,
    required this.viewerId,
  });
  final Report report;
  final String viewerId;
  @override
  State<RejectionDialog> createState() => _RejectionDialogState();
}

class _RejectionDialogState extends State<RejectionDialog> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    final auth = context.watch<AuthProvider>();
    final allowed =
        auth.status == AuthStatus.ready &&
        auth.profile?.id == widget.viewerId &&
        auth.profile?.role == UserRole.admin;
    if (!allowed) {
      return AlertDialog(
        title: const Text('Sesi berubah'),
        content: const Text(
          'Masuk ulang sebagai admin sebelum menolak laporan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Tutup'),
          ),
        ],
      );
    }
    return PopScope(
      canPop: !admin.isActing,
      child: AlertDialog(
        title: const Text('Tolak laporan'),
        content: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Alasan akan ditampilkan kepada pelapor.'),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _reason,
                  enabled: !admin.isBusy,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Alasan penolakan',
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Alasan penolakan wajib diisi.'
                      : null,
                ),
                if (admin.error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(admin.error!),
                  ),
                if (admin.isActing)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: LinearProgressIndicator(),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: admin.isBusy
                ? null
                : () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: admin.isBusy
                ? null
                : () async {
                    if (!_form.currentState!.validate()) return;
                    final updated = await admin.reject(
                      widget.report,
                      _reason.text,
                    );
                    if (context.mounted &&
                        updated != null &&
                        context.read<AuthProvider>().profile?.id ==
                            widget.viewerId) {
                      Navigator.pop(context, true);
                    }
                  },
            child: const Text('Tolak laporan'),
          ),
        ],
      ),
    );
  }
}
