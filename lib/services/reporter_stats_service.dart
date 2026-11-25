import '../models/reporter_stats.dart';

abstract interface class ReporterStatsService {
  Future<ReporterStats> loadReporterStats();
}

class ReporterStatsFailure implements Exception {
  const ReporterStatsFailure(this.message);
  final String message;
}
