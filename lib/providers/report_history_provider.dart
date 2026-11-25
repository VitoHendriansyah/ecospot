import 'package:flutter/foundation.dart';

import '../models/report.dart';
import '../models/report_progress.dart';
import '../services/report_read_service.dart';
import '../services/report_service.dart';

class ReportHistoryProvider extends ChangeNotifier {
  ReportHistoryProvider(this._service);
  final ReportReadService _service;
  List<Report> reports = const [];
  Map<String, ReportProgress> progressById = const {};
  bool isLoading = false;
  bool initialized = false;
  String? error;
  bool _disposed = false;

  Future<void> refresh() async {
    if (isLoading || _disposed) return;
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final service = _service;
      final entries = service is ReportHistoryReadService
          ? await (service as ReportHistoryReadService).loadMyReportHistory()
          : null;
      final result = entries == null
          ? await service.loadMyReports()
          : entries.map((entry) => entry.report).toList();
      if (_disposed) return;
      progressById = Map.unmodifiable({
        if (entries != null)
          for (final entry in entries) entry.report.id: entry.progress,
      });
      reports = List.unmodifiable(
        [...result]..sort((a, b) {
          final time = (b.createdAt ?? DateTime(1970)).compareTo(
            a.createdAt ?? DateTime(1970),
          );
          return time != 0 ? time : b.id.compareTo(a.id);
        }),
      );
    } catch (failure) {
      if (_disposed) return;
      error = failure is ReportFailure
          ? failure.message
          : 'Riwayat belum dapat dimuat. Silakan coba lagi.';
    } finally {
      isLoading = false;
      initialized = true;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
