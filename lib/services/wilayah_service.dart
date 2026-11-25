import 'package:latlong2/latlong.dart';

import '../models/wilayah.dart';

abstract interface class WilayahService {
  Future<List<Wilayah>> loadWilayah();
  Future<List<String>> findWilayah(LatLng position);
  Future<void> setReportWilayah(String reportId, String wilayahId);
}

class WilayahFailure implements Exception {
  const WilayahFailure(this.message);
  final String message;
}
