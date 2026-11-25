import 'package:flutter/material.dart';

import '../models/report.dart';

Color reportStatusColor(ReportStatus status) => switch (status) {
  ReportStatus.baru => Colors.red,
  ReportStatus.diverifikasi => Colors.blue,
  ReportStatus.diproses => Colors.orange,
  ReportStatus.selesai => Colors.green,
  ReportStatus.ditolak => Colors.grey,
};

class StatusMarker extends StatelessWidget {
  const StatusMarker({super.key, required this.report, required this.onTap});
  final Report report;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Laporan ${report.wasteLabel}, ${report.status.label}',
    button: true,
    child: Tooltip(
      message: '${report.wasteLabel} · ${report.status.label}',
      child: InkResponse(
        onTap: onTap,
        radius: 28,
        child: SizedBox.square(
          dimension: 48,
          child: Center(
            child: ReportMarkerDot(color: reportStatusColor(report.status)),
          ),
        ),
      ),
    ),
  );
}

class ReportMarkerDot extends StatelessWidget {
  const ReportMarkerDot({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 24,
    height: 24,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color,
      border: Border.all(color: Colors.white, width: 2.5),
      boxShadow: const [
        BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 1)),
      ],
    ),
  );
}
