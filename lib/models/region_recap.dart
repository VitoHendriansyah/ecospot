import 'report.dart';

enum RecapPeriod {
  today('today', 'Hari ini'),
  sevenDays('7d', '7 hari'),
  thirtyDays('30d', '30 hari'),
  year('year', 'Per tahun'),
  all('all', 'Semua');

  const RecapPeriod(this.databaseValue, this.label);
  final String databaseValue;
  final String label;
}

Map<String, dynamic> _object(Object? value) =>
    Map<String, dynamic>.from(value as Map);
List<T> _list<T>(Object? value, T Function(Map<String, dynamic>) parse) =>
    (value as List).map((row) => parse(_object(row))).toList(growable: false);
Map<ReportStatus, int> _counts(Object? value) {
  final source = _object(value);
  return Map.unmodifiable({
    for (final status in ReportStatus.values)
      status: (source[status.name] as num).toInt(),
  });
}

class RegionOption {
  const RegionOption({
    required this.id,
    required this.name,
    required this.level,
    this.parentId,
  });
  final String id;
  final String name;
  final String level;
  final String? parentId;
  factory RegionOption.fromJson(Map<String, dynamic> json) => RegionOption(
    id: json['id'] as String,
    name: json['nama'] as String,
    level: json['level'] as String,
    parentId: json['parent_id'] as String?,
  );
}

class RegionRecapRow {
  const RegionRecapRow({
    required this.id,
    required this.name,
    required this.level,
    required this.total,
    this.counts = const {},
  });
  final String? id;
  final String name;
  final String level;
  final int total;
  final Map<ReportStatus, int> counts;
  int count(ReportStatus status) => counts[status] ?? 0;
  factory RegionRecapRow.fromJson(Map<String, dynamic> json) => RegionRecapRow(
    id: json['id'] as String?,
    name: json['nama'] as String,
    level: json['level'] as String,
    total: (json['total'] as num).toInt(),
    counts: _counts(json['counts']),
  );
}

class YearRecap {
  const YearRecap({
    required this.year,
    required this.total,
    this.counts = const {},
  });
  final int year;
  final int total;
  final Map<ReportStatus, int> counts;
  int count(ReportStatus status) => counts[status] ?? 0;
  factory YearRecap.fromJson(Map<String, dynamic> json) => YearRecap(
    year: (json['year'] as num).toInt(),
    total: (json['total'] as num).toInt(),
    counts: _counts(json['counts']),
  );
}

class MonthRecap {
  const MonthRecap({
    required this.month,
    required this.total,
    this.counts = const {},
  });
  final int month;
  final int total;
  final Map<ReportStatus, int> counts;
  int count(ReportStatus status) => counts[status] ?? 0;
  factory MonthRecap.fromJson(Map<String, dynamic> json) => MonthRecap(
    month: (json['month'] as num).toInt(),
    total: (json['total'] as num).toInt(),
    counts: _counts(json['counts']),
  );
}

class ResponseMetric {
  const ResponseMetric({
    required this.key,
    required this.n,
    this.meanSeconds,
    this.medianSeconds,
  });
  final String key;
  final int n;
  final double? meanSeconds;
  final double? medianSeconds;
  factory ResponseMetric.fromJson(Map<String, dynamic> json) => ResponseMetric(
    key: json['key'] as String,
    n: (json['n'] as num).toInt(),
    meanSeconds: (json['mean_seconds'] as num?)?.toDouble(),
    medianSeconds: (json['median_seconds'] as num?)?.toDouble(),
  );
}

class RegionRecap {
  const RegionRecap({
    required this.scope,
    required this.selected,
    required this.regions,
    required this.groupLevel,
    required this.period,
    required this.asOf,
    required this.total,
    this.periodStart,
    this.periodEnd,
    this.years = const [],
    this.selectedYear,
    this.counts = const {},
    this.rows = const [],
    this.annual = const [],
    this.monthly = const [],
    this.durations = const [],
    this.forwardedCount = 0,
    this.waitingVerificationCount = 0,
    this.unassignedCount = 0,
  });
  final RegionOption scope;
  final RegionOption selected;
  final List<RegionOption> regions;
  final String groupLevel;
  final RecapPeriod period;
  final DateTime asOf;
  final DateTime? periodStart;
  final DateTime? periodEnd;
  final List<int> years;
  final int? selectedYear;
  final int total;
  final Map<ReportStatus, int> counts;
  final List<RegionRecapRow> rows;
  final List<YearRecap> annual;
  final List<MonthRecap> monthly;
  final List<ResponseMetric> durations;
  final int forwardedCount;
  final int waitingVerificationCount;
  final int unassignedCount;
  int count(ReportStatus status) => counts[status] ?? 0;

  factory RegionRecap.fromJson(Map<String, dynamic> json) => RegionRecap(
    scope: RegionOption.fromJson(_object(json['scope'])),
    selected: RegionOption.fromJson(_object(json['selected'])),
    regions: List.unmodifiable(_list(json['regions'], RegionOption.fromJson)),
    groupLevel: json['group_level'] as String,
    period: RecapPeriod.values.firstWhere(
      (p) => p.databaseValue == json['period'],
    ),
    asOf: DateTime.parse(json['as_of'] as String),
    periodStart: json['period_start'] == null
        ? null
        : DateTime.parse(json['period_start'] as String),
    periodEnd: json['period_end'] == null
        ? null
        : DateTime.parse(json['period_end'] as String),
    years: List.unmodifiable(
      (json['years'] as List).map((value) => (value as num).toInt()),
    ),
    selectedYear: (json['selected_year'] as num?)?.toInt(),
    total: (json['total'] as num).toInt(),
    counts: _counts(json['counts']),
    rows: List.unmodifiable(_list(json['rows'], RegionRecapRow.fromJson)),
    annual: List.unmodifiable(_list(json['annual'], YearRecap.fromJson)),
    monthly: List.unmodifiable(_list(json['monthly'], MonthRecap.fromJson)),
    durations: List.unmodifiable(
      _list(json['durations'], ResponseMetric.fromJson),
    ),
    forwardedCount: (json['forwarded_count'] as num).toInt(),
    waitingVerificationCount: (json['waiting_verification_count'] as num)
        .toInt(),
    unassignedCount: (json['unassigned_count'] as num).toInt(),
  );
}
