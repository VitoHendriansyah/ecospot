class RoutingLog {
  const RoutingLog({
    required this.id,
    required this.action,
    required this.from,
    required this.to,
    required this.reason,
    required this.createdAt,
    this.actorName,
  });
  final String id;
  final String action;
  final String from;
  final String to;
  final String reason;
  final DateTime createdAt;
  final String? actorName;
  factory RoutingLog.fromJson(Map<String, dynamic> json) => RoutingLog(
    id: json['id'] as String,
    action: json['aksi'] as String,
    from: json['from_nama'] as String,
    to: json['to_nama'] as String,
    reason: json['alasan'] as String,
    createdAt: DateTime.parse(json['created_at'] as String),
    actorName: (json['actor'] as Map?)?['nama'] as String?,
  );
}
