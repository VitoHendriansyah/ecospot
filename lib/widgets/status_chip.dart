import 'package:flutter/material.dart';

import '../models/report.dart';
import 'status_marker.dart';

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status});
  final ReportStatus status;
  @override
  Widget build(BuildContext context) => Chip(
    avatar: Icon(Icons.circle, size: 12, color: reportStatusColor(status)),
    label: Text(status.label),
  );
}
