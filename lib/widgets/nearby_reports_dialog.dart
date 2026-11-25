import 'package:flutter/material.dart';

import '../models/report.dart';
import '../models/report_submission.dart';

class NearbyReportsDialog extends StatefulWidget {
  const NearbyReportsDialog({super.key, required this.reports});
  final List<Report> reports;
  @override
  State<NearbyReportsDialog> createState() => _NearbyReportsDialogState();
}

class _NearbyReportsDialogState extends State<NearbyReportsDialog> {
  late String _selected = widget.reports.first.id;
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Ada laporan di dekat sini'),
    content: SizedBox(
      width: double.maxFinite,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .45,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Ditemukan laporan aktif dalam 50 meter. Pilih laporan yang ingin didukung, atau tetap kirim laporan baru.',
              ),
              const SizedBox(height: 12),
              for (final report in widget.reports)
                Card(
                  color: _selected == report.id
                      ? Theme.of(context).colorScheme.secondaryContainer
                      : null,
                  child: ListTile(
                    selected: _selected == report.id,
                    onTap: () => setState(() => _selected = report.id),
                    leading: Icon(
                      _selected == report.id
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                    ),
                    title: Text(report.wasteLabel),
                    subtitle: Text(
                      '${report.status.label} • ${report.supportCount} dukungan\n'
                      '${report.description?.isNotEmpty == true ? report.description : report.address ?? 'Lokasi: ${report.position.latitude.toStringAsFixed(5)}, ${report.position.longitude.toStringAsFixed(5)}'}',
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      TextButton(
        onPressed: () =>
            Navigator.pop(context, const DuplicateChoice.keepSending()),
        child: const Text('Tetap kirim'),
      ),
      FilledButton(
        onPressed: () =>
            Navigator.pop(context, DuplicateChoice.support(_selected)),
        child: const Text('Dukung laporan itu'),
      ),
    ],
  );
}
