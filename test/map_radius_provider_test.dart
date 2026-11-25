import 'dart:async';

import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/report_submission.dart';
import 'package:ecospot/providers/report_provider.dart';
import 'package:ecospot/services/report_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'map_provider_test.dart' show StubReportService;
import 'phase8_provider_test.dart' show filterReports;
import 'report_read_service_test.dart' show detailRow;

class RadiusReports extends StubReportService implements RadiusReportService {
  RadiusReports() {
    data = filterReports();
    nearby = filterReports();
  }
  List<Report> nearby = [];
  int globalCalls = 0;
  final calls = <({LatLng center, int meters})>[];
  final radiusPending = <int, Completer<List<Report>>>{};
  Object? radiusFailure;
  @override
  Future<List<Report>> loadMapReports() {
    globalCalls++;
    return super.loadMapReports();
  }

  @override
  Future<List<Report>> loadNearbyMapReports(LatLng center, int meters) async {
    calls.add((center: center, meters: meters));
    if (radiusFailure != null) throw radiusFailure!;
    return radiusPending[meters]?.future ?? nearby;
  }
}

Future<void> settledRadius() => Future<void>.delayed(Duration.zero);

void main() {
  test(
    'radius disabled without real center; default Semua does not call RPC',
    () async {
      final service = RadiusReports();
      final state = ReportProvider(service);
      addTearDown(state.dispose);
      await state.refresh();
      expect(state.selectedRadiusKm, isNull);
      expect(state.canFilterRadius, isFalse);
      expect(service.calls, isEmpty);
      state.setFilters(
        statuses: {ReportStatus.baru},
        wasteTypes: {WasteType.plastik},
      );
      state.setRadius(1);
      await settledRadius();
      expect(service.calls, isEmpty);
      expect(state.radiusError, contains('Aktifkan lokasi'));
      expect(state.filteredReports, isEmpty);
      state.setRadius(null);
      expect(state.filteredReports.single.id, 'new');
      expect(state.selectedStatuses, {ReportStatus.baru});
    },
  );

  test('radius combines with status/type, includes Selesai, no local-only distance or rejected data', () async {
    final service = RadiusReports()
      ..nearby = [filterReports()[0], filterReports()[3], filterReports()[4]];
    final state = ReportProvider(service);
    addTearDown(state.dispose);
    await state.refresh();
    state.updateRadiusCenter(const LatLng(.92, 104.45), label: 'Lokasi saya');
    state.setRadius(3);
    await settledRadius();
    expect(service.calls.single.meters, 3000);
    expect(state.filteredReports.map((r) => r.id).toSet(), {'new', 'done'});
    state.setFilters(
      statuses: {ReportStatus.selesai},
      wasteTypes: {WasteType.organik},
    );
    expect(state.filteredReports.single.id, 'done');
    expect(state.selectedRadiusKm, 3);
    expect(state.filterCount, 3);
    expect(service.calls.length, 1);
    expect(service.globalCalls, 1);
    state.setFilters(
      statuses: {ReportStatus.selesai},
      wasteTypes: {WasteType.plastik},
    );
    expect(state.filteredReports, isEmpty);
    state.setRadius(null);
    expect(state.selectedStatuses, {ReportStatus.selesai});
    expect(state.selectedWasteTypes, {WasteType.plastik});
    state.clearFilters();
    expect(state.filteredReports, hasLength(4));
    expect(state.filterCount, 0);
  });

  test('GPS/search center changes requery; clearing location fails closed and keeps other filters', () async {
    final service = RadiusReports();
    final state = ReportProvider(service);
    addTearDown(state.dispose);
    await state.refresh();
    state.updateRadiusCenter(const LatLng(1, 100), label: 'Lokasi saya');
    state.setRadius(5);
    await settledRadius();
    state.setFilters(statuses: {ReportStatus.baru}, wasteTypes: {});
    state.updateRadiusCenter(const LatLng(2, 101), label: 'Hasil pencarian');
    await settledRadius();
    expect(service.calls.last.center, const LatLng(2, 101));
    expect(service.calls.last.meters, 5000);
    state.updateRadiusCenter(null);
    await settledRadius();
    expect(state.canFilterRadius, isFalse);
    expect(state.filteredReports, isEmpty);
    expect(state.selectedStatuses, {ReportStatus.baru});
    expect(service.calls.length, 2);
    state.updateRadiusCenter(const LatLng(1, 100), label: 'Lokasi saya');
    await settledRadius();
    expect(service.calls.length, 3);
    expect(state.radiusError, isNull);
  });

  test(
    'out-of-order RPC and clearing radius cannot restore old results',
    () async {
      final service = RadiusReports()
        ..radiusPending[1000] = Completer()
        ..radiusPending[3000] = Completer();
      final state = ReportProvider(service);
      addTearDown(state.dispose);
      await state.refresh();
      state.updateRadiusCenter(const LatLng(1, 100));
      state.setRadius(1);
      state.setRadius(3);
      service.radiusPending[3000]!.complete([filterReports()[3]]);
      await settledRadius();
      expect(state.filteredReports.single.id, 'done');
      service.radiusPending[1000]!.complete([filterReports()[0]]);
      await settledRadius();
      expect(state.filteredReports.single.id, 'done');
      service.radiusPending[5000] = Completer();
      state.setRadius(5);
      state.clearFilters();
      service.radiusPending[5000]!.completeError(
        const ReportFailure('Old error'),
      );
      await settledRadius();
      expect(state.filteredReports, hasLength(4));
      expect(state.radiusError, isNull);
      expect(state.isRadiusLoading, isFalse);
    },
  );

  test('network failure never shows outside-radius cache; retry and server-only new report work', () async {
    final service = RadiusReports()
      ..radiusFailure = const ReportFailure('Koneksi radius terganggu.');
    final state = ReportProvider(service);
    addTearDown(state.dispose);
    await state.refresh();
    state.updateRadiusCenter(const LatLng(1, 100));
    state.setRadius(1);
    await settledRadius();
    expect(state.radiusError, 'Koneksi radius terganggu.');
    expect(state.filteredReports, isEmpty);
    service.radiusFailure = null;
    service.nearby = [Report.fromJson(detailRow('server-only'))];
    await state.refreshRadius();
    expect(state.filteredReports.single.id, 'server-only');
    state.applyUpdated(Report.fromJson(detailRow('outside')));
    await settledRadius();
    expect(state.filteredReports.single.id, 'server-only');
    expect(state.reports.any((r) => r.id == 'outside'), isTrue);
  });

  test('disposed provider ignores radiusPending radius response', () async {
    final service = RadiusReports()..radiusPending[1000] = Completer();
    final state = ReportProvider(service);
    state.updateRadiusCenter(const LatLng(1, 100));
    state.setRadius(1);
    state.dispose();
    service.radiusPending[1000]!.complete(filterReports());
    await settledRadius();
    expect(state.reports, isEmpty);
  });
}
