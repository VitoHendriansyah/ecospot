class PushNotice {
  const PushNotice({
    required this.id,
    required this.reportId,
    required this.recipientId,
    required this.title,
    required this.body,
  });
  final String id;
  final String reportId;
  final String recipientId;
  final String title;
  final String body;

  static final _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  static PushNotice? parse(
    Map<String, dynamic> data, {
    String? title,
    String? body,
  }) {
    final report = data['report_id'];
    final recipient = data['recipient_id'];
    final event = data['event_id'];
    if (report is! String ||
        !_uuid.hasMatch(report) ||
        recipient is! String ||
        !_uuid.hasMatch(recipient) ||
        event is! String ||
        event.isEmpty ||
        event.length > 200) {
      return null;
    }
    return PushNotice(
      id: '$recipient:$event',
      reportId: report,
      recipientId: recipient,
      title: title ?? 'EcoSpot',
      body: body ?? 'Ada pembaruan laporan.',
    );
  }
}
