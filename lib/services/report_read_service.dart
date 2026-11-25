import 'dart:typed_data';

import '../models/report.dart';
import '../models/report_detail.dart';
import '../models/report_progress.dart';

abstract interface class ReportReadService {
  Future<List<Report>> loadMyReports();
  Future<ReportDetail> loadReportDetail(String reportId);
  Future<Uint8List> loadReportPhoto(String url);
}

abstract interface class ReportHistoryReadService {
  Future<List<ReportHistoryEntry>> loadMyReportHistory();
}
