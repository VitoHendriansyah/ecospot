import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/report.dart';
import '../models/report_submission.dart';
import '../models/wilayah.dart';
import '../providers/auth_provider.dart';
import '../services/admin_service.dart';
import '../services/scoped_workflow_service.dart';
import '../services/wilayah_service.dart';

bool wilayahWithin(List<Wilayah> rows, String? target, String? scope) {
  final seen = <String>{};
  while (target != null && seen.add(target)) {
    if (target == scope) return true;
    target = rows.where((w) => w.id == target).firstOrNull?.parentId;
  }
  return false;
}

class RoutingActionDialog extends StatefulWidget {
  const RoutingActionDialog({
    super.key,
    required this.report,
    required this.move,
  });
  final Report report;
  final bool move;
  @override
  State<RoutingActionDialog> createState() => _RoutingActionDialogState();
}

class _RoutingActionDialogState extends State<RoutingActionDialog> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  final _requestId = newReportId();
  List<Wilayah> _rows = [];
  String? _target;
  String? _error;
  bool _busy = false;
  bool _attempted = false;
  @override
  void initState() {
    super.initState();
    if (widget.move) _load();
  }

  Future<void> _load() async {
    try {
      final rows = await context.read<WilayahService>().loadWilayah();
      if (mounted) setState(() => _rows = rows);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Daftar kelurahan belum dapat dimuat. Tutup dan coba lagi.',
        );
      }
    }
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _attempted = true;
      _error = null;
    });
    try {
      await context.read<ScopedWorkflowService>().routeReport(
        widget.report,
        action: widget.move ? 'pindah' : 'teruskan',
        targetId: _target,
        reason: _reason.text.trim(),
        requestId: _requestId,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is AdminFailure
              ? e.message
              : 'Tindakan belum selesai. Muat ulang sebelum mencoba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = context.watch<AuthProvider>().profile?.wilayahId;
    final targets = _rows
        .where(
          (w) => w.level == 'kelurahan' && wilayahWithin(_rows, w.id, scope),
        )
        .toList();
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text(
          widget.move
              ? 'Pindahkan ke kelurahan'
              : 'Teruskan: bukan wilayah saya',
        ),
        content: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.move
                      ? 'Laporan tetap Baru. Pilih kelurahan yang benar.'
                      : 'Laporan tetap Baru dan diteruskan ke admin kecamatan untuk diperiksa.',
                ),
                if (widget.move)
                  DropdownButtonFormField<String>(
                    initialValue: _target,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Kelurahan tujuan',
                    ),
                    items: [
                      for (final w in targets)
                        DropdownMenuItem(value: w.id, child: Text(w.name)),
                    ],
                    onChanged: _busy || _attempted
                        ? null
                        : (id) => setState(() => _target = id),
                    validator: (v) =>
                        v == null ? 'Pilih kelurahan tujuan.' : null,
                  ),
                TextFormField(
                  controller: _reason,
                  enabled: !_busy && !_attempted,
                  maxLines: 3,
                  maxLength: 1000,
                  decoration: const InputDecoration(
                    labelText: 'Alasan (wajib)',
                  ),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Alasan wajib diisi.'
                      : null,
                ),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (_attempted && !_busy)
                  const Text(
                    'Coba lagi memakai isian yang sama. Tutup dialog jika perlu mengubah isian.',
                  ),
                if (_busy) const LinearProgressIndicator(),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(widget.move ? 'Pindahkan' : 'Teruskan'),
          ),
        ],
      ),
    );
  }
}
