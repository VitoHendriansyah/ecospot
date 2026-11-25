import 'dart:async';

import 'package:ecospot/models/address_result.dart';
import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/report_submission.dart';
import 'package:ecospot/providers/address_search_provider.dart';
import 'package:ecospot/providers/report_provider.dart';
import 'package:ecospot/services/nominatim_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'map_provider_test.dart' show StubReportService;
import 'report_read_service_test.dart' show detailRow;

class FakeNominatim extends NominatimService {
  int calls = 0;
  List<AddressResult> result = [
    const AddressResult(
      label: 'Kota Tanjungpinang',
      position: LatLng(.92, 104.45),
    ),
  ];
  Completer<List<AddressResult>>? pending;
  Object? failure;
  @override
  Future<List<AddressResult>> search(String query) async {
    calls++;
    if (pending != null) return pending!.future;
    if (failure != null) throw failure!;
    return result;
  }
}

class CountingReports extends StubReportService {
  int calls = 0;
  @override
  Future<List<Report>> loadMapReports() {
    calls++;
    return super.loadMapReports();
  }
}

List<Report> filterReports() => [
  Report.fromJson({...detailRow('new'), 'jenis_sampah': 'plastik'}),
  Report.fromJson({
    ...detailRow('verified', status: 'diverifikasi'),
    'jenis_sampah': 'organik',
  }),
  Report.fromJson({
    ...detailRow('processing', status: 'diproses'),
    'jenis_sampah': 'plastik',
  }),
  Report.fromJson({
    ...detailRow('done', status: 'selesai'),
    'jenis_sampah': 'organik',
  }),
  Report.fromJson(detailRow('rejected', status: 'ditolak')),
];

void main() {
  test(
    'filters combine OR within status and AND with waste type, no reload',
    () async {
      final service = CountingReports()..data = filterReports();
      final state = ReportProvider(service);
      addTearDown(state.dispose);
      await state.refresh();
      state.setFilters(
        statuses: {ReportStatus.baru, ReportStatus.diproses},
        wasteTypes: {WasteType.plastik},
      );
      expect(state.filteredReports.map((r) => r.id), ['new', 'processing']);
      state.setFilters(
        statuses: {ReportStatus.selesai},
        wasteTypes: {WasteType.plastik},
      );
      expect(state.filteredReports, isEmpty);
      state.clearFilters();
      expect(state.filteredReports, hasLength(4));
      expect(service.calls, 1);
    },
  );
  test(
    'new report/status update is filtered immediately; rejected remains hidden',
    () async {
      final state = ReportProvider(CountingReports());
      addTearDown(state.dispose);
      state.setFilters(statuses: {ReportStatus.diproses}, wasteTypes: {});
      state.applyUpdated(Report.fromJson(detailRow('new', status: 'baru')));
      expect(state.filteredReports, isEmpty);
      state.applyUpdated(Report.fromJson(detailRow('new', status: 'diproses')));
      expect(state.filteredReports.single.id, 'new');
      state.applyUpdated(Report.fromJson(detailRow('new', status: 'ditolak')));
      expect(state.filteredReports, isEmpty);
      state.clearFilters();
      expect(state.reports, isEmpty);
    },
  );
  test(
    'typing never sends a request; blank submit validates locally',
    () async {
      final service = FakeNominatim();
      addTearDown(service.dispose);
      final state = AddressSearchProvider(service);
      addTearDown(state.dispose);
      state.setQuery('T');
      state.setQuery('Tanjungpinang');
      await Future<void>.delayed(Duration.zero);
      expect(service.calls, 0);
      state.clear();
      await state.search();
      expect(service.calls, 0);
      expect(state.error, contains('Masukkan alamat'));
    },
  );
  test(
    'explicit search has one active request and selection sends no new query',
    () async {
      final service = FakeNominatim()..pending = Completer();
      addTearDown(service.dispose);
      final state = AddressSearchProvider(service)..setQuery('Tanjungpinang');
      addTearDown(state.dispose);
      final request = state.search();
      await state.search();
      expect(service.calls, 1);
      service.pending!.complete(service.result);
      await request;
      state.select(state.results.single);
      expect(state.selected!.label, 'Kota Tanjungpinang');
      expect(state.results, isEmpty);
      expect(service.calls, 1);
      state.clear();
      expect(state.selected, isNull);
    },
  );
  test('editing/clearing query ignores old response and disposal ignores late results', () async {
    final service = FakeNominatim()..pending = Completer();
    addTearDown(service.dispose);
    final state = AddressSearchProvider(service)..setQuery('Lama');
    final old = state.search();
    state.setQuery('Baru');
    service.pending!.complete(service.result);
    await old;
    expect(state.results, isEmpty);
    expect(state.isSearching, isFalse);
    service.pending = Completer();
    final late = state.search();
    state.dispose();
    service.pending!.complete(service.result);
    await late;
    expect(state.results, isEmpty);
  });
  test('search error is friendly and retry remains available', () async {
    final service = FakeNominatim()..failure = StateError('private details');
    addTearDown(service.dispose);
    final state = AddressSearchProvider(service)..setQuery('Alamat');
    addTearDown(state.dispose);
    await state.search();
    expect(state.error, isNot(contains('private')));
    expect(state.isSearching, isFalse);
    service.failure = null;
    await state.search();
    expect(state.results, hasLength(1));
  });
}
