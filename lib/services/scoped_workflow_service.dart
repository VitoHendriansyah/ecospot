import '../models/admin_report.dart';
import '../models/profile.dart';
import '../models/report.dart';

abstract interface class ScopedWorkflowService {
  Future<List<AdminReport>> loadReviewQueue();
  Future<void> reviewReport(
    Report report, {
    required bool reject,
    String? reason,
  });
  Future<void> routeReport(
    Report report, {
    required String action,
    String? targetId,
    required String reason,
    required String requestId,
  });
  Future<List<Profile>> loadEligibleOfficers(Report report);
  Future<Profile> manageScopedUser(
    Profile user,
    UserRole role,
    String wilayahId,
  );
}
