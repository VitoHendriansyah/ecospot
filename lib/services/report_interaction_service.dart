import 'package:latlong2/latlong.dart';

import '../models/comment.dart';
import '../models/report.dart';

class ReportInteractionsData {
  ReportInteractionsData({
    required this.report,
    required this.hasSupported,
    required List<ReportComment> comments,
  }) : comments = List.unmodifiable(comments);
  final Report report;
  final bool hasSupported;
  final List<ReportComment> comments;
}

class SupportResult {
  const SupportResult({required this.report, required this.alreadySupported});
  final Report report;
  final bool alreadySupported;
  String get message => alreadySupported
      ? 'Anda sudah mendukung laporan ini.'
      : 'Terima kasih, dukungan Anda sudah tercatat.';
}

abstract interface class ReportInteractionService {
  Future<ReportInteractionsData> loadInteractions(String reportId);
  Future<SupportResult> supportReport(String reportId);
  Future<ReportComment> addComment({
    required String id,
    required String reportId,
    required String authorId,
    required String text,
  });
  Future<List<Report>> nearbyReports(LatLng position);
}

class InteractionFailure implements Exception {
  const InteractionFailure(this.message, {this.isNetworkFailure = false});
  final String message;
  final bool isNetworkFailure;
}
