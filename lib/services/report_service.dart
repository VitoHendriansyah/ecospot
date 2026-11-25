import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import '../models/report.dart';

abstract interface class ReportService {
  Future<List<Report>> loadMapReports();
  Future<Uint8List?> loadPreviewPhoto(String reportId);
}

abstract interface class RadiusReportService {
  Future<List<Report>> loadNearbyMapReports(LatLng center, int radiusMeters);
}

class ReportFailure implements Exception {
  const ReportFailure(this.message, {this.isNetworkFailure = false});
  final String message;
  final bool isNetworkFailure;
}
