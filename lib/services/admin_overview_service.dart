import '../models/admin_summary.dart';
import '../models/profile.dart';

abstract interface class AdminOverviewService {
  Future<AdminSummary> loadSummary();
  Future<List<Profile>> loadUsers();
  Future<Profile> changeRole(Profile user, UserRole role);
}
