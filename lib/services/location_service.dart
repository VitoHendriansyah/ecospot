import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../core/constants/app_config.dart';
import '../core/constants/map_constants.dart';

class LocationResult {
  const LocationResult({
    this.position = MapConstants.defaultCenter,
    this.isDeviceLocation = false,
    this.message,
    this.needsPermission = false,
    this.needsAppSettings = false,
    this.needsGpsSettings = false,
  });
  final LatLng position;
  final bool isDeviceLocation;
  final String? message;
  final bool needsPermission;
  final bool needsAppSettings;
  final bool needsGpsSettings;
}

class LocationService {
  LocationService({GeolocatorPlatform? platform})
    : _platform = platform ?? GeolocatorPlatform.instance;
  final GeolocatorPlatform _platform;

  Future<LocationResult> locate({bool requestPermission = false}) async {
    try {
      if (!await _platform.isLocationServiceEnabled().timeout(
        AppConfig.networkTimeout,
      )) {
        return const LocationResult(
          needsGpsSettings: true,
          message: 'GPS belum aktif. Peta menampilkan pusat Tanjungpinang.',
        );
      }
      var permission = await _platform.checkPermission().timeout(
        AppConfig.networkTimeout,
      );
      if (permission == LocationPermission.denied && requestPermission) {
        // Permission dialogs are user decisions, not network requests.
        permission = await _platform.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        return const LocationResult(
          needsAppSettings: true,
          message: 'Izin lokasi dinonaktifkan. Anda dapat mengaktifkannya di pengaturan aplikasi. Peta tetap dapat digunakan.',
        );
      }
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        return LocationResult(
          needsPermission: true,
          message: requestPermission
              ? 'Izin lokasi ditolak. Peta menampilkan pusat Tanjungpinang.'
              : 'Gunakan tombol Lokasi saya untuk memusatkan peta di posisi Anda.',
        );
      }
      final position = await _platform
          .getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 12),
            ),
          )
          .timeout(AppConfig.networkTimeout);
      if (!position.latitude.isFinite ||
          !position.longitude.isFinite ||
          position.latitude.abs() > 90 ||
          position.longitude.abs() > 180) {
        throw const FormatException('Invalid location');
      }
      return LocationResult(
        position: LatLng(position.latitude, position.longitude),
        isDeviceLocation: true,
      );
    } on TimeoutException {
      return const LocationResult(
        message: 'Lokasi belum ditemukan. Peta menampilkan pusat Tanjungpinang. Silakan coba lagi.',
      );
    } catch (_) {
      return const LocationResult(
        message:
            'Lokasi belum dapat diakses. Peta menampilkan pusat Tanjungpinang.',
      );
    }
  }

  Future<bool> openSettings({required bool gps}) async {
    try {
      return await (gps
              ? _platform.openLocationSettings()
              : _platform.openAppSettings())
          .timeout(AppConfig.networkTimeout);
    } catch (_) {
      return false;
    }
  }
}
