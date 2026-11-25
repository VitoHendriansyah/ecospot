enum ReporterBadge {
  first('pelapor_pertama', 'Pelapor Pertama'),
  active('pelapor_aktif', 'Pelapor Aktif'),
  guardian('penjaga_lingkungan', 'Penjaga Lingkungan');

  const ReporterBadge(this.code, this.label);
  final String code;
  final String label;

  static ReporterBadge fromCode(String code) =>
      values.firstWhere((badge) => badge.code == code);
}

/// Values and progress are calculated by reporter_stats, never awarded locally.
class ReporterStats {
  const ReporterStats({
    required this.reporterId,
    required this.totalPoints,
    required this.verifiedReports,
    required this.earnedBadges,
    required this.nextBadge,
    required this.remainingReports,
  });

  final String reporterId;
  final int totalPoints;
  final int verifiedReports;
  final List<ReporterBadge> earnedBadges;
  final ReporterBadge? nextBadge;
  final int remainingReports;

  factory ReporterStats.fromJson(Map<String, dynamic> json) => ReporterStats(
    reporterId: json['reporter_id'] as String,
    totalPoints: (json['total_points'] as num).toInt(),
    verifiedReports: (json['verified_reports'] as num).toInt(),
    earnedBadges: List.unmodifiable(
      (json['earned_badges'] as List).map(
        (value) => ReporterBadge.fromCode(value as String),
      ),
    ),
    nextBadge: json['next_badge'] == null
        ? null
        : ReporterBadge.fromCode(json['next_badge'] as String),
    remainingReports: (json['remaining_reports'] as num).toInt(),
  );
}
