import 'package:latlong2/latlong.dart';

class MapConstants {
  // PRD section 5: central Tanjungpinang when GPS is unavailable.
  static const defaultCenter = LatLng(0.9187, 104.4553);
  static const defaultZoom = 14.0;
  static const tileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const userAgentPackageName = 'com.ecospot.ecospot';
}
