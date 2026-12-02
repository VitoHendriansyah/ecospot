import 'dart:async';
import 'dart:typed_data';

import 'phase11_provider_test.dart' show FakeShare;

import 'package:ecospot/models/region_recap.dart';
import 'package:ecospot/models/report.dart';
import 'package:ecospot/providers/region_recap_provider.dart';
import 'package:ecospot/screens/admin/region_recap_screen.dart';
import 'package:ecospot/services/admin_service.dart';
import 'package:ecospot/services/region_recap_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const recapScope = RegionOption(
  id: 'district-a',
  name: 'Kecamatan A',
  level: 'kecamatan',
  parentId: 'city',
);
const recapKelA = RegionOption(
  id: 'kel-a',
  name: 'Kelurahan A',
  level: 'kelurahan',
  parentId: 'district-a',
);
const recapKelB = RegionOption(
  id: 'kel-b',
  name: 'Kelurahan B',
  level: 'kelurahan',
  parentId: 'district-a',
);
const recapCounts = <ReportStatus, int>{
  ReportStatus.baru: 2,
  ReportStatus.diverifikasi: 1,
  ReportStatus.diproses: 1,
  ReportStatus.selesai: 1,
  ReportStatus.ditolak: 1,
};

RegionRecap recapFixture({
  RegionOption scope = recapScope,
  List<RegionOption> regions = const [recapScope, recapKelA, recapKelB],
  RegionOption selected = recapScope,
  RecapPeriod period = RecapPeriod.all,
  String groupLevel = 'kecamatan',
  List<int> years = const [2026, 2024],
  int? year,
  bool empty = false,
}) => RegionRecap(
  scope: scope,
  selected: selected,
  regions: regions,
  groupLevel: groupLevel,
  period: period,
  asOf: DateTime.utc(2026, 11, 25, 8),
  periodStart: period == RecapPeriod.all
      ? null
      : DateTime.utc(year ?? 2026, 1, 1).subtract(const Duration(hours: 7)),
  periodEnd: period == RecapPeriod.all
      ? null
      : DateTime.utc(
          (year ?? 2026) + 1,
          1,
          1,
        ).subtract(const Duration(hours: 7)),
  years: empty ? [] : years,
  selectedYear: empty || years.isEmpty ? null : year ?? years.first,
  total: empty ? 0 : 6,
  counts: empty ? const {} : recapCounts,
  rows: empty
      ? []
      : [
          RegionRecapRow(
            id: selected.id,
            name: selected.name,
            level: selected.level,
            total: 6,
            counts: recapCounts,
          ),
        ],
  annual: empty
      ? []
      : [
          for (final year in years)
            YearRecap(year: year, total: 6, counts: recapCounts),
        ],
  monthly: empty
      ? []
      : [
          for (var month = 1; month <= 12; month++)
            MonthRecap(
              month: month,
              total: month == 1 ? 6 : 0,
              counts: month == 1 ? recapCounts : const {},
            ),
        ],
  durations: empty
      ? []
      : [
          for (final key in [
            'created_verified',
            'verified_processing',
            'processing_completed',
            'created_completed',
          ])
            ResponseMetric(
              key: key,
              n: key == 'created_completed' ? 0 : 4,
              meanSeconds: key == 'created_completed' ? null : 5400,
              medianSeconds: key == 'created_completed' ? null : 3600,
            ),
        ],
  forwardedCount: empty ? 0 : 2,
  waitingVerificationCount: empty ? 0 : 3,
);

class RecapRequest {
  const RecapRequest(this.wilayahId, this.level, this.period, this.year);
  final String? wilayahId;
  final String? level;
  final RecapPeriod period;
  final int? year;
}

