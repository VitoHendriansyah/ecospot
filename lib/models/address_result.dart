import 'package:latlong2/latlong.dart';

class AddressResult {
  const AddressResult({required this.label, required this.position});
  final String label;
  final LatLng position;

  factory AddressResult.fromJson(Map<String, dynamic> row) {
    final lat = double.parse(row['lat'].toString());
    final lng = double.parse(row['lon'].toString());
    final label = row['display_name'] as String;
    if (!lat.isFinite ||
        !lng.isFinite ||
        lat.abs() > 90 ||
        lng.abs() > 180 ||
        label.trim().isEmpty) {
      throw const FormatException('Invalid geocoding result');
    }
    return AddressResult(label: label, position: LatLng(lat, lng));
  }
}
