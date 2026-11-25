import '../models/report.dart';
import '../models/report_submission.dart';

abstract interface class OfficerService {
  Future<List<Report>> loadAssignedReports();
  Future<Report> startTask(String reportId);
  Future<Report> completeTask({
    required String reportId,
    required String officerId,
    required ReportPhoto photo,
    required void Function(String) onProgress,
  });
}

class OfficerFailure implements Exception {
  const OfficerFailure(this.message);
  final String message;
}