class FakeRegionRecapService implements RegionRecapService {
  final requests = <RecapRequest>[];
  Future<RegionRecap> Function(RecapRequest)? respond;
  bool fail = false;
  bool empty = false;
  @override
  Future<RegionRecap> loadRegionRecap({
    String? wilayahId,
    String? groupLevel,
    RecapPeriod period = RecapPeriod.all,
    int? year,
  }) async {
    final request = RecapRequest(wilayahId, groupLevel, period, year);
    requests.add(request);
    if (fail) throw const AdminFailure('Akses rekap ditolak.');
    if (respond != null) return respond!(request);
    final selected = wilayahId == recapKelA.id ? recapKelA : recapScope;
    return recapFixture(
      selected: selected,
      groupLevel: groupLevel ?? selected.level,
      period: period,
      year: year,
      empty: empty,
    );
  }
}

class ExportRecapFake extends FakeRegionRecapService
    implements RegionRecapExportService {
  int exports = 0;
  RegionRecap? exportedSelection;
  Completer<RegionRecapExport>? pending;
  @override
  Future<RegionRecapExport> loadRegionRecapExport(RegionRecap selection) async {
    exports++;
    exportedSelection = selection;
    return pending?.future ??
        RegionRecapExport(Uint8List.fromList([1, 2, 3]), 'ecospot.csv');
  }
}

