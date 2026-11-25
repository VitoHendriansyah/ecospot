import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/profile.dart';
import '../models/report.dart';
import '../providers/auth_provider.dart';
import '../providers/wilayah_selection.dart';
import '../services/wilayah_service.dart';
import 'wilayah_fields.dart';

Future<String?> chooseWilayah(
  BuildContext context,
  WilayahService service,
) async {
  final selection = WilayahSelection(service)..load();
  final form = GlobalKey<FormState>();
  try {
    return await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Pilih wilayah laporan'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Form(
              key: form,
              child: WilayahFields(selection: selection),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(context, selection.kelurahanId);
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  } finally {
    selection.dispose();
  }
}

class ReportWilayah extends StatefulWidget {
  const ReportWilayah({super.key, required this.report, required this.onSaved});
  final Report report;
  final Future<void> Function() onSaved;
  @override
  State<ReportWilayah> createState() => _ReportWilayahState();
}

class _ReportWilayahState extends State<ReportWilayah> {
  bool _saving = false;
  Future<void> _fill(WilayahService service) async {
    final id = await chooseWilayah(context, service);
    if (!mounted || id == null) return;
    setState(() => _saving = true);
    try {
      await service.setReportWilayah(widget.report.id, id);
      if (mounted) {
        await widget.onSaved();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Wilayah belum tersimpan. Periksa cakupan akun lalu muat ulang laporan.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<AuthProvider?>()?.profile;
    final service = context.read<WilayahService?>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Kecamatan: ${widget.report.kecamatan ?? 'Belum ditentukan'}'),
        Text('Kelurahan: ${widget.report.kelurahan ?? 'Belum ditentukan'}'),
        if (widget.report.wilayahId == null &&
            profile?.role == UserRole.admin &&
            profile?.wilayahLevel == 'kota' &&
            service != null)
          OutlinedButton.icon(
            onPressed: _saving ? null : () => _fill(service),
            icon: const Icon(Icons.edit_location_alt_outlined),
            label: Text(
              _saving ? 'Menyimpan wilayah…' : 'Isi wilayah laporan lama',
            ),
          ),
      ],
    );
  }
}
