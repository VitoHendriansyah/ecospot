String formatReportDate(DateTime value) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  final date = value.toLocal();
  String pad(int n) => n.toString().padLeft(2, '0');
  return '${date.day} ${months[date.month - 1]} ${date.year}, ${pad(date.hour)}.${pad(date.minute)}';
}

/// At most two units; timestamps remain the authoritative, precise values.
String? formatReportDuration(Duration value) {
  if (value.isNegative) return null;
  if (value.inMinutes == 0) return 'kurang dari 1 menit';
  if (value.inDays > 0) {
    final hours = value.inHours.remainder(24);
    return '${value.inDays} hari${hours > 0 ? ' $hours jam' : ''}';
  }
  if (value.inHours > 0) {
    final minutes = value.inMinutes.remainder(60);
    return '${value.inHours} jam${minutes > 0 ? ' $minutes menit' : ''}';
  }
  return '${value.inMinutes} menit';
}
