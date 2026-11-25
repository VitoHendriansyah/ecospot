import '../models/admin_report.dart';
import '../models/profile.dart';
import '../models/report.dart';

abstract interface class AdminService {
  Future<List<AdminReport>> loadAdminReports();
  Future<List<Profile>> loadOfficers();
  Future<Report> verifyReport(String reportId);
  Future<Report> rejectReport(String reportId, String reason);
  Future<Report> assignOfficer(Report report, String officerId);
}

class AdminFailure implements Exception {
  const AdminFailure(this.message);
  final String message;
}