Future<void> recapScrollTo(WidgetTester tester, Finder finder) async {
  final scrollable = find
      .descendant(of: find.byType(ListView), matching: find.byType(Scrollable))
      .first;
  final position = tester.state<ScrollableState>(scrollable).position;
  position.jumpTo(0);
  await tester.pumpAndSettle();
  for (var attempt = 0; attempt < 100; attempt++) {
    if (finder.evaluate().isNotEmpty) {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      return;
    }
    position.jumpTo(
      (position.pixels + 100).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
    await tester.pumpAndSettle();
  }
  throw StateError('Recap target not found: $finder');
}

void main() {
  test('CSV export prevents duplicate work and filter changes; cancelled scope does not share', () async {
    final service = ExportRecapFake()..pending = Completer();
    final state = RegionRecapProvider(service);
    addTearDown(state.dispose);
    await state.refresh();
    final share = FakeShare();
    final request = state.export(share, canShare: () => false);
    await state.export(share);
    await state.selectPeriod(RecapPeriod.year);
    expect(service.exports, 1);
    expect(state.period, RecapPeriod.all);
    service.pending!.complete(RegionRecapExport(Uint8List(1), 'ecospot.csv'));
    await request;
    expect(share.calls, 0);
    service.pending = null;
    await state.export(share);
    expect(share.calls, 1);
    expect(state.isExporting, isFalse);
  });

  testWidgets(
    'level comes first and limits region dropdown to that level, with return to parent',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: RegionRecapScreen(service: FakeRegionRecapService())),
      );
      await tester.pumpAndSettle();
      DropdownButton<String> select(String key) =>
          tester.widget<DropdownButton<String>>(
            find.descendant(
              of: find.byKey(ValueKey(key)),
              matching: find.byType(DropdownButton<String>),
            ),
          );
      expect(
        tester
            .getTopLeft(find.byKey(const ValueKey('recap-level-kecamatan')))
            .dy,
        lessThan(
          tester
              .getTopLeft(find.byKey(const ValueKey('recap-region-district-a')))
              .dy,
        ),
      );
      select('recap-level-kecamatan').onChanged!('kelurahan');
      await tester.pumpAndSettle();
      expect(select('recap-region-kel-a').items!.map((item) => item.value), [
        'kel-a',
        'kel-b',
      ]);
      expect(select('recap-level-kelurahan').items!.map((item) => item.value), [
        'kecamatan',
        'kelurahan',
      ]);
      select('recap-level-kelurahan').onChanged!('kecamatan');
      await tester.pumpAndSettle();
      expect(
        select('recap-region-district-a').items!.map((item) => item.value),
        ['district-a'],
      );
      expect(tester.takeException(), isNull);
    },
  );

  test('late responses cannot replace newer period results', () async {
    final first = Completer<RegionRecap>();
    final second = Completer<RegionRecap>();
    final service = FakeRegionRecapService()
      ..respond = (request) =>
          request.period == RecapPeriod.all ? first.future : second.future;
    final state = RegionRecapProvider(service);
    addTearDown(state.dispose);
    final older = state.refresh();
    final newer = state.selectPeriod(RecapPeriod.year);
    second.complete(recapFixture(period: RecapPeriod.year, year: 2024));
    await newer;
    first.complete(recapFixture());
    await older;
    expect(state.data!.period, RecapPeriod.year);
    expect(state.year, 2024);
    expect(state.isLoading, isFalse);
  });

  test('denial clears protected result; retry and disposal do not retain stale data', () async {
    final service = FakeRegionRecapService();
    final state = RegionRecapProvider(service);
    await state.refresh();
    expect(state.data, isNotNull);
    service.fail = true;
    await state.refresh();
    expect(state.data, isNull);
    expect(state.error, 'Akses rekap ditolak.');
    service.fail = false;
    final pending = Completer<RegionRecap>();
    service.respond = (_) => pending.future;
    final request = state.refresh();
    state.dispose();
    pending.complete(recapFixture());
    await request;
    expect(state.data, isNull);
  });

  test('region changes reset year and constrain grouping to supported descendant levels', () async {
    final service = FakeRegionRecapService();
    final state = RegionRecapProvider(service);
    addTearDown(state.dispose);
    await state.refresh();
    await state.selectLevel('kota');
    expect(service.requests, hasLength(1));
    await state.selectPeriod(RecapPeriod.year);
    await state.selectYear(2024);
    expect(service.requests.last.year, 2024);
    await state.selectYear(2025);
    expect(service.requests.last.year, 2024);
    await state.selectLevel('kelurahan');
    await state.selectRegion(recapKelA.id);
    expect(service.requests.last.wilayahId, recapKelA.id);
    expect(service.requests.last.year, isNull);
    expect(service.requests.last.level, 'kelurahan');
    final count = service.requests.length;
    await state.selectRegion('district-b');
    await state.selectLevel('rt');
    expect(service.requests.length, count);
    await state.selectLevel('kecamatan');
    expect(service.requests.last.wilayahId, recapScope.id);
    expect(service.requests.last.level, 'kecamatan');
  });

  test(
    'duration formatting preserves n=0 absence and valid instantaneous events',
    () {
      expect(formatRecapDuration(null), 'Belum ada data');
      expect(formatRecapDuration(double.nan), 'Belum ada data');
      expect(formatRecapDuration(-1), 'Belum ada data');
      expect(formatRecapDuration(0), '0 detik');
      expect(formatRecapDuration(0.5), 'kurang dari 1 detik');
      expect(formatRecapDuration(5400), '1 jam 30 menit');
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets(
      'small $brightness recap includes scoped filters, definitions, durations and charts',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final service = FakeRegionRecapService();
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              colorSchemeSeed: Colors.green,
              brightness: brightness,
            ),
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
              child: RegionRecapScreen(service: service),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Cakupan akun: Kecamatan A'),
          findsOneWidget,
        );
        expect(find.textContaining('Kecamatan B'), findsNothing);
        final regionSelector = tester.widget<DropdownButton<String>>(
          find.descendant(
            of: find.byKey(const ValueKey('recap-region-district-a')),
            matching: find.byType(DropdownButton<String>),
          ),
        );
        expect(regionSelector.items!.map((item) => item.value), ['district-a']);
        expect(tester.takeException(), isNull);
        await recapScrollTo(
          tester,
          find.byKey(const ValueKey('recap-section-response')),
        );
        await tester.tap(find.byKey(const ValueKey('recap-section-response')));
        await tester.pumpAndSettle();
        await recapScrollTo(tester, find.byTooltip('Definisi Waktu respons'));
        await tester.tap(find.byTooltip('Definisi Waktu respons'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('median adalah nilai tengah'),
          findsOneWidget,
        );
        await tester.tap(find.text('Tutup'));
        await tester.pumpAndSettle();
        await recapScrollTo(
          tester,
          find.byKey(const ValueKey('response-metric-created_verified')),
        );
        expect(find.text('Rata-rata: 1 jam 30 menit'), findsWidgets);
        expect(find.text('Median: 1 jam 0 menit'), findsWidgets);
        expect(
          find.text('n = 4 laporan dengan pasangan log yang valid'),
          findsWidgets,
        );
        await recapScrollTo(tester, find.text('Menunggu verifikasi > 2 hari'));
        expect(
          find.textContaining(
            'tidak mengikuti filter periode · lebih dari 48 jam',
          ),
          findsOneWidget,
        );
        await recapScrollTo(
          tester,
          find.byKey(const ValueKey('recap-section-trends')),
        );
        await tester.tap(find.byKey(const ValueKey('recap-section-trends')));
        await tester.pumpAndSettle();
        await recapScrollTo(tester, find.text('Perbandingan antar tahun'));
        expect(
          find.textContaining('Seluruh tahun pada wilayah terpilih'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'year selector uses actual years only and defaults to newest; month chart lists all months',
    (tester) async {
      final service = FakeRegionRecapService();
      await tester.pumpWidget(
        MaterialApp(home: RegionRecapScreen(service: service)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('recap-period-all')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Per tahun').last);
      await tester.pumpAndSettle();
      final selected = tester.widget<DropdownButton<int>>(
        find.descendant(
          of: find.byKey(const ValueKey('recap-year-2026')),
          matching: find.byType(DropdownButton<int>),
        ),
      );
      expect(selected.items!.map((item) => item.value), [2026, 2024]);
      expect(selected.value, 2026);
      await tester.tap(find.byKey(const ValueKey('recap-year-2026')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2024').last);
      await tester.pumpAndSettle();
      expect(service.requests.last.year, 2024);
      await recapScrollTo(
        tester,
        find.byKey(const ValueKey('recap-section-trends')),
      );
      await tester.tap(find.byKey(const ValueKey('recap-section-trends')));
      await tester.pumpAndSettle();
      await recapScrollTo(tester, find.text('Rincian per bulan 2024'));
      await recapScrollTo(tester, find.text('Januari · 6 laporan'));
      expect(find.text('Januari · 6 laporan'), findsOneWidget);
      await recapScrollTo(tester, find.text('Desember · Belum ada data'));
      expect(find.text('Desember · Belum ada data'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('empty scope has no invented year, mean or cohort total', (
    tester,
  ) async {
    final service = FakeRegionRecapService()..empty = true;
    await tester.pumpWidget(
      MaterialApp(home: RegionRecapScreen(service: service)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('recap-period-all')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Per tahun').last);
    await tester.pumpAndSettle();
    final years = tester.widget<DropdownButton<int>>(
      find.descendant(
        of: find.byKey(const ValueKey('recap-year-null')),
        matching: find.byType(DropdownButton<int>),
      ),
    );
    expect(years.items, isEmpty);
    expect(years.onChanged, isNull);
    await recapScrollTo(tester, find.text('Jumlah laporan dalam periode'));
    await recapScrollTo(
      tester,
      find.byKey(const ValueKey('recap-empty-period')),
    );
    expect(find.text('Belum ada data'), findsWidgets);
    expect(find.text('0 laporan'), findsNothing);
    await recapScrollTo(
      tester,
      find.byKey(const ValueKey('recap-section-response')),
    );
    await tester.tap(find.byKey(const ValueKey('recap-section-response')));
    await tester.pumpAndSettle();
    await recapScrollTo(tester, find.byTooltip('Definisi Waktu respons'));
    expect(find.text('Rata-rata: 0 detik'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
