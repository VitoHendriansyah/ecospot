import '../models/report.dart';
import '../models/report_submission.dart';

abstract interface class ReportSubmissionService {
  Future<Report> submitReport(
    ReportSubmission submission, {
    required void Function(String message) onProgress,
  });
}
