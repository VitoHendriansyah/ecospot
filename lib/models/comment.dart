class ReportComment {
  const ReportComment({
    required this.id,
    required this.reportId,
    required this.authorId,
    required this.text,
    required this.createdAt,
    this.authorName,
  });
  final String id;
  final String reportId;
  final String authorId;
  final String text;
  final DateTime createdAt;
  final String? authorName;

  factory ReportComment.fromJson(Map<String, dynamic> row) => ReportComment(
    id: row['id'] as String,
    reportId: row['report_id'] as String,
    authorId: row['user_id'] as String,
    text: row['isi'] as String,
    createdAt: DateTime.parse(row['created_at'] as String),
    authorName: (row['author'] as Map?)?['nama'] as String?,
  );
}
