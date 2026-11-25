import 'package:flutter/material.dart';

import '../models/report.dart';
import '../models/report_submission.dart';
import '../providers/report_provider.dart';
import 'status_marker.dart';

class MapFilterSheet extends StatefulWidget {
  const MapFilterSheet({super.key, required this.reports});
  final ReportProvider reports;
  @override
  State<MapFilterSheet> createState() => _MapFilterSheetState();
}

class _MapFilterSheetState extends State<MapFilterSheet> {
  late final _statuses = {...widget.reports.selectedStatuses};
  late final _types = {...widget.reports.selectedWasteTypes};
  late int? _radiusKm = widget.reports.selectedRadiusKm;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.reports,
    builder: (context, _) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Filter laporan',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text(
              'Pilih status dan jenis sampah. Tanpa pilihan berarti semua.',
            ),
            const SizedBox(height: 16),
            Text('Status', style: Theme.of(context).textTheme.titleMedium),
            Wrap(
              spacing: 8,
              children: [
                for (final status in ReportStatus.values.where(
                  (s) => s != ReportStatus.ditolak,
                ))
                  FilterChip(
                    label: Text(status.label),
                    selected: _statuses.contains(status),
                    avatar: Icon(
                      Icons.circle,
                      size: 12,
                      color: reportStatusColor(status),
                    ),
                    onSelected: (value) => setState(() {
                      value ? _statuses.add(status) : _statuses.remove(status);
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Jenis sampah',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final type in WasteType.values)
                  FilterChip(
                    label: Text(type.label),
                    selected: _types.contains(type),
                    onSelected: (value) => setState(() {
                      value ? _types.add(type) : _types.remove(type);
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Text('Radius', style: Theme.of(context).textTheme.titleMedium),
            Text(
              widget.reports.canFilterRadius
                  ? 'Dari ${widget.reports.radiusCenterLabel?.toLowerCase() ?? 'titik pilihan'}. Hasil pencarian dipakai lebih dahulu; hapus pencarian untuk memakai lokasi saya.'
                  : widget.reports.radiusUnavailableMessage,
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final radius in [null, 1, 3, 5])
                  ChoiceChip(
                    label: Text(radius == null ? 'Semua' : '$radius km'),
                    selected: _radiusKm == radius,
                    onSelected:
                        radius != null && !widget.reports.canFilterRadius
                        ? null
                        : (_) => setState(() => _radiusKm = radius),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                TextButton(
                  onPressed: () {
                    widget.reports.clearFilters();
                    Navigator.pop(context);
                  },
                  child: const Text('Reset filter'),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: () {
                    widget.reports.setFilters(
                      statuses: _statuses,
                      wasteTypes: _types,
                    );
                    widget.reports.setRadius(_radiusKm);
                    Navigator.pop(context);
                  },
                  child: const Text('Terapkan'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
