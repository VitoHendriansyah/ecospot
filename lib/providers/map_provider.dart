import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../core/constants/map_constants.dart';
import '../services/location_service.dart';

class MapProvider extends ChangeNotifier {
  MapProvider(this._service);
  final LocationService _service;
  LocationResult location = const LocationResult();
  LatLng cameraCenter = MapConstants.defaultCenter;
  double cameraZoom = MapConstants.defaultZoom;
  bool isLocating = false;
  bool initialized = false;
  bool _disposed = false;
  int centerRevision = 0;

  void rememberCamera(LatLng center, double zoom) {
    cameraCenter = center;
    cameraZoom = zoom;
  }

  Future<void> locate({bool requestPermission = false}) async {
    if (isLocating) return;
    isLocating = true;
    notifyListeners();
    try {
      final result = await _service.locate(
        requestPermission: requestPermission,
      );
      if (_disposed) return;
      location = result;
      cameraCenter = result.position;
      centerRevision++;
    } catch (_) {
      if (_disposed) return;
      location = const LocationResult(
        message:
            'Lokasi belum dapat diakses. Peta menampilkan pusat Tanjungpinang.',
      );
      cameraCenter = MapConstants.defaultCenter;
      centerRevision++;
    } finally {
      initialized = true;
      isLocating = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> openSettings() async {
    final opened = await _service.openSettings(gps: location.needsGpsSettings);
    if (_disposed || opened) return;
    location = LocationResult(
      position: location.position,
      message:
          'Pengaturan belum dapat dibuka. Silakan buka Pengaturan di HP Anda.',
    );
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
