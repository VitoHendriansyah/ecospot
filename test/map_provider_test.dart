import 'dart:async';
import 'dart:typed_data';

import 'package:ecospot/core/constants/map_constants.dart';
import 'package:ecospot/models/report.dart';
import 'package:ecospot/providers/map_provider.dart';
import 'package:ecospot/providers/report_provider.dart';
import 'package:ecospot/services/location_service.dart';
import 'package:ecospot/services/report_service.dart';
import 'package:ecospot/widgets/status_marker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

String pointHex({
  Endian endian = Endian.little,
  int srid = 4326,
  double lat = .9187,
  double lng = 104.4553,
}) {
  final bytes = ByteData(25);
  bytes.setUint8(0, endian == Endian.little ? 1 : 0);
  bytes.setUint32(1, 0x20000001, endian);
  bytes.setUint32(5, srid, endian);
  bytes.setFloat64(9, lng, endian);
  bytes.setFloat64(17, lat, endian);
  return bytes.buffer
      .asUint8List()
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
}

Report exampleReport(ReportStatus status) => Report(
  id: status.name,
  position: MapConstants.defaultCenter,
  wasteType: 'plastik',
  volume: 'kecil',
  status: status,
  supportCount: 2,
);

class StubLocationPlatform extends GeolocatorPlatform {
  bool enabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission requestedPermission = LocationPermission.whileInUse;
  int requests = 0;
  bool timeOut = false;
  @override
  Future<bool> isLocationServiceEnabled() async => enabled;
  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<LocationPermission> requestPermission() async {
    requests++;
    return requestedPermission;
  }

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    if (timeOut) throw TimeoutException('raw detail');
    return Position(
      latitude: 1,
      longitude: 104,
      timestamp: DateTime.now(),
      accuracy: 10,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
  }

  @override
  Future<bool> openAppSettings() async => true;
  @override
  Future<bool> openLocationSettings() async => true;
}

class StubReportService implements ReportService {
  List<Report> data = ReportStatus.values.map(exampleReport).toList();
  bool fail = false;
  Completer<List<Report>>? pending;
  @override
  Future<List<Report>> loadMapReports() async {
    if (pending != null) return pending!.future;
    if (fail) throw const ReportFailure('Laporan belum dapat dimuat.');
    return data;
  }

  @override
  Future<Uint8List?> loadPreviewPhoto(String reportId) async => null;
}

void main() {
  for (final endian in [Endian.little, Endian.big]) {
    test(
      'EWKB ${endian == Endian.little ? "little" : "big"} preserves longitude/latitude order',
      () {
        final point = Report.decodePosition(pointHex(endian: endian));
        expect(point.latitude, closeTo(.9187, .000001));
        expect(point.longitude, closeTo(104.4553, .000001));
      },
    );
  }
  test(
    'GeoJSON accepts numbers, rejects malformed and invalid coordinates',
    () {
      expect(
        Report.decodePosition({
          'type': 'Point',
          'coordinates': [104, 1],
        }).latitude,
        1,
      );
      expect(
        Report.decodePosition('{"type":"Point","coordinates":[104.45,0.92]}')
            .longitude,
        104.45,
      );
      for (final value in [
        null,
        '',
        '0102',
        pointHex(srid: 3857),
        pointHex(lat: double.nan),
        {
          'type': 'Point',
          'coordinates': [104, 91],
        },
      ]) {
        expect(() => Report.decodePosition(value), throwsA(anything));
      }
    },
  );
  test('status colors follow PRD including admin-only grey', () {
    expect(ReportStatus.values.map(reportStatusColor).toList(), [
      Colors.red,
      Colors.blue,
      Colors.orange,
      Colors.green,
      Colors.grey,
    ]);
  });

  test('granted permission resolves device position', () async {
    final result = await LocationService(platform: StubLocationPlatform())
        .locate();
    expect(result.isDeviceLocation, isTrue);
    expect(result.position.latitude, 1);
  });
  test('denied permission defaults without automatically asking', () async {
    final platform = StubLocationPlatform()
      ..permission = LocationPermission.denied;
    final result = await LocationService(platform: platform).locate();
    expect(platform.requests, 0);
    expect(result.position, MapConstants.defaultCenter);
    expect(result.needsPermission, isTrue);
  });
  test('explicit request can be denied; fallback remains usable', () async {
    final platform = StubLocationPlatform()
      ..permission = LocationPermission.denied
      ..requestedPermission = LocationPermission.denied;
    final result = await LocationService(platform: platform)
        .locate(requestPermission: true);
    expect(platform.requests, 1);
    expect(result.position, MapConstants.defaultCenter);
    expect(result.message, contains('ditolak'));
  });
  test('permanent denial directs to app settings', () async {
    final result = await LocationService(
      platform: StubLocationPlatform()
        ..permission = LocationPermission.deniedForever,
    ).locate(requestPermission: true);
    expect(result.needsAppSettings, isTrue);
    expect(result.position, MapConstants.defaultCenter);
  });
  test('disabled GPS directs to location settings and falls back', () async {
    final result = await LocationService(
      platform: StubLocationPlatform()..enabled = false,
    ).locate();
    expect(result.needsGpsSettings, isTrue);
    expect(result.isDeviceLocation, isFalse);
    expect(result.position, MapConstants.defaultCenter);
  });
  test('GPS timeout has friendly fallback message', () async {
    final result = await LocationService(
      platform: StubLocationPlatform()..timeOut = true,
    ).locate();
    expect(result.position, MapConstants.defaultCenter);
    expect(result.message, isNot(contains('raw detail')));
  });

  test('map provider can recover after enabling GPS', () async {
    final platform = StubLocationPlatform()..enabled = false;
    final map = MapProvider(LocationService(platform: platform));
    addTearDown(map.dispose);
    await map.locate();
    expect(map.cameraCenter, MapConstants.defaultCenter);
    platform.enabled = true;
    await map.locate();
    expect(map.location.isDeviceLocation, isTrue);
    expect(map.centerRevision, 2);
  });
  test('provider excludes rejected even if a service returns them', () async {
    final provider = ReportProvider(StubReportService());
    addTearDown(provider.dispose);
    await provider.refresh();
    expect(provider.reports.length, 4);
    expect(
      provider.reports.any((r) => r.status == ReportStatus.ditolak),
      isFalse,
    );
  });
  test('refresh error preserves existing markers and allows retry', () async {
    final service = StubReportService();
    final provider = ReportProvider(service);
    addTearDown(provider.dispose);
    await provider.refresh();
    service.fail = true;
    await provider.refresh();
    expect(provider.reports.length, 4);
    expect(provider.error, isNotNull);
    expect(provider.isLoading, isFalse);
    service.fail = false;
    await provider.refresh();
    expect(provider.error, isNull);
  });
  test(
    'disposing before response does not notify or retain old account data',
    () async {
      final service = StubReportService()..pending = Completer<List<Report>>();
      final provider = ReportProvider(service);
      final future = provider.refresh();
      provider.dispose();
      service.pending!.complete([exampleReport(ReportStatus.baru)]);
      await future;
      expect(provider.reports, isEmpty);
    },
  );
}
